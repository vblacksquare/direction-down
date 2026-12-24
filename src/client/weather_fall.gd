class_name WeatherFall
extends Node3D
## Client: what one weather lets fall round the camera (WeatherDef.fall), near and further off, its splashes, and its sound.
## All drops are one mesh moved by its shader; nothing is done per drop here.

## Quads in the mesh: no weather has more drops than this in a layer.
const MOST := 12000
const MOST_SPLASHES := 1500
## [size of the box, share of the drops, wider, longer, fainter] of each layer.
const LAYERS := [[Vector3(30.0, 20.0, 30.0), 0.6, 1.0, 1.0, 1.0], [Vector3(90.0, 44.0, 90.0), 0.4, 2.6, 2.0, 0.6]]
const WIND := Vector2(0.86, 0.5)

static var _meshes: Dictionary = {}

var def: WeatherDef
var _layers: Array[ShaderMaterial] = []
var _splashes: ShaderMaterial
var _sound: AudioStreamPlayer
var _loud := 1.0
var _heard := true


## heard false: without its sound.
static func make(p_def: WeatherDef, heard: bool = true) -> WeatherFall:
	var out := WeatherFall.new()
	out.def = p_def
	out._heard = heard
	out.name = "Fall_" + p_def.id.validate_node_name()
	if not p_def.fall.is_empty():
		out._build()
	return out


## What the drops stop at; without a level they fall for ever.
func over(level: Level) -> void:
	if level.heights.is_empty():
		return
	var cells := roundi(sqrt(level.heights.size()))
	var n := level.layout.samples()
	var top := ImageTexture.create_from_image(Image.create_from_data(cells, cells, false, Image.FORMAT_RF, level.heights.to_byte_array()))
	var water := ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RF, level.layout.water.to_byte_array()))
	for m in _materials():
		m.set_shader_parameter("top_tex", top)
		m.set_shader_parameter("water_tex", water)
		m.set_shader_parameter("top_half", level.outer_half)


func _ready() -> void:
	if _heard and def.sound != "":
		# Under a plain Node it is heard from all round; under this Node3D it would sound from the middle of the map.
		var everywhere := Node.new()
		add_child(everywhere)
		_sound = Sfx.loop(def.sound, everywhere) as AudioStreamPlayer
		if _sound:
			_loud = _sound.volume_linear
			_sound.volume_linear = 0.0


## share 0 to 1: how much of it there is, while one weather turns into another; heard 0 to 1: how much of its sound
## (less once the planet is left).
func show_share(share: float, heard: float = 1.0) -> void:
	if _sound:
		_sound.volume_linear = _loud * share * heard
	if _layers.is_empty():
		return
	var much := share * float(Settings.values.particle_amount) * lerpf(0.5, 1.0, EffectLoad.level)
	for i in _layers.size():
		_layers[i].set_shader_parameter("amount", float(def.fall.count) * float(LAYERS[i][1]) * much / MOST)
	if _splashes:
		_splashes.set_shader_parameter("amount", float(def.fall.splashes) * much / MOST_SPLASHES)
	visible = share > 0.0


func _materials() -> Array[ShaderMaterial]:
	return _layers + ([_splashes] as Array[ShaderMaterial] if _splashes else [] as Array[ShaderMaterial])


func _build() -> void:
	for layer: Array in LAYERS:
		var m := _add(preload("res://src/client/precipitation.gdshader"), MOST)
		m.set_shader_parameter("box", layer[0])
		m.set_shader_parameter("width", float(def.fall.width) * layer[2])
		m.set_shader_parameter("len", float(def.fall.length) * (layer[3] if def.fall.length > def.fall.width * 3.0 else layer[2]))
		m.set_shader_parameter("speed", float(def.fall.speed))
		m.set_shader_parameter("wind", WIND * float(def.fall.wind))
		m.set_shader_parameter("sway", float(def.fall.sway))
		m.set_shader_parameter("vary", float(def.fall.vary))
		m.set_shader_parameter("embers", float(def.fall.embers))
		m.set_shader_parameter("ember_color", def.fall.ember_color)
		var color: Color = def.fall.color
		m.set_shader_parameter("color", Color(color, color.a * float(layer[4])))
		_layers.append(m)
	if int(def.fall.splashes) > 0:
		_splashes = _add(preload("res://src/client/rain_splash.gdshader"), MOST_SPLASHES)
		_splashes.set_shader_parameter("color", def.fall.color)


func _add(shader: Shader, quads: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(quads)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader puts the drops round the camera: always in view.
	mi.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	add_child(mi)
	return m


static func _mesh(quads: int) -> ArrayMesh:
	if _meshes.has(quads):
		return _meshes[quads]
	var rng := RandomNumberGenerator.new()
	rng.seed = quads
	var at := PackedVector3Array()
	at.resize(quads * 4)
	var uv := PackedVector2Array()
	uv.resize(quads * 4)
	var own := PackedFloat32Array()
	own.resize(quads * 16)
	var index := PackedInt32Array()
	index.resize(quads * 6)
	for i in quads:
		var r := [rng.randf(), rng.randf(), rng.randf(), (i + 0.5) / quads]
		for c in 4:
			uv[i * 4 + c] = Vector2(c & 1, c >> 1)
			for k in 4:
				own[(i * 4 + c) * 4 + k] = r[k]
		for k in 6:
			index[i * 6 + k] = i * 4 + [0, 1, 3, 0, 3, 2][k]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = own
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_meshes[quads] = mesh
	return mesh
