extends RefCounted
## Client: what the Salt Colossus (salt_colossus.gd) does to the crust, drawn: salt breaking up through it, the ring it
## rolls out, the dust of its blows. Looks only, and nothing here is the danger colour: the telegraphs alone are.

const Me := preload("salt_colossus_fx.gd")

const SALT := Color(0.78, 0.74, 0.66)
const SALT_DARK := Color(0.58, 0.54, 0.47)
const DUST := Color(0.93, 0.9, 0.84)
const IRON := Color(0.21, 0.17, 0.16)
## The brine: wet salt, grey and a little brown, nothing that shines.
const BRINE := Color(0.5, 0.49, 0.44)
const FOAM := Color(0.86, 0.85, 0.8)
## Where the right ring of the model is from the middle of its feet, metres for one of the size it is in the game: the
## torrent leaves through it.
const MOUTH := Vector3(3.0, 15.0, -1.2)

## Seconds salt stands broken up through the crust, and takes to sink back.
const STAND := 0.9
const SINK := 0.5
## Seconds a ring takes to roll down its lane, and how far ahead of its feet it is caught, metres for the usual size.
const ROLL_TIME := 0.55
const CAUGHT := 1.6

## One of each for all the match.
static var _shards: ArrayMesh
static var _ring: TorusMesh


# --- What the server and the looks both go by: what is shown is what is hit ----------------------------------------------

## The walls that stand: the solids of the level that are its.
static func walls(world: World) -> Array:
	return world.solids.list.values().filter(func(s: Dictionary) -> bool: return (s.data as Dictionary).has("salt_wall"))


## How far round the torrent of the telegraph `t` has gone `gone` seconds after the sluice opened, radians.
static func swept(t: Dictionary, gone: float) -> float:
	return clampf(gone / float(t.values.sweep), 0.0, 1.0) * TAU


## Where the returning ring is, `share` of the way home: x to the right of the lane, y ahead of the boss. `near` metres
## ahead for one of the usual size it is caught.
static func bow_at(t: Dictionary, share: float, near: float) -> Vector2:
	var bend := float(t.values.get("bend", 0.0))
	return Vector2(2.0 * share * (1.0 - share) * bend, lerpf(float(t.length), near * float(t.get("size", 1.0)), share))


static func register(api: ModApi) -> void:
	api.vfx({"id": "salt_wall_break", "color": SALT, "play": _wall_breaks})
	api.on("solid.draw", _draw_wall)


static func _ground(world: World, at: Vector3) -> Vector3:
	at.y = world.level.height_at(at.x, at.z)
	return at


static func _piece(mesh: Mesh, color: Color) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = Palette.toon(color)
	return out


## A chipped crystal of salt: a crooked five-sided foot under a tip set off its middle, one tall and one low beside it.
## A metre high and flat faced, so that it takes the light as the model does.
static func shard() -> ArrayMesh:
	if _shards:
		return _shards
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [middle of the foot, its radius, height]
	for crystal: Array in [[Vector3.ZERO, 0.24, 1.0], [Vector3(0.22, 0.0, 0.1), 0.15, 0.55],
			[Vector3(-0.14, 0.0, -0.2), 0.13, 0.36]]:
		var middle: Vector3 = crystal[0]
		var radius: float = crystal[1]
		var tall: float = crystal[2]
		var foot: Array[Vector3] = []
		var waist: Array[Vector3] = []
		for i in 5:
			var turn := TAU * i / 5.0 + rng.randf_range(-0.25, 0.25)
			var out := Vector3(cos(turn), 0.0, sin(turn)) * radius * rng.randf_range(0.75, 1.25)
			foot.append(middle + out)
			waist.append(middle + out * 0.8 + Vector3(0.0, tall * rng.randf_range(0.45, 0.72), 0.0))
		var tip := middle + Vector3(rng.randf_range(-0.6, 0.6) * radius, tall, rng.randf_range(-0.6, 0.6) * radius)
		for i in 5:
			var j := (i + 1) % 5
			_face(st, foot[i], foot[j], waist[j])
			_face(st, foot[i], waist[j], waist[i])
			_face(st, waist[i], waist[j], tip)
	_shards = st.commit()
	return _shards


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	for p: Vector3 in [a, b, c]:
		st.add_vertex(p)


## `count` blades of salt thrown up round `at`, within `radius`, up to `tall` high.
static func spikes(world: World, at: Vector3, radius: float, count: int, tall: float) -> void:
	var root := world.fx_root()
	for i in count:
		var turn := TAU * (i + randf() * 0.6) / count
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var spot := _ground(world, at + out * radius * randf_range(0.2, 0.95))
		var height := tall * randf_range(0.5, 1.0)
		var spike := _piece(shard(), SALT_DARK if i % 3 == 0 else SALT)
		root.add_child(spike)
		spike.position = spot - Vector3(0.0, height, 0.0)
		# Leaning away from where the blow fell.
		spike.basis = (Basis(Vector3(out.z, 0.0, -out.x).normalized(), randf_range(0.2, 0.55)) * Basis(Vector3.UP, randf() * TAU))
		spike.scale = Vector3(height, height, height) * Vector3(0.9, 1.0, 0.9)
		var tween := spike.create_tween()
		tween.tween_property(spike, "position:y", spot.y - 0.08, 0.09)
		tween.tween_interval(STAND)
		tween.tween_property(spike, "position:y", spot.y - height * 1.1, SINK)
		tween.tween_callback(spike.queue_free)


static func _burst(world: World, at: Vector3, radius: float, yaw: float) -> void:
	at = _ground(world, at)
	Fx.show("shockwave", world.fx_root(), {"position": at, "radius": radius, "color": DUST})
	world.leave_mark("crater", at, Vector2.ONE * radius, yaw)
	GroundMarks.press(at, radius * 0.8)


## A blade has come down: the crust breaks where it was marked.
static func stab(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.radius)
	_burst(world, at, radius, float(telegraph.yaw))
	spikes(world, at, radius, 8, radius * 0.5)


static func arrival(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.radius)
	_burst(world, at, radius, float(telegraph.yaw))
	spikes(world, at, radius, 18, 2.6)


## The ring of brine as it runs: salt breaking up through the crust all along it, and gone behind it.
static func brine_wave(world: World, _telegraph: Dictionary) -> GroundWave:
	var out := Brine.new()
	out.world = world
	return out


static func brine(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.radius)
	_burst(world, at, radius, float(telegraph.yaw))
	spikes(world, at, radius * 0.8, 10, 2.4)


static func swing(world: World, telegraph: Dictionary) -> void:
	var at: Vector3 = telegraph.points[0]
	var radius := float(telegraph.radius)
	Fx.show("shockwave", world.fx_root(), {"position": _ground(world, at), "radius": radius, "color": DUST})
	GroundMarks.press(at, radius * 0.5)


## The ring of its shoulder, stood on its edge, with studs round it so that it is seen to turn: [what is moved about, what
## is turned as it rolls].
static func _wheel(size: float) -> Array:
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.72
		_ring.outer_radius = 1.32
		_ring.rings = 20
		_ring.ring_segments = 8
	var cart := Node3D.new()
	# It rolls a little aslant, so that its hole is seen from the far end of the lane too.
	var lean := Node3D.new()
	lean.rotation.y = 0.42
	cart.add_child(lean)
	var wheel := Node3D.new()
	lean.add_child(wheel)
	# Paler than the boss's own iron, so that it shows against the night it rolls under.
	var ring := _piece(_ring, SALT_DARK)
	# Stood on its edge, facing the way it rolls.
	ring.rotation.z = PI * 0.5
	ring.scale = Vector3.ONE * size
	wheel.add_child(ring)
	for i in 5:
		var stud := _piece(_stud(), SALT)
		stud.position = Vector3(0.0, sin(TAU * i / 5.0), cos(TAU * i / 5.0)) * 1.02 * size
		stud.scale = Vector3(0.75, 0.3, 0.3) * size
		wheel.add_child(stud)
	return [cart, wheel]


## The ring it has let go rolls down the lane and breaks the crust at its end, where it turns round.
static func roll(world: World, telegraph: Dictionary) -> void:
	var size := float(telegraph.get("size", 1.0))
	var yaw := float(telegraph.yaw)
	var ahead := PlayerMotor.aim_dir(yaw, 0.0)
	var from: Vector3 = telegraph.points[0]
	var near := from + ahead * 2.0 * size
	var far := from + ahead * float(telegraph.length)
	var radius := 1.32 * size
	var made := _wheel(size)
	var cart: Node3D = made[0]
	var wheel: Node3D = made[1]
	world.fx_root().add_child(cart)
	cart.rotation.y = yaw
	cart.position = _ground(world, near) + Vector3(0.0, radius, 0.0)
	var long := near.distance_to(far)
	var tween := cart.create_tween()
	tween.tween_method(func(share: float) -> void:
		var at := near.lerp(far, share)
		cart.position = _ground(world, at) + Vector3(0.0, radius, 0.0)
		wheel.rotation.x = -long * share / radius, 0.0, 1.0, ROLL_TIME)
	tween.tween_callback(func() -> void:
		spikes(world, far, 1.8 * size, 8, 2.0)
		Fx.show("shockwave", world.fx_root(), {"position": _ground(world, far), "radius": 2.2 * size, "color": DUST})
		cart.queue_free())
	world.leave_mark("crater", _ground(world, near.lerp(far, 0.5)), Vector2(1.0, long * 0.5) * size, yaw)


## The lane back is shown: the ring stands spinning where it turns round, throwing up salt.
static func turning(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var size := float(telegraph.get("size", 1.0))
	var far: Vector3 = (telegraph.points[0] as Vector3) + PlayerMotor.aim_dir(float(telegraph.yaw), 0.0) * float(telegraph.length)
	var made := _wheel(size)
	var cart: Node3D = made[0]
	var wheel: Node3D = made[1]
	node.add_child(cart)
	cart.rotation.y = float(telegraph.yaw)
	cart.position = _ground(world, far) + Vector3(0.0, 1.32 * size, 0.0)
	cart.visible = false
	var tween := cart.create_tween()
	# (The ring that went out is still on its way for this long.)
	tween.tween_interval(ROLL_TIME)
	tween.tween_callback(cart.show)
	tween.tween_property(wheel, "rotation:x", TAU * 3.0, maxf(float(telegraph.windup) - ROLL_TIME, 0.1)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## ... and it comes home along its bow.
static func roll_back(world: World, telegraph: Dictionary) -> void:
	var size := float(telegraph.get("size", 1.0))
	var turn := Basis(Vector3.UP, float(telegraph.yaw))
	var from: Vector3 = telegraph.points[0]
	var radius := 1.32 * size
	var made := _wheel(size)
	var cart: Node3D = made[0]
	var wheel: Node3D = made[1]
	world.fx_root().add_child(cart)
	var at := func(share: float) -> Vector3:
		var p := bow_at(telegraph, share, CAUGHT)
		return _ground(world, from + turn * Vector3(p.x, 0.0, -p.y)) + Vector3(0.0, radius, 0.0)
	cart.position = at.call(0.0)
	var tween := cart.create_tween()
	tween.tween_method(func(share: float) -> void:
		var here: Vector3 = at.call(share)
		var next: Vector3 = at.call(minf(share + 0.05, 1.05))
		cart.position = here
		cart.rotation.y = atan2(here.x - next.x, here.z - next.z)
		wheel.rotation.x = -share * 24.0
		if randf() < 0.6:
			FxMotes.of(world.fx_root()).puff(here - Vector3(0.0, radius - 0.3, 0.0), Vector3(0.0, 0.8, 0.0),
				Color(DUST, 0.55), 0.8, 0.8, 2.4), 0.0, 1.0, ROLL_TIME)
	tween.tween_callback(cart.queue_free)


static var _cube: BoxMesh


static func _stud() -> BoxMesh:
	if _cube == null:
		_cube = BoxMesh.new()
	return _cube


# --- The walls ----------------------------------------------------------------------------------------------------------

## Brine wells up where a wall is about to stand: dark and wet, spreading, with salt beginning to prick through.
static func pooling(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var at: Vector3 = telegraph.points[0]
	var yaw := float(telegraph.yaw)
	var seconds := float(telegraph.windup)
	var wide := float(telegraph.values.width)
	var side := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var motes := FxMotes.of(world.fx_root())
	for i in 9:
		var spot := _ground(world, at + side * wide * (i / 8.0 - 0.5))
		var crystal := _piece(shard(), SALT if i % 2 == 0 else BRINE)
		node.add_child(crystal)
		crystal.position = spot - Vector3(0.0, 0.2, 0.0)
		crystal.basis = Basis(Vector3.UP, i * 1.7)
		crystal.scale = Vector3(0.1, 0.1, 0.1)
		crystal.create_tween().tween_property(crystal, "scale", Vector3(1.4, 0.9, 1.4), seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		motes.puff(spot + Vector3(0.0, 0.2, 0.0), Vector3(0.0, 0.5, 0.0), Color(BRINE, 0.6), seconds, 0.6, 2.0, 2.0, 0.2,
			0.0, randf() * 0.4)


## Hook "solid.draw": a wall of salt, grown up out of the crust: a thick rough foot and crystals standing on it in two
## crowded rows, never two walls alike.
static func _draw_wall(ctx: Dictionary) -> void:
	var solid: Dictionary = ctx.solid
	if not (solid.data as Dictionary).has("salt_wall"):
		return
	ctx.cancel = true
	var node: Node3D = ctx.node
	var size: Vector3 = solid.size
	var rng := RandomNumberGenerator.new()
	rng.seed = int(solid.id) + 1
	var root := Node3D.new()
	node.add_child(root)
	var floor_y := -size.y * 0.5
	# The foot, in crooked blocks: it is solid where the box is.
	for i in 5:
		var block := _piece(_stud(), BRINE if i % 2 == 0 else SALT_DARK)
		var wide := size.x / 5.0
		var tall := rng.randf_range(0.5, 0.68) * size.y
		block.position = Vector3(-size.x * 0.5 + wide * (i + 0.5), floor_y + tall * 0.5, rng.randf_range(-0.08, 0.08))
		block.scale = Vector3(wide * 1.08, tall, size.z * rng.randf_range(0.7, 0.95))
		block.rotation.z = rng.randf_range(-0.06, 0.06)
		block.rotation.y = rng.randf_range(-0.12, 0.12)
		root.add_child(block)
	for i in 14:
		var spike := _piece(shard(), SALT_DARK if i % 4 == 0 else SALT)
		var x := -size.x * 0.5 + size.x * (i % 7 + 0.5 + rng.randf_range(-0.25, 0.25)) / 7.0
		var z := size.z * (0.22 if i < 7 else -0.22) + rng.randf_range(-0.1, 0.1)
		var tall := rng.randf_range(0.65, 1.12) * size.y * (1.0 if i < 7 else 0.85)
		spike.position = Vector3(x, floor_y, z)
		spike.basis = (Basis(Vector3.BACK, rng.randf_range(-0.14, 0.14)) * Basis(Vector3.UP, rng.randf() * TAU)) \
			.scaled_local(Vector3(2.3, tall, 2.3))
		root.add_child(spike)
	root.position.y = -size.y
	root.create_tween().tween_property(root, "position:y", 0.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var world: World = ctx.world
	var at: Vector3 = solid.center
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(10.0, at):
		var p := at + Basis(Vector3.UP, float(solid.yaw)) * Vector3(rng.randf_range(-0.5, 0.5) * size.x, floor_y + 0.3, 0.0)
		motes.puff(p, Vector3(rng.randf_range(-2.0, 2.0), 1.5, rng.randf_range(-2.0, 2.0)), Color(DUST, 0.6), 1.2, 0.8, 2.6)


## A wall gives way: it falls apart in lumps and a cloud of salt. args: position (its foot), yaw.
static func _wall_breaks(parent: Node3D, args: Dictionary) -> Node:
	var at: Vector3 = args.get("position", Vector3.ZERO)
	var side := Basis(Vector3.UP, float(args.get("yaw", 0.0))) * Vector3.RIGHT
	var motes := FxMotes.of(parent)
	for i in FxMotes.some(26.0, at):
		var p := at + side * randf_range(-3.0, 3.0) + Vector3(0.0, randf_range(0.3, 2.8), 0.0)
		var lump := randf_range(0.2, 0.7)
		motes.bit(p, Vector3(randf_range(-4.0, 4.0), randf_range(1.0, 6.0), randf_range(-4.0, 4.0)),
			SALT if i % 3 else SALT_DARK, Vector3(lump, lump * 0.7, lump * 0.8), randf_range(1.2, 2.2), at.y)
	for i in FxMotes.some(12.0, at):
		motes.puff(at + side * randf_range(-3.0, 3.0) + Vector3(0.0, randf_range(0.4, 1.8), 0.0),
			Vector3(randf_range(-1.5, 1.5), randf_range(0.2, 1.2), randf_range(-1.5, 1.5)), Color(DUST, 0.65), 1.6, 1.4, 3.6)
	return null


# --- The sluice ---------------------------------------------------------------------------------------------------------

## What the sluice is about to do, drawn under its telegraph: the whole floor faintly red round it, but for the ground
## between its legs and behind every wall, and the red front the torrent comes round with.
static func field(telegraph: Dictionary, node: Node3D) -> void:
	var view := node.get_parent()
	if view == null or view.get("world") == null:
		return
	var out := Field.new()
	out.world = view.world
	out.data = telegraph
	node.add_child(out)


## The torrent: brine out of the empty ring, falling to the crust and rushing out over it, round with the boss.
static func torrent(world: World, telegraph: Dictionary) -> void:
	var out := Torrent.new()
	out.world = world
	out.data = telegraph
	world.fx_root().add_child(out)


## It goes down: salt breaks up round it as it falls. Its own death clip plays besides.
static func fall(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var size := float(death.scale)
	# The world's own tween: it goes with the match, where a timer of the tree would outlive it.
	var wait := world.create_tween()
	wait.tween_interval(3.3)
	wait.tween_callback(func() -> void:
		if world.fx_root() != null:
			spikes(world, at + PlayerMotor.aim_dir(float(death.yaw), 0.0) * 3.0 * size, 6.0 * size, 16, 2.8))
	return false


class Brine extends GroundWave:
	## Metres of the ring to one crystal, and how many it has at most.
	const APART := 1.25
	const MOST := 160

	var world: World
	var _crest: MultiMeshInstance3D

	func run(seconds: float) -> void:
		var r := EnemyAttacks.wave_radius(_data, seconds)
		var half := float(_data.width) * 0.5
		var tall: float = _data.height if float(_data.height) > 0.0 else 1.0
		# The danger itself, flat and faint, with a hard edge in front; the salt on it shows how high to jump.
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
		_band(maxf(r - half - TAIL, 0.0), r - half, 0.05, 0.05, 0.0, 0.14)
		_band(r - half, r + half * 0.6, 0.06, 0.06, 0.14, 0.34)
		_band(r + half * 0.6, r + half, 0.09, 0.09, 0.9, 0.65)
		_end()
		if _crest == null:
			_grow()
		var many := mini(int(TAU * r / APART), MOST)
		_crest.multimesh.visible_instance_count = many
		var middle: Vector3 = _data.points[0]
		for i in many:
			# Each crystal comes up and breaks down again as the ring passes, never two alike.
			var turn := TAU * i / many + sin(i * 12.9) * 0.6 / maxf(r, 1.0)
			var out := Vector3(sin(turn), 0.0, cos(turn))
			var p := middle + out * (r + sin(i * 4.1) * half * 0.55)
			p.y = world.level.height_at(p.x, p.z)
			var high := tall * (0.55 + 0.75 * absf(sin(r * 1.3 + i * 2.4)))
			if not EnemyAttacks.wave_reaches(_data, p.y):
				high = 0.0
			var lean := Basis(Vector3(out.z, 0.0, -out.x), 0.4) * Basis(Vector3.UP, i * 1.7)
			_crest.multimesh.set_instance_transform(i, Transform3D(lean.scaled(Vector3.ONE * high), p))

	func _grow() -> void:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Me.shard()
		many.instance_count = MOST
		_crest = MultiMeshInstance3D.new()
		_crest.multimesh = many
		_crest.material_override = Palette.toon(Me.SALT)
		add_child(_crest)



class Field extends Node3D:
	## Metres of ground to one step of what is draped over it, radians of a turn to one, seconds between looks for walls.
	const STEP := 3.0
	const TURN := PI / 32.0
	const LOOK := 0.2
	## Radians of the red front, behind the way it goes.
	const FRONT := 0.22

	var world: World
	var data: Dictionary
	var _gone := 0.0
	var _next := 0.0
	var _shown := ""
	var _shade: Node3D
	var _front: MeshInstance3D

	func _ready() -> void:
		var from: Vector3 = data.points[0]
		var inner := float(data.values.inner)
		var far := float(data.values.far)
		add_child(_ring(from, inner, far, -PI, PI, Palette.DANGER, 0.1))
		add_child(_ring(from, inner - 0.5, inner, -PI, PI, Palette.DANGER, 0.7))
		add_child(_ring(from, far - 0.6, far, -PI, PI, Palette.DANGER, 0.6))
		_front = _ring(from, inner, far, 0.0, FRONT, Palette.DANGER, 0.45)
		add_child(_front)
		_shade = Node3D.new()
		add_child(_shade)
		_process(0.0)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_gone += delta
		var from: Vector3 = data.points[0]
		var way := float(data.values.way)
		var yaw := float(data.yaw) + way * Me.swept(data, _gone - float(data.windup))
		# The front is built once, from the way it starts, and turned about its middle; before it moves it beats.
		var turn := Basis(Vector3.UP, yaw - (0.0 if way > 0.0 else -FRONT))
		_front.transform = Transform3D(turn, from - turn * from)
		_front.visible = _gone >= float(data.windup) or fmod(_gone, 0.5) < 0.34
		_next -= delta
		if _next > 0.0:
			return
		_next = LOOK
		var standing := Me.walls(world)
		var now := str(standing.map(func(s: Dictionary) -> int: return s.id))
		if now == _shown:
			return
		_shown = now
		for child in _shade.get_children():
			child.queue_free()
		for wall: Dictionary in standing:
			_shadow(wall)

	## The ground behind a wall, seen from the boss, in the warm of what is safe.
	func _shadow(wall: Dictionary) -> void:
		var from: Vector3 = data.points[0]
		var center: Vector3 = wall.center
		var side := Basis(Vector3.UP, float(wall.yaw)) * Vector3.RIGHT * ((wall.size as Vector3).x * 0.5 + 0.3)
		var ends := [center - side, center + side]
		var far := float(data.values.far)
		var quad := func(u: float, v: float) -> Vector3:
			var near: Vector3 = (ends[0] as Vector3).lerp(ends[1], u)
			var out := Vector3(near.x - from.x, 0.0, near.z - from.z)
			var away := out.length()
			var p := from + out / maxf(away, 0.1) * lerpf(away + 0.6, maxf(far, away + 4.0), v)
			return _on(p)
		_shade.add_child(_grid(quad, 4, 12, BossView.SAFE_COLOR, 0.2, 0.1))

	func _ring(from: Vector3, inner: float, outer: float, a: float, b: float, color: Color, alpha: float) -> MeshInstance3D:
		var at := func(u: float, v: float) -> Vector3:
			var turn := lerpf(a, b, u)
			return _on(from + Vector3(-sin(turn), 0.0, -cos(turn)) * lerpf(inner, outer, v))
		return _grid(at, maxi(ceili((b - a) / TURN), 1), maxi(ceili((outer - inner) / STEP), 1), color, alpha, 0.05)

	func _on(p: Vector3) -> Vector3:
		return Vector3(p.x, world.level.height_at(p.x, p.z) + BossView.LIFT, p.z)

	## A sheet laid over the ground: `point` says where its corner (u, v) is, both 0..1.
	func _grid(point: Callable, nu: int, nv: int, color: Color, alpha: float, lift: float) -> MeshInstance3D:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in nu:
			for j in nv:
				var c: Array[Vector3] = []
				for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					c.append((point.call((i + k.x) / nu, (j + k.y) / nv) as Vector3) + Vector3(0.0, lift, 0.0))
				for index: int in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(c[index])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(color, alpha)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


class Torrent extends Node3D:
	## Metres out on the crust where the fall of it lands, the crests of foam it carries, and how fast it runs, m/s.
	const LANDS := 9.0
	const CRESTS := 26
	const RUSH := 34.0

	var world: World
	var data: Dictionary
	var _gone := 0.0
	var _crests: Array[MeshInstance3D] = []
	var _due := 0.0

	func _ready() -> void:
		position = data.points[0]
		# The fall of it, from the ring to the crust, and the flood running out: built facing -Z and turned with the boss.
		var far := float(data.values.far)
		var down := func(t: float) -> Vector3:
			var from := Me.MOUTH
			var to := Vector3(0.0, 0.3, -LANDS)
			var over := Vector3(from.x * 0.6, from.y * 0.95, -LANDS * 0.75)
			return from.lerp(over, t).lerp(over.lerp(to, t), t)
		add_child(_tube(down, 14, 1.5, 2.6, Me.BRINE))
		add_child(_tube(down, 14, 0.8, 1.4, Me.FOAM, Vector3(0.0, 0.9, 0.0)))
		var flood := func(t: float) -> Vector3:
			return Vector3(0.0, 0.25, -lerpf(LANDS - 1.0, far, t))
		add_child(_tube(flood, 10, 2.2, 3.4, Me.BRINE, Vector3.ZERO, 0.45))
		for i in CRESTS:
			var crest := Me._piece(Me.shard(), Me.FOAM if i % 3 else Me.SALT)
			add_child(crest)
			_crests.append(crest)
		_process(0.0)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_gone += delta
		var view: BossView = world.boss_view
		if _gone > float(data.active) + 0.05 or (view != null and _gone > 0.3 and not view.telegraphs.has(data.id)):
			queue_free()
			return
		var way := float(data.values.way)
		rotation.y = float(data.yaw) + way * Me.swept(data, _gone)
		var far := float(data.values.far)
		for i in _crests.size():
			var share := fposmod(float(i) / CRESTS + _gone * RUSH / (far - LANDS), 1.0)
			var crest := _crests[i]
			var z := lerpf(LANDS - 1.0, far, share)
			var x := sin(i * 7.3 + _gone * 9.0) * (1.0 + share * 1.8)
			crest.position = Vector3(x, -0.2, -z)
			crest.basis = (Basis(Vector3.RIGHT, -0.95) * Basis(Vector3.UP, i * 2.1)) \
				.scaled_local(Vector3(2.4, 0.9 + absf(sin(i * 3.1 + _gone * 13.0)) * 1.0, 2.4))
		_due -= delta
		if _due > 0.0:
			return
		_due = 0.035
		var motes := FxMotes.of(world.fx_root())
		var turn := Basis(Vector3.UP, rotation.y)
		var landing := position + turn * Vector3(0.0, 0.6, -LANDS)
		for i in FxMotes.some(2.0, landing):
			motes.puff(landing + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5)),
				turn * Vector3(randf_range(-6.0, 6.0), randf_range(2.0, 6.0), randf_range(-9.0, 2.0)), Color(Me.FOAM, 0.45),
				randf_range(0.5, 0.8), 1.0, 2.6)
		var out := position + turn * Vector3(0.0, 0.8, -randf_range(LANDS, far))
		for i in FxMotes.some(2.0, out):
			motes.puff(out + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)),
				turn * Vector3(randf_range(-3.0, 3.0), randf_range(1.0, 3.5), -12.0), Color(Me.DUST, 0.4),
				randf_range(0.4, 0.7), 1.0, 2.6)
			motes.bit(out, turn * Vector3(randf_range(-3.0, 3.0), randf_range(3.0, 8.0), -14.0), Me.SALT,
				Vector3.ONE * randf_range(0.2, 0.45), 0.8, position.y)

	## A round stream along `path` (t 0..1), `wide` metres across at its start and `end` at its end, pressed flat to `flat`.
	func _tube(path: Callable, steps: int, wide: float, end: float, color: Color, off := Vector3.ZERO,
			flat := 1.0) -> MeshInstance3D:
		const SIDES := 7
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: Array = []
		for i in steps + 1:
			var t := float(i) / steps
			var at: Vector3 = (path.call(t) as Vector3) + off
			var on: Vector3 = (path.call(minf(t + 0.05, 1.0)) as Vector3) - (path.call(maxf(t - 0.05, 0.0)) as Vector3)
			var d := on.normalized()
			var u := Vector3.RIGHT
			var v := u.cross(d).normalized()
			var radius := lerpf(wide, end, t) * 0.5 * (1.0 + 0.18 * sin(i * 2.7))
			var ring: Array = []
			for k in SIDES:
				var a := TAU * k / SIDES
				var out := u * cos(a) + v * sin(a) * flat
				ring.append([at + out * radius, out.normalized()])
			rings.append(ring)
		for i in steps:
			for k in SIDES:
				var j := (k + 1) % SIDES
				for corner: Array in [rings[i][k], rings[i + 1][k], rings[i + 1][j], rings[i][k], rings[i + 1][j], rings[i][j]]:
					st.set_normal(corner[1])
					st.add_vertex(corner[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var look := Palette.toon(color)
		mi.material_override = look
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


