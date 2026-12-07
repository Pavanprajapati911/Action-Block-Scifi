extends Node3D
class_name CyberpunkApartmentFX

const SFX_DOOR_OPEN: AudioStream = preload("res://resources/audio/door_open.wav")

var _time: float = 0.0
var _main_door: Node3D
var _main_door_col: CollisionShape3D
var _main_door_open: bool = false
var _main_door_lerp: float = 0.0
var _main_door_base_x: float = 0.0

var _bath_door: Node3D
var _bath_door_col: CollisionShape3D
var _bath_door_open: bool = true
var _bath_door_lerp: float = 1.0
var _bath_door_base_z: float = 0.0

var _tv_mesh: MeshInstance3D
var _tv_channel: int = 0
var _mood_mode: int = 0
var _power_dimmed: bool = false

var _traffic_vehicles: Array[Dictionary] = []
var _searchlights: Array[Node3D] = []
var _accent_lights: Array[Light3D] = []

var _player: ActionPlayer
var _combat_controller: CombatController
var _recoil_panel: Control
var _prompt_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0
var _current_interact_node: Node = null

func _ready() -> void:
	add_to_group("cyber_fx")
	_discover_nodes()
	_setup_interact_overlay()

func _discover_nodes() -> void:
	var root := get_parent()
	if root == null:
		return

	_player = root.get_node_or_null("Player") as ActionPlayer
	_combat_controller = root.get_node_or_null("CombatController") as CombatController
	var hud := root.get_node_or_null("CombatHUD") as CanvasLayer
	if hud != null:
		_recoil_panel = hud.get_node_or_null("RecoilPanel") as Control

	var doors_node := root.get_node_or_null("Architecture/Doors")
	if doors_node != null:
		_main_door = _find_named(doors_node, "Door_Main_Leaf") as Node3D
		if _main_door != null:
			_main_door_base_x = _main_door.position.x
		_bath_door = _find_named(doors_node, "Door_Bath_Leaf") as Node3D
		if _bath_door != null:
			_bath_door_base_z = _bath_door.position.z
			_bath_door.position.z = _bath_door_base_z + 1.18

	_main_door_col = root.get_node_or_null("Collision/DoorCol_Main/Col") as CollisionShape3D
	_bath_door_col = root.get_node_or_null("Collision/DoorCol_Bath/Col") as CollisionShape3D
	if _bath_door_col != null:
		_bath_door_col.disabled = _bath_door_open

	var living := root.get_node_or_null("LivingRoom")
	if living != null:
		_tv_mesh = _find_named(living, "TV_ScreenQuad") as MeshInstance3D

	var traffic_root := root.get_node_or_null("ExteriorCity/FlyingTraffic")
	if traffic_root != null:
		var idx := 0
		for v in traffic_root.get_children():
			if v is Node3D:
				_traffic_vehicles.append({
					"node": v,
					"dir": 1.0 if (idx % 2 == 0) else -1.0,
					"speed": 9.0 + fmod(float(idx) * 3.1, 14.0),
					"base_y": v.position.y,
					"phase": float(idx) * 1.27
				})
				idx += 1

	var sl_root := root.get_node_or_null("ExteriorCity/Searchlights")
	if sl_root != null:
		for c in sl_root.get_children():
			if c is Node3D:
				_searchlights.append(c)

	var lighting_root := root.get_node_or_null("Lighting")
	if lighting_root != null:
		for l in lighting_root.get_children():
			if l is Light3D and l.has_meta("mood_role"):
				_accent_lights.append(l)

func _setup_interact_overlay() -> void:
	var hud := get_parent().get_node_or_null("CombatHUD") as CanvasLayer
	if hud == null:
		return

	_prompt_label = Label.new()
	_prompt_label.name = "InteractPrompt"
	_prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt_label.offset_left = -220
	_prompt_label.offset_right = 220
	_prompt_label.offset_top = 34
	_prompt_label.offset_bottom = 64
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0))
	_prompt_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_prompt_label.add_theme_constant_override("shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override("shadow_offset_y", 1)
	_prompt_label.add_theme_font_size_override("font_size", 15)
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_prompt_label)

	_toast_label = Label.new()
	_toast_label.name = "ActionToast"
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast_label.offset_top = 68
	_toast_label.offset_bottom = 98
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.65))
	_toast_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_toast_label)

	# Update bottom controls hint cleanly to mention 1/2, E Interact, H Player Panel, N NPC Panel
	var hint := hud.get_node_or_null("ControlsHint/Margin/Label") as Label
	if hint != null:
		hint.text = "WASD Move | Shift Sprint | Space Jump | LMB Shoot | RMB Aim | 1/2 Weapon | V View | E Interact | H Player Panel | N NPC Panel | Esc Cursor"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_E and _current_interact_node != null:
				var aid: String = str(_current_interact_node.get_meta("interact_id", ""))
				var resp := trigger_station(aid)
				if not resp.is_empty():
					_show_toast(resp)
			elif k.keycode == KEY_H:
				if _combat_controller != null:
					_combat_controller.toggle_player_panel_collapsed()
				elif _recoil_panel != null:
					_recoil_panel.visible = not _recoil_panel.visible
			elif k.keycode == KEY_N and _combat_controller != null:
				_combat_controller.toggle_npc_panel_collapsed()

func _show_toast(msg: String) -> void:
	if _toast_label != null:
		_toast_label.text = msg
		_toast_timer = 2.4

func _play_3d_sfx(pos: Vector3, stream: AudioStream, vol_db: float = -4.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = vol_db
	p.max_distance = 22.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

func _find_named(node: Node, target: String) -> Node:
	if node == null:
		return null
	if node.name == target:
		return node
	for child in node.get_children():
		var found := _find_named(child, target)
		if found != null:
			return found
	return null

func _process(delta: float) -> void:
	_time += delta
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.text = ""

	# Check Area3D-only interact raycast from active camera (works in both 1st and 3rd person!)
	_update_interact_probe()

	# Smoothly slide Main Entrance Security Door
	var t_main := 1.0 if _main_door_open else 0.0
	if abs(_main_door_lerp - t_main) > 0.001:
		_main_door_lerp = move_toward(_main_door_lerp, t_main, delta * 1.6)
		if _main_door != null:
			_main_door.position.x = lerpf(_main_door_base_x, _main_door_base_x - 1.38, _main_door_lerp)
		if _main_door_col != null:
			_main_door_col.disabled = _main_door_lerp > 0.65

	# Smoothly slide Smoked-Glass Bathroom Door
	var t_bath := 1.0 if _bath_door_open else 0.0
	if abs(_bath_door_lerp - t_bath) > 0.001:
		_bath_door_lerp = move_toward(_bath_door_lerp, t_bath, delta * 2.2)
		if _bath_door != null:
			_bath_door.position.z = lerpf(_bath_door_base_z, _bath_door_base_z + 1.18, _bath_door_lerp)
		if _bath_door_col != null:
			_bath_door_col.disabled = _bath_door_lerp > 0.65

	# Exterior Night City Traffic
	for item in _traffic_vehicles:
		var node: Node3D = item["node"]
		var dir: float = item["dir"]
		var spd: float = item["speed"]
		node.position.x += dir * spd * delta
		node.position.y = float(item["base_y"]) + sin(_time * 1.4 + float(item["phase"])) * 0.25
		if dir > 0.0 and node.position.x > 88.0:
			node.position.x = -88.0
		elif dir < 0.0 and node.position.x < -88.0:
			node.position.x = 88.0

	# Distant City Searchlights
	for i in range(_searchlights.size()):
		var sl := _searchlights[i]
		sl.rotation.y = sin(_time * (0.22 + float(i) * 0.09) + float(i) * 1.8) * 0.62
		sl.rotation.x = deg_to_rad(38.0 + cos(_time * 0.18 + float(i)) * 10.0)

func _update_interact_probe() -> void:
	_current_interact_node = null
	var cam := get_viewport().get_camera_3d()
	if cam == null or _player == null:
		if _prompt_label != null:
			_prompt_label.text = ""
		return
	var origin := cam.global_position
	var max_dist := 3.6 if _player.is_first_person() else 5.2
	var target := origin + (-cam.global_basis.z.normalized()) * max_dist
	var q := PhysicsRayQueryParameters3D.create(origin, target)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 2
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col := hit["collider"] as Node
		if col != null and col.has_meta("interact_id"):
			if col.global_position.distance_to(_player.global_position + Vector3(0, 1.2, 0)) <= 3.6:
				_current_interact_node = col
	if _prompt_label != null:
		if _current_interact_node != null:
			_prompt_label.text = "[E] " + str(_current_interact_node.get_meta("interact_label", "Interact"))
		else:
			_prompt_label.text = ""

func trigger_station(action_id: String) -> String:
	match action_id:
		"main_door":
			_main_door_open = not _main_door_open
			_play_3d_sfx(Vector3(-0.9, 1.3, 7.6), SFX_DOOR_OPEN)
			return "SECURITY DOOR: " + ("UNLOCKED / OPEN" if _main_door_open else "SEALED / ARMED")
		"bath_door":
			_bath_door_open = not _bath_door_open
			_play_3d_sfx(Vector3(-3.6, 1.3, 4.4), SFX_DOOR_OPEN)
			return "BATHROOM GLASS DOOR: " + ("OPEN" if _bath_door_open else "CLOSED")
		"living_tv":
			_tv_channel = (_tv_channel + 1) % 3
			var labels := ["TV CHANNEL: N54 NIGHT CITY WIRE", "TV CHANNEL: HOME OS DIAGNOSTICS", "TV CHANNEL: STANDBY DIM"]
			if _tv_mesh != null:
				var mat := _tv_mesh.get_active_material(0)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					sm.emission_energy_multiplier = 1.65 if _tv_channel == 0 else (2.15 if _tv_channel == 1 else 0.12)
			return labels[_tv_channel]
		"kitchen_holo":
			_mood_mode = (_mood_mode + 1) % 3
			var presets := [
				{"name": "APARTMENT LIGHTING: NIGHT CITY CLASSIC", "warm": Color(1.0, 0.72, 0.42), "cool": Color(0.15, 0.82, 1.0), "mag": Color(1.0, 0.18, 0.45)},
				{"name": "APARTMENT LIGHTING: AMBER LOUNGE",       "warm": Color(1.0, 0.62, 0.25), "cool": Color(1.0, 0.52, 0.22), "mag": Color(1.0, 0.24, 0.18)},
				{"name": "APARTMENT LIGHTING: NETRUNNER CYAN",     "warm": Color(0.35, 0.85, 1.0), "cool": Color(0.08, 0.90, 1.0), "mag": Color(0.75, 0.18, 1.0)},
			]
			var p: Dictionary = presets[_mood_mode]
			for l in _accent_lights:
				var role: String = str(l.get_meta("mood_role", "warm"))
				if p.has(role):
					l.light_color = p[role]
			return str(p["name"])
		"utility_breaker":
			_power_dimmed = not _power_dimmed
			for l in _accent_lights:
				var base_e: float = float(l.get_meta("base_energy", l.light_energy))
				l.light_energy = base_e * (0.35 if _power_dimmed else 1.0)
			return "MAIN BREAKER: " + ("LOW-POWER STEALTH MODE" if _power_dimmed else "FULL RESIDENTIAL POWER")
		"equip_rifle":
			if _player != null:
				_player.select_weapon(0)
			return "EQUIPPED: SCIFI RIFLE (FULL-AUTO 7.62mm)"
		"equip_pistol":
			if _player != null:
				_player.select_weapon(1)
			return "EQUIPPED: SCIFI PISTOL (SEMI-AUTO)"
	return ""
