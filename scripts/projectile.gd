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

static var _cached_sphere_blood: SphereMesh = null
static var _cached_sphere_spark: SphereMesh = null
static var _cached_sphere_dust: SphereMesh = null
static var _cached_hole_disc: CylinderMesh = null
static var _cached_debris_box: BoxMesh = null

# Keep prototype StandardMaterial3D instances permanently referenced so Godot's
# BaseMaterial3D::shader_map refcount never drops to 0 and evicts compiled D3D12 PSOs!
static var _proto_alpha_shaded: StandardMaterial3D = null
static var _proto_alpha_unshaded: StandardMaterial3D = null
static var _proto_opaque_shaded: StandardMaterial3D = null
static var _proto_opaque_unshaded: StandardMaterial3D = null
static var _proto_enemy_tracer: StandardMaterial3D = null

static func _ensure_cached_meshes() -> void:
	if _proto_alpha_shaded == null:
		_proto_alpha_shaded = StandardMaterial3D.new()
		_proto_alpha_shaded.albedo_color = Color(0.5, 0.5, 0.5, 0.5)
		_proto_alpha_shaded.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_proto_alpha_shaded.roughness = 0.5
	if _proto_alpha_unshaded == null:
		_proto_alpha_unshaded = StandardMaterial3D.new()
		_proto_alpha_unshaded.albedo_color = Color(1.0, 0.8, 0.3, 0.5)
		_proto_alpha_unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_proto_alpha_unshaded.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if _proto_opaque_shaded == null:
		_proto_opaque_shaded = StandardMaterial3D.new()
		_proto_opaque_shaded.albedo_color = Color(0.35, 0.35, 0.35, 1.0)
		_proto_opaque_shaded.roughness = 0.45
	if _proto_opaque_unshaded == null:
		_proto_opaque_unshaded = StandardMaterial3D.new()
		_proto_opaque_unshaded.albedo_color = Color(1.0, 0.7, 0.2, 1.0)
		_proto_opaque_unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _proto_enemy_tracer == null:
		_proto_enemy_tracer = StandardMaterial3D.new()
		_proto_enemy_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_proto_enemy_tracer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_proto_enemy_tracer.albedo_color = Color(1.0, 0.16, 0.34, 0.85)
	if _cached_sphere_blood == null:
		_cached_sphere_blood = SphereMesh.new()
		_cached_sphere_blood.radius = 0.12
		_cached_sphere_blood.height = 0.24
		_cached_sphere_blood.radial_segments = 8
		_cached_sphere_blood.rings = 4
	if _cached_sphere_spark == null:
		_cached_sphere_spark = SphereMesh.new()
		_cached_sphere_spark.radius = 0.09
		_cached_sphere_spark.height = 0.18
		_cached_sphere_spark.radial_segments = 8
		_cached_sphere_spark.rings = 4
	if _cached_sphere_dust == null:
		_cached_sphere_dust = SphereMesh.new()
		_cached_sphere_dust.radius = 0.11
		_cached_sphere_dust.height = 0.22
		_cached_sphere_dust.radial_segments = 8
		_cached_sphere_dust.rings = 4
	if _cached_hole_disc == null:
		_cached_hole_disc = CylinderMesh.new()
		_cached_hole_disc.top_radius = 1.0
		_cached_hole_disc.bottom_radius = 1.0
		_cached_hole_disc.height = 0.008
		_cached_hole_disc.radial_segments = 10
	if _cached_debris_box == null:
		_cached_debris_box = BoxMesh.new()
		_cached_debris_box.size = Vector3(1.0, 1.0, 1.4)

@export var speed: float = 95.0
@export var max_lifetime: float = 2.2
@export var impact_impulse: float = 12.0
@export var bullet_gravity: float = 6.5

var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _exclude_rids: Array[RID] = []
var _has_hit: bool = false
var is_enemy_shot: bool = false
var damage: float = 12.0
var spawn_origin: Vector3 = Vector3.ZERO

func launch(origin: Vector3, direction: Vector3, shooter_rid: RID = RID(), from_enemy: bool = false, dmg: float = 12.0) -> void:
	_ensure_cached_meshes()
	global_position = origin
	spawn_origin = origin
	is_enemy_shot = from_enemy
	damage = dmg
	var dir := direction.normalized()
	_velocity = dir * speed
	look_at(origin + dir, Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT)
	if shooter_rid.is_valid():
		_exclude_rids.append(shooter_rid)
	if from_enemy:
		var tracer := get_node_or_null("TracerTail") as MeshInstance3D
		if tracer != null:
			tracer.material_override = _proto_enemy_tracer
		var bolt_light := get_node_or_null("BoltLight") as OmniLight3D
		if bolt_light != null:
			bolt_light.light_color = Color(1.0, 0.16, 0.36)
			bolt_light.light_energy = 1.45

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
		var col: Object = result["collider"]
		# Prevent enemy shots from being blocked by friendly NPCs or dead ragdolls
		if is_enemy_shot and ((col is Node and (col as Node).is_in_group("enemy_npc")) or col is PhysicalBone3D):
			if col is CollisionObject3D:
				_exclude_rids.append((col as CollisionObject3D).get_rid())
			global_position = to_pos
			return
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

	if is_enemy_shot and collider is ActionPlayer:
		var pl := collider as ActionPlayer
		pl.take_damage(damage, spawn_origin, shot_dir)
		hit_target.emit(pl, hit_pos, hit_norm)
		queue_free()
		return

	if collider is Node:
		var node := collider as Node
		if node.has_method("on_shot_hit"):
			node.call("on_shot_hit", hit_pos, hit_norm, shot_dir)
		hit_target.emit(node, hit_pos, hit_norm)

	if not is_enemy_shot:
		var directors := get_tree().get_nodes_in_group("squad_director")
		if not directors.is_empty() and directors[0].has_method("report_player_bullet_impact"):
			directors[0].call("report_player_bullet_impact", spawn_origin, hit_pos, collider)

	_spawn_surface_impact(collider, hit_pos, hit_norm, shot_dir)
	queue_free()

func _classify_surface(collider: Object) -> String:
	if collider is MannequinTarget or collider is PhysicalBone3D or (collider is Node and (collider as Node).is_in_group("enemy_npc")):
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
	_ensure_cached_meshes()
	# Blood mist puff
	var mist := MeshInstance3D.new()
	mist.mesh = _cached_sphere_blood
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var m_mat := _proto_alpha_shaded.duplicate() as StandardMaterial3D
	m_mat.albedo_color = Color(0.55, 0.03, 0.03, 0.78)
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
	_ensure_cached_meshes()
	# Hot orange-yellow spark flash
	var flash := MeshInstance3D.new()
	flash.mesh = _cached_sphere_spark
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var mat := _proto_alpha_unshaded.duplicate() as StandardMaterial3D
	mat.albedo_color = Color(1.0, 0.78, 0.28, 0.95)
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
	_ensure_cached_meshes()
	# Expanding dust puff
	var puff := MeshInstance3D.new()
	puff.mesh = _cached_sphere_dust
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var mat := _proto_alpha_shaded.duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.72, 0.72, 0.70, 0.62)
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
	_ensure_cached_meshes()
	var proto: StandardMaterial3D
	if unshaded:
		proto = _proto_alpha_unshaded if col.a < 0.99 else _proto_opaque_unshaded
	else:
		proto = _proto_alpha_shaded if col.a < 0.99 else _proto_opaque_shaded
	var mat := proto.duplicate() as StandardMaterial3D
	mat.albedo_color = col
	mat.roughness = 0.45

	for i in count:
		var p := MeshInstance3D.new()
		p.mesh = _cached_debris_box
		p.scale = Vector3.ONE * size
		p.material_override = mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(p)
		p.global_position = origin

		var spread := Vector3(randf_range(-0.85, 0.85), randf_range(-0.45, 0.95), randf_range(-0.85, 0.85))
		var dir := (normal + spread).normalized()
		var spd := randf_range(min_spd, max_spd)
		var end_pos := origin + dir * (spd * life) + Vector3(0.0, -4.5 * life * life, 0.0)

		var tw := p.create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "global_position", end_pos, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "scale", Vector3.ONE * (size * 0.08), life)
		tw.chain().tween_callback(p.queue_free)

func _spawn_bullet_hole(parent: Node, pos: Vector3, normal: Vector3, col: Color, radius: float, duration: float = 16.0) -> void:
	_ensure_cached_meshes()
	var hole := MeshInstance3D.new()
	hole.mesh = _cached_hole_disc
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var mat := _proto_alpha_shaded.duplicate() as StandardMaterial3D
	mat.albedo_color = col
	mat.roughness = 0.85
	hole.material_override = mat

	parent.add_child(hole)
	var up := normal.normalized()
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	hole.global_transform = Transform3D(Basis(x * radius, up, z * radius), pos + up * 0.008)

	var tw := hole.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.5)
	tw.chain().tween_callback(hole.queue_free)
