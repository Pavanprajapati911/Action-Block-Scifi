extends CharacterBody3D
class_name ActionPlayer

## Third-person action player using UAL1_Standard.glb holding ScifiGun.glb.

signal shot_fired
signal projectile_hit(hit_node: Node)
signal view_mode_changed(is_first_person: bool)
signal weapon_changed(weapon_name: String)
signal aim_changed(is_aiming: bool)
signal health_changed(hp: float, max_hp: float, shield: float, max_shield: float)
signal damage_taken(source_world_pos: Vector3, amount: float, shield_hit: bool)
signal player_died
signal player_respawned

@export var move_speed: float = 2.1
@export var sprint_speed: float = 6.0
@export var jump_velocity: float = 5.8
@export var gravity: float = 16.0
@export var mouse_sensitivity: float = 0.0024
@export var fire_interval: float = 0.15
@export var projectile_speed: float = 78.0
@export var first_person_fov: float = 74.0
@export var camera_recoil_deg: float = 0.5
@export var camera_recoil_recovery: float = 18.0
@export var fps_camera_recoil_scale: float = 0.45
@export var play_shoot_anim: bool = false
@export var shoot_anim_fadeout: float = 0.14
@export_range(0.0, 1.0, 0.05) var hand_wobble: float = 0.22
@export var max_health: float = 100.0
@export var max_shield: float = 60.0
@export var shield_regen_delay: float = 3.2
@export var shield_regen_rate: float = 24.0

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")
const GUN_SCENE: PackedScene = preload("res://scenes/scifi_gun.tscn")
const PISTOL_SCENE: PackedScene = preload("res://scenes/scifi_pistol.tscn")
const SFX_RIFLE: AudioStream = preload("res://resources/audio/rifle_shot.wav")
const SFX_PISTOL: AudioStream = preload("res://resources/audio/pistol_shot.wav")
const SFX_SWITCH: AudioStream = preload("res://resources/audio/weapon_switch.wav")
const SFX_HIT_SHIELD: AudioStream = preload("res://resources/audio/impact_metal.wav")
const SFX_HIT_FLESH: AudioStream = preload("res://resources/audio/impact_blood.wav")

const UPPER_BODY_BONES := [
	"spine_01", "spine_02", "spine_03", "neck_01", "Head",
	"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"index_01_l", "index_02_l", "index_03_l", "index_04_leaf_l",
	"middle_01_l", "middle_02_l", "middle_03_l", "middle_04_leaf_l",
	"pinky_01_l", "pinky_02_l", "pinky_03_l", "pinky_04_leaf_l",
	"ring_01_l", "ring_02_l", "ring_03_l", "ring_04_leaf_l",
	"thumb_01_l", "thumb_02_l", "thumb_03_l", "thumb_04_leaf_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
	"index_01_r", "index_02_r", "index_03_r", "index_04_leaf_r",
	"middle_01_r", "middle_02_r", "middle_03_r", "middle_04_leaf_r",
	"pinky_01_r", "pinky_02_r", "pinky_03_r", "pinky_04_leaf_r",
	"ring_01_r", "ring_02_r", "ring_03_r", "ring_04_leaf_r",
	"thumb_01_r", "thumb_02_r", "thumb_03_r", "thumb_04_leaf_r",
]

@onready var model_root: Node3D = $ModelRoot
@onready var char_model: Node3D = $ModelRoot/Character
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var shoot_audio: AudioStreamPlayer = $ShootAudio

var _anim_tree: AnimationTree
var _sm_playback: AnimationNodeStateMachinePlayback
var _shoot_os_node: AnimationNodeOneShot
var _spine_mod: AimSpineModifier
var _gun: ScifiGun
var _gun_holder: Node3D
var _gun_holder_rest_local: Transform3D
var _skel: Skeleton3D
var _hand_l_in_r: Transform3D = Transform3D.IDENTITY
var _weapons: Array[ScifiGun] = []
var _weapon_names: Array[String] = ["SCIFI RIFLE", "SCIFI PISTOL"]
var _weapon_fire_intervals: Array[float] = [0.15, 0.22]
var _weapon_automatic: Array[bool] = [true, false]
var _weapon_aim_fov_tp: Array[float] = [48.0, 54.0]
var _weapon_aim_fov_fp: Array[float] = [50.0, 56.0]
var _weapon_ads_offsets: Array[Vector3] = [Vector3(0.0, -0.145, -0.40), Vector3(0.0, -0.055, -0.34)]
var _weapon_sfx: Array[AudioStream] = [SFX_RIFLE, SFX_PISTOL]
var _current_weapon_idx: int = 0
var _switch_audio: AudioStreamPlayer
var _is_aiming: bool = false
var _aim_blend: float = 0.0
var _default_tp_fov: float = 68.0
var _default_spring_len: float = 2.35
var _default_spring_x: float = 0.72
var _head_attach: BoneAttachment3D
var _head_shadow_proxy: MeshInstance3D
var _fp_camera: Camera3D
var _is_first_person: bool = false
var _snap_fp_next_sync: bool = false
var _fp_baseline_local: Vector3 = Vector3(0.0, 1.66, -0.06)
var _fp_smooth_local: Vector3 = Vector3(0.0, 1.66, -0.06)
var _pitch: float = 0.0
var _fire_cooldown: float = 0.0
var _camera_recoil: float = 0.0
var _arm_recoil_pitch: float = 0.0
var _active_ladder: ClimbLadder = null
var _ladder_jump_lock: float = 0.0
var _health: float = 100.0
var _shield: float = 60.0
var _shield_regen_timer: float = 0.0
var _is_dead: bool = false
var _respawn_timer: float = 0.0
var _spawn_transform: Transform3D
var _hit_audio: AudioStreamPlayer
var _footstep_noise_timer: float = 0.0

func _ready() -> void:
	add_to_group("player")
	_spawn_transform = global_transform
	_health = max_health
	_shield = max_shield
	spring_arm.add_excluded_object(get_rid())
	_default_tp_fov = camera.fov
	_default_spring_len = spring_arm.spring_length
	_default_spring_x = spring_arm.position.x
	_setup_character_and_gun()
	shoot_audio.stream = _weapon_sfx[_current_weapon_idx]
	_switch_audio = AudioStreamPlayer.new()
	_switch_audio.stream = SFX_SWITCH
	_switch_audio.volume_db = -5.0
	add_child(_switch_audio)
	_hit_audio = AudioStreamPlayer.new()
	_hit_audio.volume_db = -4.0
	add_child(_hit_audio)
	_apply_view_mode()
	health_changed.emit(_health, max_health, _shield, max_shield)
	if not DisplayServer.get_name().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sens := mouse_sensitivity * (0.65 if _is_aiming else 1.0)
		rotate_y(-motion.relative.x * sens)
		_pitch = clampf(_pitch - motion.relative.y * sens, deg_to_rad(-65.0), deg_to_rad(65.0))
		camera_pivot.rotation.x = _pitch
		if _spine_mod:
			_spine_mod.aim_pitch = _pitch
		if _is_first_person and _fp_camera:
			_apply_fp_camera_transform()
	elif event.is_action_pressed(&"toggle_view"):
		toggle_first_person()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			elif key.keycode == KEY_1:
				select_weapon(0)
			elif key.keycode == KEY_2:
				select_weapon(1)
			elif key.keycode == KEY_R and _is_dead:
				respawn_player()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				cycle_weapon(1)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				cycle_weapon(-1)
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()

func toggle_first_person() -> void:
	set_first_person(not _is_first_person)

func set_first_person(enabled: bool) -> void:
	_is_first_person = enabled
	_apply_view_mode()
	view_mode_changed.emit(_is_first_person)

func get_gun() -> ScifiGun:
	return _gun

func get_weapon_name() -> String:
	if _current_weapon_idx >= 0 and _current_weapon_idx < _weapon_names.size():
		return _weapon_names[_current_weapon_idx]
	return "WEAPON"

func cycle_weapon(step: int) -> void:
	if _weapons.is_empty():
		return
	var next_idx := posmod(_current_weapon_idx + step, _weapons.size())
	select_weapon(next_idx)

func select_weapon(index: int) -> void:
	if index < 0 or index >= _weapons.size() or index == _current_weapon_idx:
		return
	_current_weapon_idx = index
	for i in _weapons.size():
		_weapons[i].visible = (i == _current_weapon_idx)
	_gun = _weapons[_current_weapon_idx]
	shoot_audio.stream = _weapon_sfx[_current_weapon_idx]
	_fire_cooldown = 0.0
	if _switch_audio:
		_switch_audio.pitch_scale = randf_range(0.96, 1.04)
		_switch_audio.play()
	weapon_changed.emit(get_weapon_name())

func set_shoot_anim_fadeout(val: float) -> void:
	shoot_anim_fadeout = val
	if _shoot_os_node:
		_shoot_os_node.fadeout_time = val

func set_hand_wobble(val: float) -> void:
	hand_wobble = clampf(val, 0.0, 1.0)
	if _spine_mod:
		_spine_mod.hand_wobble = hand_wobble

func is_first_person() -> bool:
	return _is_first_person

func enter_ladder(ladder: ClimbLadder) -> void:
	_active_ladder = ladder

func exit_ladder(ladder: ClimbLadder) -> void:
	if _active_ladder == ladder:
		_active_ladder = null

func _apply_view_mode() -> void:
	if _spine_mod:
		_spine_mod.first_person_mode = _is_first_person
		_spine_mod.aim_pitch = _pitch
	if _head_shadow_proxy:
		_head_shadow_proxy.visible = _is_first_person
	if camera:
		camera.current = not _is_first_person
	if _fp_camera:
		_fp_camera.current = _is_first_person
	if _is_first_person:
		_snap_fp_next_sync = true
		if _head_attach:
			_fp_smooth_local = _get_raw_head_eye_local()
			_sync_fp_camera(1.0)
	else:
		_update_ads_gun_transform()

func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 8.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 8.0))
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn_player()
		return
	_update_vitals(delta)
	_handle_movement(delta)
	_update_aim(delta)
	_update_animations(delta)
	_handle_shooting(delta)
	_emit_movement_noise(delta)

func _update_vitals(delta: float) -> void:
	if _shield_regen_timer > 0.0:
		_shield_regen_timer = maxf(0.0, _shield_regen_timer - delta)
	elif _shield < max_shield:
		_shield = minf(max_shield, _shield + shield_regen_rate * delta)
		health_changed.emit(_health, max_health, _shield, max_shield)

func _emit_movement_noise(delta: float) -> void:
	_footstep_noise_timer = maxf(0.0, _footstep_noise_timer - delta)
	var hspd := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspd > 3.8 and _footstep_noise_timer <= 0.0:
		_footstep_noise_timer = 0.55
		var directors := get_tree().get_nodes_in_group("squad_director")
		if not directors.is_empty() and directors[0].has_method("report_player_noise"):
			directors[0].call("report_player_noise", global_position + Vector3(0, 0.8, 0), 9.5)

func take_damage(amount: float, source_world_pos: Vector3, _shot_dir: Vector3 = Vector3.ZERO) -> void:
	if _is_dead or amount <= 0.0:
		return
	var shield_hit := _shield > 0.0
	var rem := amount
	if _shield > 0.0:
		var absorbed := minf(_shield, rem)
		_shield -= absorbed
		rem -= absorbed
	if rem > 0.0:
		_health = maxf(0.0, _health - rem)
	_shield_regen_timer = shield_regen_delay
	_camera_recoil = minf(_camera_recoil + deg_to_rad(1.15), deg_to_rad(14.0))
	if _hit_audio != null:
		_hit_audio.stream = SFX_HIT_SHIELD if shield_hit else SFX_HIT_FLESH
		_hit_audio.pitch_scale = randf_range(1.25, 1.45) if shield_hit else randf_range(0.88, 1.05)
		_hit_audio.play()
	damage_taken.emit(source_world_pos, amount, shield_hit)
	health_changed.emit(_health, max_health, _shield, max_shield)
	if _health <= 0.0:
		_is_dead = true
		_respawn_timer = 2.6
		velocity = Vector3.ZERO
		player_died.emit()

func reset_vitals() -> void:
	_health = max_health
	_shield = max_shield
	_shield_regen_timer = 0.0
	_is_dead = false
	health_changed.emit(_health, max_health, _shield, max_shield)

func respawn_player() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_pitch = 0.0
	_camera_recoil = 0.0
	_arm_recoil_pitch = 0.0
	camera_pivot.rotation.x = 0.0
	if _spine_mod:
		_spine_mod.aim_pitch = 0.0
		_spine_mod.recoil_pitch_rad = 0.0
	reset_vitals()
	var directors := get_tree().get_nodes_in_group("squad_director")
	if not directors.is_empty() and directors[0].has_method("on_player_respawned"):
		directors[0].call("on_player_respawned")
	player_respawned.emit()

func is_dead() -> bool:
	return _is_dead

func get_health() -> float:
	return _health

func get_shield() -> float:
	return _shield

func _update_aim(delta: float) -> void:
	var wants_aim := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if wants_aim != _is_aiming:
		_is_aiming = wants_aim
		aim_changed.emit(_is_aiming)

	var target_blend := 1.0 if _is_aiming else 0.0
	_aim_blend = lerpf(_aim_blend, target_blend, minf(1.0, delta * 12.0))

	var aim_tp_fov := _weapon_aim_fov_tp[_current_weapon_idx] if _current_weapon_idx < _weapon_aim_fov_tp.size() else 50.0
	var aim_fp_fov := _weapon_aim_fov_fp[_current_weapon_idx] if _current_weapon_idx < _weapon_aim_fov_fp.size() else 52.0
	if camera:
		camera.fov = lerpf(_default_tp_fov, aim_tp_fov, _aim_blend)
	if spring_arm:
		spring_arm.spring_length = lerpf(_default_spring_len, 1.45, _aim_blend)
		spring_arm.position.x = lerpf(_default_spring_x, 0.54, _aim_blend)
	if _fp_camera:
		_fp_camera.fov = lerpf(first_person_fov, aim_fp_fov, _aim_blend)

func _handle_movement(delta: float) -> void:
	if _ladder_jump_lock > 0.0:
		_ladder_jump_lock = maxf(0.0, _ladder_jump_lock - delta)

	var input_vec := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var move_dir := (global_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	if _active_ladder != null and _ladder_jump_lock <= 0.0:
		var facing_ladder := (-global_basis.z).dot(-_active_ladder.get_climb_normal()) > 0.15
		if Input.is_action_just_pressed(&"jump"):
			velocity.y = jump_velocity * 0.9
			_ladder_jump_lock = 0.25
		elif facing_ladder and input_vec.y < -0.1:
			velocity.y = 4.4
			velocity.x = lerpf(velocity.x, move_dir.x * 2.2, minf(1.0, 10.0 * delta))
			velocity.z = lerpf(velocity.z, move_dir.z * 2.2, minf(1.0, 10.0 * delta))
			if global_position.y >= _active_ladder.get_top_y() - 0.12:
				var step_in := -_active_ladder.get_climb_normal()
				velocity.x = step_in.x * 3.8
				velocity.z = step_in.z * 3.8
				velocity.y = 1.6
			move_and_slide()
			return
		elif facing_ladder and input_vec.y > 0.1 and not is_on_floor():
			velocity.y = -3.8
			velocity.x = lerpf(velocity.x, move_dir.x * 2.0, minf(1.0, 10.0 * delta))
			velocity.z = lerpf(velocity.z, move_dir.z * 2.0, minf(1.0, 10.0 * delta))
			move_and_slide()
			return
		elif not is_on_floor() and facing_ladder:
			velocity.y = lerpf(velocity.y, 0.0, minf(1.0, 12.0 * delta))
			velocity.x = lerpf(velocity.x, move_dir.x * 2.2, minf(1.0, 10.0 * delta))
			velocity.z = lerpf(velocity.z, move_dir.z * 2.2, minf(1.0, 10.0 * delta))
			move_and_slide()
			return

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = jump_velocity

	var target_speed := sprint_speed if (Input.is_action_pressed(&"sprint") and not _is_aiming) else move_speed
	if _is_aiming:
		target_speed *= 0.72
	if input_vec.y > 0.1:
		target_speed *= 0.85

	var accel := 14.0 if is_on_floor() else 5.0
	if move_dir.length_squared() > 0.001:
		velocity.x = lerpf(velocity.x, move_dir.x * target_speed, minf(1.0, accel * delta))
		velocity.z = lerpf(velocity.z, move_dir.z * target_speed, minf(1.0, accel * delta))
	else:
		var decel := 12.0 if is_on_floor() else 2.5
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, decel * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, decel * delta))

	move_and_slide()

func _update_animations(delta: float) -> void:
	if not _anim_tree or not _sm_playback:
		return

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var local_vel := global_basis.inverse() * velocity
	# Player faces -Z, so moving backward means local_vel.z > 0.
	var moving_backward := local_vel.z > 0.4

	if not is_on_floor():
		_sm_playback.travel(&"Jump")
		_anim_tree.set(&"parameters/LowerSpeed/scale", 1.0)
	elif Input.is_action_pressed(&"sprint") and horiz_speed > 0.35:
		_sm_playback.travel(&"Sprint")
		var sprint_scale := clampf(horiz_speed / maxf(0.1, sprint_speed), 0.4, 1.5)
		_anim_tree.set(&"parameters/LowerSpeed/scale", -sprint_scale if moving_backward else sprint_scale)
	elif horiz_speed > 0.25:
		_sm_playback.travel(&"Walk")
		var walk_scale := clampf(horiz_speed / maxf(0.1, move_speed), 0.35, 1.5)
		_anim_tree.set(&"parameters/LowerSpeed/scale", -walk_scale if moving_backward else walk_scale)
	else:
		_sm_playback.travel(&"Idle")
		_anim_tree.set(&"parameters/LowerSpeed/scale", 1.0)

	var aim_norm := clampf(_pitch / deg_to_rad(70.0), -1.0, 1.0)
	_anim_tree.set(&"parameters/AimPitch/blend_position", aim_norm)
	if _spine_mod:
		_spine_mod.aim_pitch = _pitch

	if _camera_recoil > 0.0001:
		_camera_recoil = lerpf(_camera_recoil, 0.0, minf(1.0, delta * camera_recoil_recovery))
	camera.rotation.x = _camera_recoil

	if _arm_recoil_pitch > 0.0001 and _gun:
		_arm_recoil_pitch = lerpf(_arm_recoil_pitch, 0.0, minf(1.0, delta * _gun.recoil_recovery_speed))
	else:
		_arm_recoil_pitch = 0.0
	if _spine_mod:
		_spine_mod.recoil_pitch_rad = _arm_recoil_pitch

func _get_active_camera() -> Camera3D:
	if _is_first_person and _fp_camera:
		return _fp_camera
	return camera

func _on_skeleton_updated() -> void:
	if _is_first_person:
		if _snap_fp_next_sync:
			_snap_fp_next_sync = false
			_sync_fp_camera(1.0)
		else:
			_sync_fp_camera(get_process_delta_time())

func _get_raw_head_eye_local() -> Vector3:
	# Head bone sits at the base/center of the skull; offset +14cm up and -7cm forward (-Z) to eye level.
	var head_local := to_local(_head_attach.global_position)
	return head_local + Vector3(0.0, 0.14, -0.07)

func _sync_fp_camera(delta: float) -> void:
	if not _fp_camera or not _head_attach:
		return
	var raw_local: Vector3 = _get_raw_head_eye_local()
	if _head_shadow_proxy:
		_head_shadow_proxy.global_transform = Transform3D(Basis.IDENTITY, to_global(to_local(_head_attach.global_position) + Vector3(0.0, 0.13, 0.0)))

	if delta >= 1.0:
		_fp_baseline_local = raw_local
		_fp_smooth_local = raw_local
	else:
		# Slow baseline smooths out Jog_Fwd/Sprint knee-bend drop & stride bobbing.
		var base_y_rate := minf(1.0, delta * (1.2 if is_on_floor() else 16.0))
		_fp_baseline_local.x = lerpf(_fp_baseline_local.x, raw_local.x, minf(1.0, delta * 2.0))
		_fp_baseline_local.y = lerpf(_fp_baseline_local.y, raw_local.y, base_y_rate)
		_fp_baseline_local.z = lerpf(_fp_baseline_local.z, raw_local.z, minf(1.0, delta * 6.0))

		# Keep only ~12% of rapid head bobbing around the smoothed baseline.
		var damped_target := Vector3(
			lerpf(_fp_baseline_local.x, raw_local.x, 0.12),
			lerpf(_fp_baseline_local.y, raw_local.y, 0.12 if is_on_floor() else 1.0),
			lerpf(_fp_baseline_local.z, raw_local.z, 0.25)
		)
		_fp_smooth_local.x = lerpf(_fp_smooth_local.x, damped_target.x, minf(1.0, delta * 6.0))
		_fp_smooth_local.y = lerpf(_fp_smooth_local.y, damped_target.y, minf(1.0, delta * (6.5 if is_on_floor() else 18.0)))
		_fp_smooth_local.z = lerpf(_fp_smooth_local.z, damped_target.z, minf(1.0, delta * 10.0))

	_apply_fp_camera_transform()

func _apply_fp_camera_transform() -> void:
	var fp_pitch := clampf(_pitch + _camera_recoil * fps_camera_recoil_scale, deg_to_rad(-80.0), deg_to_rad(80.0))
	var cam_basis := Basis.from_euler(Vector3(fp_pitch, rotation.y, 0.0), EULER_ORDER_YXZ)
	_fp_camera.global_transform = Transform3D(cam_basis, to_global(_fp_smooth_local))
	_update_ads_gun_transform()

func _update_ads_gun_transform() -> void:
	if not _gun_holder:
		return
	_gun_holder.transform = _gun_holder_rest_local
	if _is_first_person and _aim_blend > 0.001 and _fp_camera and _spine_mod and _skel:
		var ads_offset := _weapon_ads_offsets[_current_weapon_idx] if _current_weapon_idx < _weapon_ads_offsets.size() else Vector3(0.0, -0.10, -0.36)
		var ads_basis := (_fp_camera.global_transform.basis * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * 0.142)
		var ads_pos := _fp_camera.global_transform * ads_offset
		var ads_global := Transform3D(ads_basis, ads_pos)
		var target_hand_r_global := ads_global * _gun_holder_rest_local.affine_inverse()
		var skel_inv := _skel.global_transform.affine_inverse()
		_spine_mod.ads_hand_r_skel = skel_inv * target_hand_r_global
		_spine_mod.ads_hand_l_skel = _spine_mod.ads_hand_r_skel * _hand_l_in_r
		_spine_mod.ads_ik_weight = _aim_blend
	elif _spine_mod:
		_spine_mod.ads_ik_weight = 0.0

func _handle_shooting(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)

	var is_auto := _current_weapon_idx >= 0 and _current_weapon_idx < _weapon_automatic.size() and _weapon_automatic[_current_weapon_idx]
	var shoot_triggered := Input.is_action_pressed(&"shoot") if is_auto else Input.is_action_just_pressed(&"shoot")
	var wants_fire := shoot_triggered and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if wants_fire and _fire_cooldown <= 0.0:
		_fire_cooldown = fire_interval
		_fire_shot()

func _fire_shot() -> void:
	if not _gun or _is_dead:
		return

	var muzzle_pos := _gun.get_muzzle_position()
	var aim_point := _compute_aim_point(muzzle_pos)
	var base_dir := (aim_point - muzzle_pos).normalized()

	# Apply live gun/arm recoil pitch and subtle horizontal spread so bullets follow the gun's real barrel angle
	var active_cam := _get_active_camera()
	var right_axis := active_cam.global_basis.x.normalized()
	var up_axis := active_cam.global_basis.y.normalized()
	var total_recoil_pitch := (_arm_recoil_pitch + _gun.get_recoil_pitch()) * (0.55 if _is_aiming else 1.0)
	var horiz_spread := randf_range(-1.0, 1.0) * total_recoil_pitch * (0.10 if _is_aiming else 0.22)
	var recoil_basis := Basis(up_axis, horiz_spread) * Basis(right_axis, total_recoil_pitch)
	var shot_dir := (recoil_basis * base_dir).normalized()

	var proj := PROJECTILE_SCENE.instantiate() as SciFiProjectile
	proj.speed = projectile_speed
	get_tree().current_scene.add_child(proj)
	proj.hit_target.connect(_on_projectile_hit)
	proj.launch(muzzle_pos, shot_dir, get_rid())

	_gun.trigger_fire_effects()
	var gun_pitch_rad := deg_to_rad(_gun.recoil_pitch_deg) * (0.55 if _is_aiming else 1.0)
	_arm_recoil_pitch = minf(_arm_recoil_pitch + gun_pitch_rad, deg_to_rad(32.0))
	# Kick actual player aim pitch upward based on the gun's recoil pitch setting
	_pitch = clampf(_pitch + gun_pitch_rad * 0.45, deg_to_rad(-65.0), deg_to_rad(65.0))
	camera_pivot.rotation.x = _pitch
	if _spine_mod:
		_spine_mod.aim_pitch = _pitch
	if play_shoot_anim:
		_anim_tree.set(&"parameters/ShootOS/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_camera_recoil = minf(_camera_recoil + deg_to_rad(camera_recoil_deg), deg_to_rad(14.0))
	if _is_first_person and _fp_camera:
		_apply_fp_camera_transform()
	if shoot_audio.stream:
		shoot_audio.pitch_scale = randf_range(0.95, 1.06)
		shoot_audio.play()
	var directors := get_tree().get_nodes_in_group("squad_director")
	if not directors.is_empty() and directors[0].has_method("report_player_gunshot"):
		directors[0].call("report_player_gunshot", muzzle_pos)
	shot_fired.emit()

func _compute_aim_point(muzzle_pos: Vector3) -> Vector3:
	var active_cam := _get_active_camera()
	var cam_origin := active_cam.global_position
	var cam_forward := -active_cam.global_basis.z.normalized()
	var far_point := cam_origin + cam_forward * 85.0

	var query := PhysicsRayQueryParameters3D.create(cam_origin, far_point)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		# Ensure the hit point lies well in front of the muzzle along camera aim.
		if (hit_pos - muzzle_pos).dot(cam_forward) > 0.65:
			return hit_pos
	return far_point

func _on_projectile_hit(hit_node: Node, _hit_pos: Vector3, _hit_norm: Vector3) -> void:
	projectile_hit.emit(hit_node)

func _setup_character_and_gun() -> void:
	var skel: Skeleton3D = char_model.get_node("Armature/Skeleton3D")
	_skel = skel
	var anim_player: AnimationPlayer = char_model.get_node("AnimationPlayer")

	# Measure exact hand_r, hand_l, and pelvis reference pose in Pistol_Aim_Neutral before activating AnimationTree.
	anim_player.play(&"Pistol_Aim_Neutral")
	anim_player.seek(0.05, true)
	var pelvis_idx := skel.find_bone(&"pelvis")
	var hand_r_idx := skel.find_bone(&"hand_r")
	var hand_l_idx := skel.find_bone(&"hand_l")
	var ref_pelvis_pose := skel.get_bone_global_pose(pelvis_idx)
	var ref_pelvis_basis := ref_pelvis_pose.basis
	var hr_pose := skel.get_bone_global_pose(hand_r_idx)
	var hl_pose := skel.get_bone_global_pose(hand_l_idx)
	_hand_l_in_r = hr_pose.affine_inverse() * hl_pose
	anim_player.stop()

	_spine_mod = AimSpineModifier.new()
	_spine_mod.name = "AimSpineModifier"
	skel.add_child(_spine_mod)
	_spine_mod.configure_from_reference(ref_pelvis_basis, ref_pelvis_pose.origin)
	_spine_mod.hand_wobble = hand_wobble

	_head_attach = BoneAttachment3D.new()
	_head_attach.name = "HeadAttachment"
	_head_attach.bone_name = &"Head"
	skel.add_child(_head_attach)

	_fp_camera = Camera3D.new()
	_fp_camera.name = "FirstPersonCamera"
	_fp_camera.fov = first_person_fov
	_fp_camera.near = 0.04
	_fp_camera.current = false
	_head_attach.add_child(_fp_camera)

	# Shadow-only proxy preserves the player's head shadow on the floor while the skull is collapsed in FPS.
	_head_shadow_proxy = MeshInstance3D.new()
	_head_shadow_proxy.name = "HeadShadowProxy"
	var head_sphere := SphereMesh.new()
	head_sphere.radius = 0.115
	head_sphere.height = 0.26
	_head_shadow_proxy.mesh = head_sphere
	_head_shadow_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_head_shadow_proxy.visible = false
	add_child(_head_shadow_proxy)

	skel.skeleton_updated.connect(_on_skeleton_updated)

	var attach := BoneAttachment3D.new()
	attach.name = "RightHandAttachment"
	attach.bone_name = &"hand_r"
	skel.add_child(attach)

	var gun_holder := Node3D.new()
	gun_holder.name = "GunHolder"
	attach.add_child(gun_holder)

	# Align ScifiGun grip inside hand_r/hand_l with barrel level along +Z in character space.
	var desired_in_char := Transform3D(Basis.IDENTITY, Vector3(-0.160, 1.462, 0.533))
	gun_holder.transform = hr_pose.affine_inverse() * desired_in_char
	gun_holder.scale = Vector3.ONE * 0.142
	_gun_holder = gun_holder
	_gun_holder_rest_local = gun_holder.transform

	var rifle := GUN_SCENE.instantiate() as ScifiGun
	gun_holder.add_child(rifle)
	var pistol := PISTOL_SCENE.instantiate() as ScifiGun
	pistol.visible = false
	gun_holder.add_child(pistol)

	_weapons = [rifle, pistol]
	_current_weapon_idx = 0
	_gun = rifle
	fire_interval = _weapon_fire_intervals[0]

	_build_animation_tree()

func _build_animation_tree() -> void:
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "AnimationTree"
	char_model.add_child(_anim_tree)
	_anim_tree.anim_player = NodePath("../AnimationPlayer")
	_anim_tree.root_node = NodePath("..")

	var root_tree := AnimationNodeBlendTree.new()

	var lower_sm := AnimationNodeStateMachine.new()
	var n_idle := AnimationNodeAnimation.new()
	n_idle.animation = &"Idle"
	var n_walk := AnimationNodeAnimation.new()
	n_walk.animation = &"Walk"
	var n_sprint := AnimationNodeAnimation.new()
	n_sprint.animation = &"Sprint"
	var n_jump := AnimationNodeAnimation.new()
	n_jump.animation = &"Jump"

	lower_sm.add_node(&"Idle", n_idle, Vector2(120, 80))
	lower_sm.add_node(&"Walk", n_walk, Vector2(320, 80))
	lower_sm.add_node(&"Sprint", n_sprint, Vector2(520, 80))
	lower_sm.add_node(&"Jump", n_jump, Vector2(320, 240))

	var tr_start := AnimationNodeStateMachineTransition.new()
	tr_start.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	lower_sm.add_transition(&"Start", &"Idle", tr_start)

	var states := [&"Idle", &"Walk", &"Sprint", &"Jump"]
	for from_s in states:
		for to_s in states:
			if from_s != to_s:
				var tr := AnimationNodeStateMachineTransition.new()
				tr.xfade_time = 0.14
				lower_sm.add_transition(from_s, to_s, tr)

	root_tree.add_node(&"LowerSM", lower_sm, Vector2(-460, 0))

	var lower_speed := AnimationNodeTimeScale.new()
	root_tree.add_node(&"LowerSpeed", lower_speed, Vector2(-240, 0))

	var aim_bs := AnimationNodeBlendSpace1D.new()
	var a_down := AnimationNodeAnimation.new()
	a_down.animation = &"Pistol_Aim_Down"
	var a_mid := AnimationNodeAnimation.new()
	a_mid.animation = &"Pistol_Aim_Neutral"
	var a_up := AnimationNodeAnimation.new()
	a_up.animation = &"Pistol_Aim_Up"
	aim_bs.add_blend_point(a_down, -1.0, -1, &"down")
	aim_bs.add_blend_point(a_mid, 0.0, -1, &"neutral")
	aim_bs.add_blend_point(a_up, 1.0, -1, &"up")
	root_tree.add_node(&"AimPitch", aim_bs, Vector2(-460, 220))

	var shoot_anim := AnimationNodeAnimation.new()
	shoot_anim.animation = &"Pistol_Shoot"
	root_tree.add_node(&"ShootAnim", shoot_anim, Vector2(-460, 380))

	_shoot_os_node = AnimationNodeOneShot.new()
	_shoot_os_node.fadein_time = 0.02
	_shoot_os_node.fadeout_time = shoot_anim_fadeout
	root_tree.add_node(&"ShootOS", _shoot_os_node, Vector2(-220, 260))

	var upper_blend := AnimationNodeBlend2.new()
	upper_blend.filter_enabled = true
	for b in UPPER_BODY_BONES:
		upper_blend.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	root_tree.add_node(&"UpperBlend", upper_blend, Vector2(60, 100))

	root_tree.connect_node(&"LowerSpeed", 0, &"LowerSM")
	root_tree.connect_node(&"ShootOS", 0, &"AimPitch")
	root_tree.connect_node(&"ShootOS", 1, &"ShootAnim")
	root_tree.connect_node(&"UpperBlend", 0, &"LowerSpeed")
	root_tree.connect_node(&"UpperBlend", 1, &"ShootOS")
	root_tree.connect_node(&"output", 0, &"UpperBlend")

	_anim_tree.tree_root = root_tree
	_anim_tree.active = true
	_anim_tree.set(&"parameters/UpperBlend/blend_amount", 1.0)
	_anim_tree.set(&"parameters/LowerSpeed/scale", 1.0)
	_anim_tree.set(&"parameters/AimPitch/blend_position", 0.0)
	_sm_playback = _anim_tree.get(&"parameters/LowerSM/playback") as AnimationNodeStateMachinePlayback

func _build_laser_wav() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.13
	var total := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase := 0.0
	for i in total:
		var t := float(i) / float(sample_rate)
		var env := exp(-t * 28.0)
		var freq := lerpf(1180.0, 210.0, minf(1.0, t / duration))
		phase += TAU * freq / float(sample_rate)
		var sample := (sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + randf_range(-0.1, 0.1)) * env * 0.35
		var s16 := clampi(int(sample * 32767.0), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.data = data
	return wav
