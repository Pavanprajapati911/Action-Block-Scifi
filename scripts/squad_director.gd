extends Node3D
class_name SquadDirector

## Central AAA Tactical AI Coordinator for the Cyberpunk Penthouse.
## Manages squad perception relay, Attack Tokens (preventing unfair simultaneous aimbot bursts),
## dynamic cover scoring across Level 1 & Level 2, and gunfire suppression propagation.

signal squad_status_changed(alert_label: String, alive_count: int)

@export var max_lethal_tokens: int = 2
@export var token_duration: float = 2.4
@export var token_cooldown: float = 1.1

# Live runtime AI tuning knobs (driven by NPC AI Controls panel)
var ai_move_speed_scale: float = 1.0
var ai_fire_rate_scale: float = 1.0
var ai_damage_scale: float = 1.0
var ai_spread_scale: float = 1.0
var ai_reaction_scale: float = 1.0
var ai_aggression: float = 0.50
var ai_can_shoot: bool = true
var ai_can_move: bool = true
var ai_hp_scale: float = 1.0

var player: ActionPlayer
var nav_region: NavigationRegion3D

var _npcs: Array[Node] = []
var _cover_points: Array[Dictionary] = []
var _cover_claims: Dictionary = {} # cover_idx -> npc instance_id
var _active_tokens: Dictionary = {} # npc instance_id -> expiry_sec
var _token_cooldowns: Dictionary = {} # npc instance_id -> ready_sec

var last_known_player_pos: Vector3 = Vector3.ZERO
var last_seen_time: float = -999.0
var alert_state: String = "STANDBY" # STANDBY | ALERT | COMBAT
var _time_sec: float = 0.0
var _nav_baked: bool = false

func _ready() -> void:
	add_to_group("squad_director")
	_init_penthouse_cover_points()
	call_deferred("_deferred_setup")

func _deferred_setup() -> void:
	var root := get_parent()
	if root != null:
		player = root.get_node_or_null("Player") as ActionPlayer
		nav_region = root.get_node_or_null("NavRegion") as NavigationRegion3D
		if nav_region != null:
			ensure_navmesh_baked()
	_emit_status()

func ensure_navmesh_baked() -> void:
	if _nav_baked or nav_region == null:
		return
	var root := get_parent()
	if root != null:
		var col_node := root.get_node_or_null("Collision")
		if col_node != null and not col_node.is_in_group("nav_source_geo"):
			col_node.add_to_group("nav_source_geo")
	var nm := nav_region.navigation_mesh
	if nm == null:
		nm = NavigationMesh.new()
		nav_region.navigation_mesh = nm
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_source_geo"
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.50
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.50
	nm.agent_max_slope = 50.0
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.region_min_size = 2.0
	if nm.get_polygon_count() == 0:
		nav_region.bake_navigation_mesh(false)
	_nav_baked = true

func _init_penthouse_cover_points() -> void:
	_cover_points = [
		# Level 1 — Living Room, Entry, Kitchen, Stair Base, Bathroom
		{"pos": Vector3(-5.7, 0.0, -3.35), "peek": Vector3(0.75, 0.0, 0.25),  "floor": 1, "overwatch": false},
		{"pos": Vector3(-5.85, 0.0, 0.95), "peek": Vector3(0.80, 0.0, -0.25), "floor": 1, "overwatch": false},
		{"pos": Vector3(-3.1, 0.0, -3.7),  "peek": Vector3(0.35, 0.0, 0.65),  "floor": 1, "overwatch": false},
		{"pos": Vector3(1.05, 0.0, -3.5),  "peek": Vector3(-0.70, 0.0, 0.35), "floor": 1, "overwatch": false},
		{"pos": Vector3(1.15, 0.0, 0.35),  "peek": Vector3(-0.75, 0.0, 0.30), "floor": 1, "overwatch": false},
		{"pos": Vector3(-3.2, 0.0, 1.95),  "peek": Vector3(0.70, 0.0, 0.35),  "floor": 1, "overwatch": false},
		{"pos": Vector3(1.35, 0.0, 2.25),  "peek": Vector3(-0.70, 0.0, 0.30), "floor": 1, "overwatch": false},
		{"pos": Vector3(5.45, 0.0, -4.15), "peek": Vector3(-0.45, 0.0, 0.65), "floor": 1, "overwatch": false},
		{"pos": Vector3(7.05, 0.0, -2.55), "peek": Vector3(-0.60, 0.0, 0.65), "floor": 1, "overwatch": false},
		{"pos": Vector3(5.5, 0.0, -0.75),  "peek": Vector3(-0.65, 0.0, -0.25),"floor": 1, "overwatch": false},
		{"pos": Vector3(3.65, 0.0, -0.35), "peek": Vector3(-0.65, 0.0, 0.45), "floor": 1, "overwatch": false},
		{"pos": Vector3(3.85, 0.0, 1.45),  "peek": Vector3(-0.70, 0.0, 0.25), "floor": 1, "overwatch": false},
		{"pos": Vector3(-4.25, 0.0, 5.15), "peek": Vector3(0.85, 0.0, -0.35), "floor": 1, "overwatch": false},
		{"pos": Vector3(-6.1, 0.0, 5.85),  "peek": Vector3(0.80, 0.0, -0.45), "floor": 1, "overwatch": false},
		# Level 2 — Balcony Overwatch, Gallery, Stair Landing, Bedroom, Wardrobe, Workspace
		{"pos": Vector3(-4.75, 3.6, 3.25), "peek": Vector3(0.0, 0.0, -0.45),  "floor": 2, "overwatch": true},
		{"pos": Vector3(-3.25, 3.6, 3.25), "peek": Vector3(0.0, 0.0, -0.45),  "floor": 2, "overwatch": true},
		{"pos": Vector3(-1.45, 3.6, 3.45), "peek": Vector3(0.0, 0.0, -0.45),  "floor": 2, "overwatch": true},
		{"pos": Vector3(0.15, 3.6, 4.9),   "peek": Vector3(-0.45, 0.0, -0.45),"floor": 2, "overwatch": true},
		{"pos": Vector3(1.35, 3.6, 5.95),  "peek": Vector3(-0.55, 0.0, -0.45),"floor": 2, "overwatch": false},
		{"pos": Vector3(4.35, 3.6, -1.65), "peek": Vector3(-0.65, 0.0, 0.35), "floor": 2, "overwatch": false},
		{"pos": Vector3(4.2, 3.6, -4.25),  "peek": Vector3(0.45, 0.0, 0.55),  "floor": 2, "overwatch": false},
		{"pos": Vector3(6.65, 3.6, 4.85),  "peek": Vector3(-0.75, 0.0, 0.25), "floor": 2, "overwatch": false},
		{"pos": Vector3(-4.55, 3.6, 5.95), "peek": Vector3(0.55, 0.0, -0.55), "floor": 2, "overwatch": true},
	]

func register_npc(npc: Node) -> void:
	if not _npcs.has(npc):
		_npcs.append(npc)
	_emit_status()

func unregister_npc(npc: Node) -> void:
	release_attack_token(npc)
	release_cover(npc)
	_npcs.erase(npc)
	_emit_status()

func on_npc_state_changed() -> void:
	_emit_status()

func _physics_process(delta: float) -> void:
	_time_sec += delta
	# Expire stale attack tokens so firing pressure rotates smoothly across the squad
	var expired: Array = []
	for id in _active_tokens.keys():
		if _time_sec >= float(_active_tokens[id]):
			expired.append(id)
	for id in expired:
		_active_tokens.erase(id)
		_token_cooldowns[id] = _time_sec + token_cooldown

	# Gradually relax alert state if player stayed completely undetected for a long time
	if alert_state == "COMBAT" and (_time_sec - last_seen_time) > 14.0:
		alert_state = "ALERT"
		_emit_status()
	elif alert_state == "ALERT" and (_time_sec - last_seen_time) > 26.0:
		alert_state = "STANDBY"
		_emit_status()

func request_attack_token(npc: Node) -> bool:
	var id := npc.get_instance_id()
	if _active_tokens.has(id):
		return true
	if _token_cooldowns.has(id) and _time_sec < float(_token_cooldowns[id]):
		return false
	if _active_tokens.size() >= max_lethal_tokens:
		return false
	_active_tokens[id] = _time_sec + token_duration
	return true

func has_attack_token(npc: Node) -> bool:
	return _active_tokens.has(npc.get_instance_id())

func release_attack_token(npc: Node) -> void:
	var id := npc.get_instance_id()
	if _active_tokens.has(id):
		_active_tokens.erase(id)
		_token_cooldowns[id] = _time_sec + token_cooldown

func release_cover(npc: Node) -> void:
	var id := npc.get_instance_id()
	var to_clear: Array = []
	for idx in _cover_claims.keys():
		if _cover_claims[idx] == id:
			to_clear.append(idx)
	for idx in to_clear:
		_cover_claims.erase(idx)

func claim_best_cover(npc: Node3D, target_pos: Vector3, role: String, current_cover_idx: int = -1) -> Dictionary:
	var npc_id := npc.get_instance_id()
	var npc_pos := npc.global_position
	var npc_floor := 2 if npc_pos.y > 2.0 else 1
	var player_floor := 2 if target_pos.y > 2.0 else 1
	var space := get_world_3d().direct_space_state

	var best_idx := -1
	var best_score := -99999.0

	for i in _cover_points.size():
		if _cover_claims.has(i) and _cover_claims[i] != npc_id:
			continue
		var cp: Dictionary = _cover_points[i]
		var cpos: Vector3 = cp["pos"]
		var peek: Vector3 = cp["peek"]
		var cfloor: int = cp["floor"]
		var is_ow: bool = cp["overwatch"]

		var dist_to_player := cpos.distance_to(target_pos)
		var dist_to_npc := cpos.distance_to(npc_pos)

		# Avoid standing directly on top of the player
		if dist_to_player < 2.6:
			continue

		var score := 0.0

		# Role-specific preferred engagement distance & elevation
		match role:
			"overwatch":
				score += 24.0 if (is_ow and cfloor == 2) else (-14.0 if cfloor == 1 else 4.0)
				score -= absf(dist_to_player - 10.5) * 1.4
			"flanker":
				score += 12.0 if cfloor == player_floor else -6.0
				score -= absf(dist_to_player - 5.8) * 1.8
				# Reward crossfire flanking angle relative to other living squadmates
				var to_cover := (cpos - target_pos)
				to_cover.y = 0.0
				if to_cover.length_squared() > 0.1:
					var dir_c := to_cover.normalized()
					for mate in _npcs:
						if mate == npc or not is_instance_valid(mate) or (mate.has_method("is_alive") and not mate.call("is_alive")):
							continue
						var to_m := ((mate as Node3D).global_position - target_pos)
						to_m.y = 0.0
						if to_m.length_squared() > 0.1:
							var dot_v := dir_c.dot(to_m.normalized())
							if dot_v < 0.35:
								score += 5.0
							elif dot_v > 0.85:
								score -= 6.0
			_:
				# Trooper: sturdy mid-range cover on same floor or overlooking floor
				score += 10.0 if cfloor == player_floor else 2.0
				score -= absf(dist_to_player - 8.5) * 1.4

		# Prefer reachable local cover rather than sprinting across the entire building needlessly
		score -= dist_to_npc * 0.9
		if cfloor != npc_floor and role != "flanker":
			score -= 8.0

		# Raycast cover safety (crouch height) & peek fire-lane (standing peek offset)
		var player_eye := target_pos + Vector3(0.0, 1.45, 0.0)
		var q_crouch := PhysicsRayQueryParameters3D.create(cpos + Vector3(0.0, 0.95, 0.0), player_eye)
		q_crouch.collide_with_areas = false
		q_crouch.collide_with_bodies = true
		q_crouch.collision_mask = 1
		var crouch_hit := space.intersect_ray(q_crouch)
		var has_hard_cover := not crouch_hit.is_empty() and not (crouch_hit["collider"] is ActionPlayer)
		if has_hard_cover:
			score += 16.0

		var q_peek := PhysicsRayQueryParameters3D.create(cpos + peek + Vector3(0.0, 1.52, 0.0), player_eye)
		q_peek.collide_with_areas = false
		q_peek.collide_with_bodies = true
		q_peek.collision_mask = 1
		var peek_hit := space.intersect_ray(q_peek)
		var has_peek_los := peek_hit.is_empty() or (peek_hit["collider"] is ActionPlayer)
		if has_peek_los:
			score += 20.0
		else:
			score -= 10.0

		# Mild hysteresis so NPCs don't jitter endlessly unless current spot is bad
		if i == current_cover_idx:
			score += 4.5

		if score > best_score:
			best_score = score
			best_idx = i

	if best_idx < 0:
		return {}

	release_cover(npc)
	_cover_claims[best_idx] = npc_id
	var chosen: Dictionary = _cover_points[best_idx].duplicate()
	chosen["index"] = best_idx
	return chosen

func report_player_spotted(spotter: Node3D, pos: Vector3) -> void:
	last_known_player_pos = pos
	last_seen_time = _time_sec
	var prev := alert_state
	alert_state = "COMBAT"
	if prev != alert_state:
		_emit_status()

	# Share player position with nearby squadmates (tactical radio relay)
	for npc in _npcs:
		if npc == spotter or not is_instance_valid(npc):
			continue
		if npc.has_method("on_squad_intel"):
			var d := (npc as Node3D).global_position.distance_to(spotter.global_position)
			if d <= 16.5:
				npc.call("on_squad_intel", pos, true)

func report_player_gunshot(origin: Vector3) -> void:
	last_known_player_pos = origin
	if alert_state == "STANDBY":
		alert_state = "ALERT"
		last_seen_time = _time_sec
		_emit_status()
	for npc in _npcs:
		if not is_instance_valid(npc):
			continue
		var d := (npc as Node3D).global_position.distance_to(origin)
		if d <= 20.0 and npc.has_method("on_sound_heard"):
			npc.call("on_sound_heard", origin, 1.0)

func report_player_noise(origin: Vector3, radius: float) -> void:
	for npc in _npcs:
		if not is_instance_valid(npc):
			continue
		var d := (npc as Node3D).global_position.distance_to(origin)
		if d <= radius and npc.has_method("on_sound_heard"):
			npc.call("on_sound_heard", origin, 0.55)

func report_player_bullet_impact(shot_origin: Vector3, hit_pos: Vector3, hit_collider: Object) -> void:
	var seg := hit_pos - shot_origin
	var seg_len_sq := maxf(0.001, seg.length_squared())
	for npc in _npcs:
		if not is_instance_valid(npc):
			continue
		if npc.has_method("is_alive") and not npc.call("is_alive"):
			continue
		if npc == hit_collider:
			continue
		var chest := (npc as Node3D).global_position + Vector3(0.0, 1.25, 0.0)
		var impact_dist := chest.distance_to(hit_pos)
		var t := clampf((chest - shot_origin).dot(seg) / seg_len_sq, 0.0, 1.0)
		var closest := shot_origin + seg * t
		var flyby_dist := chest.distance_to(closest)
		if impact_dist < 2.6 or flyby_dist < 1.35:
			if npc.has_method("add_suppression"):
				var amt := 0.55 if impact_dist < 1.8 else 0.32
				npc.call("add_suppression", amt, shot_origin)

func on_player_respawned() -> void:
	_active_tokens.clear()
	_token_cooldowns.clear()
	alert_state = "STANDBY"
	last_seen_time = -999.0
	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("reset_combat_state"):
			npc.call("reset_combat_state")
	_emit_status()

func get_alive_count() -> int:
	var cnt := 0
	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("is_alive") and npc.call("is_alive"):
			cnt += 1
	return cnt

func set_all_npc_max_hp(new_hp: int) -> void:
	var clamped := clampi(new_hp, 1, 20)
	for npc in _npcs:
		if is_instance_valid(npc) and npc.has_method("apply_runtime_max_hp"):
			npc.call("apply_runtime_max_hp", clamped)

func _emit_status() -> void:
	squad_status_changed.emit(alert_state, get_alive_count())
