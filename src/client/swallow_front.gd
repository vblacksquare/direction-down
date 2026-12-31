class_name SwallowFront
extends Node3D
## Client, looks only: what closes in on the landing zone where the way off has no gun (rule "end": "swallowed"),
## instead of VoidFog and called as it is. Nothing grey and nothing over the sky: what is solid past the front goes
## black and cracks, lit gold from where the level's light comes, a thin hot line runs along the front itself, and
## behind it slabs and dust leave the ground for that light. Who stands past it has the edges of the screen drawn in.
## It slows nobody down and hurts nobody: the server does that, by the same circle (Evacuation.fog_radius).

const PRIORITY := VoidFog.PRIORITY
## Slabs and pieces of dust that fly at once, spread round the whole circle; most of the circle is over nothing.
const SLABS := 260
const DUST := 900
## Metres a second the front may be seen to move, for what rides just behind it.
const FASTEST := 12.0
## How fast the screen's edges close and open as somebody crosses the front, a second.
const CLOSE_RATE := 2.5
## Who is this far past the front knows it, metres.
const PAST := 0.3

## Whose screen this is, or null (a test, a picture): pause and the hero who is watched are read from it.
var world: World
## How far the screen's edges are drawn in, 0 to 1.
var beyond := 0.0
## Its own seconds: they stand still while the game is paused.
var clock := 0.0

var _sheet: ShaderMaterial
var _flying: Array[ShaderMaterial] = []
var _center := Vector3.ZERO
var _front := INF
## Metres a second the front comes in, smoothed; negative while it draws back.
var _speed := 0.0
var _seen := INF
var _since := 0.0
## The level whose ground and light are in the shaders.
var _level: WeakRef


func _init(p_world: World = null) -> void:
	world = p_world
	_sheet = _material(preload("res://src/client/swallow_front.gdshader"), PRIORITY)
	_sheet.set_shader_parameter("noise_tex", VoidFog.noise())
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_add(quad, _sheet, null)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var slab := _shard(rng)
	var mote := QuadMesh.new()
	mote.size = Vector2(1.0, 1.0)
	# Drawn after the sheet, and not in the depth it reads: it would else black out what lifts off.
	var stone := _material(preload("res://src/client/swallow_slab.gdshader"), PRIORITY + 1)
	var dust := _material(preload("res://src/client/swallow_dust.gdshader"), PRIORITY + 2)
	for pair: Array in [[slab, stone, SLABS], [mote, dust, DUST]]:
		_flying.append(pair[1])
		_add(pair[0], pair[1], _scatter(pair[0], Graphics.particles(pair[2]), rng))
	visible = false


func _ready() -> void:
	_settle()


## The same call as VoidFog's: clear within `front` metres of `center`, `strength`: how far it has come up, `rage`: how
## deadly it looks (0 to 1). The colour of the planet's fog is not used: this is no fog.
func show_fog(center: Vector3, front: float, strength: float, rage: float, _color: Color) -> void:
	visible = strength > 0.0 and front < INF
	if not visible:
		_seen = INF
		return
	_settle()
	_center = center
	_front = front
	for material: ShaderMaterial in [_sheet] + _flying:
		material.set_shader_parameter("center", center)
		material.set_shader_parameter("front", front)
		material.set_shader_parameter("strength", strength)
		material.set_shader_parameter("rage", rage)
		material.set_shader_parameter("clock", clock)


## Where the feet of the one who watches are, or null for nobody. harmed: false for one no front can hurt.
func watch(at: Variant, delta: float, harmed := true) -> void:
	var past := 0.0
	if at != null and visible and harmed:
		var from: Vector3 = at - _center
		past = 1.0 if Vector2(from.x, from.z).length() > _front + PAST else 0.0
	beyond = move_toward(beyond, past, delta * CLOSE_RATE)
	_sheet.set_shader_parameter("beyond", beyond)
	_sheet.set_shader_parameter("hero", at if at != null else Vector3(0.0, -1000.0, 0.0))


func advance(delta: float) -> void:
	clock += delta
	_since += delta
	if _front == INF or not visible:
		return
	if _seen < INF and _since > 0.0:
		var now := clampf((_seen - _front) / _since, -FASTEST, FASTEST)
		_speed = lerpf(_speed, now, 1.0 - exp(-3.0 * _since))
	_seen = _front
	_since = 0.0
	for material: ShaderMaterial in _flying:
		material.set_shader_parameter("speed", _speed)
		material.set_shader_parameter("clock", clock)
	_sheet.set_shader_parameter("clock", clock)


## Everything of it in view and nothing of it showing: for the warm-up of the shaders.
func sample() -> void:
	visible = true
	for material: ShaderMaterial in [_sheet] + _flying:
		material.set_shader_parameter("front", 100000.0)
		material.set_shader_parameter("strength", 0.0)


func _process(delta: float) -> void:
	if world == null:
		advance(delta)
		return
	if world.paused:
		return
	advance(delta)
	var p := world.view_player()
	var at: Variant = p.position if p and p.alive else null
	# Who holds the boss's place is past every front and harmed by none.
	watch(at, delta, p != null and not p.motor.get("holding", false))


## Takes the ground the slabs leave from and the side the light comes from of the level that is up.
func _settle() -> void:
	var level: Level = world.level if world else null
	if level == null or (_level != null and _level.get_ref() == level):
		return
	settle(level)


func settle(level: Level) -> void:
	_level = weakref(level)
	var side := int(sqrt(float(level.heights.size())))
	var ground: Texture2D = null
	if side > 1:
		ground = ImageTexture.create_from_image(Image.create_from_data(side, side, false, Image.FORMAT_RF,
			level.heights.to_byte_array()))
	var toward := level.sun_toward()
	for material: ShaderMaterial in [_sheet] + _flying:
		material.set_shader_parameter("toward", toward)
		material.set_shader_parameter("outer", level.outer_half)
	for material: ShaderMaterial in [_sheet] + _flying:
		material.set_shader_parameter("ground", ground)


## A broken piece of paving, a metre across: seven uneven sides, flat faces. The colour of a corner says how near the
## edge it is, for the light the edges catch.
static func _shard(rng: RandomNumberGenerator) -> ArrayMesh:
	var ring: Array[Vector3] = []
	for i in 7:
		var angle := TAU * (i + rng.randf_range(-0.3, 0.3)) / 7.0
		ring.append(Vector3(cos(angle), 0.0, sin(angle) * 0.8) * rng.randf_range(0.3, 0.6))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(at: Vector3, normal: Vector3, edge: float) -> void:
		tool.set_color(Color(edge, 0.0, 0.0))
		tool.set_normal(normal)
		tool.add_vertex(at)
	var thick := Vector3(0.0, 0.09, 0.0)
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		# Clockwise as seen from outside, Godot's front.
		corner.call(thick, Vector3.UP, 0.0)
		corner.call(a + thick, Vector3.UP, 1.0)
		corner.call(b + thick, Vector3.UP, 1.0)
		corner.call(-thick, Vector3.DOWN, 0.0)
		corner.call(b - thick, Vector3.DOWN, 1.0)
		corner.call(a - thick, Vector3.DOWN, 1.0)
		var out := (b - a).cross(Vector3.DOWN).normalized()
		for at: Vector3 in [a + thick, a - thick, b - thick, a + thick, b - thick, b + thick]:
			corner.call(at, out, 1.0)
	return tool.commit()


static func _material(shader: Shader, priority: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	return material


static func _scatter(mesh: Mesh, count: int, rng: RandomNumberGenerator) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		# Evenly round the circle, and by chance in everything else.
		many.set_instance_custom_data(i, Color((i + rng.randf()) / float(count), rng.randf(), rng.randf(), rng.randf()))
	return many


func _add(mesh: Mesh, material: ShaderMaterial, many: MultiMesh) -> void:
	var drawn: GeometryInstance3D
	if many:
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		drawn = node
	else:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		drawn = node
	drawn.material_override = material
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shaders put them far from where they are said to be.
	drawn.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	add_child(drawn)
