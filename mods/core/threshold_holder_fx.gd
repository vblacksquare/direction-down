extends RefCounted
## What is seen of the Holder's attacks (threshold_holder.gd): its chains, the stumps that shelter from the pull, the
## points of darkness, the wave of the lash, the blocks that fly by, the dust drawn north. Looks only.

const TreantFx := preload("treant_fx.gd")
const Hole := preload("threshold_hole.gd")

const STONE := Color(0.27, 0.27, 0.29)
const DUST := Color(0.36, 0.35, 0.38, 0.55)
const AMBER := Color(1.0, 0.6, 0.2)
## How far north of its point it stands before the fight, metres: the point itself stays free.
const STANDS_OFF := 7.0


static func draw_solid(ctx: Dictionary, _dir: String) -> void:
	var data: Dictionary = ctx.solid.data
	if data.has("holder_stump"):
		ctx.cancel = true
		(ctx.node as Node3D).add_child(stump(ctx.solid.size, int(data.get("n", 0))))
	elif str(data.get("sleeper", "")) == "threshold_holder" or data.has("holder_remnant"):
		ctx.cancel = true


## The stump of a broken pier: uneven, flat enough on top to stand on, as big as the box that stops bodies.
static func stump(size: Vector3, which: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = which * 977 + 13
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 9
	var half := size * 0.5
	var low: Array[Vector3] = []
	var mid: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in sides:
		var a := TAU * i / sides
		var round_ := Vector2(cos(a), sin(a))
		# out to the sides of the box, a little less here and there
		var out := round_ / maxf(absf(round_.x), absf(round_.y))
		low.append(Vector3(out.x * half.x * 1.08, -half.y, out.y * half.z * 1.08))
		var k := rng.randf_range(0.86, 1.02)
		mid.append(Vector3(out.x * half.x * k, rng.randf_range(-0.3, 0.6), out.y * half.z * k))
		var j := rng.randf_range(0.66, 0.92)
		top.append(Vector3(out.x * half.x * j, half.y - rng.randf_range(0.0, 0.7), out.y * half.z * j))
	var face := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var normal := (c - a).cross(b - a).normalized()
		for p: Vector3 in [a, b, c]:
			tool.set_normal(normal)
			tool.add_vertex(p)
	for i in sides:
		var n := (i + 1) % sides
		face.call(low[i], low[n], mid[n])
		face.call(low[i], mid[n], mid[i])
		face.call(mid[i], mid[n], top[n])
		face.call(mid[i], top[n], top[i])
		face.call(top[i], top[n], Vector3(0.0, half.y - 0.25, 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = tool.commit()
	mi.material_override = Palette.toon(STONE)
	return mi


static func waking(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var later := _later(node)
	for i in 10:
		later.after(0.4 * i, func() -> void:
			_dust(world, at + Vector3(0.0, 0.0, -STANDS_OFF * (1.0 - i / 10.0)), 3.0 + i * 0.5, 8)
			TreantFx._shake(world, at, 0.2 + i * 0.05, 80.0))


static func arrived(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 36)
	TreantFx._shake(world, at, 1.0, TreantFx.FELT)


static func swept(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var reach: float = data.reach
	var half := deg_to_rad(float(data.angle))
	for i in 9:
		var a := float(data.yaw) + lerpf(-half, half, i / 8.0)
		var p := at + Vector3(-sin(a), 0.0, -cos(a)) * reach * 0.7
		_dust(world, p, 3.0, 6)
	TreantFx._shake(world, at, 0.8, 45.0)


static func palmed(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 24)
	Sfx.play_at("holder_stone", at)
	TreantFx._shake(world, at, 1.0, 45.0)


static func lash_marks(_telegraph: Dictionary, _node: Node3D) -> void:
	pass


static func lashing(world: World, data: Dictionary, _node: Node3D) -> void:
	Sfx.play_at("holder_chain", data.points[0])
	TreantFx._shake(world, data.points[0], 0.3, 50.0)


static func lashed(world: World, data: Dictionary) -> void:
	var wave := Lash.new()
	wave.setup(world, data)
	world.fx_root().add_child(wave)


static func pressing(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var orb := _orb(0.4)
	orb.position = at + Vector3(0.0, 1.6, 0.0)
	node.add_child(orb)
	orb.scale = Vector3.ONE * 0.1
	orb.create_tween().tween_property(orb, "scale", Vector3.ONE, float(data.windup))
	_dust(world, at, 1.5, 6)


static func well(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var dark := Well.new()
	dark.setup(world, at, float(data.windup), _orb(1.1))
	node.add_child(dark)
	Sfx.play_at("holder_dark", at)


static func well_falls(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 24)
	Sfx.play_at("holder_stone", at)
	TreantFx._shake(world, at, 0.9, 40.0)


static func hauling(world: World, data: Dictionary, node: Node3D) -> void:
	Sfx.play_at("holder_chain", data.points[0])
	var rings := Countdown.new()
	rings.setup(world, float(data.windup))
	node.add_child(rings)


static func hauled(world: World, data: Dictionary) -> void:
	Sfx.play_at("holder_chain", data.points[0])
	Sfx.play_at("holder_stone", data.points[0])
	var p: Player = world.local_player
	if p:
		TreantFx._shake(world, p.position, 1.0, 10.0)
		_stream(world, p.position, 60)


static func letting_go(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var later := _later(node)
	for i in 6:
		later.after(0.33 * i, func() -> void:
			Sfx.play_at("holder_chain", at)
			TreantFx._shake(world, at, 0.3 + i * 0.1, 80.0))


## One step of the pull: the dust of the deck streams north, thicker the harder it pulls.
static func pulling(world: World, data: Dictionary, node: Node3D) -> void:
	var current: Array = data.get("current", [2.0, 0.0])
	var strength := float(current[0])
	Hole.pull(1.0, float(data.windup) + 0.5)
	var later := _later(node)
	var each := func() -> void:
		var p: Player = world.local_player
		if p:
			_stream(world, p.position, int(3.0 + strength * 2.0))
	for i in int(float(data.windup) / 0.1):
		later.after(0.1 * i, each)


static func block(world: World, data: Dictionary, node: Node3D) -> void:
	var flying := Block.new()
	flying.setup(data.points[0], float(data.length), float(data.windup),
		stump(Vector3(3.4, 1.5, 2.6), int(data.points[0].x * 7.0)))
	node.add_child(flying)


static func blocked(world: World, data: Dictionary) -> void:
	var from: Vector3 = data.points[0]
	for i in 8:
		_dust(world, from + Vector3(0.0, 0.0, -float(data.length) * (i + 0.5) / 8.0), 2.2, 5)
	Sfx.play_at("holder_stone", from + Vector3(0.0, 0.0, -float(data.length) * 0.5))


static func caught(world: World, data: Dictionary, _node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	Sfx.play_at("holder_chain", at, 4.0)
	_burst(world, at, 6.0, 24)
	TreantFx._shake(world, at, 1.0, 60.0)


static func hauling_back(world: World, data: Dictionary, _node: Node3D) -> void:
	Sfx.play_at("holder_chain", data.points[0], 3.0)
	TreantFx._shake(world, data.points[0], 0.5, 60.0)


static func hauled_back(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	_burst(world, at, float(data.radius), 36)
	TreantFx._shake(world, at, 1.0, TreantFx.FELT)


static func dies(_world: World, _death: Dictionary) -> bool:
	return false


# --- Helpers ------------------------------------------------------------------

static func _later(node: Node3D) -> TreantFx.Later:
	var later := TreantFx.Later.new()
	node.add_child(later)
	return later


static func _dust(world: World, at: Vector3, radius: float, count: int) -> void:
	var motes := FxMotes.of(world.fx_root())
	for k in FxMotes.some(float(count), at):
		var a := randf() * TAU
		var p := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.2, radius)
		motes.puff(p + Vector3(0.0, 0.3, 0.0), Vector3(cos(a), randf_range(0.3, 1.2), sin(a)) * 1.6, DUST,
			randf_range(0.8, 1.6), randf_range(0.5, 1.2), 2.4)


static func _burst(world: World, at: Vector3, radius: float, count: int) -> void:
	_dust(world, at, radius * 0.8, count)
	world.leave_mark("crater", at, Vector2.ONE * radius)


## Grit and dust running north past a point.
static func _stream(world: World, around: Vector3, count: int) -> void:
	var motes := FxMotes.of(world.fx_root())
	for k in FxMotes.some(float(count), around):
		var from := around + Vector3(randf_range(-14.0, 14.0), randf_range(0.1, 3.5), randf_range(-4.0, 16.0))
		motes.spark(from, Vector3(0.0, randf_range(-0.2, 0.4), -randf_range(9.0, 18.0)), Color(0.7, 0.66, 0.62, 0.7),
			0.7, 0.05, 0.03, 0.0, 0.0)


## A sphere of perfect black with a thin ring of amber light round it.
static func _orb(radius: float) -> Node3D:
	var root := Node3D.new()
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	ball.mesh = sphere
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	ball.material_override = black
	root.add_child(ball)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 1.18
	torus.outer_radius = radius * 1.32
	rim.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = AMBER
	rim.material_override = glow
	rim.rotation = Vector3(1.25, 0.0, 0.25)
	root.add_child(rim)
	return root


## A point of darkness that stands, grows heavier and falls in on itself.
class Well extends Node3D:
	var _world: World
	var _time := 0.0
	var _lasts := 8.0
	var _orb: Node3D
	var _dusted := 0.0

	func setup(world: World, at: Vector3, lasts: float, orb: Node3D) -> void:
		_world = world
		_lasts = lasts
		position = at + Vector3(0.0, 1.6, 0.0)
		_orb = orb
		add_child(_orb)

	func _process(delta: float) -> void:
		_time += delta
		var left := _lasts - _time
		var swell := minf(_time * 3.0, 1.0) * (1.0 + 0.3 * clampf(1.0 - left / 1.5, 0.0, 1.0))
		if left < 0.25:
			swell *= maxf(left / 0.25, 0.05)
		_orb.scale = Vector3.ONE * swell
		_orb.rotate_y(delta * 2.5)
		_dusted -= delta
		if _dusted <= 0.0:
			_dusted = 0.08
			var motes := FxMotes.of(_world.fx_root())
			for k in FxMotes.some(4.0, position):
				var a := randf() * TAU
				var far := randf_range(3.0, 13.0)
				var from := position + Vector3(cos(a) * far, randf_range(-1.4, 1.0), sin(a) * far)
				motes.spark(from, (position - from) * 1.4, Color(0.75, 0.55, 0.35, 0.8), 0.7, 0.07, 0.03, 0.0, 0.0)


## The wave of the lash: a low crest of broken deck running out along its lane.
class Lash extends Node3D:
	const SPEED := 34.0

	var _world: World
	var _from: Vector3
	var _ahead: Vector3
	var _length := 45.0
	var _width := 6.0
	var _front := 3.0
	var _dusted := 0.0
	var _crest: MeshInstance3D

	func setup(world: World, data: Dictionary) -> void:
		_world = world
		_from = data.points[0]
		var yaw: float = data.yaw
		_ahead = Vector3(-sin(yaw), 0.0, -cos(yaw))
		_length = data.length
		_width = data.width
		_crest = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(_width, 0.8, 1.4)
		_crest.mesh = box
		_crest.material_override = Palette.toon(Color(0.22, 0.2, 0.2))
		_crest.rotation.y = yaw
		add_child(_crest)

	func _process(delta: float) -> void:
		_front += SPEED * delta
		if _front > _length:
			queue_free()
			return
		var at := _from + _ahead * _front
		at.y = _world.level.height_at(at.x, at.z)
		_crest.position = at + Vector3(0.0, 0.25, 0.0)
		_dusted -= delta
		if _dusted <= 0.0:
			_dusted = 0.03
			var motes := FxMotes.of(_world.fx_root())
			var side := Vector3(-_ahead.z, 0.0, _ahead.x)
			for k in FxMotes.some(5.0, at):
				motes.puff(at + side * randf_range(-_width, _width) * 0.5, Vector3(0.0, randf_range(1.0, 3.0), 0.0),
					Color(0.36, 0.35, 0.38, 0.55), 0.8, 0.5, 2.0)


## Rings under every hero as the chain goes taut: when they close, the deck jolts.
class Countdown extends Node3D:
	var _world: World
	var _time := 0.0
	var _lasts := 1.8
	var _rings: Array[MeshInstance3D] = []

	func setup(world: World, lasts: float) -> void:
		_world = world
		_lasts = lasts

	func _process(delta: float) -> void:
		_time += delta
		var p: Player = _world.local_player
		if p == null:
			return
		if _rings.is_empty():
			for i in 2:
				var ring := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.92
				torus.outer_radius = 1.0
				ring.mesh = torus
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.albedo_color = Palette.DANGER
				ring.material_override = mat
				add_child(ring)
				_rings.append(ring)
		var at := p.position
		at.y = _world.level.height_at(at.x, at.z) + 0.15
		var k := clampf(_time / _lasts, 0.0, 1.0)
		_rings[0].position = at
		_rings[0].scale = Vector3.ONE * lerpf(4.0, 1.0, k)
		_rings[1].position = at


## A block of the station torn loose, tumbling north low over the deck along its lane.
class Block extends Node3D:
	var _from: Vector3
	var _length := 44.0
	var _lasts := 1.6
	var _time := 0.0
	var _block: MeshInstance3D

	func setup(from: Vector3, length: float, windup: float, body: MeshInstance3D) -> void:
		_from = from
		_length = length
		_lasts = windup
		_block = body
		_block.visible = false
		add_child(_block)

	func _process(delta: float) -> void:
		_time += delta
		# It is over the middle of the lane as the blow lands, and gone north soon after.
		var k := (_time - (_lasts - 0.45)) / 0.9
		_block.visible = k >= 0.0 and k <= 1.6
		if not _block.visible:
			return
		_block.position = _from + Vector3(0.0, 1.2 + 0.25 * sin(k * 9.0), -_length * k)
		_block.rotation = Vector3(-k * 5.0, k * 1.4, k * 0.7)
