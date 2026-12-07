extends Node
class_name CyberpunkLoadingScreen

## Async scene & GPU PSO precompiler loader.
## Streams cyberpunk_apartment.tscn on a worker thread, then sweeps the apartment
## and pre-renders every weapon, muzzle flash, bullet, impact VFX, and enemy hit-flash
## material behind the loading curtain so gameplay starts with zero startup or first-shot lag.

const TARGET_SCENE_PATH: String = "res://scenes/cyberpunk_apartment.tscn"
const TacticalNPCScript := preload("res://scripts/tactical_npc.gd")

const EXTRA_PRELOAD_PATHS: Array[String] = [
	"res://scenes/projectile.tscn",
	"res://scenes/scifi_gun.tscn",
	"res://scenes/scifi_pistol.tscn",
	"res://scenes/props/tactical_npc.tscn",
	"res://resources/materials/mat_muzzle_front.tres",
	"res://resources/materials/mat_muzzle_side.tres",
	"res://resources/materials/mat_mannequin_white.tres",
	"res://resources/audio/rifle_shot.wav",
	"res://resources/audio/pistol_shot.wav",
	"res://resources/audio/weapon_switch.wav",
	"res://resources/audio/door_open.wav",
	"res://resources/audio/impact_blood.wav",
	"res://resources/audio/impact_metal.wav",
	"res://resources/audio/impact_glass.wav",
	"res://resources/audio/impact_concrete.wav",
]

@onready var _backdrop: ColorRect = $Overlay/Backdrop
@onready var _progress_bar: ProgressBar = $Overlay/Backdrop/Center/Card/VBox/ProgressBar
@onready var _status_label: Label = $Overlay/Backdrop/Center/Card/VBox/StatusRow/StatusLabel
@onready var _percent_label: Label = $Overlay/Backdrop/Center/Card/VBox/StatusRow/PercentLabel

var _loaded_refs: Array = []
var _display_pct: float = 0.0
var _target_pct: float = 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_progress(2.0, "Requesting apartment & combat packages...")
	call_deferred("_run_load_pipeline")

func _process(delta: float) -> void:
	if _display_pct < _target_pct:
		_display_pct = move_toward(_display_pct, _target_pct, maxf(28.0, (_target_pct - _display_pct) * 6.0) * delta)
		_progress_bar.value = _display_pct
		_percent_label.text = "%d%%" % int(roundf(_display_pct))

func _set_progress(pct: float, status: String) -> void:
	_target_pct = maxf(_target_pct, clampf(pct, 0.0, 100.0))
	_status_label.text = status

func _wait_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame

func _run_load_pipeline() -> void:
	await _wait_frames(2)

	# 1. Start background threaded loading for the main apartment + combat resources
	var all_paths: Array[String] = [TARGET_SCENE_PATH]
	all_paths.append_array(EXTRA_PRELOAD_PATHS)
	for p in all_paths:
		ResourceLoader.load_threaded_request(p, "", true)

	# Poll threaded loading smoothly without blocking the UI thread
	var total_files := float(all_paths.size())
	var finished_map := {}
	while finished_map.size() < all_paths.size():
		var sum_prog := 0.0
		for p in all_paths:
			if finished_map.has(p):
				sum_prog += 1.0
				continue
			var prog_arr: Array = []
			var st := ResourceLoader.load_threaded_get_status(p, prog_arr)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				finished_map[p] = ResourceLoader.load_threaded_get(p)
				_loaded_refs.append(finished_map[p])
				sum_prog += 1.0
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				sum_prog += float(prog_arr[0]) if not prog_arr.is_empty() else 0.2
			else:
				# Fallback sync load if threaded status reports error/invalid
				finished_map[p] = load(p)
				_loaded_refs.append(finished_map[p])
				sum_prog += 1.0
		var ratio := sum_prog / maxf(1.0, total_files)
		_set_progress(5.0 + ratio * 40.0, "Streaming apartment architecture & combat assets...")
		await get_tree().process_frame

	var apt_packed := finished_map.get(TARGET_SCENE_PATH) as PackedScene
	if apt_packed == null:
		push_error("LoadingScreen: Failed to load " + TARGET_SCENE_PATH)
		return

	# 2. Instantiate apartment cleanly behind the opaque loading overlay (audio muted during warmup)
	_set_progress(52.0, "Initializing apartment physics, lights & NPCs...")
	await _wait_frames(2)

	var master_idx := AudioServer.get_bus_index("Master")
	var prev_muted := AudioServer.is_bus_mute(master_idx)
	AudioServer.set_bus_mute(master_idx, true)

	var apt := apt_packed.instantiate() as Node3D
	var player := apt.get_node_or_null("Player") as ActionPlayer
	var combat_hud := apt.get_node_or_null("CombatHUD") as CanvasLayer
	var targets_root := apt.get_node_or_null("Targets")
	var director := apt.get_node_or_null("SquadDirector")
	if combat_hud != null:
		combat_hud.visible = false
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if targets_root != null:
		targets_root.process_mode = Node.PROCESS_MODE_DISABLED
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED

	get_tree().root.add_child(apt)
	await _wait_frames(4)

	# Bake 2-floor apartment NavigationMesh cleanly behind the loading screen
	if director != null:
		_set_progress(57.0, "Baking tactical AI navigation & cover graph...")
		director.set("nav_region", apt.get_node_or_null("NavRegion") as NavigationRegion3D)
		director.call("ensure_navmesh_baked")
		await _wait_frames(2)

	# 3. Warm up ReflectionProbes, SDFGI & all room Forward+ shaders via multi-angle camera sweep
	_set_progress(62.0, "Precompiling Forward+ shaders & lighting probes...")
	var warm_cam := Camera3D.new()
	warm_cam.name = "WarmupCamera"
	warm_cam.fov = 90.0
	warm_cam.near = 0.05
	warm_cam.far = 360.0
	apt.add_child(warm_cam)
	warm_cam.current = true

	var sweep_views := [
		{"pos": Vector3(-5.0, 2.2, 2.2),  "look": Vector3(0.0, 1.8, -6.0),  "pct": 67.0, "msg": "Warming Living Room & Night City shaders..."},
		{"pos": Vector3(3.4,  2.0, -4.5), "look": Vector3(7.0, 1.5, -1.2),  "pct": 72.0, "msg": "Warming Kitchen, Utility & Holo shaders..."},
		{"pos": Vector3(-4.0, 1.8, 5.4),  "look": Vector3(-7.6, 1.5, 3.6),  "pct": 76.0, "msg": "Warming Bathroom tiles, mirror & glass..."},
		{"pos": Vector3(3.5,  5.2, -4.4), "look": Vector3(7.8, 4.8, 2.5),   "pct": 80.0, "msg": "Warming Master Bedroom & Wardrobe..."},
		{"pos": Vector3(-3.0, 5.2, 4.8),  "look": Vector3(-6.8, 4.5, 6.6),  "pct": 84.0, "msg": "Warming Upper Balcony & Workspace..."},
	]
	for sv in sweep_views:
		_set_progress(float(sv["pct"]), str(sv["msg"]))
		warm_cam.global_position = sv["pos"]
		warm_cam.look_at(sv["look"], Vector3.UP)
		await _wait_frames(3)

	# 4. Warm up ALL first-shot, weapon-switch, projectile, impact VFX & enemy hit-flash PSOs!
	_set_progress(88.0, "Precompiling weapons, muzzle flashes & ballistic VFX...")
	var vfx_stage := _build_combat_vfx_warmup_stage(warm_cam, apt)
	await _wait_frames(4)

	# Prime every combat audio stream (2D + 3D) silently so buffers & spatial mixers warm up
	_set_progress(93.0, "Priming 3D combat audio & ballistic pipeline...")
	var audio_primes := _prime_audio_streams(apt)
	await _wait_frames(2)

	# Fire real silent warmup shots behind the opaque loading curtain (Rifle + Pistol) so
	# Godot's Forward+ D3D12 pipeline compiles the exact live muzzle flash, projectile,
	# impact VFX, and AudioStreamPlayer3D paths before fade-in!
	if is_instance_valid(vfx_stage):
		vfx_stage.queue_free()
	if is_instance_valid(warm_cam):
		warm_cam.current = false
		warm_cam.queue_free()

	get_tree().current_scene = apt
	var pre_shot_children := {}
	for c in apt.get_children():
		pre_shot_children[c] = true
	if player != null:
		var warm_hits := [0]
		var on_warm_hit := func(_hit_node: Node) -> void:
			warm_hits[0] += 1
		player.projectile_hit.connect(on_warm_hit)

		player.process_mode = Node.PROCESS_MODE_INHERIT
		if player.camera != null:
			player.camera.current = true
		await _wait_frames(3)

		# Silent Rifle warmup shot: wait until bullet hits + impact VFX renders
		var before_cnt: int = warm_hits[0]
		var hit_seen := false
		var post_hit := 0
		player.call("_fire_shot")
		for _i in range(45):
			await get_tree().process_frame
			if warm_hits[0] > before_cnt:
				hit_seen = true
			if hit_seen:
				post_hit += 1
				if post_hit >= 6:
					break

		# Silent Pistol warmup shot + 1st-person camera warmup
		player.select_weapon(1)
		player.set_first_person(true)
		await _wait_frames(3)
		before_cnt = warm_hits[0]
		hit_seen = false
		post_hit = 0
		player.call("_fire_shot")
		for _i in range(45):
			await get_tree().process_frame
			if warm_hits[0] > before_cnt:
				hit_seen = true
			if hit_seen:
				post_hit += 1
				if post_hit >= 6:
					break
		if player.projectile_hit.is_connected(on_warm_hit):
			player.projectile_hit.disconnect(on_warm_hit)

		# Cleanly restore player back to pristine initial state (Rifle, 3rd-person, zero recoil/pitch)
		player.set_first_person(false)
		player.select_weapon(0)
		player.set("_pitch", 0.0)
		player.set("_camera_recoil", 0.0)
		player.set("_arm_recoil_pitch", 0.0)
		player.set("_fire_cooldown", 0.0)
		player.camera_pivot.rotation.x = 0.0
		if player.get("_spine_mod") != null:
			player.get("_spine_mod").aim_pitch = 0.0
			player.get("_spine_mod").recoil_pitch_rad = 0.0
		if player.get("_weapons") is Array:
			for wi in range(player.get("_weapons").size()):
				var g := player.get("_weapons")[wi] as ScifiGun
				if g != null:
					g.visible = (wi == 0)
					g.set("_flash_timer", 0.0)
					g.set("_recoil_kick", 0.0)
					g.set("_recoil_pitch", 0.0)
					if g.muzzle_flash != null:
						g.muzzle_flash.visible = false
					if g.muzzle_light != null:
						g.muzzle_light.light_energy = 0.0

		# Mount 4 permanent sub-pixel GPU shader pins inside player.camera_pivot (0.2mm, GI & shadows disabled)
		# so Godot 4.7 Forward+ never evicts compiled impact-VFX D3D12 PSOs when decals/shards expire!
		_mount_combat_shader_pins(player)

	# Clean ONLY warmup decals/particles/audio newly spawned onto Apartment root & restore NPC HP/CombatController
	for child in apt.get_children():
		if not pre_shot_children.has(child):
			child.queue_free()
	var targets_node := apt.get_node_or_null("Targets")
	if targets_node != null:
		for t in targets_node.get_children():
			if t is MannequinTarget:
				var mt := t as MannequinTarget
				if mt.is_shootable and not mt.pose_mode.begins_with("fallen"):
					mt._hp = mt.max_hp
					mt._destroyed = false
					if mt._runtime_mat != null:
						mt._runtime_mat.albedo_color = Color(0.94, 0.94, 0.95)
						mt._runtime_mat.emission_energy_multiplier = 0.0
			elif t.has_method("reset_combat_state"):
				t.call("reset_combat_state")
		targets_node.process_mode = Node.PROCESS_MODE_INHERIT
	if director != null:
		director.call("on_player_respawned")
		director.process_mode = Node.PROCESS_MODE_INHERIT
	if player != null:
		player.reset_vitals()
	var cc := apt.get_node_or_null("CombatController") as CombatController
	if cc != null:
		cc._hits = 0
		cc._targets_destroyed = 0
		cc._hitmarker_timer = 0.0
		cc._crosshair_spread = 0.0
		cc.call("_update_score_label")

	for ap in audio_primes:
		if is_instance_valid(ap):
			ap.stop()
			ap.queue_free()

	if combat_hud != null:
		combat_hud.visible = true

	AudioServer.set_bus_mute(master_idx, prev_muted)

	_set_progress(100.0, "Ready.")
	_display_pct = 100.0
	_progress_bar.value = 100.0
	_percent_label.text = "100%"
	await _wait_frames(3)

	if not DisplayServer.get_name().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Smooth fade-out reveal directly into crisp, lag-free gameplay!
	var tw := create_tween()
	tw.tween_property(_backdrop, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished

	queue_free()

func _build_combat_vfx_warmup_stage(warm_cam: Camera3D, apt: Node3D) -> Node3D:
	# Place a temporary micro-stage 2.2m directly in front of warm_cam (hidden behind opaque loading overlay!)
	# containing EVERY shader/material/mesh permutation triggered on first shot, weapon switch, and bullet impact.
	var stage := Node3D.new()
	stage.name = "CombatWarmupStage"
	warm_cam.add_child(stage)
	stage.position = Vector3(0.0, 0.0, -2.2)

	# 1. Both Scifi Rifle & Scifi Pistol + their active 3-plane additive muzzle flashes & MuzzleLights!
	var rifle_ps := load("res://scenes/scifi_gun.tscn") as PackedScene
	var pistol_ps := load("res://scenes/scifi_pistol.tscn") as PackedScene
	for i in range(2):
		var ps := rifle_ps if i == 0 else pistol_ps
		if ps != null:
			var gun := ps.instantiate() as ScifiGun
			gun.position = Vector3(-0.65 + float(i) * 0.45, 0.25, 0.0)
			gun.scale = Vector3.ONE * 0.14
			stage.add_child(gun)
			gun.trigger_fire_effects()
			if gun.muzzle_flash != null:
				gun.muzzle_flash.visible = true
			if gun.muzzle_light != null:
				gun.muzzle_light.light_energy = 4.0

	# 2. Live 7.62mm Projectile (7.62mm_bullet.glb + TracerTail + BoltLight) paused in front of camera
	#    + execute exact projectile impact VFX helpers on stage so D3D12 compiles every real impact PSO!
	SciFiProjectile._ensure_cached_meshes()
	var proj_ps := load("res://scenes/projectile.tscn") as PackedScene
	if proj_ps != null:
		var proj := proj_ps.instantiate() as SciFiProjectile
		proj.set_physics_process(false)
		proj.position = Vector3(0.25, 0.25, 0.0)
		stage.add_child(proj)
		proj._spawn_concrete_dust(stage, stage.global_position + Vector3(-0.4, -0.2, 0.0), Vector3.BACK)
		proj._spawn_metal_sparks(stage, stage.global_position + Vector3(0.0, -0.2, 0.0), Vector3.BACK)
		proj._spawn_glass_shards(stage, stage.global_position + Vector3(0.4, -0.2, 0.0), Vector3.BACK)
		proj._spawn_blood_effect(stage, null, stage.global_position + Vector3(0.2, -0.2, 0.0), Vector3.BACK, Vector3.FORWARD)
		proj._spawn_bullet_hole(stage, stage.global_position + Vector3(0.0, -0.35, 0.0), Vector3.BACK, Color(0.1, 0.1, 0.1, 0.85), 0.08, 0.5)

	# 3. Every StandardMaterial3D shader permutation dynamically spawned by projectile.gd on first bullet hit:
	#    (a) Shaded + Alpha (blood mist, concrete dust, glass shards, bullet hole / blood splatter disc)
	#    (b) Unshaded + Alpha (hot metal spark flash)
	#    (c) Opaque Shaded (blood droplets, concrete debris chips)
	#    (d) Opaque Unshaded (hot metal spark debris)
	#    (e) Emissive Mannequin hit-flash material (mannequin_target.gd _flash_hit!)
	var sp := SphereMesh.new()
	sp.radius = 0.08
	sp.height = 0.16
	var bx := BoxMesh.new()
	bx.size = Vector3(0.08, 0.08, 0.08)
	var cy := CylinderMesh.new()
	cy.top_radius = 0.08
	cy.bottom_radius = 0.08
	cy.height = 0.01

	var mat_a := StandardMaterial3D.new()
	mat_a.albedo_color = Color(0.55, 0.03, 0.03, 0.78)
	mat_a.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_a.roughness = 0.35

	var mat_b := StandardMaterial3D.new()
	mat_b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_b.albedo_color = Color(1.0, 0.78, 0.28, 0.95)
	mat_b.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color(0.32, 0.33, 0.35, 1.0)
	mat_c.roughness = 0.45

	var mat_d := StandardMaterial3D.new()
	mat_d.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_d.albedo_color = Color(1.0, 0.68, 0.18, 1.0)

	var base_mann := load("res://resources/materials/mat_mannequin_white.tres") as StandardMaterial3D
	var mat_e := base_mann.duplicate() as StandardMaterial3D if base_mann != null else StandardMaterial3D.new()
	mat_e.albedo_color = Color(1.0, 0.35, 0.25)
	mat_e.emission_enabled = true
	mat_e.emission = Color(1.0, 0.25, 0.15)
	mat_e.emission_energy_multiplier = 1.6

	var specs := [
		{"mesh": sp, "mat": mat_a, "x": -0.60},
		{"mesh": sp, "mat": mat_b, "x": -0.30},
		{"mesh": bx, "mat": mat_c, "x":  0.00},
		{"mesh": bx, "mat": mat_d, "x":  0.30},
		{"mesh": cy, "mat": mat_a, "x":  0.60},
		{"mesh": sp, "mat": mat_e, "x":  0.85},
	]
	for s in specs:
		var mi := MeshInstance3D.new()
		mi.mesh = s["mesh"]
		mi.material_override = s["mat"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(float(s["x"]), -0.25, 0.0)
		stage.add_child(mi)

	# Also briefly make the player's own Pistol & Rifle muzzle flashes visible so their exact bone-attached instances compile too
	var player := apt.get_node_or_null("Player") as ActionPlayer
	if player != null and player.get("_weapons") is Array:
		for g_obj in player.get("_weapons"):
			var g := g_obj as ScifiGun
			if g != null:
				g.visible = true
				if g.muzzle_flash != null:
					g.muzzle_flash.visible = true

	return stage

func _mount_combat_shader_pins(player: ActionPlayer) -> void:
	SciFiProjectile._ensure_cached_meshes()
	TacticalNPCScript.ensure_static_vfx()
	var mount_parent: Node3D = player.camera_pivot if player.camera_pivot != null else player
	var rig := Node3D.new()
	rig.name = "CombatShaderPins"
	rig.position = Vector3(0.0, -0.22, -0.75)
	mount_parent.add_child(rig)

	var pairs := [
		[SciFiProjectile._cached_hole_disc,    SciFiProjectile._proto_alpha_shaded],
		[SciFiProjectile._cached_sphere_spark, SciFiProjectile._proto_alpha_unshaded],
		[SciFiProjectile._cached_debris_box,   SciFiProjectile._proto_opaque_shaded],
		[SciFiProjectile._cached_debris_box,   SciFiProjectile._proto_opaque_unshaded],
		[TacticalNPCScript._cached_laser_mesh, TacticalNPCScript._proto_laser_mat],
		[TacticalNPCScript._cached_laser_mesh, SciFiProjectile._proto_enemy_tracer],
	]
	for pair in pairs:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = (pair[1] as StandardMaterial3D).duplicate()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.scale = Vector3.ONE * 0.0002
		rig.add_child(mi)

func _prime_audio_streams(parent: Node) -> Array[Node]:
	var players: Array[Node] = []
	for p in EXTRA_PRELOAD_PATHS:
		if p.ends_with(".wav"):
			var stream := load(p) as AudioStream
			if stream != null:
				var ap := AudioStreamPlayer.new()
				ap.stream = stream
				ap.volume_db = -80.0
				parent.add_child(ap)
				ap.play()
				players.append(ap)
				var ap3d := AudioStreamPlayer3D.new()
				ap3d.stream = stream
				ap3d.volume_db = -80.0
				parent.add_child(ap3d)
				ap3d.play()
				players.append(ap3d)
	return players
