class_name Hellfire
extends MeshInstance3D
## Client, looks only: the fire that runs over the whole sector after the ship's shot (Evacuation, EvacuationView).

## Over the void fog, under the shot (OrbitalSight).
const PRIORITY := VoidFog.PRIORITY + 3
## Steps through the flames for every pixel, and with the volumetric fog switched off in the settings.
const STEPS := 28
const STEPS_LOW := 14

static var _noise: NoiseTexture2D

var _fire: ShaderMaterial


func _init() -> void:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.seed = 11
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.noise = noise
	_fire = ShaderMaterial.new()
	_fire.shader = preload("res://src/client/hellfire.gdshader")
	_fire.render_priority = PRIORITY
	_fire.set_shader_parameter("noise_tex", _noise)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	material_override = _fire
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts it before the camera: always in view.
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	visible = false


## Everything within `front` metres of `center` burns; heat: how much of the sector that is, 0 to 1.
func show_fire(center: Vector3, front: float, heat: float) -> void:
	visible = front > 0.0
	if not visible:
		return
	_fire.set_shader_parameter("center", center)
	_fire.set_shader_parameter("front", front)
	_fire.set_shader_parameter("heat", heat)
	_fire.set_shader_parameter("steps", STEPS if Settings.values.volumetric_fog else STEPS_LOW)
