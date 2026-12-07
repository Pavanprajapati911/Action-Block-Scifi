extends Node3D
class_name SciFiProjectile

## Realistic ballistic 7.62mm projectile with swept raycast hit detection,
## subtle gravity drop, and surface-aware impact effects (blood, metal sparks,
## glass shards, concrete dust & bullet holes).

signal hit_target(hit_node: Node, hit_position: Vector3, hit_normal: Vector3)

const SFX_BLOOD: AudioStream = preload("res://resources/audio/impact_blood.wav")
const SFX_METAL: AudioStream = preload("res://resources/audio/impact_metal.wav")
const SFX_GLASS: AudioStream = preload("res://resources/audio/impact_glass.wav")
const SFX_CONCRETE: AudioStream = preload("res://resources/audio/impact_concrete.wav")

@export var speed: float = 95.0
@export var max_lifetime: float = 2.2
@export var impact_impulse: float = 12.0
@export var bullet_gravity: float = 6.5

var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _exclude_rids: Array[RID] = []
var _has_hit: bool = false

func launch(origin: Vector3, direction: Vector3, shooter_rid: RID = RID()) -> void:
	global_position = origin
	var dir := direction.normalized()
	_velocity = dir * speed
	look_at(origin + dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	if shooter_rid.is_valid():
		_exclude_rids.append(shooter_rid)

func _physics_process(delta: float) -> void:
	if _has_hit:
		return
	_age += delta
	if _age >= max_lifetime:
		queue_free()
		return

	_velocity.y -= bullet_gravity * delta
	var from_pos := global_position
	var to_pos := from_pos + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = _exclude_rids
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var space_state := get_world_3d().direct_space_state
	var result := space_state.intersect_ray(query)
	if not result.is_empty():
		_on_hit(result)
	else:
		global_position = to_pos
		if _velocity.length_squared() > 0.01:
			var dir := _velocity.normalized()
			look_at(to_pos + dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)

func _on_hit(result: Dictionary) -> void:
	_has_hit = true
	var hit_pos: Vector3 = result["position"]
	var hit_norm: Vector3 = result["normal"]
	var collider: Object = result["collider"]
	var shot_dir := _velocity.normalized()
	global_position = hit_pos

	if collider is RigidBody3D:
		var rb := collider as RigidBody3D
		rb.apply_impulse(shot_dir * impact_impulse, hit_pos - rb.global_position)
	elif collider is PhysicalBone3D:
		var pb := collider as PhysicalBone3D
		pb.apply_central_impulse(shot_dir * (impact_impulse * 0.65))

	if collider is Node:
		var node := collider as Node
		if node.has_method("on_shot_hit"):
			node.call("on_shot_hit", hit_pos, hit_norm, shot_dir)
		hit_target.emit(node, hit_pos, hit_norm)

	_spawn_surface_impact(collider, hit_pos, hit_norm, shot_dir)
	queue_free()

func _classify_surface(collider: Object) -> String:
	if collider is MannequinTarget or collider is PhysicalBone3D:
		return "blood"
	if collider is Node:
		var n := collider as Node
		var nm := String(n.name).to_lower()
		var pnm := String(n.get_parent().name).to_lower() if n.get_parent() else ""
		if nm.contains("glass"):
			return "glass"
		if nm.contains("car") or pnm.contains("car") or nm.contains("door") or nm.contains("rail") or nm.contains("metal") or nm.contains("ladder") or nm.contains("bench"):
			return "metal"
	return "concrete"

func _spawn_surface_impact(collider: Object, pos: Vector3, normal: Vector3, shot_dir: Vector3) -> void:
	var parent := get_parent()
	if not parent:
		return

	var surface := _classify_surface(collider)
	match surface:
		"blood":
			_spawn_blood_effect(parent, collider, pos, normal, shot_dir)
			_play_impact_sfx(parent, pos, SFX_BLOOD, -2.0)
		"metal":
			_spawn_metal_sparks(parent, pos, normal)
			_spawn_bullet_hole(parent, pos, normal, Color(0.06, 0.06, 0.07, 0.92), 0.055)
			_play_impact_sfx(parent, pos, SFX_METAL, -3.0)
		"glass":
			_spawn_glass_shards(parent, pos, normal)
			_spawn_bullet_hole(parent, pos, normal, Color(0.85, 0.92, 0.96, 0.55), 0.08)
			_play_impact_sfx(parent, pos, SFX_GLASS, -3.0)
		_:
			_spawn_concrete_dust(parent, pos, normal)
			_spawn_bullet_hole(parent, pos, normal, Color(0.10, 0.10, 0.11, 0.88), 0.065)
			_play_impact_sfx(parent, pos, SFX_CONCRETE, -5.0)

func _play_impact_sfx(parent: Node, pos: Vector3, stream: AudioStream, vol_db: float) -> void:
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = stream
	sfx.volume_db = vol_db
	sfx.max_distance = 36.0
	sfx.pitch_scale = randf_range(0.92, 1.08)
	parent.add_child(sfx)
	sfx.global_position = pos
	sfx.finished.connect(sfx.queue_free)
	sfx.play()

func _spawn_blood_effect(parent: Node, hit_collider: Object, pos: Vector3, normal: Vector3, shot_dir: Vector3) -> void:
	# Blood mist puff
	var mist := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12
	sp.height = 0.24
	sp.radial_segments = 8
	sp.rings = 4
	mist.mesh = sp
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.55, 0.03, 0.03, 0.78)
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.roughness = 0.35
	mist.material_override = m_mat
	parent.add_child(mist)
	mist.global_position = pos + normal * 0.04
	var mt := mist.create_tween()
	mt.set_parallel(true)
	mt.tween_property(mist, "scale", Vector3.ONE * 2.4, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mt.tween_property(m_mat, "albedo_color:a", 0.0, 0.24)
	mt.chain().tween_callback(mist.queue_free)

	# Spray droplets flying outward & falling with gravity
	var spray_dir := (normal * 0.65 + shot_dir * 0.35).normalized()
	_spawn_debris_burst(parent, pos + normal * 0.05, spray_dir, 14, Color(0.52, 0.02, 0.02, 0.95), 0.026, 2.2, 5.5, 0.48, false)

	# Project a blood splatter onto the solid floor below the hit (excluding the enemy collider)
	var floor_q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.05, 0), pos + Vector3(randf_range(-0.45, 0.45), -3.5, randf_range(-0.45, 0.45)))
	floor_q.collide_with_areas = false
	floor_q.collide_with_bodies = true
	floor_q.collision_mask = 1
	if hit_collider is CollisionObject3D:
		floor_q.exclude = [(hit_collider as CollisionObject3D).get_rid()]
	var fhit := get_world_3d().direct_space_state.intersect_ray(floor_q)
	if not fhit.is_empty():
		var fcol: Object = fhit["collider"]
		var fnorm: Vector3 = fhit["normal"]
		if fnorm.y > 0.75 and not (fcol is MannequinTarget) and not (fcol is PhysicalBone3D):
			var fpos: Vector3 = fhit["position"]
			_spawn_bullet_hole(parent, fpos, fnorm, Color(0.42, 0.02, 0.02, 0.85), randf_range(0.16, 0.32), 18.0)

func _spawn_metal_sparks(parent: Node, pos: Vector3, normal: Vector3) -> void:
	# Hot orange-yellow spark flash
	var flash := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.09
	sp.height = 0.18
	flash.mesh = sp
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.28, 0.95)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = mat
	parent.add_child(flash)
	flash.global_position = pos + normal * 0.03
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.9, 0.10)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tw.chain().tween_callback(flash.queue_free)

	_spawn_debris_burst(parent, pos + normal * 0.04, normal, 12, Color(1.0, 0.68, 0.18, 1.0), 0.018, 3.5, 7.5, 0.32, true)

func _spawn_glass_shards(parent: Node, pos: Vector3, normal: Vector3) -> void:
	_spawn_debris_burst(parent, pos + normal * 0.04, normal, 10, Color(0.78, 0.88, 0.94, 0.65), 0.032, 1.8, 4.8, 0.45, false)

func _spawn_concrete_dust(parent: Node, pos: Vector3, normal: Vector3) -> void:
	# Expanding dust puff
	var puff := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.11
	sp.height = 0.22
	sp.radial_segments = 8
	sp.rings = 4
	puff.mesh = sp
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.72, 0.70, 0.62)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.95
	puff.material_override = mat
	parent.add_child(puff)
	puff.global_position = pos + normal * 0.05
	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.8, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "global_position", pos + normal * 0.26 + Vector3(0, 0.14, 0), 0.28)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.chain().tween_callback(puff.queue_free)

	# Concrete debris chips
	_spawn_debris_burst(parent, pos + normal * 0.04, normal, 7, Color(0.32, 0.33, 0.35, 0.95), 0.022, 1.8, 4.6, 0.38, false)

func _spawn_debris_burst(parent: Node, origin: Vector3, normal: Vector3, count: int, col: Color, size: float, min_spd: float, max_spd: float, life: float, unshaded: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size, size * 1.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.45
	if col.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in count:
		var p := MeshInstance3D.new()
		p.mesh = mesh
		p.material_override = mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(p)
		p.global_position = origin

		var spread := Vector3(randf_range(-0.85, 0.85), randf_range(-0.45, 0.95), randf_range(-0.85, 0.85))
		var dir := (normal + spread).normalized()
		var spd := randf_range(min_spd, max_spd)
		var end_pos := origin + dir * (spd * life) + Vector3(0.0, -4.5 * life * life, 0.0)

		var tw := p.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "global_position", end_pos, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", Vector3.ONE * 0.08, life)
		tw.chain().tween_callback(p.queue_free)

func _spawn_bullet_hole(parent: Node, pos: Vector3, normal: Vector3, col: Color, radius: float, duration: float = 16.0) -> void:
	var hole := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.008
	disc.radial_segments = 10
	hole.mesh = disc
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.85
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hole.material_override = mat

	parent.add_child(hole)
	var up := normal.normalized()
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	hole.global_transform = Transform3D(Basis(x, up, z), pos + up * 0.008)

	var tw := hole.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.5)
	tw.chain().tween_callback(hole.queue_free)
