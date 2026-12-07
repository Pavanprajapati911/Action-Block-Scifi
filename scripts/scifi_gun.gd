extends Node3D
class_name ScifiGun

## Wrapper around Temp/ScifiGun.glb that applies PBR material colors,
## manages recoil kickback, and exposes the muzzle spawn transform.

@export var recoil_kick_amount: float = 0.16
@export var recoil_pitch_deg: float = 2.2
@export var recoil_recovery_speed: float = 20.0

@onready var model_root: Node3D = $Model
@onready var muzzle: Marker3D = $Muzzle
@onready var muzzle_flash: MeshInstance3D = $Muzzle/MuzzleFlashMesh
@onready var muzzle_light: OmniLight3D = $Muzzle/MuzzleLight

var _flash_timer: float = 0.0
var _recoil_kick: float = 0.0
var _recoil_pitch: float = 0.0
var _base_model_pos: Vector3
var _base_model_rot: Vector3

func _ready() -> void:
	_base_model_pos = model_root.position
	_base_model_rot = model_root.rotation
	_apply_gun_materials()
	muzzle_flash.visible = false
	muzzle_light.light_energy = 0.0

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		var t: float = _flash_timer / 0.055
		muzzle_flash.visible = _flash_timer > 0.0
		muzzle_flash.scale = Vector3.ONE * lerpf(0.6, 1.35, t)
		muzzle_light.light_energy = 4.0 * t
	else:
		muzzle_flash.visible = false
		muzzle_light.light_energy = 0.0

	if _recoil_kick > 0.0001 or _recoil_pitch > 0.0001:
		var rec_t := minf(1.0, delta * recoil_recovery_speed)
		_recoil_kick = lerpf(_recoil_kick, 0.0, rec_t)
		_recoil_pitch = lerpf(_recoil_pitch, 0.0, rec_t)
		model_root.position = _base_model_pos + Vector3(0.0, 0.0, -_recoil_kick)
		model_root.rotation = _base_model_rot + Vector3(-_recoil_pitch, 0.0, 0.0)
	else:
		model_root.position = _base_model_pos
		model_root.rotation = _base_model_rot

func trigger_fire_effects() -> void:
	_flash_timer = 0.055
	muzzle_flash.rotation.z = randf() * TAU
	# Model is scaled ~0.142 by parent GunHolder, so raw Z kick of 0.35 ≈ 5 cm world kick.
	_recoil_kick = recoil_kick_amount
	_recoil_pitch = deg_to_rad(recoil_pitch_deg)

func get_muzzle_position() -> Vector3:
	return muzzle.global_position

func get_muzzle_forward() -> Vector3:
	return muzzle.global_transform.basis.z.normalized()

func get_recoil_pitch() -> float:
	return _recoil_pitch

func _apply_gun_materials() -> void:
	# ScifiGun.glb materials lack baked baseColorFactor for procedural Blender shaders,
	# so assign clean PBR shades matching each named material slot.
	var palette := {
		"Mat_Graphite_Dark": [Color(0.16, 0.18, 0.21), 0.35, 0.50],
		"Mat_Graphite_Mid": [Color(0.28, 0.31, 0.36), 0.30, 0.45],
		"Mat_Graphite_Light": [Color(0.45, 0.48, 0.53), 0.35, 0.40],
		"Mat_Slate_Blue": [Color(0.20, 0.38, 0.56), 0.25, 0.38],
		"Mat_Brushed_Steel": [Color(0.62, 0.65, 0.70), 0.85, 0.30],
		"Mat_Hardware_Steel": [Color(0.50, 0.52, 0.56), 0.90, 0.26],
		"Mat_Rubber_Dark": [Color(0.10, 0.10, 0.12), 0.0, 0.88],
		"Mat_Rubber_Stippled": [Color(0.12, 0.12, 0.14), 0.02, 0.85],
		"Mat_Accent_Red": [Color(0.90, 0.16, 0.16), 0.2, 0.35],
		"Mat_Accent_Yellow": [Color(0.98, 0.75, 0.12), 0.1, 0.40],
		"Mat_Paint_White_Worn": [Color(0.88, 0.90, 0.92), 0.0, 0.55],
		"Mat_Optic_Lens": [Color(0.05, 0.40, 0.55, 0.85), 0.4, 0.05],
	}
	for child in model_root.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			for s in mi.mesh.get_surface_count():
				var orig := mi.mesh.surface_get_material(s)
				if orig and palette.has(orig.resource_name):
					var spec: Array = palette[orig.resource_name]
					var mat := StandardMaterial3D.new()
					mat.albedo_color = spec[0]
					mat.metallic = spec[1]
					mat.roughness = spec[2]
					if orig.resource_name == "Mat_Optic_Lens":
						mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						mat.emission_enabled = true
						mat.emission = Color(0.08, 0.45, 0.60)
						mat.emission_energy_multiplier = 0.6
					mi.set_surface_override_material(s, mat)
