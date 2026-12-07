extends Node3D
class_name CombatController

## Map-agnostic combat scene controller.
## Attach to your level root (or place as a child node) alongside Player (player.tscn),
## CombatHUD (combat_hud.tscn), and any MannequinTarget / TargetBlock enemies.

const DamageArcScript := preload("res://scripts/damage_arc.gd")
const SquadDirectorScript := preload("res://scripts/squad_director.gd")
const TacticalNPCScript := preload("res://scripts/tactical_npc.gd")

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
var _alert_label: String = "STANDBY"
var _alive_hostiles: int = 0
var _director: Node

# Vitals & Tactical Combat Feedback UI
var _hp_bar: ProgressBar
var _shield_bar: ProgressBar
var _hp_val_label: Label
var _shield_val_label: Label
var _damage_arc: Control
var _flash_rect: ColorRect
var _flash_timer: float = 0.0
var _flash_color: Color = Color(1.0, 0.12, 0.22, 0.0)
var _low_hp_ratio: float = 1.0
var _death_overlay: ColorRect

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
		player.health_changed.connect(_on_health_changed)
		player.damage_taken.connect(_on_damage_taken)
		player.player_died.connect(_on_player_died)
		player.player_respawned.connect(_on_player_respawned)
		_is_first_person = player.is_first_person()
		_weapon_name = player.get_weapon_name()

	if targets_root:
		_connect_targets_recursive(targets_root)

	_director = get_parent().get_node_or_null("SquadDirector")
	if _director != null and _director.has_signal("squad_status_changed"):
		_director.connect("squad_status_changed", _on_squad_status_changed)
		_alert_label = str(_director.get("alert_state"))
		_alive_hostiles = int(_director.call("get_alive_count"))

	if hitmarker:
		hitmarker.visible = false
	_setup_tactical_vitals_hud()
	if player:
		_on_health_changed(player.get_health(), player.max_health, player.get_shield(), player.max_shield)
	_update_score_label()
	if show_recoil_panel:
		_setup_recoil_panel()

func _connect_targets_recursive(node: Node) -> void:
	for child in node.get_children():
		if child is TargetBlock or child is MannequinTarget or child.is_in_group("enemy_npc") or child.get_script() == TacticalNPCScript:
			if child.has_signal("destroyed") and not child.is_connected("destroyed", _on_target_destroyed):
				child.connect("destroyed", _on_target_destroyed)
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

	if _flash_rect != null:
		if _flash_timer > 0.0:
			_flash_timer = maxf(0.0, _flash_timer - delta)
			var a := (_flash_timer / 0.24) * 0.24
			_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, a)
		elif _low_hp_ratio < 0.36:
			var pulse := 0.07 + 0.05 * sin(Time.get_ticks_msec() * 0.008)
			_flash_rect.color = Color(0.95, 0.08, 0.16, pulse)
		else:
			_flash_rect.color = Color(0.0, 0.0, 0.0, 0.0)

func _on_shot_fired() -> void:
	_crosshair_spread = 1.0

func _on_projectile_hit(hit_node: Node) -> void:
	if hit_node is TargetBlock or hit_node is MannequinTarget or hit_node.is_in_group("enemy_npc") or hit_node is RigidBody3D or hit_node is PhysicalBone3D:
		_hits += 1
		_hitmarker_timer = 0.14
		_update_score_label()

func _on_target_destroyed() -> void:
	_targets_destroyed += 1
	_update_score_label()

func _on_squad_status_changed(alert_name: String, alive_cnt: int) -> void:
	_alert_label = alert_name
	_alive_hostiles = alive_cnt
	_update_score_label()

func _on_health_changed(hp: float, max_hp: float, shield: float, max_sh: float) -> void:
	_low_hp_ratio = hp / maxf(1.0, max_hp)
	if _hp_bar != null:
		_hp_bar.max_value = max_hp
		_hp_bar.value = hp
	if _shield_bar != null:
		_shield_bar.max_value = max_sh
		_shield_bar.value = shield
	if _hp_val_label != null:
		_hp_val_label.text = "%d" % int(ceilf(hp))
	if _shield_val_label != null:
		_shield_val_label.text = "%d" % int(ceilf(shield))

func _on_damage_taken(source_world_pos: Vector3, _amount: float, shield_hit: bool) -> void:
	if _damage_arc != null:
		_damage_arc.add_hit(source_world_pos, shield_hit)
	_flash_color = Color(0.18, 0.85, 1.0, 1.0) if shield_hit else Color(1.0, 0.10, 0.20, 1.0)
	_flash_timer = 0.24

func _on_player_died() -> void:
	if _death_overlay != null:
		_death_overlay.visible = true

func _on_player_respawned() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false
	if _damage_arc != null:
		_damage_arc.clear_all()
	_flash_timer = 0.0

func _setup_tactical_vitals_hud() -> void:
	if hud == null:
		return

	# Full-screen subtle damage/shield flash & low-HP tint
	_flash_rect = ColorRect.new()
	_flash_rect.name = "DamageFlash"
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	hud.add_child(_flash_rect)
	hud.move_child(_flash_rect, 0)

	# 360-degree directional incoming-fire arc around crosshair
	_damage_arc = DamageArcScript.new()
	_damage_arc.name = "DamageArcOverlay"
	_damage_arc.set("player", player)
	hud.add_child(_damage_arc)

	# Bottom-left Vitals Card (above ControlsHint)
	var panel := PanelContainer.new()
	panel.name = "VitalsPanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 20.0
	panel.offset_top = -132.0
	panel.offset_right = 310.0
	panel.offset_bottom = -64.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.05, 0.07, 0.11, 0.78)
	pstyle.border_color = Color(0.24, 0.80, 0.96, 0.55)
	pstyle.set_border_width_all(1)
	pstyle.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", pstyle)
	hud.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	# Shield Row
	var sh_row := _make_vital_row("SHIELD", Color(0.18, 0.88, 1.0))
	vbox.add_child(sh_row["row"])
	_shield_bar = sh_row["bar"]
	_shield_val_label = sh_row["val"]

	# Health Row
	var hp_row := _make_vital_row("HEALTH", Color(1.0, 0.22, 0.36))
	vbox.add_child(hp_row["row"])
	_hp_bar = hp_row["bar"]
	_hp_val_label = hp_row["val"]

	# Flatlined / Reboot Overlay
	_death_overlay = ColorRect.new()
	_death_overlay.name = "FlatlinedOverlay"
	_death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.color = Color(0.12, 0.01, 0.04, 0.72)
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.visible = false
	hud.add_child(_death_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.add_child(center)

	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 8)
	center.add_child(dbox)

	var dtitle := Label.new()
	dtitle.text = "FLATLINED // CRITICAL TRAUMA"
	dtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dtitle.add_theme_font_size_override("font_size", 32)
	dtitle.add_theme_color_override("font_color", Color(1.0, 0.20, 0.34))
	dbox.add_child(dtitle)

	var dsub := Label.new()
	dsub.text = "AUTO-REBOOTING IN 2.5s   |   PRESS [R] FOR IMMEDIATE RESPAWN"
	dsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dsub.add_theme_font_size_override("font_size", 14)
	dsub.add_theme_color_override("font_color", Color(0.76, 0.92, 1.0))
	dbox.add_child(dsub)

func _make_vital_row(label_text: String, fill_col: Color) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(58, 0)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", fill_col)
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.11, 0.16, 0.92)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	row.add_child(bar)

	var val := Label.new()
	val.text = "100"
	val.custom_minimum_size = Vector2(32, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", 12)
	val.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	row.add_child(val)

	return {"row": row, "bar": bar, "val": val}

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
	score_label.text = "HOSTILES %d [%s]  |  KILLS %d  |  %s  |  %s" % [_alive_hostiles, _alert_label, _targets_destroyed, _weapon_name, view_tag]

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
