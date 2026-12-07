extends SkeletonModifier3D
class_name FPHeadHider

@export var hide_head: bool = true

var _head_idx: int = -1
var _neck_idx: int = -1

func _ready() -> void:
	_cache_bones()

func _cache_bones() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	_head_idx = skel.find_bone("Head")
	_neck_idx = skel.find_bone("neck_01")

func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	if _head_idx == -1:
		_cache_bones()
	if hide_head:
		if _head_idx >= 0:
			skel.set_bone_pose_scale(_head_idx, Vector3(0.001, 0.001, 0.001))
		if _neck_idx >= 0:
			skel.set_bone_pose_scale(_neck_idx, Vector3(0.25, 0.25, 0.25))
	else:
		if _head_idx >= 0:
			skel.set_bone_pose_scale(_head_idx, Vector3.ONE)
		if _neck_idx >= 0:
			skel.set_bone_pose_scale(_neck_idx, Vector3.ONE)
