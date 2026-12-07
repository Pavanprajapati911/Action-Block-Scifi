extends SkeletonModifier3D
class_name AimSpineModifier

## Keeps the upper torso aligned with the Pistol_Aim reference pelvis pose
## so running, walking, or jumping leg motion does not tilt or twist the aim.
## In first-person view, also collapses the Head bone so the skull never clips the head camera.

@export var pelvis_bone_name: StringName = &"pelvis"
@export var spine_bone_name: StringName = &"spine_01"
@export var upper_spine_bone_name: StringName = &"spine_03"
@export var neck_bone_name: StringName = &"neck_01"
@export var head_bone_name: StringName = &"Head"

var ref_pelvis_basis: Basis = Basis.IDENTITY
var ref_pelvis_origin: Vector3 = Vector3.ZERO
var hand_wobble: float = 0.22
var aim_pitch: float = 0.0
var recoil_pitch_rad: float = 0.0
var first_person_mode: bool = false
var ads_ik_weight: float = 0.0
var ads_hand_r_skel: Transform3D = Transform3D.IDENTITY
var ads_hand_l_skel: Transform3D = Transform3D.IDENTITY

var _pelvis_idx: int = -1
var _spine_idx: int = -1
var _upper_spine_idx: int = -1
var _neck_idx: int = -1
var _head_idx: int = -1
var _upperarm_r_idx: int = -1
var _lowerarm_r_idx: int = -1
var _upperarm_l_idx: int = -1
var _lowerarm_l_idx: int = -1
var _hand_r_idx: int = -1
var _hand_l_idx: int = -1
var _has_ref: bool = false

func configure_from_reference(pelvis_basis: Basis, pelvis_origin: Vector3 = Vector3.ZERO) -> void:
	ref_pelvis_basis = pelvis_basis.orthonormalized()
	ref_pelvis_origin = pelvis_origin
	_has_ref = true

func _skeleton_changed(_old_skeleton: Skeleton3D, new_skeleton: Skeleton3D) -> void:
	_refresh_indices(new_skeleton)

func _ready() -> void:
	_refresh_indices(get_skeleton())

func _refresh_indices(skel: Skeleton3D) -> void:
	if skel:
		_pelvis_idx = skel.find_bone(pelvis_bone_name)
		_spine_idx = skel.find_bone(spine_bone_name)
		_upper_spine_idx = skel.find_bone(upper_spine_bone_name)
		_neck_idx = skel.find_bone(neck_bone_name)
		_head_idx = skel.find_bone(head_bone_name)
		_upperarm_r_idx = skel.find_bone(&"upperarm_r")
		_lowerarm_r_idx = skel.find_bone(&"lowerarm_r")
		_upperarm_l_idx = skel.find_bone(&"upperarm_l")
		_lowerarm_l_idx = skel.find_bone(&"lowerarm_l")
		_hand_r_idx = skel.find_bone(&"hand_r")
		_hand_l_idx = skel.find_bone(&"hand_l")
	else:
		_pelvis_idx = -1
		_spine_idx = -1
		_upper_spine_idx = -1
		_neck_idx = -1
		_head_idx = -1
		_upperarm_r_idx = -1
		_lowerarm_r_idx = -1
		_upperarm_l_idx = -1
		_lowerarm_l_idx = -1
		_hand_r_idx = -1
		_hand_l_idx = -1

func _process_modification() -> void:
	if not _has_ref:
		return
	var skel: Skeleton3D = get_skeleton()
	if not skel or _pelvis_idx < 0 or _spine_idx < 0:
		return

	var p_pose: Transform3D = skel.get_bone_global_pose(_pelvis_idx)
	var p_cur: Basis = p_pose.basis.orthonormalized()
	var s_local_cur: Basis = Basis(skel.get_bone_pose_rotation(_spine_idx))
	# Replace pelvis locomotion rotation with ref_pelvis_basis for everything above spine_01.
	var target_local: Basis = p_cur.inverse() * ref_pelvis_basis * s_local_cur
	skel.set_bone_pose_rotation(_spine_idx, target_local.orthonormalized().get_rotation_quaternion())

	# Damp pelvis walk/sprint bobbing at spine_01 so legs step naturally while hands stay steady.
	if ref_pelvis_origin.length_squared() > 0.0001:
		var bob_delta: Vector3 = p_pose.origin - ref_pelvis_origin
		var remove_bob: Vector3 = -bob_delta * (1.0 - clampf(hand_wobble, 0.0, 1.0))
		var s_rest_pos: Vector3 = skel.get_bone_rest(_spine_idx).origin
		skel.set_bone_pose_position(_spine_idx, s_rest_pos + p_cur.inverse() * remove_bob)

	if ads_ik_weight > 0.001:
		if _upperarm_r_idx >= 0 and _lowerarm_r_idx >= 0 and _hand_r_idx >= 0:
			_solve_two_bone_ik(skel, _upperarm_r_idx, _lowerarm_r_idx, _hand_r_idx, ads_hand_r_skel, Vector3(-0.6, -0.8, -0.3), ads_ik_weight)
		if _upperarm_l_idx >= 0 and _lowerarm_l_idx >= 0 and _hand_l_idx >= 0:
			_solve_two_bone_ik(skel, _upperarm_l_idx, _lowerarm_l_idx, _hand_l_idx, ads_hand_l_skel, Vector3(0.6, -0.8, -0.3), ads_ik_weight)

	if recoil_pitch_rad > 0.0001:
		if _upper_spine_idx >= 0:
			_apply_char_pitch_kick(skel, _upper_spine_idx, -recoil_pitch_rad * 0.35)
		if _upperarm_r_idx >= 0:
			_apply_char_pitch_kick(skel, _upperarm_r_idx, -recoil_pitch_rad * 0.75)
		if _upperarm_l_idx >= 0:
			_apply_char_pitch_kick(skel, _upperarm_l_idx, -recoil_pitch_rad * 0.75)
		if _hand_r_idx >= 0:
			_apply_char_pitch_kick(skel, _hand_r_idx, -recoil_pitch_rad * 0.95)
		if _hand_l_idx >= 0:
			_apply_char_pitch_kick(skel, _hand_l_idx, -recoil_pitch_rad * 0.95)

	if _head_idx >= 0:
		if first_person_mode:
			if _neck_idx >= 0:
				skel.force_update_bone_child_transform(_spine_idx)
				var neck_global: Basis = skel.get_bone_global_pose(_neck_idx).basis.orthonormalized()
				var desired_head_char := Basis(Vector3.RIGHT, -aim_pitch)
				var head_local: Basis = neck_global.inverse() * desired_head_char
				skel.set_bone_pose_rotation(_head_idx, head_local.orthonormalized().get_rotation_quaternion())
			skel.set_bone_pose_scale(_head_idx, Vector3.ONE * 0.001)
		else:
			skel.set_bone_pose_scale(_head_idx, Vector3.ONE)

func _apply_char_pitch_kick(skel: Skeleton3D, bone_idx: int, angle_rad: float) -> void:
	var parent_idx := skel.get_bone_parent(bone_idx)
	var parent_global := skel.get_bone_global_pose(parent_idx).basis.orthonormalized() if parent_idx >= 0 else Basis.IDENTITY
	var local_axis := (parent_global.inverse() * Vector3.RIGHT).normalized()
	var cur_local := Basis(skel.get_bone_pose_rotation(bone_idx))
	var kick_rot := Basis(local_axis, angle_rad)
	skel.set_bone_pose_rotation(bone_idx, (kick_rot * cur_local).orthonormalized().get_rotation_quaternion())

func _solve_two_bone_ik(skel: Skeleton3D, upper_idx: int, lower_idx: int, hand_idx: int, target_xform: Transform3D, pole_hint: Vector3, weight: float) -> void:
	skel.force_update_bone_child_transform(skel.get_bone_parent(upper_idx))
	var p_upper := skel.get_bone_global_pose(upper_idx).origin
	var p_lower := skel.get_bone_global_pose(lower_idx).origin
	var p_hand := skel.get_bone_global_pose(hand_idx).origin

	var len1 := p_upper.distance_to(p_lower)
	var len2 := p_lower.distance_to(p_hand)
	if len1 < 0.01 or len2 < 0.01:
		return

	var target_pos := p_hand.lerp(target_xform.origin, weight)
	var to_target := target_pos - p_upper
	var dist := clampf(to_target.length(), 0.02, (len1 + len2) * 0.995)
	var dir := to_target.normalized()

	# Law of cosines for elbow position
	var cos_a := clampf((len1 * len1 + dist * dist - len2 * len2) / (2.0 * len1 * dist), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var bend_plane := pole_hint - dir * pole_hint.dot(dir)
	if bend_plane.length_squared() < 0.0001:
		bend_plane = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	bend_plane = bend_plane.normalized()
	var desired_elbow := p_upper + dir * (len1 * cos_a) + bend_plane * (len1 * sin_a)

	# Rotate upper arm to point toward desired_elbow
	_aim_bone_toward(skel, upper_idx, p_lower - p_upper, desired_elbow - p_upper)
	skel.force_update_bone_child_transform(upper_idx)

	# Rotate lower arm to point toward target_pos
	var new_lower := skel.get_bone_global_pose(lower_idx).origin
	var new_hand := skel.get_bone_global_pose(hand_idx).origin
	_aim_bone_toward(skel, lower_idx, new_hand - new_lower, target_pos - new_lower)
	skel.force_update_bone_child_transform(lower_idx)

	# Match hand orientation cleanly to target_xform.basis
	var parent_b := skel.get_bone_global_pose(lower_idx).basis.orthonormalized()
	var cur_hand_b := skel.get_bone_global_pose(hand_idx).basis.orthonormalized()
	var desired_hand_b := cur_hand_b.slerp(target_xform.basis.orthonormalized(), weight)
	var local_hand_b := (parent_b.inverse() * desired_hand_b).orthonormalized()
	skel.set_bone_pose_rotation(hand_idx, local_hand_b.get_rotation_quaternion())

func _aim_bone_toward(skel: Skeleton3D, bone_idx: int, from_dir: Vector3, to_dir: Vector3) -> void:
	var a := from_dir.normalized()
	var b := to_dir.normalized()
	var dot_ab := clampf(a.dot(b), -1.0, 1.0)
	if dot_ab > 0.9999:
		return
	var axis := a.cross(b)
	if axis.length_squared() < 0.00001:
		return
	var delta_global := Basis(axis.normalized(), acos(dot_ab))
	var parent_idx := skel.get_bone_parent(bone_idx)
	var parent_b := skel.get_bone_global_pose(parent_idx).basis.orthonormalized() if parent_idx >= 0 else Basis.IDENTITY
	var cur_global := skel.get_bone_global_pose(bone_idx).basis.orthonormalized()
	var new_local := (parent_b.inverse() * delta_global * cur_global).orthonormalized()
	skel.set_bone_pose_rotation(bone_idx, new_local.get_rotation_quaternion())
