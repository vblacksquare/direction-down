class_name VoidFog
extends Node3D
## Client, looks only: the void fog that closes in on the landing zone (Evacuation), and the violet sparks in it. It
## slows nobody down, unlike the fog past the border of the map.

## Drawn after everything see-through in the world, so it covers that too.
const PRIORITY := 100
const SPARKS := 1600
## Steps through the fog for every pixel, and with the volumetric fog switched off in the settings.
const STEPS := 14
const STEPS_LOW := 8

static var _noise: NoiseTexture2D

var _fog: ShaderMaterial
var _sparks: ShaderMaterial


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
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_fog = _add(quad, preload("res://src/client/void_fog.gdshader"), PRIORITY)
	_fog.set_shader_parameter("noise_tex", _noise)
	_sparks = _add(WeatherFall._mesh(SPARKS), preload("res://src/client/void_sparks.gdshader"), PRIORITY + 1)
	visible = false


## Clear within `front` metres of `center`. strength: how far it has come up, rage: how deadly it looks (0 to 1).
func show_fog(center: Vector3, front: float, strength: float, rage: float) -> void:
	visible = strength > 0.0
	if not visible:
		return
	for m: ShaderMaterial in [_fog, _sparks]:
		m.set_shader_parameter("center", center)
		m.set_shader_parameter("front", front)
		m.set_shader_parameter("strength", strength)
		m.set_shader_parameter("rage", rage)
	_fog.set_shader_parameter("steps", STEPS if Settings.values.volumetric_fog else STEPS_LOW)
	_sparks.set_shader_parameter("amount", float(Settings.values.particle_amount))


func _add(mesh: Mesh, shader: Shader, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = priority
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders put them before the camera: always in view.
	mi.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	add_child(mi)
	return m
