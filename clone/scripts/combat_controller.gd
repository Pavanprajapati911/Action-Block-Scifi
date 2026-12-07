extends Node3D
class_name CombatController

## Map-agnostic combat scene controller.
## Attach to your level root (or place as a child node) alongside Player (player.tscn),
## CombatHUD (combat_hud.tscn), and any MannequinTarget / TargetBlock enemies.

@export var player_path: NodePath = ^"Player"
@export var hud_path: NodePath = ^"CombatHUD"
@export var targets_root_path: NodePath = ^"Targets"
@export var show_recoil_panel: bool = true

var player: ActionPlayer
var hud: CanvasLayer
var targets_root: Node

var crosshair: Control
var hitmarker: Control
var score_label: Label
var cursor_prompt: PanelContainer
var recoil_panel: PanelContainer
var recoil_vbox: VBoxContainer

var _hits: int = 0
var _targets_destroyed: int = 0
var _is_first_person: bool = false
var _weapon_name: String = "SCIFI RIFLE"
var _is_aiming: bool = false
var _crosshair_spread: float = 0.0
var _hitmarker_timer: float = 0.0
var _recoil_reset_callbacks: Array[Callable] = []

func _ready() -> void:
	player = get_node_or_null(player_path) as ActionPlayer
	hud = get_node_or_null(hud_path) as CanvasLayer
	if not hud:
		hud = get_node_or_null("HUD") as CanvasLayer
	targets_root = get_node_or_null(targets_root_path)

	if hud:
		crosshair = hud.get_node_or_null("Crosshair") as Control
		hitmarker = hud.get_node_or_null("Hitmarker") as Control
		score_label = hud.get_node_or_null("TopLeftPanel/Margin/ScoreLabel") as Label
		cursor_prompt = hud.get_node_or_null("CursorPrompt") as PanelContainer
		recoil_panel = hud.get_node_or_null("RecoilPanel") as PanelContainer
		recoil_vbox = hud.get_node_or_null("RecoilPanel/Margin/VBox") as VBoxContainer
		if recoil_panel:
			recoil_panel.visible = show_recoil_panel

	if player:
		player.shot_fired.connect(_on_shot_fired)
		player.projectile_hit.connect(_on_projectile_hit)
		player.view_mode_changed.connect(_on_view_mode_changed)
		player.weapon_changed.connect(_on_weapon_changed)
		player.aim_changed.connect(_on_aim_changed)
		_is_first_person = player.is_first_person()
		_weapon_name = player.get_weapon_name()

	if targets_root:
		_connect_targets_recursive(targets_root)

	if hitmarker:
		hitmarker.visible = false
	_update_score_label()
	if show_recoil_panel:
		_setup_recoil_panel()

func _connect_targets_recursive(node: Node) -> void:
	for child in node.get_children():
		if child is TargetBlock or child is MannequinTarget:
			if not child.destroyed.is_connected(_on_target_destroyed):
				child.destroyed.connect(_on_target_destroyed)
		_connect_targets_recursive(child)

func _process(delta: float) -> void:
	if _crosshair_spread > 0.01:
		_crosshair_spread = lerpf(_crosshair_spread, 0.0, minf(1.0, delta * 14.0))
	else:
		_crosshair_spread = 0.0
	if crosshair:
		var base_scale := 0.68 if _is_aiming else 1.0
		crosshair.scale = Vector2.ONE * (base_scale + _crosshair_spread * 0.45)

	if hitmarker:
		if _hitmarker_timer > 0.0:
			_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
			hitmarker.visible = _hitmarker_timer > 0.0
			hitmarker.modulate.a = clampf(_hitmarker_timer / 0.12, 0.0, 1.0)
		else:
			hitmarker.visible = false

	if cursor_prompt:
		if not DisplayServer.get_name().contains("headless"):
			cursor_prompt.visible = (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
		else:
			cursor_prompt.visible = false

func _on_shot_fired() -> void:
	_crosshair_spread = 1.0

func _on_projectile_hit(hit_node: Node) -> void:
	if hit_node is TargetBlock or hit_node is MannequinTarget or hit_node is RigidBody3D or hit_node is PhysicalBone3D:
		_hits += 1
		_hitmarker_timer = 0.14
		_update_score_label()

func _on_target_destroyed() -> void:
	_targets_destroyed += 1
	_update_score_label()

func _on_view_mode_changed(is_fp: bool) -> void:
	_is_first_person = is_fp
	_update_score_label()

func _on_weapon_changed(wname: String) -> void:
	_weapon_name = wname
	_update_score_label()

func _on_aim_changed(aiming: bool) -> void:
	_is_aiming = aiming

func _update_score_label() -> void:
	if not score_label:
		return
	var view_tag := "1ST PERSON" if _is_first_person else "3RD PERSON"
	score_label.text = "HITS  %d   |   TARGETS  %d   |   %s   |   %s" % [_hits, _targets_destroyed, _weapon_name, view_tag]

func _setup_recoil_panel() -> void:
	if not player or not recoil_vbox:
		return
	var gun: ScifiGun = player.get_gun()
	if not gun:
		return

	_add_recoil_slider("Gun Kick", 0.0, 2.5, 0.05, gun.recoil_kick_amount, func(v: float) -> void:
		if player.get_gun():
			player.get_gun().recoil_kick_amount = v
	)
	_add_recoil_slider("Gun Pitch (deg)", 0.0, 35.0, 0.5, gun.recoil_pitch_deg, func(v: float) -> void:
		if player.get_gun():
			player.get_gun().recoil_pitch_deg = v
	)
	_add_recoil_slider("Gun Recovery", 2.0, 30.0, 0.5, gun.recoil_recovery_speed, func(v: float) -> void:
		if player.get_gun():
			player.get_gun().recoil_recovery_speed = v
	)
	_add_recoil_slider("Cam Kick (deg)", 0.0, 12.0, 0.2, player.camera_recoil_deg, func(v: float) -> void:
		player.camera_recoil_deg = v
	)
	_add_recoil_slider("Cam Recovery", 2.0, 30.0, 0.5, player.camera_recoil_recovery, func(v: float) -> void:
		player.camera_recoil_recovery = v
	)
	_add_recoil_slider("FPS Cam Scale", 0.0, 1.5, 0.05, player.fps_camera_recoil_scale, func(v: float) -> void:
		player.fps_camera_recoil_scale = v
	)
	_add_recoil_slider("Anim Fade Out", 0.02, 0.40, 0.01, player.shoot_anim_fadeout, func(v: float) -> void:
		player.set_shoot_anim_fadeout(v)
	)
	_add_recoil_slider("Shots / Sec", 1.0, 20.0, 0.5, 1.0 / maxf(0.01, player.fire_interval), func(v: float) -> void:
		player.fire_interval = 1.0 / maxf(0.1, v)
	)
	_add_recoil_slider("Hand Wobble", 0.0, 1.0, 0.05, player.hand_wobble, func(v: float) -> void:
		player.set_hand_wobble(v)
	)

	var anim_toggle := CheckBox.new()
	anim_toggle.text = "Play Shoot Anim"
	anim_toggle.button_pressed = player.play_shoot_anim
	anim_toggle.toggled.connect(func(pressed: bool) -> void:
		player.play_shoot_anim = pressed
	)
	recoil_vbox.add_child(anim_toggle)
	_recoil_reset_callbacks.append(func() -> void:
		anim_toggle.button_pressed = false
	)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Defaults"
	reset_btn.pressed.connect(func() -> void:
		for cb in _recoil_reset_callbacks:
			cb.call()
	)
	recoil_vbox.add_child(reset_btn)

func _add_recoil_slider(label_text: String, min_v: float, max_v: float, step_v: float, default_v: float, on_change: Callable) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)

	var header := HBoxContainer.new()
	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val_lbl := Label.new()
	val_lbl.text = "%.2f" % default_v
	header.add_child(name_lbl)
	header.add_child(val_lbl)
	row.add_child(header)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = default_v
	slider.value_changed.connect(func(val: float) -> void:
		val_lbl.text = "%.2f" % val
		on_change.call(val)
	)
	row.add_child(slider)
	recoil_vbox.add_child(row)

	_recoil_reset_callbacks.append(func() -> void:
		slider.value = default_v
	)
