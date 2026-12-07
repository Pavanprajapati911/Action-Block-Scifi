extends Node

# Phase 6 & 7: Integrates all 26 Blender GLBs, PBR shaders, textures, cinematic lighting,
# Night City exterior skyline, exact collisions, and preserved UAL1 Player into scenes/cyberpunk_apartment.tscn

var _root: Node3D

# Textures
var _tex_tv: Texture2D
var _tex_kitchen_holo: Texture2D
var _tex_samurai: Texture2D
var _tex_arasaka: Texture2D
var _tex_noir: Texture2D
var _tex_keypad: Texture2D
var _tex_monitors: Texture2D
var _tex_holo_city: Texture2D

# Shaders
var _sh_conc_floor: Shader
var _sh_conc_wall: Shader
var _sh_bath_tile: Shader
var _sh_rug: Shader
var _sh_wood: Shader
var _sh_metal: Shader
var _sh_win_glass: Shader
var _sh_holo: Shader
var _sh_screen: Shader
var _sh_skyline: Shader

# Shared ShaderMaterials
var _mat_conc_floor: ShaderMaterial
var _mat_conc_wall: ShaderMaterial
var _mat_conc_ceil: ShaderMaterial
var _mat_bath_wall: ShaderMaterial
var _mat_bath_floor: ShaderMaterial
var _mat_rug: ShaderMaterial
var _mat_wood: ShaderMaterial
var _mat_dark_steel: ShaderMaterial
var _mat_brushed_metal: ShaderMaterial
var _mat_win_glass: ShaderMaterial
var _mat_smoked_glass: StandardMaterial3D
var _mat_mirror: StandardMaterial3D

func _ready() -> void:
	print("=== INTEGRATING AAA CYBERPUNK APARTMENT ===")
	_load_resources()
	_build_pbr_materials()

	_root = Node3D.new()
	_root.name = "Apartment"

	var fx := Node3D.new()
	fx.name = "ApartmentFX"
	fx.set_script(load("res://scripts/apartment_fx.gd"))
	_add(_root, fx)

	_build_world_environment_and_probes()
	_build_architecture()
	_build_rooms()
	_build_lighting()
	_build_exterior_city()
	_build_collisions_and_interactions()
	_build_preserved_player()

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes"))
	var packed := PackedScene.new()
	var err := packed.pack(_root)
	if err != OK:
		push_error("Failed to pack apartment scene: " + str(err))
		get_tree().quit(1)
		return

	var save_path := "res://scenes/cyberpunk_apartment.tscn"
	err = ResourceSaver.save(packed, save_path)
	if err != OK:
		push_error("Failed to save apartment scene: " + str(err))
		get_tree().quit(1)
		return

	print("SUCCESS: Packed & saved ", save_path)
	_root.queue_free()
	get_tree().quit(0)

func _load_resources() -> void:
	_tex_tv = load("res://assets/textures/apt_living_tv.png")
	_tex_kitchen_holo = load("res://assets/textures/apt_kitchen_holo.png")
	_tex_samurai = load("res://assets/textures/apt_samurai_poster.png")
	_tex_arasaka = load("res://assets/textures/apt_arasaka_banner.png")
	_tex_noir = load("res://assets/textures/apt_noir_art.png")
	_tex_keypad = load("res://assets/textures/apt_keypad_ui.png")
	_tex_monitors = load("res://assets/textures/cyber_monitors_atlas.jpg")
	_tex_holo_city = load("res://assets/textures/holo_billboard_city.jpg")

	_sh_conc_floor = load("res://assets/shaders/apt_concrete_floor.gdshader")
	_sh_conc_wall = load("res://assets/shaders/apt_concrete_wall.gdshader")
	_sh_bath_tile = load("res://assets/shaders/apt_bath_tile.gdshader")
	_sh_rug = load("res://assets/shaders/apt_woven_rug.gdshader")
	_sh_wood = load("res://assets/shaders/apt_dark_wood.gdshader")
	_sh_metal = load("res://assets/shaders/apt_brushed_metal.gdshader")
	_sh_win_glass = load("res://assets/shaders/apt_window_glass.gdshader")
	_sh_holo = load("res://assets/shaders/hologram_projection.gdshader")
	_sh_screen = load("res://assets/shaders/cyber_screen.gdshader")
	_sh_skyline = load("res://assets/shaders/skyline_windows.gdshader")

func _build_pbr_materials() -> void:
	_mat_conc_floor = ShaderMaterial.new()
	_mat_conc_floor.shader = _sh_conc_floor
	_mat_conc_floor.set_shader_parameter("concrete_base", Color(0.068, 0.072, 0.080))
	_mat_conc_floor.set_shader_parameter("polish_amount", 0.62)

	_mat_conc_wall = ShaderMaterial.new()
	_mat_conc_wall.shader = _sh_conc_wall
	_mat_conc_wall.set_shader_parameter("concrete_color", Color(0.095, 0.100, 0.112))

	_mat_conc_ceil = ShaderMaterial.new()
	_mat_conc_ceil.shader = _sh_conc_wall
	_mat_conc_ceil.set_shader_parameter("concrete_color", Color(0.062, 0.066, 0.074))

	_mat_bath_wall = ShaderMaterial.new()
	_mat_bath_wall.shader = _sh_bath_tile
	_mat_bath_wall.set_shader_parameter("tile_color", Color(0.044, 0.048, 0.056))
	_mat_bath_wall.set_shader_parameter("tile_size", Vector2(0.46, 0.20))
	_mat_bath_wall.set_shader_parameter("base_roughness", 0.34)

	_mat_bath_floor = ShaderMaterial.new()
	_mat_bath_floor.shader = _sh_bath_tile
	_mat_bath_floor.set_shader_parameter("tile_color", Color(0.036, 0.040, 0.048))
	_mat_bath_floor.set_shader_parameter("tile_size", Vector2(0.75, 0.75))
	_mat_bath_floor.set_shader_parameter("base_roughness", 0.24)

	_mat_rug = ShaderMaterial.new()
	_mat_rug.shader = _sh_rug

	_mat_wood = ShaderMaterial.new()
	_mat_wood.shader = _sh_wood

	_mat_dark_steel = ShaderMaterial.new()
	_mat_dark_steel.shader = _sh_metal
	_mat_dark_steel.set_shader_parameter("metal_color", Color(0.038, 0.042, 0.050))
	_mat_dark_steel.set_shader_parameter("metallic_amount", 0.86)
	_mat_dark_steel.set_shader_parameter("base_roughness", 0.32)

	_mat_brushed_metal = ShaderMaterial.new()
	_mat_brushed_metal.shader = _sh_metal
	_mat_brushed_metal.set_shader_parameter("metal_color", Color(0.16, 0.175, 0.195))
	_mat_brushed_metal.set_shader_parameter("metallic_amount", 0.94)
	_mat_brushed_metal.set_shader_parameter("base_roughness", 0.24)

	_mat_win_glass = ShaderMaterial.new()
	_mat_win_glass.shader = _sh_win_glass

	_mat_smoked_glass = StandardMaterial3D.new()
	_mat_smoked_glass.albedo_color = Color(0.05, 0.09, 0.12, 0.24)
	_mat_smoked_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_smoked_glass.roughness = 0.05
	_mat_smoked_glass.metallic = 0.08
	_mat_smoked_glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_mirror = StandardMaterial3D.new()
	_mat_mirror.albedo_color = Color(0.72, 0.76, 0.80)
	_mat_mirror.metallic = 1.0
	_mat_mirror.roughness = 0.03

func _add(parent: Node, child: Node) -> Node:
	parent.add_child(child)
	child.owner = _root
	return child

func _make_group(parent: Node, nname: String) -> Node3D:
	var g := Node3D.new()
	g.name = nname
	_add(parent, g)
	return g

func _place_glb(parent: Node, nname: String, res_path: String, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, seed_idx: int = 0) -> Node3D:
	var packed := load(res_path) as PackedScene
	if packed == null:
		push_error("Missing GLB: " + res_path)
		return null
	var inst := packed.instantiate() as Node3D
	inst.name = nname
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	_add(parent, inst)
	_root.set_editable_instance(inst, true)
	_apply_pbr_overrides(inst, seed_idx)
	return inst

func _apply_pbr_overrides(node: Node, seed_idx: int) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s)
				if mat == null:
					continue
				var mn := mat.resource_name
				match mn:
					"Mat_ConcreteFloor":
						mi.set_surface_override_material(s, _mat_conc_floor)
					"Mat_ConcreteWall":
						mi.set_surface_override_material(s, _mat_conc_wall)
					"Mat_ConcreteCeil":
						mi.set_surface_override_material(s, _mat_conc_ceil)
					"Mat_BathTileWall":
						mi.set_surface_override_material(s, _mat_bath_wall)
					"Mat_BathTileFloor":
						mi.set_surface_override_material(s, _mat_bath_floor)
					"Mat_WovenRug":
						mi.set_surface_override_material(s, _mat_rug)
					"Mat_DarkWood":
						mi.set_surface_override_material(s, _mat_wood)
					"Mat_DarkSteel":
						mi.set_surface_override_material(s, _mat_dark_steel)
					"Mat_BrushedMetal":
						mi.set_surface_override_material(s, _mat_brushed_metal)
					"Mat_WindowGlass":
						mi.set_surface_override_material(s, _mat_win_glass)
					"Mat_SmokedGlass":
						mi.set_surface_override_material(s, _mat_smoked_glass)
					"Mat_Mirror":
						mi.set_surface_override_material(s, _mat_mirror)
					"Mat_LivingTV":
						var tvm := StandardMaterial3D.new()
						tvm.albedo_texture = _tex_tv
						tvm.emission_enabled = true
						tvm.emission_texture = _tex_tv
						tvm.emission_energy_multiplier = 1.65
						tvm.roughness = 0.12
						mi.set_surface_override_material(s, tvm)
					"Mat_KitchenHolo":
						var khm := ShaderMaterial.new()
						khm.shader = _sh_holo
						khm.set_shader_parameter("use_texture", true)
						khm.set_shader_parameter("albedo_tex", _tex_kitchen_holo)
						khm.set_shader_parameter("emission_strength", 3.1)
						khm.set_shader_parameter("scanline_density", 140.0)
						khm.set_shader_parameter("glitch_intensity", 0.02)
						khm.set_shader_parameter("opacity", 0.96)
						mi.set_surface_override_material(s, khm)
					"Mat_KeypadUI":
						var km := StandardMaterial3D.new()
						km.albedo_texture = _tex_keypad
						km.emission_enabled = true
						km.emission_texture = _tex_keypad
						km.emission_energy_multiplier = 1.8
						km.roughness = 0.18
						mi.set_surface_override_material(s, km)
					"Mat_Art_0":
						mi.set_surface_override_material(s, _art_mat(_tex_samurai, 0.35))
					"Mat_Art_1":
						mi.set_surface_override_material(s, _art_mat(_tex_arasaka, 0.45))
					"Mat_Art_2":
						mi.set_surface_override_material(s, _art_mat(_tex_noir, 0.30))
					"Mat_EmAmber", "Mat_EmWarmWhite", "Mat_EmCyan", "Mat_EmMagenta", "Mat_EmRed":
						if mat is StandardMaterial3D:
							var dup := mat.duplicate() as StandardMaterial3D
							dup.emission_energy_multiplier = 2.6
							mi.set_surface_override_material(s, dup)
					_:
						if mn.begins_with("Mat_Screen_"):
							var qi := (int(mn.trim_prefix("Mat_Screen_")) + seed_idx) % 4
							var sm := ShaderMaterial.new()
							sm.shader = _sh_screen
							sm.set_shader_parameter("screen_atlas", _tex_monitors)
							sm.set_shader_parameter("quadrant", Vector2(float(qi % 2), float(qi / 2)))
							sm.set_shader_parameter("emission_strength", 1.95)
							sm.set_shader_parameter("time_offset", float(seed_idx * 2 + s))
							mi.set_surface_override_material(s, sm)
	for child in node.get_children():
		_apply_pbr_overrides(child, seed_idx)

func _art_mat(tex: Texture2D, em_energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_energy_multiplier = em_energy
	m.roughness = 0.88
	m.metallic = 0.0
	m.metallic_specular = 0.12
	return m

func _build_world_environment_and_probes() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()

	# Deep moody Night City twilight-magenta/indigo sky matching Reference Panel 1!
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.014, 0.018, 0.042)
	smat.sky_horizon_color = Color(0.115, 0.042, 0.145)
	smat.ground_bottom_color = Color(0.015, 0.018, 0.032)
	smat.ground_horizon_color = Color(0.055, 0.068, 0.125)
	smat.sky_curve = 0.24
	sky.sky_material = smat
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.15, 0.22)
	env.ambient_light_energy = 0.48

	# Cinematic AAA Forward+ Tonemapping & Post-Processing (restraint & crisp material definition!)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 7.0

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.52
	env.glow_strength = 0.82
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 1.15
	env.glow_hdr_scale = 1.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.55

	env.ssil_enabled = true
	env.ssil_radius = 4.2
	env.ssil_intensity = 1.15

	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 1.8
	env.ssr_depth_tolerance = 0.25

	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_bounce_feedback = 0.58
	env.sdfgi_energy = 1.10

	# Refined subtle atmospheric fog (heavy outside in skyline canyon, crystal clear inside!)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.38, 0.48, 0.72)
	env.volumetric_fog_emission = Color(0.008, 0.012, 0.024)
	env.volumetric_fog_anisotropy = 0.60
	env.volumetric_fog_length = 110.0

	we.environment = env
	_add(_root, we)

	# Room-tuned ReflectionProbes for realistic concrete, mirror & glass reflections!
	var probes := _make_group(_root, "ReflectionProbes")
	for pspec in [
		{"name": "Probe_LivingAtrium", "pos": Vector3(-3.0, 3.4, -1.5), "sz": Vector3(13.0, 7.6, 10.5)},
		{"name": "Probe_Kitchen",      "pos": Vector3(5.8,  1.8, -2.6), "sz": Vector3(7.0,  3.8, 7.2)},
		{"name": "Probe_Bathroom",     "pos": Vector3(-6.3, 1.8, 5.1),  "sz": Vector3(5.8,  3.8, 5.2)},
		{"name": "Probe_BedroomUpper", "pos": Vector3(5.8,  5.2, -2.4), "sz": Vector3(7.2,  3.8, 7.5)},
	]:
		var rp := ReflectionProbe.new()
		rp.name = pspec["name"]
		rp.position = pspec["pos"]
		rp.size = pspec["sz"]
		rp.interior = true
		rp.box_projection = true
		rp.intensity = 1.05
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		_add(probes, rp)

func _build_architecture() -> void:
	var arch := _make_group(_root, "Architecture")
	_place_glb(arch, "Floors",   "res://assets/models/architecture/arch_floors.glb")
	_place_glb(arch, "Walls",    "res://assets/models/architecture/arch_walls.glb")
	_place_glb(arch, "Ceilings", "res://assets/models/architecture/arch_ceilings_lighting.glb")
	_place_glb(arch, "Windows",  "res://assets/models/architecture/arch_panoramic_windows.glb")
	_place_glb(arch, "Doors",    "res://assets/models/architecture/arch_door_portals.glb")
	_place_glb(arch, "Stairs",   "res://assets/models/architecture/arch_stairs_railings.glb")

func _build_rooms() -> void:
	# --- LEVEL 01: A. ENTRANCE ---
	var entrance := _make_group(_root, "Entrance")
	_place_glb(entrance, "EntranceStorageUnit", "res://assets/models/furniture/entrance_storage_unit.glb",
		Vector3(1.42, 0.0, 5.15), Vector3(0, -90, 0))

	# --- LEVEL 01: B. MAIN LIVING ROOM (Exact Panel 1 Layout!) ---
	var living := _make_group(_root, "LivingRoom")
	_place_glb(living, "SectionalSofa", "res://assets/models/furniture/living_sectional_sofa.glb",
		Vector3(-8.22, 0.0, -1.60), Vector3(0, 90, 0))
	_place_glb(living, "CoffeeTableAndRug", "res://assets/models/furniture/living_coffee_table.glb",
		Vector3(-5.25, 0.0, -1.75), Vector3(0, 90, 0))
	_place_glb(living, "MediaWallAndTV", "res://assets/models/furniture/living_media_wall.glb",
		Vector3(1.96, 0.0, -1.80), Vector3(0, -90, 0))
	_place_glb(living, "SamuraiWallPoster", "res://assets/models/props/art_samurai_poster.glb",
		Vector3(-8.95, 2.08, -1.60), Vector3(0, 90, 0))
	_place_glb(living, "LivingWindowPlant", "res://assets/models/props/indoor_plant_tall.glb",
		Vector3(-8.15, 0.0, -5.15), Vector3(0, 24, 0))

	# --- LEVEL 01: C. KITCHEN & DINING AREA (Exact Panel 3 Layout!) ---
	var kitchen := _make_group(_root, "Kitchen")
	_place_glb(kitchen, "KitchenCabinetWall", "res://assets/models/furniture/kitchen_cabinet_wall.glb",
		Vector3(8.62, 0.0, -2.45), Vector3(0, -90, 0))
	_place_glb(kitchen, "KitchenIsland", "res://assets/models/furniture/kitchen_island.glb",
		Vector3(5.55, 0.0, -2.55), Vector3(0, -90, 0))
	for si in range(3):
		_place_glb(kitchen, "KitchenStool_%d" % si, "res://assets/models/furniture/kitchen_stool.glb",
			Vector3(4.65, 0.0, -3.28 + float(si) * 0.72), Vector3(0, 15 * si, 0))
	_place_glb(kitchen, "KitchenCredenzaHolo", "res://assets/models/furniture/kitchen_credenza_holo.glb",
		Vector3(2.84, 0.0, -1.80), Vector3(0, 90, 0))
	_place_glb(kitchen, "KitchenCornerPlant", "res://assets/models/props/indoor_plant_tall.glb",
		Vector3(8.20, 0.0, -5.35), Vector3(0, -45, 0), Vector3(0.88, 0.88, 0.88))

	# --- LEVEL 01: D. LUXURY DARK BATHROOM (Exact Panel 4 Layout!) ---
	var bathroom := _make_group(_root, "Bathroom")
	_place_glb(bathroom, "WalkInShower", "res://assets/models/furniture/bathroom_shower_unit.glb",
		Vector3(-7.58, 0.0, 3.96), Vector3.ZERO)
	_place_glb(bathroom, "VanityAndHaloMirror", "res://assets/models/furniture/bathroom_vanity_mirror.glb",
		Vector3(-4.95, 0.0, 3.24), Vector3.ZERO)
	_place_glb(bathroom, "SmartToiletAndDecor", "res://assets/models/furniture/bathroom_toilet_decor.glb",
		Vector3(-4.95, 0.0, 7.12), Vector3(0, 180, 0))

	# --- LEVEL 01: E. UTILITY & STORAGE ROOM ---
	var utility := _make_group(_root, "UtilityRoom")
	_place_glb(utility, "UtilityInfrastructure", "res://assets/models/props/utility_room_kit.glb",
		Vector3(6.95, 0.0, 4.26), Vector3(0, 180, 0))

	# --- LEVEL 02: B. MASTER BEDROOM (Exact Panel 2 Layout!) ---
	var bedroom := _make_group(_root, "Bedroom")
	_place_glb(bedroom, "MasterPlatformBed", "res://assets/models/furniture/bedroom_master_bed.glb",
		Vector3(7.68, 3.60, -2.65), Vector3(0, -90, 0))
	_place_glb(bedroom, "ArasakaBanner", "res://assets/models/props/art_arasaka_banner.glb",
		Vector3(8.94, 5.76, -2.65), Vector3(0, -90, 0))
	_place_glb(bedroom, "BedroomWindowPlant", "res://assets/models/props/indoor_plant_tall.glb",
		Vector3(3.15, 3.60, -5.25), Vector3(0, 35, 0), Vector3(0.92, 0.92, 0.92))

	# --- LEVEL 02: C. WARDROBE & DRESSING SUITE ---
	var wardrobe := _make_group(_root, "Wardrobe")
	_place_glb(wardrobe, "OpenWardrobeSuite", "res://assets/models/furniture/wardrobe_dressing_suite.glb",
		Vector3(8.56, 3.60, 3.25), Vector3(0, -90, 0))

	# --- LEVEL 02: D. PRIVATE WORKSPACE ---
	var workspace := _make_group(_root, "Workspace")
	_place_glb(workspace, "CyberWorkDesk", "res://assets/models/furniture/workspace_cyber_desk.glb",
		Vector3(-6.20, 3.60, 6.90), Vector3(0, 180, 0), Vector3.ONE, 0)
	_place_glb(workspace, "CyberWorkChair", "res://assets/models/furniture/workspace_chair.glb",
		Vector3(-6.15, 3.60, 5.90), Vector3(0, 16, 0))
	_place_glb(workspace, "WorkspaceNoirArt", "res://assets/models/props/art_noir_framed.glb",
		Vector3(-8.94, 5.25, 6.05), Vector3(0, 90, 0))

	# --- LEVEL 02: E. UPPER OBSERVATION BALCONY & GALLERY ---
	var balcony := _make_group(_root, "Balcony")
	_place_glb(balcony, "BalconyPlant", "res://assets/models/props/indoor_plant_tall.glb",
		Vector3(-8.35, 3.60, 3.25), Vector3(0, 12, 0), Vector3(0.85, 0.85, 0.85))
	_place_glb(balcony, "GalleryNoirArt", "res://assets/models/props/art_noir_framed.glb",
		Vector3(-0.20, 5.25, 7.45), Vector3(0, 180, 0))

func _add_omni(parent: Node, nname: String, pos: Vector3, col: Color, energy: float, rng: float, shadows: bool, mood_role: String = "warm") -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = nname
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.light_volumetric_fog_energy = 0.65
	l.omni_range = rng
	l.omni_attenuation = 1.5
	l.shadow_enabled = shadows
	l.set_meta("mood_role", mood_role)
	l.set_meta("base_energy", energy)
	_add(parent, l)
	return l

func _build_lighting() -> void:
	var lights := _make_group(_root, "Lighting")

	# --- LEVEL 01: MAIN LIVING ROOM (Exact Panel 1 Warm/Cyan/Magenta Balance!) ---
	_add_omni(lights, "Living_WarmCeil",   Vector3(-3.2, 5.80, -1.6), Color(1.0, 0.84, 0.68), 3.0, 12.5, true,  "warm")
	_add_omni(lights, "Living_TableAmber", Vector3(-5.0, 1.05, -1.7), Color(1.0, 0.62, 0.24), 1.8, 5.5,  false, "warm")
	_add_omni(lights, "Living_TV_Cyan",    Vector3(0.95, 1.75, -1.8), Color(0.18, 0.72, 1.0), 2.8, 7.8,  false, "cool")
	_add_omni(lights, "Living_SofaRed",    Vector3(-8.0, 2.25, -1.6), Color(1.0, 0.14, 0.30), 2.2, 6.2,  false, "mag")
	_add_omni(lights, "Living_WindowBlue", Vector3(-3.2, 3.20, -4.8), Color(0.32, 0.56, 1.0), 2.2, 10.5, false, "cool")

	# --- LEVEL 01: ENTRANCE & STAIRCASE ---
	_add_omni(lights, "Entrance_Warm",     Vector3(-0.9, 2.95, 5.2),  Color(1.0, 0.80, 0.58), 2.4, 7.5,  false, "warm")
	_add_omni(lights, "Entrance_MagPortal",Vector3(-0.9, 2.55, 2.75), Color(1.0, 0.14, 0.42), 2.2, 6.5,  false, "mag")
	_add_omni(lights, "Stair_AmberMid",    Vector3(2.70, 2.45, 3.4),  Color(1.0, 0.66, 0.28), 2.4, 7.0,  false, "warm")
	_add_omni(lights, "Vestibule_Warm",    Vector3(-0.9, 2.85, 8.7),  Color(1.0, 0.64, 0.28), 2.2, 5.5,  false, "warm")

	# --- LEVEL 01: KITCHEN & DINING (Exact Panel 3 Warm Overhead + Cyan Fridge/Holo!) ---
	_add_omni(lights, "Kitchen_SquareKey", Vector3(5.55, 2.82, -2.55),Color(1.0, 0.88, 0.74), 3.4, 9.5,  true,  "warm")
	_add_omni(lights, "Kitchen_CounterWrm",Vector3(7.60, 1.55, -2.80),Color(1.0, 0.68, 0.32), 2.2, 5.8,  false, "warm")
	_add_omni(lights, "Kitchen_FridgeCyan",Vector3(7.65, 1.65, -0.45),Color(0.12, 0.86, 1.0), 2.0, 5.2,  false, "cool")
	_add_omni(lights, "Kitchen_HoloCyan",  Vector3(3.45, 1.85, -1.80),Color(0.08, 0.86, 1.0), 2.0, 5.5,  false, "cool")

	# --- LEVEL 01: LUXURY BATHROOM (Exact Panel 4 Warm Mirror Halo + Cool Cyan Shower!) ---
	_add_omni(lights, "Bath_MirrorWarm",   Vector3(-4.95, 2.05, 4.35),Color(1.0, 0.72, 0.38), 3.6, 7.6,  true,  "warm")
	_add_omni(lights, "Bath_ShowerCyan",   Vector3(-7.55, 2.85, 3.95),Color(0.14, 0.86, 1.0), 3.4, 6.8,  false, "cool")
	_add_omni(lights, "Bath_ToiletCyan",   Vector3(-5.15, 1.25, 6.40),Color(0.14, 0.84, 1.0), 2.0, 5.2,  false, "cool")

	# --- LEVEL 01: UTILITY ROOM ---
	_add_omni(lights, "Utility_Overhead",  Vector3(6.90, 2.95, 2.75), Color(0.92, 0.96, 1.0), 2.6, 6.8,  false, "warm")

	# --- LEVEL 02: MASTER BEDROOM (Exact Panel 2 Warm Amber Bed + Crimson Shelf + City Blue!) ---
	_add_omni(lights, "Bed_CeilAmber",     Vector3(5.65, 6.35, -2.55),Color(1.0, 0.72, 0.36), 3.2, 10.5, true,  "warm")
	_add_omni(lights, "Bed_HeadWarm",      Vector3(7.35, 4.65, -2.65),Color(1.0, 0.62, 0.24), 2.0, 5.8,  false, "warm")
	_add_omni(lights, "Bed_CrimsonShelf",  Vector3(8.25, 5.45, -4.05),Color(1.0, 0.14, 0.22), 1.8, 4.8,  false, "mag")
	_add_omni(lights, "Bed_PortalMag",     Vector3(4.65, 5.95, 0.85), Color(1.0, 0.14, 0.42), 2.2, 6.5,  false, "mag")

	# --- LEVEL 02: WARDROBE, WORKSPACE & BALCONY ---
	_add_omni(lights, "Wardrobe_Amber",    Vector3(7.35, 6.30, 3.80), Color(1.0, 0.74, 0.42), 3.0, 8.2,  false, "warm")
	_add_omni(lights, "UpperCorr_Key",     Vector3(4.55, 6.40, 4.20), Color(1.0, 0.88, 0.76), 2.4, 7.8,  false, "warm")
	_add_omni(lights, "Workspace_Cyan",    Vector3(-6.10, 6.10, 6.05),Color(0.22, 0.84, 1.0), 2.8, 7.8,  true,  "cool")
	_add_omni(lights, "Balcony_Amber",     Vector3(-3.60, 6.45, 3.55),Color(1.0, 0.72, 0.38), 2.4, 9.2,  false, "warm")

	# Night City Skylight Directional Rim casting atmospheric cyan-violet light through the panoramic windows!
	var city_rim := DirectionalLight3D.new()
	city_rim.name = "NightCitySkylineRim"
	city_rim.rotation_degrees = Vector3(-18.0, 165.0, 0.0)
	city_rim.light_color = Color(0.38, 0.52, 0.98)
	city_rim.light_energy = 0.72
	city_rim.light_volumetric_fog_energy = 1.4
	city_rim.shadow_enabled = true
	city_rim.shadow_bias = 0.04
	_add(lights, city_rim)

func _build_exterior_city() -> void:
	var city := _make_group(_root, "ExteriorCity")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2077
	var neon_pal := [Color(1.0, 0.14, 0.58), Color(0.08, 0.88, 1.0), Color(0.62, 0.25, 1.0), Color(1.0, 0.62, 0.14)]

	# Dense Night City Skyscraper Canyon outside the panoramic North windows (Z = -18..-155m)
	for i in range(42):
		var layer := i / 14
		var tz := -22.0 - float(layer) * 32.0 - rng.randf_range(0.0, 24.0)
		var tx := rng.randf_range(-88.0, 88.0)
		if layer == 0 and abs(tx) < 8.0:
			tx = (11.0 + rng.randf_range(0.0, 9.0)) * (-1.0 if i % 2 == 0 else 1.0)
		var tw := rng.randf_range(7.0, 16.0) + float(layer) * 3.5
		var td := rng.randf_range(7.0, 15.0) + float(layer) * 3.0
		var th := rng.randf_range(46.0, 95.0) + float(layer) * 28.0
		var base_y := -38.0

		var bmat := ShaderMaterial.new()
		bmat.shader = _sh_skyline
		var ncol: Color = neon_pal[i % neon_pal.size()]
		bmat.set_shader_parameter("accent_neon", ncol)
		bmat.set_shader_parameter("building_seed", float(i) * 4.13 + 1.0)
		bmat.set_shader_parameter("lit_ratio", rng.randf_range(0.32, 0.56))
		bmat.set_shader_parameter("emission_strength", rng.randf_range(1.8, 3.0))

		var b := MeshInstance3D.new()
		b.name = "Megastructure_%d" % i
		b.position = Vector3(tx, base_y + th * 0.5, tz)
		var bm := BoxMesh.new()
		bm.size = Vector3(tw, th, td)
		b.mesh = bm
		b.material_override = bmat
		_add(city, b)

		# Glowing neon crown + red aviation beacon
		var crown := MeshInstance3D.new()
		crown.name = "Crown_%d" % i
		crown.position = Vector3(tx, base_y + th - 0.5, tz)
		var cm := BoxMesh.new()
		cm.size = Vector3(tw + 0.35, 0.40, td + 0.35)
		crown.mesh = cm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = ncol
		cmat.emission_enabled = true
		cmat.emission = ncol
		cmat.emission_energy_multiplier = 3.8
		crown.material_override = cmat
		_add(city, crown)

	# Towering Luminous Night City Holographic Skyscraper Billboards (Exact Panel 1 Skyline Glow!)
	var ad_specs := [
		{"pos": Vector3(-13.5, 10.0, -26.0), "rot": Vector3(0, 18, 0),  "sz": Vector2(8.5, 16.0), "tex": _tex_holo_city},
		{"pos": Vector3(4.5,   12.0, -38.0), "rot": Vector3(0, -10, 0), "sz": Vector2(9.5, 17.5), "tex": _tex_holo_city},
		{"pos": Vector3(21.0,  11.5, -30.0), "rot": Vector3(0, -22, 0), "sz": Vector2(9.0, 16.5), "tex": _tex_holo_city},
		{"pos": Vector3(-26.0, 14.0, -48.0), "rot": Vector3(0, 26, 0),  "sz": Vector2(11.0, 19.5),"tex": _tex_holo_city},
		{"pos": Vector3(-3.5,  8.5,  -46.0), "rot": Vector3(0, 6, 0),   "sz": Vector2(12.0, 7.2), "tex": _tex_arasaka},
	]
	for ai in range(ad_specs.size()):
		var ad: Dictionary = ad_specs[ai]
		var am := ShaderMaterial.new()
		am.shader = _sh_holo
		am.set_shader_parameter("use_texture", true)
		am.set_shader_parameter("albedo_tex", ad["tex"])
		am.set_shader_parameter("emission_strength", 2.5)
		am.set_shader_parameter("scanline_density", 150.0)
		am.set_shader_parameter("glitch_intensity", 0.06)
		am.set_shader_parameter("opacity", 0.90)
		var aq := MeshInstance3D.new()
		aq.name = "SkylineBillboard_%d" % ai
		aq.position = ad["pos"]
		aq.rotation_degrees = ad["rot"]
		var aqm := QuadMesh.new()
		aqm.size = ad["sz"]
		aq.mesh = aqm
		aq.material_override = am
		_add(city, aq)

	# Animated Distant Flying Traffic Lanes
	var traffic := _make_group(city, "FlyingTraffic")
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.25, 0.92, 1.0)
	hmat.emission_enabled = true
	hmat.emission = Color(0.25, 0.92, 1.0)
	hmat.emission_energy_multiplier = 6.5
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(1.0, 0.14, 0.28)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.14, 0.28)
	tmat.emission_energy_multiplier = 6.5

	for vi in range(24):
		var veh := Node3D.new()
		veh.name = "Spinner_%d" % vi
		veh.position = Vector3(rng.randf_range(-80.0, 80.0), rng.randf_range(-6.0, 18.0), rng.randf_range(-16.0, -68.0))
		_add(traffic, veh)
		var right := (vi % 2 == 0)
		var hm := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(0.55, 0.22, 0.8)
		hm.mesh = hbm
		hm.position = Vector3(1.2 if right else -1.2, 0.0, 0.0)
		hm.material_override = hmat
		_add(veh, hm)
		var tm := MeshInstance3D.new()
		var tbm := BoxMesh.new()
		tbm.size = Vector3(2.4, 0.16, 0.7)
		tm.mesh = tbm
		tm.position = Vector3(-1.4 if right else 1.4, 0.0, 0.0)
		tm.material_override = tmat
		_add(veh, tm)

	# 2 Subtle Distant City Volumetric Searchlights
	var sl_root := _make_group(city, "Searchlights")
	for si in range(2):
		var sl := SpotLight3D.new()
		sl.name = "Searchlight_%d" % si
		sl.position = Vector3(-20.0 if si == 0 else 22.0, -18.0, -36.0 - float(si) * 14.0)
		sl.rotation_degrees = Vector3(38.0, 0.0, 0.0)
		sl.light_color = Color(0.95, 0.20, 0.62) if si == 0 else Color(0.15, 0.85, 1.0)
		sl.light_energy = 14.0
		sl.light_volumetric_fog_energy = 4.5
		sl.spot_range = 120.0
		sl.spot_angle = 13.0
		sl.shadow_enabled = false
		_add(sl_root, sl)

func _add_col_box(parent: Node, nname: String, g_min: Vector3, g_max: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = nname
	sb.position = (g_min + g_max) * 0.5
	sb.rotation_degrees = rot_deg
	_add(parent, sb)
	var cs := CollisionShape3D.new()
	cs.name = "Col"
	var bs := BoxShape3D.new()
	bs.size = g_max - g_min
	cs.shape = bs
	_add(sb, cs)
	return sb

func _add_interact_zone(parent: Node, nname: String, pos: Vector3, sz: Vector3, interact_id: String, label: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = nname
	sb.position = pos
	sb.collision_layer = 2
	sb.collision_mask = 0
	sb.set_meta("interact_id", interact_id)
	sb.set_meta("interact_label", label)
	_add(parent, sb)
	var cs := CollisionShape3D.new()
	cs.name = "Col"
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	_add(sb, cs)
	return sb

func _build_collisions_and_interactions() -> void:
	var col := _make_group(_root, "Collision")

	# --- LEVEL 01 & LEVEL 02 FLOORS (Zero gaps!) ---
	_add_col_box(col, "Col_Floor_L1",        Vector3(-9.2, -0.30, -6.2), Vector3(9.2, 0.0, 10.0))
	_add_col_box(col, "Col_Floor_L2_Bed",    Vector3(2.40, 3.36, -6.10), Vector3(9.15, 3.60, 0.80))
	_add_col_box(col, "Col_Floor_L2_CorrW",  Vector3(3.65, 3.36, 0.80),  Vector3(9.15, 3.60, 7.65))
	_add_col_box(col, "Col_Floor_L2_Landing",Vector3(-2.20, 3.36, 5.80), Vector3(3.65, 3.60, 7.65))
	_add_col_box(col, "Col_Floor_L2_Gallery",Vector3(-2.20, 3.36, 4.60), Vector3(1.75, 3.60, 5.80))
	_add_col_box(col, "Col_Floor_L2_Balcony",Vector3(-9.15, 3.36, 2.60), Vector3(1.75, 3.60, 4.60))
	_add_col_box(col, "Col_Floor_L2_Work",   Vector3(-9.15, 3.36, 4.60), Vector3(-2.20, 3.60, 7.65))
	_add_col_box(col, "Col_Ceiling_Roof",    Vector3(-9.3, 7.00, -6.2),  Vector3(9.3, 7.30, 7.8))

	# --- OUTER ENVELOPE WALLS & PANORAMIC WINDOW GLASS ---
	_add_col_box(col, "Col_Wall_West",       Vector3(-9.30, 0.0, -6.2), Vector3(-9.00, 7.05, 7.75))
	_add_col_box(col, "Col_Wall_East",       Vector3(9.00,  0.0, -6.2), Vector3(9.30,  7.05, 7.75))
	_add_col_box(col, "Col_Wall_NorthWin",   Vector3(-9.2,  0.0, -6.20),Vector3(9.2,   7.05, -5.92))
	_add_col_box(col, "Col_Wall_SouthL1_L",  Vector3(-9.2,  0.0, 7.50), Vector3(-1.65, 3.60, 7.76))
	_add_col_box(col, "Col_Wall_SouthL1_R",  Vector3(-0.15, 0.0, 7.50), Vector3(9.2,   3.60, 7.76))
	_add_col_box(col, "Col_Wall_SouthL2",    Vector3(-9.2,  3.60, 7.50),Vector3(9.2,   7.05, 7.76))
	# Outer Entry Vestibule
	_add_col_box(col, "Col_Vest_Back",       Vector3(-2.6, 0.0, 9.75),  Vector3(0.8, 3.36, 10.0))
	_add_col_box(col, "Col_Vest_L",          Vector3(-2.6, 0.0, 7.74),  Vector3(-2.4, 3.36, 9.75))
	_add_col_box(col, "Col_Vest_R",          Vector3(0.6,  0.0, 7.74),  Vector3(0.8, 3.36, 9.75))

	# --- LEVEL 01 INTERIOR PARTITION COLLIDERS (Every doorway 1.36m+ wide left 100% OPEN!) ---
	_add_col_box(col, "Col_LK_FeatureWall",  Vector3(2.26, 0.0, -4.02), Vector3(2.54, 3.36, 0.42))
	_add_col_box(col, "Col_EntryArch_L",     Vector3(-3.60, 0.0, 2.68), Vector3(-2.30, 3.36, 2.92))
	_add_col_box(col, "Col_EntryArch_R",     Vector3(0.50,  0.0, 2.68), Vector3(1.75, 3.36, 2.92))
	_add_col_box(col, "Col_Bath_North",      Vector3(-9.00, 0.0, 2.68), Vector3(-3.48, 3.36, 2.92))
	_add_col_box(col, "Col_Bath_East_N",     Vector3(-3.72, 0.0, 2.80), Vector3(-3.48, 3.36, 3.72))
	_add_col_box(col, "Col_Bath_East_S",     Vector3(-3.72, 0.0, 5.08), Vector3(-3.48, 3.36, 7.50))
	_add_col_box(col, "Col_Util_North_W",    Vector3(4.80,  0.0, 0.68), Vector3(6.12, 3.36, 0.92))
	_add_col_box(col, "Col_Util_North_E",    Vector3(7.48,  0.0, 0.68), Vector3(9.00, 3.36, 0.92))
	_add_col_box(col, "Col_Util_West",       Vector3(4.68,  0.0, 0.68), Vector3(4.92, 3.36, 7.50))
	_add_col_box(col, "Col_Util_South",      Vector3(4.80,  0.0, 4.68), Vector3(9.00, 3.36, 4.92))
	_add_col_box(col, "Col_UnderStairCore",  Vector3(1.74,  0.0, 4.35), Vector3(3.66, 2.05, 7.50))

	# --- LEVEL 02 INTERIOR PARTITION COLLIDERS ---
	_add_col_box(col, "Col_Bed_WestAtrium",  Vector3(2.28, 3.60, -6.00),Vector3(2.52, 7.00, 0.80))
	_add_col_box(col, "Col_Bed_South_W",     Vector3(2.40, 3.60, 0.68), Vector3(3.95, 7.00, 0.92))
	_add_col_box(col, "Col_Bed_South_Mid",   Vector3(5.35, 3.60, 0.68), Vector3(6.58, 7.00, 0.92))
	_add_col_box(col, "Col_Bed_South_E",     Vector3(8.02, 3.60, 0.68), Vector3(9.00, 7.00, 0.92))
	_add_col_box(col, "Col_Ward_West_N",     Vector3(5.48, 3.60, 0.80), Vector3(5.72, 7.00, 3.52))
	_add_col_box(col, "Col_Ward_West_S",     Vector3(5.48, 3.60, 4.88), Vector3(5.72, 7.00, 7.50))
	_add_col_box(col, "Col_Work_North_W",    Vector3(-9.00, 3.60, 4.48),Vector3(-4.55, 7.00, 4.72))
	_add_col_box(col, "Col_Work_North_E",    Vector3(-3.05, 3.60, 4.48),Vector3(-2.08, 7.00, 4.72))
	_add_col_box(col, "Col_Work_East_N",     Vector3(-2.32, 3.60, 4.60),Vector3(-2.08, 7.00, 5.25))
	_add_col_box(col, "Col_Work_East_S",     Vector3(-2.32, 3.60, 6.75),Vector3(-2.08, 7.00, 7.50))

	# --- SMOOTH WALKABLE STAIRCASE COLLISION RAMP & SAFETY BALUSTRADES ---
	# Matches arch_stairs_railings.glb exactly (Z = 1.20, Y=0.0 -> Z = 5.80, Y=3.60)
	var run := 4.60
	var rise := 3.60
	var slope_deg := rad_to_deg(atan2(rise, run))
	var slope_len := sqrt(run * run + rise * rise)
	var ramp_sb := StaticBody3D.new()
	ramp_sb.name = "Col_MainStairRamp"
	ramp_sb.position = Vector3(2.70, rise * 0.5 - 0.05, 1.20 + run * 0.5)
	ramp_sb.rotation_degrees = Vector3(-slope_deg, 0.0, 0.0)
	_add(col, ramp_sb)
	var rcs := CollisionShape3D.new()
	rcs.name = "Col"
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(1.78, 0.16, slope_len + 0.28)
	rcs.shape = rbs
	_add(ramp_sb, rcs)

	# Stair Side Railings & Upper Observation Balcony / Stairwell Guardrail Colliders
	_add_col_box(col, "Col_Rail_Balcony",    Vector3(-9.00, 3.60, 2.60), Vector3(1.78, 4.75, 2.74))
	_add_col_box(col, "Col_Rail_StairwellW", Vector3(1.68,  3.60, 2.60), Vector3(1.80, 4.75, 5.80))
	_add_col_box(col, "Col_Rail_StairwellE", Vector3(3.58,  3.60, 0.85), Vector3(3.70, 4.75, 5.80))

	# Interactive Sliding Door Colliders (enabled/disabled smoothly by apartment_fx.gd!)
	_add_col_box(col, "DoorCol_Main", Vector3(-1.62, 0.0, 7.54), Vector3(-0.18, 2.50, 7.70))
	_add_col_box(col, "DoorCol_Bath", Vector3(-3.66, 0.0, 3.74), Vector3(-3.54, 2.42, 5.06))

	# --- SIMPLE CLEAN FURNITURE COLLIDERS (Never blocking walkways!) ---
	_add_col_box(col, "Col_SofaMain",      Vector3(-8.85, 0.0, -3.45), Vector3(-7.65, 0.90, 0.25))
	_add_col_box(col, "Col_SofaChaise",    Vector3(-7.70, 0.0, -0.92), Vector3(-6.40, 0.55, 0.15))
	_add_col_box(col, "Col_CoffeeTable",   Vector3(-5.80, 0.0, -2.65), Vector3(-4.70, 0.45, -0.85))
	_add_col_box(col, "Col_MediaConsole",  Vector3(1.65,  0.0, -3.75), Vector3(2.26,  1.20, -0.25))
	_add_col_box(col, "Col_KitchenIsland", Vector3(5.00,  0.0, -3.85), Vector3(6.10,  0.96, -1.25))
	_add_col_box(col, "Col_KitchenCabs",   Vector3(8.22,  0.0, -5.15), Vector3(9.00,  2.95, 0.25))
	_add_col_box(col, "Col_KitchenCred",   Vector3(2.55,  0.0, -2.92), Vector3(3.15,  0.95, -0.68))
	_add_col_box(col, "Col_BathShowerG",   Vector3(-8.95, 0.0, 4.92),  Vector3(-7.30, 2.80, 5.06))
	_add_col_box(col, "Col_BathShowerE",   Vector3(-6.28, 0.0, 2.95),  Vector3(-6.16, 2.80, 5.06))
	_add_col_box(col, "Col_BathVanity",    Vector3(-5.76, 0.0, 2.95),  Vector3(-4.14, 0.92, 3.55))
	_add_col_box(col, "Col_BathToilet",    Vector3(-5.25, 0.0, 6.75),  Vector3(-4.65, 0.85, 7.45))
	_add_col_box(col, "Col_UtilRack",      Vector3(5.85,  0.0, 3.92),  Vector3(8.65,  2.30, 4.65))
	_add_col_box(col, "Col_EntryBench",    Vector3(1.15,  0.0, 4.30),  Vector3(1.72,  0.55, 6.00))
	_add_col_box(col, "Col_MasterBed",     Vector3(6.05,  3.60, -4.50),Vector3(8.95,  4.35, -0.80))
	_add_col_box(col, "Col_WardrobeCab",   Vector3(8.18,  3.60, 1.55), Vector3(8.98,  6.40, 5.00))
	_add_col_box(col, "Col_WorkDesk",      Vector3(-7.35, 3.60, 6.42), Vector3(-5.05, 4.45, 7.45))

	# --- INTERACTIVE STATIONS (Uses existing player_fp.gd E-key RayCast!) ---
	_add_interact_zone(col, "Interact_MainDoor",  Vector3(-0.10, 1.35, 7.38), Vector3(1.4, 1.8, 0.8), "main_door", "Unlock / Seal Main Security Door")
	_add_interact_zone(col, "Interact_BathDoor",  Vector3(-3.60, 1.35, 4.40), Vector3(0.9, 2.0, 1.4), "bath_door", "Open / Close Bathroom Glass Door")
	_add_interact_zone(col, "Interact_LivingTV",  Vector3(1.85,  1.65, -1.80),Vector3(0.8, 1.6, 2.6), "living_tv", "Switch Living Room Smart-TV Channel")
	_add_interact_zone(col, "Interact_KitchenHUD",Vector3(2.90,  1.75, -1.80),Vector3(0.8, 1.4, 2.0), "kitchen_holo", "Cycle Apartment Lighting Mood")
	_add_interact_zone(col, "Interact_Breaker",   Vector3(5.38,  1.55, 4.18), Vector3(0.9, 1.2, 0.8), "utility_breaker", "Toggle Utility Main Power Mode")

func _build_preserved_player() -> void:
	# Preserves existing player character (temp/UAL1_Standard.glb) & movement controller (scripts/player_fp.gd) 100% untouched!
	var player := CharacterBody3D.new()
	player.name = "Player"
	# Spawn inside Main Entrance Corridor looking straight North into the double-height Living Room & Night City Skyline!
	player.position = Vector3(-0.90, 0.06, 6.10)
	player.set_script(load("res://scripts/player_fp.gd"))
	_add(_root, player)

	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	cs.position = Vector3(0.0, 0.90, 0.0)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.80
	cs.shape = cap
	_add(player, cs)

	var char_packed := load("res://temp/UAL1_Standard.glb") as PackedScene
	if char_packed != null:
		var rig := char_packed.instantiate() as Node3D
		rig.name = "CharacterRig"
		rig.rotation.y = PI
		_add(player, rig)
