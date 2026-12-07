@tool
extends StaticBody3D
class_name MannequinTarget

## Enemy / mannequin target using UAL1_Standard.glb with full PhysicalBoneSimulator3D
## ragdoll physics on death (or immediately for fallen balcony dummies).

signal destroyed

const UAL_SCENE: PackedScene = preload("res://models/UAL1_Standard.glb")
const BASE_MAT: StandardMaterial3D = preload("res://resources/materials/mat_mannequin_white.tres")

@export_enum("standing_guard", "standing_aim", "fallen_left", "fallen_edge") var pose_mode: String = "standing_guard":
	set(value):
		pose_mode = value
		if is_inside_tree():
			_apply_initial_pose()

@export var is_shootable: bool = true:
	set(value):
		is_shootable = value
		if is_inside_tree():
			_update_collider()

@export var max_hp: int = 3
@export var respawn_delay: float = 5.0
@export var ragdoll_impulse: float = 11.0

var _hp: int = 3
var _destroyed: bool = false
var _char_root: Node3D
var _skel: Skeleton3D
var _anim_player: AnimationPlayer
var _ragdoll_sim: PhysicalBoneSimulator3D
var _phys_bones: Dictionary = {}
var _col_shape: CollisionShape3D
var _runtime_mat: StandardMaterial3D
var _mesh_instances: Array[MeshInstance3D] = []

func _ready() -> void:
	_hp = max_hp
	if not Engine.is_editor_hint():
		_runtime_mat = BASE_MAT.duplicate() as StandardMaterial3D
		# Pre-enable emission at 0.0 energy so first bullet hit never triggers a skinned PSO recompile hitch!
		_runtime_mat.emission_enabled = true
		_runtime_mat.emission = Color(1.0, 0.25, 0.15)
		_runtime_mat.emission_energy_multiplier = 0.0
	_setup_character()
	_update_collider()
	_apply_initial_pose()

	if not Engine.is_editor_hint():
		_build_ragdoll()
		if not is_shootable or pose_mode.begins_with("fallen"):
			call_deferred("_activate_fallen_ragdoll")

func _setup_character() -> void:
	var existing := get_node_or_null("CharacterModel")
	if existing:
		remove_child(existing)
		existing.queue_free()

	_char_root = UAL_SCENE.instantiate() as Node3D
	_char_root.name = "CharacterModel"
	add_child(_char_root)

	_skel = _char_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	_anim_player = _char_root.get_node_or_null("AnimationPlayer") as AnimationPlayer

	_mesh_instances.clear()
	_collect_and_style_meshes(_char_root)

func _collect_and_style_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_mesh_instances.append(mi)
		mi.material_override = _runtime_mat if _runtime_mat else BASE_MAT
	for c in node.get_children():
		_collect_and_style_meshes(c)

func _update_collider() -> void:
	if not _col_shape or not is_instance_valid(_col_shape):
		_col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if not _col_shape:
		_col_shape = CollisionShape3D.new()
		_col_shape.name = "CollisionShape3D"
		add_child(_col_shape)

	if is_shootable and not pose_mode.begins_with("fallen"):
		var cap := CapsuleShape3D.new()
		cap.radius = 0.30
		cap.height = 1.78
		_col_shape.shape = cap
		_col_shape.position = Vector3(0.0, 0.89, 0.0)
		_col_shape.disabled = false
	else:
		_col_shape.shape = null
		_col_shape.disabled = true

func _apply_initial_pose() -> void:
	if not _char_root:
		return
	_char_root.position = Vector3.ZERO
	_char_root.rotation = Vector3.ZERO

	if _anim_player:
		match pose_mode:
			"standing_aim":
				if _anim_player.has_animation(&"Pistol_Aim_Neutral"):
					_anim_player.play(&"Pistol_Aim_Neutral")
			"standing_guard":
				if _anim_player.has_animation(&"Idle"):
					_anim_player.play(&"Idle")
			"fallen_left":
				if _anim_player.has_animation(&"Idle"):
					_anim_player.play(&"Idle")
					_anim_player.seek(0.0, true)
					_anim_player.stop()
				_char_root.position = Vector3(0.0, 0.25, 0.7)
				_char_root.rotation_degrees = Vector3(-85, -14, 14)
			"fallen_edge":
				if _anim_player.has_animation(&"Idle"):
					_anim_player.play(&"Idle")
					_anim_player.seek(0.0, true)
					_anim_player.stop()
				_char_root.position = Vector3(0.0, 0.25, 0.85)
				_char_root.rotation_degrees = Vector3(-86, 6, 180)

func _build_ragdoll() -> void:
	if not _skel:
		return

	_ragdoll_sim = PhysicalBoneSimulator3D.new()
	_ragdoll_sim.name = "PhysicalBoneSimulator3D"
	_skel.add_child(_ragdoll_sim)
	_phys_bones.clear()

	# [bone_name, child_bone_for_length, radius, mass, is_root]
	var specs := [
		["pelvis", "spine_01", 0.14, 14.0, true],
		["spine_01", "spine_03", 0.14, 12.0, false],
		["spine_03", "neck_01", 0.15, 14.0, false],
		["Head", "", 0.11, 4.5, false],
		["upperarm_l", "lowerarm_l", 0.06, 3.0, false],
		["lowerarm_l", "hand_l", 0.05, 2.2, false],
		["upperarm_r", "lowerarm_r", 0.06, 3.0, false],
		["lowerarm_r", "hand_r", 0.05, 2.2, false],
		["thigh_l", "calf_l", 0.085, 7.0, false],
		["calf_l", "foot_l", 0.065, 4.5, false],
		["thigh_r", "calf_r", 0.085, 7.0, false],
		["calf_r", "foot_r", 0.065, 4.5, false],
	]

	for spec in specs:
		var bname: String = spec[0]
		var child_name: String = spec[1]
		var radius: float = spec[2]
		var mass_val: float = spec[3]
		var is_root: bool = spec[4]

		var bidx := _skel.find_bone(bname)
		if bidx < 0:
			continue

		var bone_rest: Transform3D = _skel.get_bone_global_rest(bidx)
		var length := radius * 2.2
		var dir := Vector3.UP
		if child_name != "":
			var cidx := _skel.find_bone(child_name)
			if cidx >= 0:
				var child_rest: Transform3D = _skel.get_bone_global_rest(cidx)
				var delta_v := child_rest.origin - bone_rest.origin
				if delta_v.length() > 0.05:
					length = delta_v.length()
					dir = delta_v.normalized()

		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bname
		pb.bone_name = bname
		pb.mass = mass_val
		pb.linear_damp = 0.35
		pb.angular_damp = 1.2
		pb.collision_layer = 4
		pb.collision_mask = 1 | 4
		pb.can_sleep = true

		# Align capsule along bone-to-child direction
		var body_basis := _basis_from_up(dir)
		var world_center := bone_rest.origin + dir * (length * 0.5)
		var body_global := Transform3D(body_basis, world_center)
		pb.body_offset = bone_rest.affine_inverse() * body_global

		if not is_root:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.joint_offset = Transform3D.IDENTITY
			pb.set(&"joint_constraints/swing_span", 42.0)
			pb.set(&"joint_constraints/twist_span", 30.0)
			pb.set(&"joint_constraints/bias", 0.3)
			pb.set(&"joint_constraints/softness", 0.8)
			pb.set(&"joint_constraints/relaxation", 1.0)

		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(radius * 2.05, length * 0.92)
		col.shape = cap
		pb.add_child(col)

		_ragdoll_sim.add_child(pb)
		_phys_bones[bname] = pb

	_ragdoll_sim.active = false

func _basis_from_up(up_dir: Vector3) -> Basis:
	var y := up_dir.normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

func _activate_fallen_ragdoll() -> void:
	if not _ragdoll_sim:
		return
	if _anim_player:
		_anim_player.stop()
	_ragdoll_sim.active = true
	_ragdoll_sim.physical_bones_start_simulation()

func on_shot_hit(_hit_pos: Vector3, _hit_norm: Vector3, shot_dir: Vector3) -> void:
	if not is_shootable or _destroyed:
		return

	_hp -= 1
	_flash_hit()

	if _hp <= 0:
		_trigger_ragdoll_and_respawn(shot_dir)

func _flash_hit() -> void:
	if not _runtime_mat:
		return
	var tween := create_tween()
	_runtime_mat.albedo_color = Color(1.0, 0.35, 0.25)
	_runtime_mat.emission_enabled = true
	_runtime_mat.emission = Color(1.0, 0.25, 0.15)
	_runtime_mat.emission_energy_multiplier = 1.6

	var health_ratio := clampf(float(_hp) / float(max_hp), 0.25, 1.0)
	var rest_col := Color(0.94, 0.94, 0.95).lerp(Color(0.95, 0.65, 0.62), 1.0 - health_ratio)
	tween.set_parallel(true)
	tween.tween_property(_runtime_mat, "albedo_color", rest_col, 0.18)
	tween.tween_property(_runtime_mat, "emission_energy_multiplier", 0.0, 0.18)

func _trigger_ragdoll_and_respawn(shot_dir: Vector3) -> void:
	_destroyed = true
	if _col_shape:
		_col_shape.set_deferred("disabled", true)
	destroyed.emit()

	if _anim_player:
		_anim_player.stop()

	if _ragdoll_sim:
		_ragdoll_sim.active = true
		_ragdoll_sim.physical_bones_start_simulation()
		var dir := shot_dir.normalized()
		var chest_pb: PhysicalBone3D = _phys_bones.get("spine_03")
		if chest_pb:
			chest_pb.apply_central_impulse(dir * ragdoll_impulse + Vector3.UP * 2.2)
		var pelvis_pb: PhysicalBone3D = _phys_bones.get("pelvis")
		if pelvis_pb:
			pelvis_pb.apply_central_impulse(dir * (ragdoll_impulse * 0.6))

	var timer := get_tree().create_timer(respawn_delay)
	timer.timeout.connect(_respawn)

func _respawn() -> void:
	if not is_inside_tree():
		return
	if _ragdoll_sim:
		_ragdoll_sim.physical_bones_stop_simulation()
		_ragdoll_sim.active = false
	if _skel:
		_skel.reset_bone_poses()

	_hp = max_hp
	_destroyed = false
	if _runtime_mat:
		_runtime_mat.albedo_color = Color(0.94, 0.94, 0.95)
		_runtime_mat.emission_enabled = true
		_runtime_mat.emission_energy_multiplier = 0.0
	if _col_shape:
		_col_shape.set_deferred("disabled", false)
	_apply_initial_pose()
