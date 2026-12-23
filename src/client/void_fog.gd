class_name VoidFog
extends Node3D
## Client, looks only: the fog that closes in on the landing zone (Evacuation): ordinary fog of the planet's colour with
## a few dark rifts of the void in it. It slows nobody down, unlike the fog past the border of the map.

## Drawn after everything see-through in the world, so it covers that too.
const PRIORITY := 100
## Steps through the fog for every pixel, and with the volumetric fog switched off in the settings.
const STEPS := 16
const STEPS_LOW := 9

static var _noise: NoiseTexture2D

var _fog: ShaderMaterial


## The billows of the fog, shared with the fog past the border of the map.
static func noise() -> NoiseTexture2D:
	if _noise == null:
		var source := FastNoiseLite.new()
		source.seed = 11
		source.frequency = 0.012
		source.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.noise = source
	return _noise


func _init() -> void:
	_fog = ShaderMaterial.new()
	_fog.shader = preload("res://src/client/void_fog.gdshader")
	_fog.render_priority = PRIORITY
	_fog.set_shader_parameter("noise_tex", noise())
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _fog
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts it before the camera: always in view.
	mi.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	add_child(mi)
	visible = false


## Clear within `front` metres of `center`. strength: how far it has come up, rage: how deadly it looks (0 to 1), color:
## of the fog itself.
func show_fog(center: Vector3, front: float, strength: float, rage: float, color: Color) -> void:
	visible = strength > 0.0
	if not visible:
		return
	_fog.set_shader_parameter("center", center)
	_fog.set_shader_parameter("front", front)
	_fog.set_shader_parameter("strength", strength)
	_fog.set_shader_parameter("rage", rage)
	_fog.set_shader_parameter("color", color)
	_fog.set_shader_parameter("steps", STEPS if Settings.values.volumetric_fog else STEPS_LOW)
