extends RefCounted
## Client: what the Salt Colossus (salt_colossus.gd) does to the crust, drawn: salt breaking up through it, the ring it
## rolls out, the dust of its blows. Looks only, and nothing here is the danger colour: the telegraphs alone are.

const Me := preload("salt_colossus_fx.gd")

const SALT := Color(0.78, 0.74, 0.66)
const SALT_DARK := Color(0.58, 0.54, 0.47)
const DUST := Color(0.93, 0.9, 0.84)
const IRON := Color(0.21, 0.17, 0.16)

## Seconds salt stands broken up through the crust, and takes to sink back.
const STAND := 0.9
const SINK := 0.5
## Seconds a ring takes to roll down its lane.
const ROLL_TIME := 0.55

## One of each for all the match.
static var _shards: ArrayMesh
static var _ring: TorusMesh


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


## The ring it has let go rolls down the lane and breaks up at its end.
static func roll(world: World, telegraph: Dictionary) -> void:
	var size := float(telegraph.get("size", 1.0))
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.72
		_ring.outer_radius = 1.32
		_ring.rings = 20
		_ring.ring_segments = 8
	var yaw := float(telegraph.yaw)
	var ahead := PlayerMotor.aim_dir(yaw, 0.0)
	var from: Vector3 = telegraph.points[0]
	var near := from + ahead * 2.0 * size
	var far := from + ahead * float(telegraph.length)
	var radius := 1.32 * size
	var cart := Node3D.new()
	world.fx_root().add_child(cart)
	cart.rotation.y = yaw
	cart.position = _ground(world, near) + Vector3(0.0, radius, 0.0)
	# It rolls a little aslant, so that its hole is seen from the far end of the lane too.
	var lean := Node3D.new()
	lean.rotation.y = 0.42
	cart.add_child(lean)
	var wheel := Node3D.new()
	lean.add_child(wheel)
	var ring := _piece(_ring, IRON)
	# Stood on its edge, facing the way it rolls.
	ring.rotation.z = PI * 0.5
	ring.scale = Vector3.ONE * size
	wheel.add_child(ring)
	# Studs round it, so that it is seen to turn.
	for i in 5:
		var stud := _piece(_stud(), SALT)
		stud.position = Vector3(0.0, sin(TAU * i / 5.0), cos(TAU * i / 5.0)) * 1.02 * size
		stud.scale = Vector3(0.75, 0.3, 0.3) * size
		wheel.add_child(stud)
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


static var _cube: BoxMesh


static func _stud() -> BoxMesh:
	if _cube == null:
		_cube = BoxMesh.new()
	return _cube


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

