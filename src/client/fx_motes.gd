class_name FxMotes
extends Node3D
## Client: the small things effects throw about: sparks, puffs of smoke and dust, bits of debris, tracers, star-shaped
## flashes and short lamps. Each is written once into a ring of one MultiMesh and moved by its shader from then on, so a
## hundred shots a second cost next to nothing; the oldest give way to the new. One for each parent: FxMotes.of(parent).
## Places and speeds are in the parent's space. Every call may give `wait`, seconds until the thing appears.

enum { SPARK, PUFF, BIT, TRACER, STAR }

const NAME := "FxMotes"
## How many of each kind at once.
const ROOM: Array[int] = [1024, 420, 320, 128, 48]
const LAMPS := 4
## Seconds an empty pool is still drawn, so that steady fire does not switch it off and on.
const LINGER := 1.0
## Instances are placed by their shaders: the box that keeps them from being culled.
const ANYWHERE := AABB(Vector3.ONE * -4096.0, Vector3.ONE * 8192.0)
const SHADERS: Array[Shader] = [preload("res://src/client/mote_spark.gdshader"), preload("res://src/client/mote_puff.gdshader"),
	preload("res://src/client/mote_bit.gdshader"), preload("res://src/client/mote_tracer.gdshader"),
	preload("res://src/client/mote_star.gdshader")]

## Seconds this has lived: what the births of the motes are counted in.
var now := 0.0
var _layers: Array[MultiMeshInstance3D] = []
var _next: Array[int] = []
var _until: Array[float] = []
var _lamps: Array[OmniLight3D] = []
## [born, seconds, energy] of each lamp
var _lit: Array = []


static func of(parent: Node3D) -> FxMotes:
	var found := parent.get_node_or_null(NAME) as FxMotes
	if found and not found.is_queued_for_deletion():
		return found
	var out := FxMotes.new()
	out.name = NAME
	parent.add_child(out)
	return out


## The share of an effect's particles to show near `at`: the particle setting, the effects intensity and a busy fight.
static func share(at: Vector3) -> float:
	var intensity := float(Settings.values.effects_intensity)
	return float(Settings.values.particle_amount) * (1.0 if EffectLoad.protected([at]) else intensity * EffectLoad.level)


## `count` thinned to the share near `at`, what is left over decided by chance: a thin effect still shows now and then.
static func some(count: float, at: Vector3) -> int:
	var n := count * share(at)
	return int(n) + (1 if randf() < n - floorf(n) else 0)


func _init() -> void:
	var meshes: Array[Mesh] = [_strip(-1.0, 0.0), _quad(), BoxMesh.new(), _strip(0.0, 1.0), _quad()]
	for kind in ROOM.size():
		var look := ShaderMaterial.new()
		look.shader = SHADERS[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = meshes[kind]
		mm.instance_count = ROOM[kind]
		mm.visible_instance_count = 0
		var layer := MultiMeshInstance3D.new()
		layer.multimesh = mm
		layer.material_override = look
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.custom_aabb = ANYWHERE
		layer.visible = false
		add_child(layer)
		_layers.append(layer)
		_next.append(0)
		_until.append(0.0)
	for i in LAMPS:
		var lamp := OmniLight3D.new()
		lamp.visible = false
		lamp.omni_attenuation = 1.6
		add_child(lamp)
		_lamps.append(lamp)
		_lit.append([0.0, 0.0, 0.0])


## A quad from -0.5 to 0.5.
static func _quad() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	return q


## A flat strip along x from `from` to `to`, a metre wide: the shader lays it along its way.
static func _strip(from: float, to: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(from, -0.5), Vector2(to, -0.5), Vector2(to, 0.5), Vector2(from, -0.5), Vector2(to, 0.5),
			Vector2(from, 0.5)]:
		st.set_uv(Vector2(corner.x - from, corner.y + 0.5))
		st.add_vertex(Vector3(corner.x, corner.y, 0.0))
	return st.commit()


## A spark: a streak as long as it flies in `tail` seconds, falling and slowing, white-hot at first and then `color`.
func spark(at: Vector3, velocity: Vector3, color: Color, life: float, width := 0.018, tail := 0.03, gravity := 12.0,
		drag := 2.0, wait := 0.0) -> void:
	_add(SPARK, at, velocity, Vector3(gravity, drag, tail), Vector3(width, 0.0, 0.0), color, life, 0.0, 0.0, wait)


## A soft lump of smoke, dust or steam that grows from `from_size` to `to_size` metres as it slows and lifts by `rise`
## metres a second each second. color.a: how thick. heat: how much it glows with its own colour at first.
func puff(at: Vector3, velocity: Vector3, color: Color, life: float, from_size: float, to_size: float, drag := 3.0,
		rise := 0.3, heat := 0.0, wait := 0.0) -> void:
	_add(PUFF, at, velocity, Vector3(rise, drag, heat), Vector3(from_size, to_size, randf() * 100.0), color, life, 0.0, 0.0,
		wait)


## A tumbling box (a casing, a chip of stone) that falls and lies where it comes to the height `floor_y`.
func bit(at: Vector3, velocity: Vector3, color: Color, size: Vector3, life: float, floor_y := -1.0e6, gravity := 16.0,
		spin := 14.0, wait := 0.0) -> void:
	_add(BIT, at, velocity, Vector3(gravity, 0.0, spin), size, color, life, floor_y, randf() * 100.0, wait)


## A thin line that runs from `from` to `to` at `speed` metres a second, `tail` metres long, and fades over `life`.
## With a speed and a tail longer than the line it is there whole: a smear that fades.
func tracer(from: Vector3, to: Vector3, color: Color, width: float, speed: float, tail: float, life := 0.0,
		wait := 0.0) -> void:
	var way := to - from
	var seconds := life if life > 0.0 else (way.length() + tail) / speed
	_add(TRACER, from, way, Vector3(speed, tail, width), Vector3.ZERO, color, seconds, 1.0 if life > 0.0 else 0.0, 0.0,
		wait)


## A star-shaped flash, never twice the same.
func star(at: Vector3, color: Color, size: float, life: float, wait := 0.0) -> void:
	_add(STAR, at, Vector3.ZERO, Vector3(size, randf() * 100.0, 0.0), Vector3.ZERO, color, life, 0.0, 0.0, wait)


## A short hard light. Faint where flashes are off; the oldest lamp is taken when all are lit.
func lamp(at: Vector3, color: Color, energy: float, reach: float, life: float) -> void:
	var best := 0
	for i in LAMPS:
		if not _lamps[i].visible:
			best = i
			break
		if _lit[i][0] < _lit[best][0]:
			best = i
	var light := _lamps[best]
	light.position = at
	light.light_color = color
	light.omni_range = reach
	light.light_energy = energy * Access.flash()
	light.visible = true
	_lit[best] = [now, maxf(life, 0.01), light.light_energy]


func _add(kind: int, at: Vector3, col0: Vector3, col1: Vector3, col2: Vector3, color: Color, life: float, a: float,
		b: float, wait: float) -> void:
	var mm := _layers[kind].multimesh
	var i := _next[kind]
	_next[kind] = (i + 1) % ROOM[kind]
	mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
	mm.set_instance_transform(i, Transform3D(Basis(col0, col1, col2), at))
	mm.set_instance_color(i, color)
	mm.set_instance_custom_data(i, Color(now + wait, life, a, b))
	_until[kind] = maxf(_until[kind], now + wait + life)
	_layers[kind].visible = true
	(_layers[kind].material_override as ShaderMaterial).set_shader_parameter("now", now)


func _process(delta: float) -> void:
	now += delta
	for kind in ROOM.size():
		var layer := _layers[kind]
		if not layer.visible:
			continue
		if now > _until[kind] + LINGER:
			# Nothing left to show: it costs nothing until the next one.
			layer.visible = false
			layer.multimesh.visible_instance_count = 0
			_next[kind] = 0
		else:
			(layer.material_override as ShaderMaterial).set_shader_parameter("now", now)
	for i in LAMPS:
		if not _lamps[i].visible:
			continue
		var k := (now - float(_lit[i][0])) / float(_lit[i][1])
		if k >= 1.0:
			_lamps[i].visible = false
		else:
			_lamps[i].light_energy = float(_lit[i][2]) * (1.0 - k) * (1.0 - k)
