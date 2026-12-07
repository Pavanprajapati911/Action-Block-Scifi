extends Control
class_name DamageArcOverlay

## Draws crisp 360-degree directional cyberpunk threat arcs around screen center
## pointing toward the world position of any enemy that damaged the player.

var player: ActionPlayer
var _entries: Array[Dictionary] = [] # {source: Vector3, time_left: float, max_time: float, shield_hit: bool}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func add_hit(source_world_pos: Vector3, shield_hit: bool) -> void:
	_entries.append({
		"source": source_world_pos,
		"time_left": 0.85,
		"max_time": 0.85,
		"shield_hit": shield_hit,
	})
	if _entries.size() > 6:
		_entries.pop_front()
	queue_redraw()

func clear_all() -> void:
	_entries.clear()
	queue_redraw()

func _process(delta: float) -> void:
	if _entries.is_empty():
		return
	var keep: Array[Dictionary] = []
	for e in _entries:
		e["time_left"] = float(e["time_left"]) - delta
		if float(e["time_left"]) > 0.0:
			keep.append(e)
	_entries = keep
	queue_redraw()

func _draw() -> void:
	if _entries.is_empty() or player == null or not is_instance_valid(player):
		return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.145
	var cam := get_viewport().get_camera_3d()
	var fwd := -cam.global_basis.z if cam != null else -player.global_basis.z
	var right := cam.global_basis.x if cam != null else player.global_basis.x
	fwd.y = 0.0
	right.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()

	for e in _entries:
		var src: Vector3 = e["source"]
		var to_src := src - player.global_position
		to_src.y = 0.0
		var alpha := clampf(float(e["time_left"]) / float(e["max_time"]), 0.0, 1.0)
		var angle := -PI * 0.5 # default top (front)
		if to_src.length_squared() > 0.01:
			var d := to_src.normalized()
			var local_x := d.dot(right)
			var local_y := -d.dot(fwd) # screen -Y is forward (top of crosshair)
			angle = atan2(local_y, local_x)

		var col := Color(0.22, 0.90, 1.0, alpha * 0.92) if bool(e["shield_hit"]) else Color(1.0, 0.16, 0.28, alpha * 0.95)
		var arc_half := 0.34
		draw_arc(center, radius, angle - arc_half, angle + arc_half, 18, col, 5.0, true)
		# Crisp center chevron tick pointing outward toward the attacker
		var tip := center + Vector2(cos(angle), sin(angle)) * (radius + 11.0)
		var b1 := center + Vector2(cos(angle - 0.10), sin(angle - 0.10)) * (radius + 2.0)
		var b2 := center + Vector2(cos(angle + 0.10), sin(angle + 0.10)) * (radius + 2.0)
		draw_colored_polygon(PackedVector2Array([tip, b1, b2]), col)
