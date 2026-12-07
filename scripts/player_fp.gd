extends CharacterBody3D
class_name CyberPlayerFP

@export var walk_speed: float = 3.2
@export var sprint_speed: float = 5.6
@export var crouch_speed: float = 1.75
@export var jump_velocity: float = 4.6
@export var mouse_sensitivity: float = 0.0022
@export var eye_height_stand: float = 1.62
@export var eye_height_crouch: float = 1.08

var _pitch: float = 0.0
var _is_crouching: bool = false
var _is_third_person: bool = false
var _hud_visible: bool = true
var _interact_timer: float = 0.0
var _bob_phase: float = 0.0
var _current_anim: String = ""
var _was_on_floor: bool = true
var _land_timer: float = 0.0
var _status_toast_timer: float = 0.0

var _camera_pivot: Node3D
var _fp_camera: Camera3D
var _tp_arm: SpringArm3D
var _tp_camera: Camera3D
var _flashlight: SpotLight3D
var _interact_ray: RayCast3D
var _character_rig: Node3D
var _anim_player: AnimationPlayer
var _head_hider: FPHeadHider
var _collision_shape: CollisionShape3D

# Minimalist Cyberpunk HUD nodes
var _hud_root: CanvasLayer
var _crosshair: ColorRect
var _prompt_label: Label
var _controls_panel: PanelContainer
var _toast_label: Label
var _mode_label: Label

func _ready() -> void:
	_setup_nodes()
	_setup_character_rig()
	_setup_hud()

	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _setup_nodes() -> void:
	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_camera_pivot = get_node_or_null("CameraPivot") as Node3D
	if _camera_pivot == null:
		_camera_pivot = Node3D.new()
		_camera_pivot.name = "CameraPivot"
		_camera_pivot.position = Vector3(0.0, eye_height_stand, -0.08)
		add_child(_camera_pivot)

	_fp_camera = _camera_pivot.get_node_or_null("FPCamera") as Camera3D
	if _fp_camera == null:
		_fp_camera = Camera3D.new()
		_fp_camera.name = "FPCamera"
		_fp_camera.fov = 76.0
		_fp_camera.near = 0.08
		_fp_camera.far = 350.0
		_fp_camera.current = true
		_camera_pivot.add_child(_fp_camera)

	# Shoulder-mounted cyber flashlight (F key)
	_flashlight = _fp_camera.get_node_or_null("CyberFlashlight") as SpotLight3D
	if _flashlight == null:
		_flashlight = SpotLight3D.new()
		_flashlight.name = "CyberFlashlight"
		_flashlight.position = Vector3(0.14, -0.10, -0.10)
		_flashlight.light_color = Color(0.75, 0.94, 1.0)
		_flashlight.light_energy = 5.5
		_flashlight.light_volumetric_fog_energy = 2.6
		_flashlight.spot_range = 18.0
		_flashlight.spot_angle = 32.0
		_flashlight.spot_angle_attenuation = 1.6
		_flashlight.shadow_enabled = true
		_flashlight.visible = false
		_fp_camera.add_child(_flashlight)

	# Interaction raycast from center of screen
	_interact_ray = _fp_camera.get_node_or_null("InteractRay") as RayCast3D
	if _interact_ray == null:
		_interact_ray = RayCast3D.new()
		_interact_ray.name = "InteractRay"
		_interact_ray.target_position = Vector3(0.0, 0.0, -3.4)
		_interact_ray.collide_with_areas = true
		_interact_ray.collide_with_bodies = true
		_interact_ray.collision_mask = 0xFFFFFFFF
		_fp_camera.add_child(_interact_ray)

	# Optional third-person inspection arm (toggled via V key)
	_tp_arm = _camera_pivot.get_node_or_null("TPArm") as SpringArm3D
	if _tp_arm == null:
		_tp_arm = SpringArm3D.new()
		_tp_arm.name = "TPArm"
		_tp_arm.spring_length = 2.8
		_tp_arm.position = Vector3(0.35, 0.05, 0.0)
		_tp_arm.add_excluded_object(get_rid())
		_camera_pivot.add_child(_tp_arm)

		_tp_camera = Camera3D.new()
		_tp_camera.name = "TPCamera"
		_tp_camera.fov = 72.0
		_tp_camera.near = 0.1
		_tp_camera.far = 350.0
		_tp_camera.current = false
		_tp_arm.add_child(_tp_camera)
	else:
		_tp_camera = _tp_arm.get_node_or_null("TPCamera") as Camera3D

func _setup_character_rig() -> void:
	_character_rig = get_node_or_null("CharacterRig") as Node3D
	if _character_rig == null:
		var packed := load("res://temp/UAL1_Standard.glb") as PackedScene
		if packed != null:
			_character_rig = packed.instantiate()
			_character_rig.name = "CharacterRig"
			# UAL1_Standard.glb faces +Z; rotate 180 deg to face -Z (camera forward)
			_character_rig.rotation.y = PI
			add_child(_character_rig)

	if _character_rig == null:
		return

	# Find AnimationPlayer and Skeleton3D recursively inside UAL1_Standard.glb
	_anim_player = _find_node_by_class(_character_rig, "AnimationPlayer") as AnimationPlayer
	var skeleton := _find_node_by_class(_character_rig, "Skeleton3D") as Skeleton3D

	if skeleton != null:
		_head_hider = skeleton.get_node_or_null("FPHeadHider") as FPHeadHider
		if _head_hider == null:
			_head_hider = FPHeadHider.new()
			_head_hider.name = "FPHeadHider"
			_head_hider.hide_head = not _is_third_person
			skeleton.add_child(_head_hider)

	# Ensure all locomotion animations loop seamlessly (Godot glTF strips "_Loop" suffix)
	if _anim_player != null:
		var loop_clips := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump"]
		for clip in loop_clips:
			if _anim_player.has_animation(clip):
				var anim := _anim_player.get_animation(clip)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_play_anim("Idle", 0.0)

func _find_node_by_class(root: Node, cls: String) -> Node:
	if root.is_class(cls):
		return root
	for child in root.get_children():
		var found := _find_node_by_class(child, cls)
		if found != null:
			return found
	return null

func _setup_hud() -> void:
	_hud_root = CanvasLayer.new()
	_hud_root.name = "CyberHUD"
	add_child(_hud_root)

	# Subtle glowing cyan center reticle dot
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(center)

	_crosshair = ColorRect.new()
	_crosshair.custom_minimum_size = Vector2(4, 4)
	_crosshair.color = Color(0.0, 0.95, 1.0, 0.78)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_crosshair)

	# Interaction prompt below reticle
	_prompt_label = Label.new()
	_prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt_label.offset_left = -220
	_prompt_label.offset_right = 220
	_prompt_label.offset_top = 28
	_prompt_label.offset_bottom = 60
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_color_override("font_color", Color(0.15, 0.96, 1.0))
	_prompt_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_prompt_label.add_theme_constant_override("shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override("shadow_offset_y", 1)
	_prompt_label.add_theme_font_size_override("font_size", 15)
	_prompt_label.text = ""
	_hud_root.add_child(_prompt_label)

	# Top-left cyberpunk location header with sleek translucent backdrop pill
	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(20, 16)
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.02, 0.035, 0.055, 0.65)
	top_style.border_color = Color(0.0, 0.88, 1.0, 0.55)
	top_style.set_border_width_all(1)
	top_style.border_width_left = 3
	top_style.set_corner_radius_all(3)
	top_style.set_content_margin_all(8)
	top_panel.add_theme_stylebox_override("panel", top_style)
	_hud_root.add_child(top_panel)

	_mode_label = Label.new()
	_mode_label.add_theme_color_override("font_color", Color(0.05, 0.94, 1.0, 0.95))
	_mode_label.add_theme_font_size_override("font_size", 14)
	_mode_label.text = "SECTOR 09 // NIGHTFALL SANCTUARY  [FP EXPLORATION]"
	top_panel.add_child(_mode_label)

	# Status toast notification (top-center)
	_toast_label = Label.new()
	_toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast_label.offset_top = 22
	_toast_label.offset_bottom = 52
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.65))
	_toast_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.text = ""
	_hud_root.add_child(_toast_label)

	# Bottom-left sleek translucent controls card
	_controls_panel = PanelContainer.new()
	_controls_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_controls_panel.offset_left = 20
	_controls_panel.offset_top = -124
	_controls_panel.offset_right = 375
	_controls_panel.offset_bottom = -18
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.035, 0.055, 0.62)
	style.border_color = Color(0.0, 0.88, 1.0, 0.55)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(3)
	style.set_content_margin_all(10)
	_controls_panel.add_theme_stylebox_override("panel", style)
	_hud_root.add_child(_controls_panel)

	var hint := Label.new()
	hint.add_theme_color_override("font_color", Color(0.82, 0.93, 0.98, 0.9))
	hint.add_theme_font_size_override("font_size", 13)
	hint.text = "WASD: Move   |   SHIFT: Sprint   |   C / CTRL: Crouch\nSPACE: Jump  |   E: Interact     |   F: Flashlight\nV: 1st/3rd Person   |   H: Hide HUD   |   ESC: Cursor"
	_controls_panel.add_child(hint)

func show_toast(msg: String) -> void:
	if _toast_label != null:
		_toast_label.text = msg
		_status_toast_timer = 2.6

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		rotate_y(-mm.relative.x * mouse_sensitivity)
		_pitch = clamp(_pitch - mm.relative.y * mouse_sensitivity, deg_to_rad(-80.0), deg_to_rad(82.0))
		_camera_pivot.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
					Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				else:
					Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			KEY_F:
				_flashlight.visible = not _flashlight.visible
				show_toast("FLASHLIGHT: " + ("ONLINE" if _flashlight.visible else "OFFLINE"))
			KEY_V:
				_is_third_person = not _is_third_person
				_fp_camera.current = not _is_third_person
				_tp_camera.current = _is_third_person
				if _head_hider != null:
					_head_hider.hide_head = not _is_third_person
				_mode_label.text = "SECTOR 09 // NIGHTFALL SANCTUARY  " + ("[3P VIEW]" if _is_third_person else "[FP EXPLORATION]")
				show_toast("CAMERA: " + ("THIRD-PERSON" if _is_third_person else "FIRST-PERSON"))
			KEY_H:
				_hud_visible = not _hud_visible
				_hud_root.visible = _hud_visible
			KEY_E:
				_try_interact()

func _try_interact() -> void:
	var target := _get_interactable_node()
	if target != null:
		_interact_timer = 0.75
		_play_anim("Interact", 0.12)
		var env_fx := get_tree().get_first_node_in_group("cyber_fx")
		if env_fx != null and env_fx.has_method("trigger_station"):
			var action_id: String = str(target.get_meta("interact_id", ""))
			var response: String = env_fx.trigger_station(action_id)
			if not response.is_empty():
				show_toast(response)

func _get_interactable_node() -> Node:
	if _interact_ray == null or not _interact_ray.is_colliding():
		return null
	var col := _interact_ray.get_collider() as Node
	while col != null:
		if col.has_meta("interact_id"):
			return col
		col = col.get_parent()
	return null

func _physics_process(delta: float) -> void:
	# Toast countdown
	if _status_toast_timer > 0.0:
		_status_toast_timer -= delta
		if _status_toast_timer <= 0.0 and _toast_label != null:
			_toast_label.text = ""

	if _interact_timer > 0.0:
		_interact_timer -= delta
	if _land_timer > 0.0:
		_land_timer -= delta

	# Gravity & Jump
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		if not _was_on_floor and velocity.y <= -2.0:
			_land_timer = 0.22
		if Input.is_key_pressed(KEY_SPACE) and not _is_crouching:
			velocity.y = jump_velocity
	_was_on_floor = is_on_floor()

	# Crouch & Sprint
	_is_crouching = Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL)
	var is_sprinting := Input.is_key_pressed(KEY_SHIFT) and not _is_crouching

	# Directional Movement (WASD + Arrows)
	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vec.x += 1.0
	input_vec = input_vec.normalized()

	var move_dir := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var target_speed := crouch_speed if _is_crouching else (sprint_speed if is_sprinting else walk_speed)

	if move_dir.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, move_dir.x * target_speed, 18.0 * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * target_speed, 18.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)

	move_and_slide()

	# Smooth eye height & subtle grounded headbob in FP mode
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var target_eye_y := eye_height_crouch if _is_crouching else eye_height_stand
	var bob_y := 0.0
	var bob_x := 0.0
	if is_on_floor() and horiz_speed > 0.25 and not _is_third_person:
		_bob_phase += delta * (11.5 if is_sprinting else 7.6)
		var amp := 0.036 if is_sprinting else 0.020
		bob_y = sin(_bob_phase) * amp
		bob_x = cos(_bob_phase * 0.5) * amp * 0.45
	else:
		_bob_phase = lerp(_bob_phase, 0.0, 6.0 * delta)

	# Keep camera slightly forward of the neck (-Z) so looking down shows chest & legs naturally
	var target_cam_pos := Vector3(bob_x, target_eye_y + bob_y, -0.14 if not _is_third_person else 0.0)
	_camera_pivot.position = _camera_pivot.position.lerp(target_cam_pos, clamp(12.0 * delta, 0.0, 1.0))

	# Update collision capsule height for crouching smoothly
	if _collision_shape != null and _collision_shape.shape is CapsuleShape3D:
		var cap := _collision_shape.shape as CapsuleShape3D
		var desired_h := 1.25 if _is_crouching else 1.80
		cap.height = lerp(cap.height, desired_h, clamp(10.0 * delta, 0.0, 1.0))
		_collision_shape.position.y = cap.height * 0.5

	# Update UAL1_Standard character animations
	_update_animations(horiz_speed, is_sprinting)

	# Update interactive prompt
	var inter := _get_interactable_node()
	if inter != null:
		var label_text: String = str(inter.get_meta("interact_label", "Interact"))
		_prompt_label.text = "[E] " + label_text
		_crosshair.color = Color(1.0, 0.22, 0.62, 0.95)
	else:
		_prompt_label.text = ""
		_crosshair.color = Color(0.0, 0.95, 1.0, 0.78)

func _update_animations(horiz_speed: float, is_sprinting: bool) -> void:
	if _anim_player == null:
		return
	if _interact_timer > 0.0:
		return
	if not is_on_floor():
		if velocity.y > 0.5:
			_play_anim("Jump_Start", 0.08)
		else:
			_play_anim("Jump", 0.14)
		return
	if _land_timer > 0.0 and horiz_speed < 0.4:
		_play_anim("Jump_Land", 0.08)
		return
	if _is_crouching:
		if horiz_speed > 0.25:
			_play_anim("Crouch_Fwd", 0.16)
		else:
			_play_anim("Crouch_Idle", 0.16)
	else:
		if horiz_speed > 4.2 and is_sprinting:
			_play_anim("Sprint", 0.16)
		elif horiz_speed > 2.2:
			_play_anim("Jog_Fwd", 0.16)
		elif horiz_speed > 0.25:
			_play_anim("Walk", 0.16)
		else:
			_play_anim("Idle", 0.20)

func _play_anim(anim_name: String, blend: float) -> void:
	if _anim_player == null or _current_anim == anim_name:
		return
	if _anim_player.has_animation(anim_name):
		_anim_player.play(anim_name, blend)
		_current_anim = anim_name
