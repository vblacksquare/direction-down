extends RefCounted
## Client: what the lightning of Storm Roost looks like. Looks only; the ring on the ground that says where it falls is
## the game's own.

## This script, so the inner classes reach its constants and static functions.
const Me := preload("storm_fx.gd")

const BOLT := preload("res://src/client/lightning.gdshader")
const COLOR := Color(0.72, 0.84, 1.0)
## Where a moth's staff head is while it calls, metres in the model, and its height in the game beside the model's.
const STAFF_HEAD := Vector3(0.88, 2.55, -0.33)
const MOTH_SCALE := 0.942
## How high the line of light and the bolts come from, metres: the clouds, as near as the eye needs.
const SKY := 26.0


## warn_view of the call: a line of light comes down out of the sky to the staff and holds, brighter as the blow nears.
static func calling(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var line := Call.new()
	line.world = world
	line.slot = int(telegraph.enemy)
	line.windup = maxf(float(telegraph.windup), 0.1)
	line.seed_from = int(telegraph.id)
	node.add_child(line)


## strike_view of the call: the lightning itself.
static func bolt(world: World, telegraph: Dictionary) -> void:
	var stroke := Stroke.new()
	stroke.radius = float(telegraph.radius)
	stroke.seed_from = int(telegraph.id)
	stroke.position = telegraph.points[0]
	stroke.world = world
	world.fx_root().add_child(stroke)
	Fx.shockwave(world.fx_root(), stroke.position + Vector3(0.0, 0.05, 0.0), stroke.radius, EffectLoad.shine([stroke.position]))


## VfxDef of its own, drawn only by the warm-up of a match, so that the first bolt does not wait for the renderer.
static func warm(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	root.position = args.position
	parent.add_child(root)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	ribbon(mesh, [Vector3.ZERO, Vector3.UP], 0.1, 1.0, Vector3.RIGHT)
	mesh.surface_end()
	for halo: float in [0.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = material(halo)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


static func material(halo: float) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = BOLT
	look.set_shader_parameter("color", COLOR)
	look.set_shader_parameter("halo", halo)
	return look


## A strip along `points`, `width` across and turned by `side`, into an ImmediateMesh surface already begun. light 0 to 1.
static func ribbon(mesh: ImmediateMesh, points: Array, width: float, light: float, side: Vector3) -> void:
	var w := side * width * 0.5
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		for v: Array in [[a - w, 0.0], [a + w, 1.0], [b + w, 1.0], [a - w, 0.0], [b + w, 1.0], [b - w, 0.0]]:
			mesh.surface_set_uv(Vector2(v[1], light))
			mesh.surface_add_vertex(v[0])


## Points from `from` to `to`, each but the ends knocked aside by up to `stray` metres.
static func jagged(rng: RandomNumberGenerator, from: Vector3, to: Vector3, steps: int, stray: float) -> Array:
	var out: Array = [from]
	for i in range(1, steps):
		out.append(from.lerp(to, float(i) / steps) + Vector3(rng.randf_range(-stray, stray),
			rng.randf_range(-stray, stray) * 0.3, rng.randf_range(-stray, stray)))
	out.append(to)
	return out


## Sideways to the eye that looks at a line near `at`.
static func across(node: Node3D, at: Vector3) -> Vector3:
	var camera := node.get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.RIGHT
	var side := (at - camera.global_position).cross(Vector3.UP).normalized()
	return side if side != Vector3.ZERO else Vector3.RIGHT


## The line of light over a calling moth.
class Call extends Node3D:
	var world: World
	var slot := -1
	var windup := 1.6
	var seed_from := 0
	var _age := 0.0
	var _mesh := ImmediateMesh.new()
	var _line: MeshInstance3D
	var _spark: MeshInstance3D
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		_line = MeshInstance3D.new()
		_line.mesh = _mesh
		_line.material_override = Me.material(0.0)
		_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_line)
		_spark = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 2.2
		_spark.mesh = quad
		_spark.material_override = Me.material(1.0)
		_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_spark)
		_draw()

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		_draw()

	func _draw() -> void:
		_mesh.clear_surfaces()
		var moth := world.drawn_enemy(slot)
		visible = not moth.is_empty()
		if not visible:
			return
		var head: Vector3 = moth.position + Basis(Vector3.UP, float(moth.yaw)) * Me.STAFF_HEAD * Me.MOTH_SCALE * float(moth.size)
		# It comes down over the first half of the call, then stands and grows.
		var t := clampf(_age / windup, 0.0, 1.0)
		var reach := smoothstep(0.1, 0.5, t)
		if reach <= 0.0:
			_spark.visible = false
			return
		var top := head + Vector3(1.5, Me.SKY, -1.0)
		var tip := top.lerp(head, reach)
		# It shifts a few times a second, the same whatever the frame rate.
		_rng.seed = seed_from * 31 + int(_age * 11.0)
		var side := Me.across(self, head)
		var bright := Access.flash() * (0.35 + 0.65 * t)
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var points := Me.jagged(_rng, top, tip, 10, 0.45)
		Me.ribbon(_mesh, points, 0.2 + 0.22 * t, bright, side)
		_mesh.surface_end()
		_spark.visible = reach >= 1.0
		if _spark.visible:
			var camera := get_viewport().get_camera_3d()
			_spark.global_position = head
			if camera:
				_spark.global_basis = camera.global_basis
			(_spark.material_override as ShaderMaterial).set_shader_parameter("power", bright)


## The bolt that falls, with the light it throws on the ground.
class Stroke extends Node3D:
	const LIFE := 0.5

	var world: World
	var radius := 2.6
	var seed_from := 0
	var _age := 0.0
	var _materials: Array[ShaderMaterial] = []
	var _lamp: OmniLight3D

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_from
		var side := Me.across(self, global_position)
		var top := Vector3(rng.randf_range(-5.0, 5.0), Me.SKY, rng.randf_range(-5.0, 5.0))
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var points := Me.jagged(rng, top, Vector3.ZERO, 12, 1.0)
		Me.ribbon(mesh, points, 0.55, 1.0, side)
		# Two forks leave it on the way down.
		for k: int in [4, 8]:
			var from: Vector3 = points[k]
			var away := side * (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(1.5, 3.0)
			Me.ribbon(mesh, Me.jagged(rng, from, from + away + Vector3.DOWN * rng.randf_range(2.0, 4.0), 5, 0.4),
				0.2, 0.6, side)
		mesh.surface_end()
		_add(mesh, 0.0, Transform3D.IDENTITY)
		var pool := QuadMesh.new()
		pool.size = Vector2.ONE * radius * 2.4
		_add(pool, 1.0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.08, 0.0)))
		_lamp = OmniLight3D.new()
		_lamp.light_color = Me.COLOR
		_lamp.omni_range = radius * 4.0
		_lamp.light_specular = 0.0
		_lamp.position = Vector3(0.0, 2.0, 0.0)
		add_child(_lamp)
		_light()

	func _add(mesh: Mesh, halo: float, at: Transform3D) -> void:
		var look := Me.material(halo)
		_materials.append(look)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = look
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = at
		add_child(mi)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		_light()

	func _light() -> void:
		# With flashes off: no flicker and no light on the land, the stroke shows faintly and fades.
		var flashes: bool = Settings.values.flashes
		var now := LightningStroke.beat(_age) if flashes else Access.FAINT * (1.0 - _age / LIFE)
		for m in _materials:
			m.set_shader_parameter("power", now)
		_lamp.light_energy = 4.0 * now if flashes else 0.0
		_lamp.visible = flashes and now > 0.01
