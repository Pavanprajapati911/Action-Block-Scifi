extends CharacterBody3D
class_name TacticalNPC

## AAA Tactical Cyberpunk Combat NPC using UAL1_Standard.glb + ScifiGun/Pistol + Jolt Ragdoll.
## Features vision-cone + raycast LOS perception, sound investigation, SquadDirector coordination
## (Attack Tokens, LKP intel sharing, dynamic cover scoring across Level 1 & Level 2),
## First-Shot Grace + Sightline Ramp accuracy, Overwatch laser telegraph, suppression, & hit-flinch.

signal destroyed

const UAL_SCENE: PackedScene = preload("res://models/UAL1_Standard.glb")
const BASE_MAT: StandardMaterial3D = preload("res://resources/materials/mat_mannequin_white.tres")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectile.tscn")
const RIFLE_SCENE: PackedScene = preload("res://scenes/scifi_gun.tscn")
const PISTOL_SCENE: PackedScene = preload("res://scenes/scifi_pistol.tscn")
const SFX_RIFLE: AudioStream = preload("res://resources/audio/rifle_shot.wav")
const SFX_PISTOL: AudioStream = preload("res://resources/audio/pistol_shot.wav")
const SquadDirectorScript := preload("res://scripts/squad_director.gd")

const UPPER_BODY_BONES := [
	"spine_01", "spine_02", "spine_03", "neck_01", "Head",
	"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
]

static var _proto_laser_mat: StandardMaterial3D = null
static var _cached_laser_mesh: CylinderMesh = null

static func ensure_static_vfx() -> void:
	if _proto_laser_mat == null:
		_proto_laser_mat = StandardMaterial3D.new()
		_proto_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_proto_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_proto_laser_mat.albedo_color = Color(1.0, 0.14, 0.34, 0.72)
	if _cached_laser_mesh == null:
		_cached_laser_mesh = CylinderMesh.new()
		_cached_laser_mesh.top_radius = 0.0045
		_cached_laser_mesh.bottom_radius = 0.0045
		_cached_laser_mesh.height = 1.0
		_cached_laser_mesh.radial_segments = 6

enum AIState {
	STANDBY,
	INVESTIGATE,
	MOVE_TO_COVER,
	ENGAGE_COVER,
	FLANK_ADVANCE,
	SUPPRESSED,
	RELOADING,
}

@export_enum("trooper", "flanker", "overwatch") var archetype: String = "trooper"
@export var max_hp: int = 4
@export var respawn_delay: float = 12.0
@export var ragdoll_impulse: float = 11.5

# Tuned per archetype in _configure_archetype()
var _move_speed: float = 3.3
var _sprint_speed: float = 4.6
var _burst_count: int = 3
var _shot_interval: float = 0.15
var _burst_cooldown: float = 1.2
var _mag_size: int = 15
var _bullet_damage: float = 10.0
var _base_spread_deg: float = 2.0
var _armor_tint: Color = Color(0.86, 0.88, 0.90)
var _accent_emit: Color = Color(1.0, 0.55, 0.18)

var _hp: int = 4
var _destroyed: bool = false
var _spawn_transform: Transform3D

# Rig, animation, gun, ragdoll
var _char_root: Node3D
var _skel: Skeleton3D
var _anim_player: AnimationPlayer
var _anim_tree: AnimationTree
var _sm_playback: AnimationNodeStateMachinePlayback
var _ragdoll_sim: PhysicalBoneSimulator3D
var _phys_bones: Dictionary = {}
var _col_shape: CollisionShape3D
var _runtime_mat: StandardMaterial3D
var _gun: ScifiGun
var _gun_holder: Node3D
var _shoot_audio: AudioStreamPlayer3D
var _laser_mesh: MeshInstance3D
var _nav_agent: NavigationAgent3D

# AI Tactical Brain State
var _director: SquadDirectorScript
var _player: ActionPlayer
var _state: AIState = AIState.STANDBY
var _awareness: float = 0.0
var _can_see_player: bool = false
var _last_known_pos: Vector3 = Vector3.ZERO
var _time_since_seen: float = 999.0
var _exposure_time: float = 0.0
var _shots_in_engagement: int = 0
var _suppression: float = 0.0
var _stagger_timer: float = 0.0
var _ammo: int = 15
var _reload_timer: float = 0.0
var _decision_timer: float = 0.0
var _state_timer: float = 0.0
var _burst_shots_left: int = 0
var _shot_timer: float = 0.0
var _burst_wait_timer: float = 0.0
var _laser_charge_timer: float = 0.0
var _is_peeking: bool = false
var _peek_toggle_timer: float = 0.0
var _strafe_dir: float = 1.0
var _current_cover: Dictionary = {}
var _move_target: Vector3 = Vector3.ZERO
var _use_sprint: bool = false
var _aim_pitch: float = 0.0

func _ready() -> void:
	ensure_static_vfx()
	add_to_group("enemy_npc")
	collision_layer = 8
	collision_mask = 1 | 2 | 8
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	_spawn_transform = global_transform

	_configure_archetype()
	_hp = max_hp
	_ammo = _mag_size
	_strafe_dir = 1.0 if (randf() > 0.5) else -1.0

	_runtime_mat = BASE_MAT.duplicate() as StandardMaterial3D
	_runtime_mat.albedo_color = _armor_tint
	# Pre-enable emission at 0.0 energy so first bullet hit never causes a Forward+ PSO hitch
	_runtime_mat.emission_enabled = true
	_runtime_mat.emission = Color(1.0, 0.25, 0.15)
	_runtime_mat.emission_energy_multiplier = 0.0

	_setup_collider()
	_setup_navigation()
	_setup_audio()
	_setup_character_and_weapon()
	_setup_laser_sight()
	_build_ragdoll()

	call_deferred("_deferred_connect_squad")

func _exit_tree() -> void:
	if _director != null and is_instance_valid(_director):
		_director.unregister_npc(self)

func _configure_archetype() -> void:
	match archetype:
		"flanker":
			_move_speed = 3.9
			_sprint_speed = 5.3
			_burst_count = 3
			_shot_interval = 0.22
			_burst_cooldown = 1.45
			_mag_size = 12
			_bullet_damage = 8.0
			_base_spread_deg = 2.8
			_armor_tint = Color(0.50, 0.46, 0.56)
			_accent_emit = Color(1.0, 0.18, 0.55)
		"overwatch":
			_move_speed = 2.9
			_sprint_speed = 4.1
			_burst_count = 2
			_shot_interval = 0.22
			_burst_cooldown = 1.90
			_mag_size = 10
			_bullet_damage = 14.0
			_base_spread_deg = 1.2
			_armor_tint = Color(0.56, 0.68, 0.78)
			_accent_emit = Color(0.18, 0.90, 1.0)
		_: # "trooper"
			_move_speed = 3.3
			_sprint_speed = 4.6
			_burst_count = 3
			_shot_interval = 0.16
			_burst_cooldown = 1.35
			_mag_size = 15
			_bullet_damage = 9.0
			_base_spread_deg = 2.1
			_armor_tint = Color(0.84, 0.86, 0.88)
			_accent_emit = Color(1.0, 0.60, 0.18)

func _deferred_connect_squad() -> void:
	var dirs := get_tree().get_nodes_in_group("squad_director")
	if not dirs.is_empty():
		_director = dirs[0] as SquadDirectorScript
		if _director != null:
			_director.register_npc(self)
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		_player = players[0] as ActionPlayer

func _setup_collider() -> void:
	_col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _col_shape == null:
		_col_shape = CollisionShape3D.new()
		_col_shape.name = "CollisionShape3D"
		add_child(_col_shape)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.78
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.89, 0.0)
	_col_shape.disabled = false

func _setup_navigation() -> void:
	_nav_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if _nav_agent == null:
		_nav_agent = NavigationAgent3D.new()
		_nav_agent.name = "NavigationAgent3D"
		add_child(_nav_agent)
	_nav_agent.path_desired_distance = 0.85
	_nav_agent.target_desired_distance = 0.85
	_nav_agent.path_height_offset = 0.40
	_nav_agent.path_max_distance = 2.0

func _setup_audio() -> void:
	_shoot_audio = AudioStreamPlayer3D.new()
	_shoot_audio.name = "ShootAudio3D"
	_shoot_audio.stream = SFX_PISTOL if archetype == "flanker" else SFX_RIFLE
	_shoot_audio.volume_db = -5.5
	_shoot_audio.max_distance = 32.0
	add_child(_shoot_audio)

func _setup_character_and_weapon() -> void:
	var existing := get_node_or_null("CharacterModel")
	if existing != null:
		remove_child(existing)
		existing.queue_free()

	_char_root = UAL_SCENE.instantiate() as Node3D
	_char_root.name = "CharacterModel"
	add_child(_char_root)

	_skel = _char_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	_anim_player = _char_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	_apply_runtime_material(_char_root)

	if _skel != null and _anim_player != null:
		_anim_player.play(&"Pistol_Aim_Neutral")
		_anim_player.seek(0.05, true)
		var hand_r_idx := _skel.find_bone(&"hand_r")
		var hr_pose := _skel.get_bone_global_pose(hand_r_idx)
		_anim_player.stop()

		var attach := BoneAttachment3D.new()
		attach.name = "RightHandAttachment"
		attach.bone_name = &"hand_r"
		_skel.add_child(attach)

		_gun_holder = Node3D.new()
		_gun_holder.name = "GunHolder"
		attach.add_child(_gun_holder)

		var desired_in_char := Transform3D(Basis.IDENTITY, Vector3(-0.160, 1.462, 0.533))
		_gun_holder.transform = hr_pose.affine_inverse() * desired_in_char
		_gun_holder.scale = Vector3.ONE * 0.142

		var gun_ps := PISTOL_SCENE if archetype == "flanker" else RIFLE_SCENE
		_gun = gun_ps.instantiate() as ScifiGun
		_gun_holder.add_child(_gun)

		_build_animation_tree()

func _apply_runtime_material(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = _runtime_mat
	for c in node.get_children():
		_apply_runtime_material(c)

func _build_animation_tree() -> void:
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "AnimationTree"
	_char_root.add_child(_anim_tree)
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

	lower_sm.add_node(&"Idle", n_idle, Vector2(120, 80))
	lower_sm.add_node(&"Walk", n_walk, Vector2(320, 80))
	lower_sm.add_node(&"Sprint", n_sprint, Vector2(520, 80))

	var tr_start := AnimationNodeStateMachineTransition.new()
	tr_start.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	lower_sm.add_transition(&"Start", &"Idle", tr_start)

	var states := [&"Idle", &"Walk", &"Sprint"]
	for from_s in states:
		for to_s in states:
			if from_s != to_s:
				var trans := AnimationNodeStateMachineTransition.new()
				trans.xfade_time = 0.14
				lower_sm.add_transition(from_s, to_s, trans)

	root_tree.add_node(&"LowerSM", lower_sm, Vector2(-420, 0))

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
	root_tree.add_node(&"AimPitch", aim_bs, Vector2(-420, 220))

	var shoot_anim := AnimationNodeAnimation.new()
	shoot_anim.animation = &"Pistol_Shoot"
	root_tree.add_node(&"ShootAnim", shoot_anim, Vector2(-420, 380))

	var shoot_os := AnimationNodeOneShot.new()
	shoot_os.fadein_time = 0.02
	shoot_os.fadeout_time = 0.12
	root_tree.add_node(&"ShootOS", shoot_os, Vector2(-200, 260))

	var upper_blend := AnimationNodeBlend2.new()
	upper_blend.filter_enabled = true
	for b in UPPER_BODY_BONES:
		upper_blend.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	root_tree.add_node(&"UpperBlend", upper_blend, Vector2(60, 100))

	root_tree.connect_node(&"ShootOS", 0, &"AimPitch")
	root_tree.connect_node(&"ShootOS", 1, &"ShootAnim")
	root_tree.connect_node(&"UpperBlend", 0, &"LowerSM")
	root_tree.connect_node(&"UpperBlend", 1, &"ShootOS")
	root_tree.connect_node(&"output", 0, &"UpperBlend")

	_anim_tree.tree_root = root_tree
	_anim_tree.active = true
	_anim_tree.set(&"parameters/UpperBlend/blend_amount", 0.35)
	_anim_tree.set(&"parameters/AimPitch/blend_position", 0.0)
	_sm_playback = _anim_tree.get(&"parameters/LowerSM/playback") as AnimationNodeStateMachinePlayback

func _setup_laser_sight() -> void:
	_laser_mesh = MeshInstance3D.new()
	_laser_mesh.name = "OverwatchLaser"
	_laser_mesh.mesh = _cached_laser_mesh
	_laser_mesh.material_override = _proto_laser_mat
	_laser_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_laser_mesh.visible = false
	add_child(_laser_mesh)

func _build_ragdoll() -> void:
	if _skel == null:
		return
	_ragdoll_sim = PhysicalBoneSimulator3D.new()
	_ragdoll_sim.name = "PhysicalBoneSimulator3D"
	_skel.add_child(_ragdoll_sim)
	_phys_bones.clear()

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
				var dv := child_rest.origin - bone_rest.origin
				if dv.length() > 0.05:
					length = dv.length()
					dir = dv.normalized()

		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bname
		pb.bone_name = bname
		pb.mass = mass_val
		pb.linear_damp = 0.35
		pb.angular_damp = 1.2
		pb.collision_layer = 4
		pb.collision_mask = 1 | 4
		pb.can_sleep = true

		var body_basis := _basis_from_up(dir)
		var world_center := bone_rest.origin + dir * (length * 0.5)
		pb.body_offset = bone_rest.affine_inverse() * Transform3D(body_basis, world_center)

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

func is_alive() -> bool:
	return not _destroyed

func _physics_process(delta: float) -> void:
	if _destroyed:
		_hide_laser()
		return

	if _player == null or not is_instance_valid(_player):
		var players := get_tree().get_nodes_in_group("player")
		if not players.is_empty():
			_player = players[0] as ActionPlayer
		return

	if _player.is_dead():
		_hide_laser()
		_apply_idle_physics(delta)
		return

	_suppression = maxf(0.0, _suppression - delta * 0.42)
	if _stagger_timer > 0.0:
		_stagger_timer = maxf(0.0, _stagger_timer - delta)
		_hide_laser()
		_apply_idle_physics(delta)
		return

	_update_perception(delta)
	_update_tactical_decisions(delta)
	_execute_state(delta)
	_update_animations(delta)

func _update_perception(delta: float) -> void:
	var eye_pos := global_position + Vector3(0.0, 1.52, 0.0)
	var player_chest := _player.global_position + Vector3(0.0, 1.28, 0.0)
	var to_player := player_chest - eye_pos
	var dist := to_player.length()

	var saw_now := false
	if dist <= 25.0 and dist > 0.2:
		var dir := to_player / dist
		var forward := global_basis.z.normalized()
		# Alert/combat NPCs have wider 360-aware scanning; standby uses realistic 115-deg FOV cone
		var min_dot := -1.0 if _state != AIState.STANDBY else 0.48
		if forward.dot(dir) >= min_dot or dist < 3.6:
			var q := PhysicsRayQueryParameters3D.create(eye_pos, player_chest)
			q.collide_with_areas = false
			q.collide_with_bodies = true
			q.collision_mask = 1 # World walls & solid furniture only
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty():
				saw_now = true

	_can_see_player = saw_now
	if saw_now:
		var react_scale := _director.ai_reaction_scale if _director != null else 1.0
		var rate := (3.6 if dist < 6.5 else (2.0 if dist < 14.0 else 1.25)) * react_scale
		_awareness = minf(1.0, _awareness + rate * delta)
		_last_known_pos = _player.global_position
		_time_since_seen = 0.0
		if _awareness >= 0.72:
			_exposure_time += delta
			if _director != null:
				_director.report_player_spotted(self, _player.global_position)
	else:
		_time_since_seen += delta
		if _time_since_seen > 1.1:
			_exposure_time = maxf(0.0, _exposure_time - delta * 1.4)
			if _time_since_seen > 2.2:
				_shots_in_engagement = 0
		if _time_since_seen > 8.0:
			_awareness = maxf(0.0, _awareness - delta * 0.25)

func _update_tactical_decisions(delta: float) -> void:
	_decision_timer -= delta
	if _decision_timer > 0.0:
		return
	_decision_timer = randf_range(0.24, 0.36)

	# Handle active reload first
	if _state == AIState.RELOADING:
		return

	if _ammo <= 0:
		_enter_reload()
		return

	# High suppression forces brief duck/reposition!
	if _suppression >= 0.85 and _state != AIState.SUPPRESSED:
		_state = AIState.SUPPRESSED
		_state_timer = randf_range(0.75, 1.35)
		_burst_shots_left = 0
		_laser_charge_timer = 0.0
		_hide_laser()
		if _director != null:
			_director.release_attack_token(self)
		return

	if _state == AIState.SUPPRESSED:
		return

	# Standby -> react only once awareness builds or intel arrives
	if _state == AIState.STANDBY:
		if _awareness >= 0.72:
			_choose_combat_maneuver()
		return

	# Investigating sound -> engage immediately if player spotted
	if _state == AIState.INVESTIGATE:
		if _can_see_player and _awareness >= 0.65:
			_choose_combat_maneuver()
		elif _state_timer <= 0.0:
			_state = AIState.STANDBY
		return

	# Combat Utility Evaluation
	if _time_since_seen > 16.0:
		_state = AIState.STANDBY
		if _director != null:
			_director.release_cover(self)
			_director.release_attack_token(self)
		_current_cover.clear()
		return

	var dist_to_lkp := global_position.distance_to(_last_known_pos)

	# If player pushed too close to our cover, or we haven't seen player for 3.5s, reposition/flank!
	var aggr := _director.ai_aggression if _director != null else 0.5
	if _state == AIState.ENGAGE_COVER:
		if dist_to_lkp < 3.2 and archetype != "flanker":
			_choose_combat_maneuver()
		elif _time_since_seen > lerpf(5.0, 1.8, aggr) and (archetype == "flanker" or randf() < aggr):
			_enter_flank_advance()
		elif _state_timer <= 0.0:
			if aggr > 0.72 and randf() < aggr * 0.7:
				_enter_flank_advance()
			else:
				_choose_combat_maneuver()
	elif _state == AIState.FLANK_ADVANCE:
		if _can_see_player and dist_to_lkp < 7.5 and archetype != "flanker":
			_choose_combat_maneuver()
		elif _state_timer <= 0.0:
			_choose_combat_maneuver()

func _choose_combat_maneuver() -> void:
	_hide_laser()
	_laser_charge_timer = 0.0
	if _director != null:
		var cur_idx: int = int(_current_cover.get("index", -1))
		var cover: Dictionary = _director.claim_best_cover(self, _last_known_pos, archetype, cur_idx)
		if not cover.is_empty():
			_current_cover = cover
			var cpos: Vector3 = cover["pos"]
			if global_position.distance_to(cpos) > 1.35:
				_state = AIState.MOVE_TO_COVER
				_move_target = cpos
				_use_sprint = true
				_state_timer = 6.5
				_nav_agent.target_position = _move_target
			else:
				_state = AIState.ENGAGE_COVER
				_state_timer = randf_range(4.5, 7.5)
				_is_peeking = true
				_peek_toggle_timer = randf_range(1.8, 3.0)
			return
	_enter_flank_advance()

func _enter_flank_advance() -> void:
	_state = AIState.FLANK_ADVANCE
	_use_sprint = (archetype == "flanker")
	_state_timer = randf_range(3.5, 5.5)
	# Approach LKP from a slight lateral flank offset rather than straight down player's crosshair
	var to_lkp := _last_known_pos - global_position
	to_lkp.y = 0.0
	var side := Vector3(-to_lkp.z, 0.0, to_lkp.x).normalized() * _strafe_dir * 1.8
	_move_target = _last_known_pos + side
	_nav_agent.target_position = _move_target

func _enter_reload() -> void:
	_state = AIState.RELOADING
	_reload_timer = 1.85
	_burst_shots_left = 0
	_laser_charge_timer = 0.0
	_hide_laser()
	if _director != null:
		_director.release_attack_token(self)

func _execute_state(delta: float) -> void:
	_state_timer = maxf(0.0, _state_timer - delta)
	_burst_wait_timer = maxf(0.0, _burst_wait_timer - delta)

	match _state:
		AIState.STANDBY:
			_hide_laser()
			_apply_idle_physics(delta)

		AIState.INVESTIGATE:
			_hide_laser()
			_navigate_toward(_move_target, _move_speed * 0.72, delta)
			_face_point(_move_target, delta, 5.0)

		AIState.MOVE_TO_COVER:
			_hide_laser()
			var spd := _sprint_speed if _use_sprint else _move_speed
			var arrived := _navigate_toward(_move_target, spd, delta)
			if _can_see_player:
				_face_point(_player.global_position, delta, 8.0)
				# Flankers can take opportunistic potshots while moving!
				if archetype == "flanker" and _burst_wait_timer <= 0.0 and _ammo > 0:
					_try_start_or_fire_burst(delta, false)
			else:
				_face_velocity(delta)
			if arrived or _state_timer <= 0.0:
				_state = AIState.ENGAGE_COVER
				_state_timer = randf_range(4.5, 7.5)
				_is_peeking = true
				_peek_toggle_timer = randf_range(1.6, 2.8)

		AIState.ENGAGE_COVER:
			_peek_toggle_timer -= delta
			if _peek_toggle_timer <= 0.0:
				_is_peeking = not _is_peeking
				_peek_toggle_timer = randf_range(1.8, 3.0) if _is_peeking else randf_range(0.75, 1.35)
				if not _is_peeking:
					_strafe_dir = -_strafe_dir
					_hide_laser()
					_laser_charge_timer = 0.0
					if _director != null:
						_director.release_attack_token(self)

			var cover_base: Vector3 = _current_cover.get("pos", global_position)
			var peek_off: Vector3 = _current_cover.get("peek", Vector3.ZERO)
			var desired_pos := cover_base + (peek_off if _is_peeking else Vector3.ZERO)

			if global_position.distance_to(desired_pos) > 0.35:
				_steer_direct(desired_pos, _move_speed * 0.78, delta)
			else:
				_apply_idle_physics(delta)

			var aim_target := _player.global_position if _can_see_player else _last_known_pos
			_face_point(aim_target, delta, 9.5)

			if _is_peeking and _ammo > 0:
				if _can_see_player:
					_try_start_or_fire_burst(delta, true)
				elif _time_since_seen < 3.2 and archetype != "overwatch" and _burst_wait_timer <= 0.0:
					# Suppressive fire toward player's Last Known Position!
					_fire_suppressive_round()
			else:
				_hide_laser()

		AIState.FLANK_ADVANCE:
			var spd := _sprint_speed if _use_sprint else _move_speed
			_navigate_toward(_move_target, spd, delta)
			if _can_see_player:
				_face_point(_player.global_position, delta, 10.0)
				_try_start_or_fire_burst(delta, true)
			else:
				_hide_laser()
				_face_velocity(delta)

		AIState.SUPPRESSED:
			_hide_laser()
			var cover_base: Vector3 = _current_cover.get("pos", global_position)
			if global_position.distance_to(cover_base) > 0.4:
				_steer_direct(cover_base, _move_speed, delta)
			else:
				_apply_idle_physics(delta)
			_face_point(_last_known_pos, delta, 6.0)
			if _state_timer <= 0.0:
				_suppression *= 0.35
				_choose_combat_maneuver()

		AIState.RELOADING:
			_hide_laser()
			var cover_base: Vector3 = _current_cover.get("pos", global_position)
			if global_position.distance_to(cover_base) > 0.45:
				_steer_direct(cover_base, _move_speed * 0.8, delta)
			else:
				_apply_idle_physics(delta)
			_reload_timer -= delta
			if _reload_timer <= 0.0:
				_ammo = _mag_size
				_burst_wait_timer = 0.25
				_choose_combat_maneuver()

func _try_start_or_fire_burst(delta: float, allow_laser: bool) -> void:
	if _director != null and not _director.ai_can_shoot:
		_hide_laser()
		_burst_shots_left = 0
		return
	if _ammo <= 0:
		_enter_reload()
		return

	var fr_scale := maxf(0.25, _director.ai_fire_rate_scale if _director != null else 1.0)
	# Continue active burst
	if _burst_shots_left > 0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_fire_at_player(true)
			_burst_shots_left -= 1
			_shot_timer = _shot_interval / fr_scale
			if _burst_shots_left <= 0:
				_burst_wait_timer = (_burst_cooldown / fr_scale) * randf_range(0.85, 1.2)
				_hide_laser()
		return

	if _burst_wait_timer > 0.0:
		_hide_laser()
		return

	# Request lethal Attack Token from SquadDirector!
	var has_token := true
	if _director != null:
		has_token = _director.request_attack_token(self)

	if not has_token:
		_hide_laser()
		# No lethal token free: occasional suppressive pressure without stacking unfair aimbot bursts
		if _burst_wait_timer <= 0.0 and randf() < 0.25:
			_fire_suppressive_round()
		else:
			_burst_wait_timer = randf_range(1.2, 1.9) / fr_scale
		return

	# Overwatch Marksman telegraphs lethal bursts with a crisp laser sight!
	if archetype == "overwatch" and allow_laser:
		if _laser_charge_timer <= 0.0:
			_laser_charge_timer = 0.55 / maxf(0.35, _director.ai_reaction_scale if _director != null else 1.0)
		_laser_charge_timer -= delta
		_update_laser_beam(_player.global_position + Vector3(0.0, 1.28, 0.0))
		if _laser_charge_timer > 0.0:
			return

	_burst_shots_left = mini(_burst_count, _ammo)
	_shot_timer = 0.0

func _fire_at_player(lethal: bool) -> void:
	if _gun == null or _player == null:
		return
	var muzzle_pos := _gun.get_muzzle_position()
	var target_pos := _player.global_position + Vector3(0.0, 1.22, 0.0)
	var dist := muzzle_pos.distance_to(target_pos)
	var base_dir := (target_pos - muzzle_pos).normalized()

	# First-Shot Grace + Sightline Exposure Ramp (challenging & intense, never cheap aimbot!)
	var spread_deg := _base_spread_deg
	if not lethal:
		spread_deg += 4.2
	elif _shots_in_engagement == 0:
		# First warning shot zips past player's shoulder/cover so they feel immediate tension & can react!
		var side := Vector3(-base_dir.z, 0.0, base_dir.x).normalized() * (1.0 if randf() > 0.5 else -1.0)
		var miss_off := side * randf_range(0.45, 0.72) + Vector3(0.0, randf_range(-0.12, 0.28), 0.0)
		base_dir = ((target_pos + miss_off) - muzzle_pos).normalized()
		spread_deg = 1.0
	else:
		# Tightens the longer player stays exposed in the open; widens when player sprints!
		var ramp := clampf(_exposure_time / 2.8, 0.0, 1.0)
		spread_deg = lerpf(_base_spread_deg * 1.9, _base_spread_deg * 0.75, ramp)
		if _player.velocity.length() > 3.5:
			spread_deg += 2.1

	# Lead moving player slightly when exposed at mid/long range
	if lethal and _shots_in_engagement > 0 and dist > 4.0:
		var lead_t := clampf(dist / 62.0, 0.0, 0.22) * 0.45
		base_dir = ((target_pos + _player.velocity * lead_t) - muzzle_pos).normalized()

	var spread_scale := _director.ai_spread_scale if _director != null else 1.0
	var shot_dir := _apply_cone_spread(base_dir, deg_to_rad(spread_deg * spread_scale))
	_spawn_enemy_bullet(muzzle_pos, shot_dir)
	_shots_in_engagement += 1
	_ammo = maxi(0, _ammo - 1)

func _fire_suppressive_round() -> void:
	if _director != null and not _director.ai_can_shoot:
		return
	if _gun == null or _ammo <= 0:
		return
	var fr_scale := maxf(0.25, _director.ai_fire_rate_scale if _director != null else 1.0)
	var muzzle_pos := _gun.get_muzzle_position()
	var target_pos := _last_known_pos + Vector3(randf_range(-0.55, 0.55), randf_range(0.95, 1.55), randf_range(-0.55, 0.55))
	var shot_dir := _apply_cone_spread((target_pos - muzzle_pos).normalized(), deg_to_rad(3.5))
	_spawn_enemy_bullet(muzzle_pos, shot_dir)
	_ammo = maxi(0, _ammo - 1)
	_burst_wait_timer = randf_range(1.3, 2.2) / fr_scale

func _spawn_enemy_bullet(muzzle_pos: Vector3, shot_dir: Vector3) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var dmg_scale := _director.ai_damage_scale if _director != null else 1.0
	var proj := PROJECTILE_SCENE.instantiate() as SciFiProjectile
	proj.speed = 64.0 # Slightly slower than player bullets so glowing crimson tracers are super readable!
	scene_root.add_child(proj)
	proj.launch(muzzle_pos, shot_dir, get_rid(), true, _bullet_damage * dmg_scale)

	if _gun != null:
		_gun.trigger_fire_effects()
	if _anim_tree != null:
		_anim_tree.set(&"parameters/ShootOS/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if _shoot_audio != null:
		_shoot_audio.pitch_scale = randf_range(0.88, 1.02)
		_shoot_audio.play()

func _apply_cone_spread(dir: Vector3, max_rad: float) -> Vector3:
	if max_rad <= 0.0001:
		return dir
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	var real_up := right.cross(dir).normalized()
	var rx := randf_range(-max_rad, max_rad)
	var ry := randf_range(-max_rad, max_rad)
	return (dir + right * tan(rx) + real_up * tan(ry)).normalized()

func _update_laser_beam(target_pos: Vector3) -> void:
	if _laser_mesh == null or _gun == null:
		return
	var start := _gun.get_muzzle_position()
	var diff := target_pos - start
	var length := diff.length()
	if length < 0.15:
		_laser_mesh.visible = false
		return
	var dir := diff / length
	var mid := start + dir * (length * 0.5)
	_laser_mesh.visible = true
	var y_axis := dir
	var ref := Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	_laser_mesh.global_transform = Transform3D(Basis(x_axis, y_axis * length, z_axis), mid)

func _hide_laser() -> void:
	if _laser_mesh != null:
		_laser_mesh.visible = false

func _navigate_toward(dest: Vector3, speed: float, delta: float) -> bool:
	if _director != null and not _director.ai_can_move:
		_apply_idle_physics(delta)
		return false
	var spd_scale := _director.ai_move_speed_scale if _director != null else 1.0
	var eff_speed := speed * spd_scale
	var moved_dir := Vector3.ZERO
	if _nav_agent != null and not _nav_agent.is_navigation_finished():
		var next_pos := _nav_agent.get_next_path_position()
		var diff := next_pos - global_position
		diff.y = 0.0
		if diff.length_squared() > 0.02:
			moved_dir = diff.normalized()
	if moved_dir.length_squared() < 0.01:
		var flat := dest - global_position
		flat.y = 0.0
		if flat.length() <= 0.70:
			_apply_idle_physics(delta)
			return true
		moved_dir = flat.normalized()

	velocity.x = lerpf(velocity.x, moved_dir.x * eff_speed, minf(1.0, delta * 9.0))
	velocity.z = lerpf(velocity.z, moved_dir.z * eff_speed, minf(1.0, delta * 9.0))
	if not is_on_floor():
		velocity.y -= 16.0 * delta
	move_and_slide()
	return global_position.distance_to(dest) <= 0.75

func _steer_direct(dest: Vector3, speed: float, delta: float) -> void:
	if _director != null and not _director.ai_can_move:
		_apply_idle_physics(delta)
		return
	var spd_scale := _director.ai_move_speed_scale if _director != null else 1.0
	var eff_speed := speed * spd_scale
	var diff := dest - global_position
	diff.y = 0.0
	if diff.length() > 0.15:
		var dir := diff.normalized()
		velocity.x = lerpf(velocity.x, dir.x * eff_speed, minf(1.0, delta * 10.0))
		velocity.z = lerpf(velocity.z, dir.z * eff_speed, minf(1.0, delta * 10.0))
	else:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 12.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 12.0))
	if not is_on_floor():
		velocity.y -= 16.0 * delta
	move_and_slide()

func _apply_idle_physics(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 10.0))
	if not is_on_floor():
		velocity.y -= 16.0 * delta
	move_and_slide()

func _face_point(target_pos: Vector3, delta: float, turn_speed: float) -> void:
	var diff := target_pos - global_position
	var flat := Vector2(diff.x, diff.z)
	if flat.length_squared() > 0.01:
		var target_yaw := atan2(diff.x, diff.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * turn_speed))
	var horiz := maxf(0.5, flat.length())
	var pitch_rad := atan2((target_pos.y + 1.25) - (global_position.y + 1.48), horiz)
	_aim_pitch = lerpf(_aim_pitch, clampf(pitch_rad / deg_to_rad(55.0), -1.0, 1.0), minf(1.0, delta * 8.0))

func _face_velocity(delta: float) -> void:
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length_squared() > 0.15:
		var target_yaw := atan2(velocity.x, velocity.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 8.0))

func _update_animations(_delta: float) -> void:
	if _anim_tree == null or _sm_playback == null:
		return
	var hspd := Vector2(velocity.x, velocity.z).length()
	if hspd > 3.9:
		_sm_playback.travel(&"Sprint")
	elif hspd > 0.3:
		_sm_playback.travel(&"Walk")
	else:
		_sm_playback.travel(&"Idle")

	var combat_aim := 1.0 if (_state != AIState.STANDBY and _state != AIState.RELOADING) else 0.35
	_anim_tree.set(&"parameters/UpperBlend/blend_amount", combat_aim)
	_anim_tree.set(&"parameters/AimPitch/blend_position", _aim_pitch)

# --- External Squad / Perception Events ---

func on_squad_intel(pos: Vector3, full_combat: bool) -> void:
	if _destroyed:
		return
	_last_known_pos = pos
	_time_since_seen = minf(_time_since_seen, 1.2)
	_awareness = maxf(_awareness, 0.9 if full_combat else 0.55)
	if _state == AIState.STANDBY or _state == AIState.INVESTIGATE:
		_choose_combat_maneuver()

func on_sound_heard(origin: Vector3, intensity: float) -> void:
	if _destroyed:
		return
	if _state == AIState.STANDBY:
		_last_known_pos = origin
		_awareness = maxf(_awareness, 0.55 * intensity)
		_state = AIState.INVESTIGATE
		_move_target = origin
		_state_timer = 7.0
		if _nav_agent != null:
			_nav_agent.target_position = _move_target
	elif not _can_see_player:
		_last_known_pos = origin
		_time_since_seen = minf(_time_since_seen, 2.5)

func add_suppression(amount: float, shooter_pos: Vector3) -> void:
	if _destroyed:
		return
	_suppression = clampf(_suppression + amount, 0.0, 1.4)
	_last_known_pos = shooter_pos
	_awareness = 1.0
	if _state == AIState.STANDBY or _state == AIState.INVESTIGATE:
		_choose_combat_maneuver()

# --- Damage, Hit-Flinch, Jolt Ragdoll & Respawn ---

func on_shot_hit(_hit_pos: Vector3, _hit_norm: Vector3, shot_dir: Vector3) -> void:
	if _destroyed:
		return
	_hp -= 1
	_flash_hit()

	# Hit-flinch interrupts burst & alerts squad!
	_stagger_timer = 0.26
	_burst_shots_left = 0
	_laser_charge_timer = 0.0
	_exposure_time *= 0.45
	_suppression = minf(1.4, _suppression + 0.45)
	_hide_laser()

	if _player != null:
		_last_known_pos = _player.global_position
		_awareness = 1.0
		if _director != null:
			_director.report_player_spotted(self, _player.global_position)
		if _state == AIState.STANDBY or _state == AIState.INVESTIGATE:
			_choose_combat_maneuver()

	if _hp <= 0:
		_trigger_ragdoll_and_respawn(shot_dir)

func _flash_hit() -> void:
	if _runtime_mat == null:
		return
	var tw := create_tween()
	_runtime_mat.albedo_color = Color(1.0, 0.35, 0.25)
	_runtime_mat.emission_enabled = true
	_runtime_mat.emission = Color(1.0, 0.25, 0.15)
	_runtime_mat.emission_energy_multiplier = 1.65

	var ratio := clampf(float(_hp) / float(max_hp), 0.25, 1.0)
	var rest_col := _armor_tint.lerp(Color(0.95, 0.55, 0.50), 1.0 - ratio)
	tw.set_parallel(true)
	tw.tween_property(_runtime_mat, "albedo_color", rest_col, 0.18)
	tw.tween_property(_runtime_mat, "emission_energy_multiplier", 0.0, 0.18)

func _trigger_ragdoll_and_respawn(shot_dir: Vector3) -> void:
	_destroyed = true
	_hide_laser()
	velocity = Vector3.ZERO
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	if _gun != null:
		_gun.visible = false
	if _director != null:
		_director.release_attack_token(self)
		_director.release_cover(self)
		_director.on_npc_state_changed()
	destroyed.emit()

	if _anim_tree != null:
		_anim_tree.active = false
	if _anim_player != null:
		_anim_player.stop()

	if _ragdoll_sim != null:
		_ragdoll_sim.active = true
		_ragdoll_sim.physical_bones_start_simulation()
		var dir := shot_dir.normalized()
		var chest_pb: PhysicalBone3D = _phys_bones.get("spine_03")
		if chest_pb != null:
			chest_pb.apply_central_impulse(dir * ragdoll_impulse + Vector3.UP * 2.2)
		var pelvis_pb: PhysicalBone3D = _phys_bones.get("pelvis")
		if pelvis_pb != null:
			pelvis_pb.apply_central_impulse(dir * (ragdoll_impulse * 0.6))

	var timer := get_tree().create_timer(respawn_delay)
	timer.timeout.connect(_respawn)

func _respawn() -> void:
	if not is_inside_tree():
		return
	if _ragdoll_sim != null:
		_ragdoll_sim.physical_bones_stop_simulation()
		_ragdoll_sim.active = false
	if _skel != null:
		_skel.reset_bone_poses()

	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_hp = max_hp
	_ammo = _mag_size
	_destroyed = false
	_awareness = 0.0
	_suppression = 0.0
	_stagger_timer = 0.0
	_exposure_time = 0.0
	_shots_in_engagement = 0
	_burst_shots_left = 0
	_laser_charge_timer = 0.0
	_state = AIState.STANDBY
	_current_cover.clear()

	if _runtime_mat != null:
		_runtime_mat.albedo_color = _armor_tint
		_runtime_mat.emission_enabled = true
		_runtime_mat.emission_energy_multiplier = 0.0
	if _gun != null:
		_gun.visible = true
	if _col_shape != null:
		_col_shape.set_deferred("disabled", false)
	if _anim_tree != null:
		_anim_tree.active = true
	if _director != null:
		_director.on_npc_state_changed()

func apply_runtime_max_hp(new_max: int) -> void:
	var was_full := (_hp >= max_hp)
	max_hp = maxi(1, new_max)
	if not _destroyed:
		_hp = max_hp if was_full else mini(_hp, max_hp)

func reset_combat_state() -> void:
	if _destroyed:
		return
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_hp = max_hp
	_ammo = _mag_size
	_awareness = 0.0
	_suppression = 0.0
	_stagger_timer = 0.0
	_exposure_time = 0.0
	_shots_in_engagement = 0
	_burst_shots_left = 0
	_laser_charge_timer = 0.0
	_state = AIState.STANDBY
	_current_cover.clear()
	_hide_laser()
	if _runtime_mat != null:
		_runtime_mat.albedo_color = _armor_tint
		_runtime_mat.emission_energy_multiplier = 0.0
