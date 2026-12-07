extends StaticBody3D
class_name TargetBlock

## Shootable action target block that flashes, pops, and respawns when destroyed.

signal destroyed

@export var max_hp: int = 3
@export var respawn_delay: float = 3.0

@onready var visual: Node3D = $Visual
@onready var core_mesh: MeshInstance3D = $Visual/CoreMesh
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var _hp: int
var _core_mat: StandardMaterial3D
var _base_color := Color(1.0, 0.42, 0.14)
var _destroyed: bool = false

func _ready() -> void:
	_hp = max_hp
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = _base_color
	_core_mat.emission_enabled = true
	_core_mat.emission = _base_color
	_core_mat.emission_energy_multiplier = 1.4
	_core_mat.roughness = 0.3
	core_mesh.material_override = _core_mat

func on_shot_hit(_hit_pos: Vector3, _hit_norm: Vector3, _shot_dir: Vector3) -> void:
	if _destroyed:
		return

	_hp -= 1
	_flash_hit()

	if _hp <= 0:
		_destroy_and_schedule_respawn()

func _flash_hit() -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	_core_mat.albedo_color = Color.WHITE
	_core_mat.emission = Color(0.55, 0.96, 1.0)
	_core_mat.emission_energy_multiplier = 3.2
	visual.scale = Vector3(1.18, 1.18, 1.18)

	var health_ratio := clampf(float(_hp) / float(max_hp), 0.25, 1.0)
	var rest_color := _base_color.lerp(Color(1.0, 0.14, 0.12), 1.0 - health_ratio)
	tween.tween_property(visual, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_core_mat, "albedo_color", rest_color, 0.16)
	tween.tween_property(_core_mat, "emission", rest_color, 0.16)
	tween.tween_property(_core_mat, "emission_energy_multiplier", 1.5, 0.16)

func _destroy_and_schedule_respawn() -> void:
	_destroyed = true
	collision_shape.set_deferred("disabled", true)
	destroyed.emit()

	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3.ONE * 0.01, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(func(): visual.visible = false)
	tween.tween_interval(respawn_delay)
	tween.tween_callback(_respawn)

func _respawn() -> void:
	_hp = max_hp
	_destroyed = false
	_core_mat.albedo_color = _base_color
	_core_mat.emission = _base_color
	_core_mat.emission_energy_multiplier = 1.4
	visual.visible = true
	visual.scale = Vector3.ONE * 0.05
	collision_shape.set_deferred("disabled", false)

	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
