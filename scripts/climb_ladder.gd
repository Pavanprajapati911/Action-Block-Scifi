@tool
extends Node3D
class_name ClimbLadder

## Procedural metallic ladder with optional climbable Area3D volume.
## Visible in both the Godot Editor and at runtime.

const LADDER_MAT: Material = preload("res://resources/materials/mat_metal_ladder.tres")

@export var ladder_height: float = 4.65:
	set(value):
		ladder_height = maxf(0.8, value)
		if is_inside_tree():
			_rebuild()

@export var ladder_width: float = 0.62:
	set(value):
		ladder_width = maxf(0.3, value)
		if is_inside_tree():
			_rebuild()

@export var rung_spacing: float = 0.34:
	set(value):
		rung_spacing = maxf(0.18, value)
		if is_inside_tree():
			_rebuild()

@export var climbable: bool = true:
	set(value):
		climbable = value
		if is_inside_tree():
			_rebuild()

func _ready() -> void:
	_rebuild()

func get_top_y() -> float:
	return global_position.y + ladder_height

func get_climb_normal() -> Vector3:
	# Ladder faces +Z in local space.
	return global_basis.z.normalized()

func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()

	var half_w := ladder_width * 0.5
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.055, ladder_height, 0.055)

	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "RailL" if side < 0.0 else "RailR"
		rail.mesh = rail_mesh
		rail.material_override = LADDER_MAT
		rail.position = Vector3(side * half_w, ladder_height * 0.5, 0.0)
		add_child(rail)

	var rung_mesh := BoxMesh.new()
	rung_mesh.size = Vector3(ladder_width - 0.04, 0.042, 0.042)
	var rung_count := maxi(2, int(floor((ladder_height - 0.2) / rung_spacing)))
	for i in rung_count:
		var y := 0.22 + float(i) * rung_spacing
		if y > ladder_height - 0.1:
			break
		var rung := MeshInstance3D.new()
		rung.name = "Rung_%d" % i
		rung.mesh = rung_mesh
		rung.material_override = LADDER_MAT
		rung.position = Vector3(0.0, y, 0.01)
		add_child(rung)

	if climbable:
		var area := Area3D.new()
		area.name = "ClimbArea"
		area.collision_layer = 0
		area.collision_mask = 2
		area.monitoring = true
		area.monitorable = false
		area.set_meta("ladder", self)
		add_child(area)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(ladder_width + 0.35, ladder_height + 0.3, 0.85)
		col.shape = box
		col.position = Vector3(0.0, ladder_height * 0.5, 0.35)
		area.add_child(col)

		if not Engine.is_editor_hint():
			area.body_entered.connect(_on_body_entered)
			area.body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	if body.has_method("enter_ladder"):
		body.call("enter_ladder", self)

func _on_body_exited(body: Node3D) -> void:
	if body.has_method("exit_ladder"):
		body.call("exit_ladder", self)
