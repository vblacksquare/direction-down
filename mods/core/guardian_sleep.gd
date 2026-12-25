extends RefCounted
## The Guardian before its fight, on its own planet: a low hump of paving on the great square, two crooked belfries on
## it and chains from it to iron rings round the square. A strange old monument until the point is called.
##
## The hump and the belfries are the boss's own model lying under the square (clip "sleep"): the arrival wakes that very
## figure (clip "wake", EnemyDef.boss "sleeps"), so nothing is swapped. The server puts its body there as solids while
## the boss point waits for it: looked at every tick, so it is there from a run's first tick, comes back for a new run or
## a rearmed point and goes when anything arrives, throwing clear whoever stood on it. The clients draw the rest
## (Monument) where they are told such solids stand.

const GuardianFx := preload("guardian_fx.gd")

## In a solid's data.
const KEY := "guardian_sleep"
## The body of the hump in the sleeper's own frame: [centre (y: of its floor), size, walkable]. Steps one can walk up,
## and the two belfries. These and the metres below are for a Guardian of ordinary size (_size).
const SOLIDS: Array = [
	[Vector3(0.0, 0.0, 0.6), Vector3(8.4, 0.42, 7.2), true],
	[Vector3(0.0, 0.0, 0.74), Vector3(7.0, 0.84, 6.05), true],
	[Vector3(0.0, 0.0, 0.84), Vector3(5.4, 1.27, 4.9), true],
	[Vector3(0.0, 0.0, 0.9), Vector3(3.8, 1.7, 3.8), true],
	[Vector3(-1.5, 1.5, 1.55), Vector3(2.0, 7.2, 2.0), false],
	[Vector3(1.9, 1.5, 0.7), Vector3(1.6, 5.8, 1.6), false],
]
## The middle of the hump, metres behind the point.
const MIDDLE := Vector3(0.0, 0.0, 0.6)
## Half the width and length of the mound where it meets the paving.
const MOUND := Vector2(4.4, 3.8)
## Whoever is this near the middle when it is called is thrown clear, so fast up and out (m/s).
const THROW_RADIUS := 6.2
const THROW := 11.0
## How deep it lies under its arrival's own pose, metres (guardian_anim.SLEEP_LIFT at the game's size).
const SUNK := -5.4 * GuardianFx.SCALE
## Seconds between two times a bell touches itself; the figure's sleeping clip plays on the same beat (BossView).
const BELL_EVERY := 13.0

static var _id := ""
static var _planet := ""


static func register(api: ModApi, id: String, planet: String) -> void:
	_id = id
	_planet = planet
	api.sound({"id": "guardian_touch", "files": ["sounds/guardian/guardian_bell_01.wav",
		"sounds/guardian/guardian_bell_02.wav", "sounds/guardian/guardian_bell_03.wav"], "volume_db": -17.0,
		"pitch_random": 0.02, "max_voices": 1, "max_distance": 90.0, "subtitle": "CAPTION_GUARDIAN_TOUCH"})
	api.on("run.tick", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_keep(ctx.world))
	api.on("boss.activate", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world) and not ctx.cancel:
			_rise(ctx.world, str(ctx.def_id)))
	api.on("solid.draw", func(ctx: Dictionary) -> void:
		if (ctx.solid.data as Dictionary).has(KEY):
			ctx.cancel = true
			Monument.of(ctx.world, ctx.solid.data.at).sleep(_size()))
	api.on("boss.changed", func(ctx: Dictionary) -> void:
		if ctx.stage == "arriving" and ctx.def_id == id and int(ctx.get("fight", 0)) == 0:
			Monument.wake(ctx.world))


## How many times as big as an ordinary one the Guardian that lies here is.
static func _size() -> float:
	return (Content.enemies[_id] as EnemyDef).size_scale()


# --- Server ------------------------------------------------------------------

## Whether the point of this level waits for the Guardian and nobody else.
static func _waits(world: World) -> bool:
	return str(world.level_info().get("planet", "")) == _planet and world.boss_fight.stage == "idle" \
		and not world.run_over and GameModeDef.now().boss and BossFight.bosses(_planet) == [_id]


static func _keep(world: World) -> void:
	if not world.is_server or world.boss_fight == null or world.solids == null:
		return
	var there := _body(world)
	var waits := _waits(world)
	if waits == (not there.is_empty()):
		return
	if waits:
		_lay(world)
		return
	for solid in there:
		world.solids.remove(solid)


static func _body(world: World) -> Array[int]:
	var out: Array[int] = []
	for solid: Dictionary in world.solids.list.values():
		if (solid.data as Dictionary).has(KEY):
			out.append(solid.id)
	return out


## The point is called, and the arrival is about to be measured: the body goes at once, so that the boss comes down on
## the paving and not on its own back (walkable solids are ground).
static func _rise(world: World, who: String) -> void:
	if not world.is_server or world.solids == null:
		return
	var there := _body(world)
	for solid in there:
		world.solids.remove(solid)
	if not there.is_empty() and who == _id:
		_throw(world)


static func _lay(world: World) -> void:
	var at := world.boss_fight.point()
	var yaw := BossFight.lair_yaw(at)
	var big := _size()
	for part: Array in SOLIDS:
		var size: Vector3 = part[1] * big
		var centre: Vector3 = at + ((part[0] as Vector3) * big + Vector3(0.0, size.y * 0.5, 0.0)).rotated(Vector3.UP, yaw)
		world.solids.add({"center": centre, "size": size, "yaw": yaw, "walkable": part[2], "data": {KEY: true, "sleeper": _id, "at": at}})


## It moves under their feet: up and away, unhurt.
static func _throw(world: World) -> void:
	var at := world.boss_fight.point()
	var big := _size()
	var middle := at + MIDDLE.rotated(Vector3.UP, BossFight.lair_yaw(at)) * big
	for p: Player in world.players.values():
		if not p.alive:
			continue
		var away := Vector3(p.position.x - middle.x, 0.0, p.position.z - middle.z)
		if away.length() > THROW_RADIUS * big or p.position.y - at.y > 16.0 * big:
			continue
		var way := away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		p.knock(way * THROW + Vector3(0.0, THROW, 0.0))


# --- Client ------------------------------------------------------------------

## What stands round the sleeper and is its own: the loose paving at the foot of the hump, the chains and their rings,
## the warm breath out of the cracks. A child of the level, so it goes with it. Its frame is scaled to the size of the
## sleeper, so everything in it is in metres of an ordinary one.
class Monument extends Node3D:
	const NAME := "GuardianMonument"
	const CHAINS := 6
	## Seconds into the waking at which each chain snaps.
	const SNAPS: Array[float] = [1.2, 1.55, 1.8, 2.05, 2.25, 2.45]
	const LINK := 0.55
	## How far out the rings stand, metres of the world: the square is no larger for a larger sleeper.
	const RINGS := Vector2(14.0, 19.0)
	const IRON := Color(0.13, 0.12, 0.125)
	## The paving of the city, lighter than what has lain on its back.
	const PAVED: Array[Color] = [Color(0.55, 0.52, 0.53), Color(0.42, 0.4, 0.44)]
	const BREATH := Color(1.0, 0.5, 0.08)

	var world: World
	var where := Vector3.ZERO  # the boss point it lies on
	var woken := -1.0  # seconds since it woke, -1 while it sleeps
	var _built: Node3D
	var _chains: Array = []  # {"mesh": MultiMesh, "links": [{at, basis, velocity, loose, hump}], "snapped"}
	var _slabs: Array = []  # {"node", "leaves", "velocity", "spin", "floor"}
	var _lights: Array[OmniLight3D] = []
	var _seams: StandardMaterial3D
	var _breath := 1.0
	var _beat := 0
	var _glow := 9.0
	var _big := 1.0
	var _lost := 0.0
	var _rng := RandomNumberGenerator.new()

	static func of(p_world: World, p_where: Vector3) -> Monument:
		var found := p_world.level.get_node_or_null(NAME) as Monument
		if found and not found.is_queued_for_deletion():
			return found
		var made := Monument.new()
		made.name = NAME
		made.world = p_world
		made.where = p_where
		p_world.level.add_child(made)
		return made

	static func wake(p_world: World) -> void:
		var found := p_world.level.get_node_or_null(NAME) as Monument
		if found and found.woken < 0.0:
			found.woken = 0.0

	## The point waits for it: everything as it has lain for centuries. `big`: how many times as big as an ordinary one it is.
	func sleep(big: float) -> void:
		if _built and woken < 0.0:
			return
		if _built:
			_built.queue_free()
		woken = -1.0
		_lost = 0.0
		_beat = int(world.run_time / BELL_EVERY)
		_chains.clear()
		_slabs.clear()
		_built = Node3D.new()
		add_child(_built)
		global_position = where
		_big = big
		scale = Vector3.ONE * _big
		rotation.y = BossFight.lair_yaw(global_position)
		_rng.seed = int(global_position.x * 7.0) ^ int(global_position.z * 13.0)
		_skirt()
		_caps()
		_glow_seams()
		for i in CHAINS:
			_chain(i)
		_lights.clear()
		# One among the belfries, three low round the foot, where the glow comes out.
		for at: Vector3 in [Vector3(0.0, 2.6, 0.0), Vector3(0.0, 0.9, -4.4), Vector3(4.6, 0.9, 1.6), Vector3(-4.6, 0.9, 1.6)]:
			var light := OmniLight3D.new()
			light.light_color = BREATH
			light.light_energy = 0.0
			light.omni_range = 9.0 * _big
			light.position = MIDDLE + at
			_built.add_child(light)
			_lights.append(light)

	## A point of its own frame on the ground of the level, and so far over it.
	func _ground(local: Vector3, over: float) -> Vector3:
		var at := to_global(local)
		at.y = world.level.height_at(at.x, at.z) + over * _big
		return to_local(at)

	## Broken paving pushed up round the foot of the hump.
	func _skirt() -> void:
		var looks := [Palette.toon(PAVED[0], true), Palette.toon(PAVED[1], true)]
		# [how many, how far out (1: where the mound meets the paving), how high, the tip towards the hump]
		for ring: Array in [[22, 0.96, 0.6, 0.55], [26, 1.17, 0.22, 0.24], [20, 1.42, 0.03, 0.06]]:
			for i in int(ring[0]):
				var a: float = TAU * (i + _rng.randf_range(-0.25, 0.25)) / float(ring[0])
				var out := Vector3(sin(a), 0.0, cos(a))
				var far: float = ring[1] * _rng.randf_range(0.94, 1.08)
				var size := Vector3(_rng.randf_range(0.95, 1.5), _rng.randf_range(0.22, 0.4), _rng.randf_range(0.8, 1.25))
				var tip := Basis(out.cross(Vector3.UP).normalized(), float(ring[3]) * _rng.randf_range(0.5, 1.5))
				var spot := MIDDLE + Vector3(out.x * MOUND.x, 0.0, out.z * MOUND.y) * far
				var at := _ground(spot, float(ring[2]) * _rng.randf_range(0.6, 1.2))
				_slab(Transform3D(tip * Basis(Vector3.UP, a + _rng.randf_range(-0.3, 0.3)) * Basis.from_scale(size), at),
					looks[_rng.randi() % 2], out, 0.8 + (far - 0.9) * 1.2 + _rng.randf() * 0.6)

	## Flagstones still lying on the two swells of the mound (its shoulders).
	func _caps() -> void:
		var looks := [Palette.toon(PAVED[0], true), Palette.toon(PAVED[1], true)]
		var radii := Vector3(1.9, 2.05, 2.1)
		for side: float in [-1.0, 1.0]:
			var over := Vector3(side * 2.65, -0.06, -1.1)
			for ring: Array in [[1, 0.0], [5, 0.45], [7, 0.85]]:
				for i in int(ring[0]):
					var a: float = TAU * i / float(ring[0]) + _rng.randf_range(-0.3, 0.3)
					var tilt: float = float(ring[1]) + _rng.randf_range(-0.1, 0.1)
					var n := Vector3(sin(tilt) * sin(a), cos(tilt), sin(tilt) * cos(a))
					if n.x * side < -0.45:
						continue
					var up := Basis(Vector3.UP.cross(n).normalized(), tilt) if tilt > 0.02 else Basis()
					var size := Vector3(_rng.randf_range(0.75, 1.15), 0.17, _rng.randf_range(0.65, 0.95))
					_slab(Transform3D(up * Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(size),
						over + n * radii * 1.02), looks[_rng.randi() % 2], n, 0.9 + _rng.randf() * 0.5)

	## A loose stone that the waking throws off `out`, so many seconds in.
	func _slab(where: Transform3D, look: Material, out: Vector3, leaves: float) -> void:
		var slab := MeshInstance3D.new()
		slab.mesh = GuardianFx._slab()
		slab.material_override = look
		slab.transform = where
		_built.add_child(slab)
		var flat := Vector3(out.x, 0.0, out.z).normalized()
		_slabs.append({"node": slab, "leaves": leaves,
			"velocity": flat * _rng.randf_range(2.5, 7.0) + Vector3(0.0, _rng.randf_range(4.0, 9.0), 0.0),
			"spin": Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-3.0, 3.0), _rng.randf_range(-5.0, 5.0)),
			"floor": world.level.height_at(slab.global_position.x, slab.global_position.z)})

	## The cracks between the stones: thin broken lines round and out of the foot, lit from under when it breathes.
	func _glow_seams() -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 30:
			var a := TAU * i / 30.0 + _rng.randf_range(-0.1, 0.1)
			var far := _rng.randf_range(1.0, 1.15)
			var points: Array[Vector3] = []
			for k in 6:
				var out := Vector3(sin(a), 0.0, cos(a))
				points.append(_ground(MIDDLE + Vector3(out.x * MOUND.x, 0.0, out.z * MOUND.y) * far, 0.09))
				a += _rng.randf_range(-0.07, 0.07)
				far += _rng.randf_range(0.1, 0.2)
			for k in points.size() - 1:
				var side := (points[k + 1] - points[k]).cross(Vector3.UP).normalized()
				var wide := 0.16 * (1.0 - k / 6.0)
				var thin := 0.16 * (1.0 - (k + 1) / 6.0)
				for v: Vector3 in [points[k] - side * wide, points[k] + side * wide, points[k + 1] + side * thin,
						points[k] - side * wide, points[k + 1] + side * thin, points[k + 1] - side * thin]:
					st.add_vertex(v)
		_seams = StandardMaterial3D.new()
		_seams.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_seams.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_seams.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_seams.cull_mode = BaseMaterial3D.CULL_DISABLED
		_seams.albedo_color = Color(BREATH, 0.0)
		var seams := MeshInstance3D.new()
		seams.mesh = st.commit()
		seams.material_override = _seams
		seams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_built.add_child(seams)

	## A chain from the hump down to the paving and along it to a ring set in a block.
	func _chain(i: int) -> void:
		var a := TAU * (i + 0.5) / CHAINS + _rng.randf_range(-0.2, 0.2)
		var out := Vector3(sin(a), 0.0, cos(a))
		var far := maxf(_rng.randf_range(RINGS.x, RINGS.y) / _big, 9.5)
		var path: Array[Vector3] = [MIDDLE + out * 2.5 + Vector3(0.0, 2.0, 0.0), MIDDLE + out * 4.5 + Vector3(0.0, 1.3, 0.0),
			_ground(MIDDLE + out * 6.8, 0.16), _ground(MIDDLE + out * (far - 2.0), 0.16), _ground(MIDDLE + out * far, 0.55)]
		var links: Array = []
		var carried := 0.0
		for k in path.size() - 1:
			var from := path[k]
			var step := path[k + 1] - from
			var along := step.normalized()
			while carried < step.length():
				var at := from + along * carried
				if k >= 2 and k < path.size() - 2:  # it lies on the paving
					at = _ground(at, 0.16)
				var side := along.cross(Vector3.UP).normalized()
				var up := side.cross(along).normalized()
				var flat := links.size() % 2 == 0
				var basis := Basis(along * 1.35, (up if flat else side) * 1.0, (side if flat else -up) * 0.85)
				links.append({"at": at, "basis": basis, "velocity": Vector3.ZERO, "loose": false,
					"floor": (world.level.height_at(to_global(at).x, to_global(at).z) - global_position.y) / _big + 0.12})
				carried += LINK
			carried -= step.length()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.17
		torus.outer_radius = 0.35
		torus.rings = 12
		torus.ring_segments = 6
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = torus
		mesh.instance_count = links.size()
		for k in links.size():
			mesh.set_instance_transform(k, Transform3D(links[k].basis, links[k].at))
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = mesh
		drawn.material_override = Palette.toon(IRON)
		_built.add_child(drawn)
		_chains.append({"mesh": mesh, "links": links, "snapped": false})
		_ring(path[-1], out)

	## The iron ring in its block of stone.
	func _ring(at: Vector3, out: Vector3) -> void:
		var block := MeshInstance3D.new()
		block.mesh = GuardianFx._slab()
		block.material_override = Palette.toon(PAVED[1], true)
		block.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)) * Basis.from_scale(Vector3(1.9, 0.62, 1.9)),
			_ground(at + out * 0.5, 0.2))
		_built.add_child(block)
		var iron := TorusMesh.new()
		iron.inner_radius = 0.6
		iron.outer_radius = 0.92
		iron.rings = 16
		iron.ring_segments = 8
		var ring := MeshInstance3D.new()
		ring.mesh = iron
		ring.material_override = Palette.toon(IRON)
		ring.transform = Transform3D(Basis(out.cross(Vector3.UP).normalized(), 1.1), _ground(at + out * 0.35, 0.82))
		_built.add_child(ring)

	func _process(delta: float) -> void:
		if world.paused or _built == null:
			return
		if woken < 0.0:
			_asleep(delta)
		else:
			woken += delta
			_get_up(delta)

	func _asleep(delta: float) -> void:
		var there := world.solids.list.values().any(func(s: Dictionary) -> bool: return (s.data as Dictionary).has(KEY))
		if not there:
			# Something else has come to the point, or the arrival is on its way here: a moment to tell which.
			_lost += delta
			if _lost > 1.5:
				queue_free()
				return
		else:
			_lost = 0.0
		_breathe(delta)
		var beat := int(world.run_time / BELL_EVERY)
		if beat != _beat:
			_beat = beat  # the figure's clip swings its bells on the same beat (BossView)
			Sfx.play_at("guardian_touch", to_global(GuardianFx.BELLS[_rng.randi() % 2] + Vector3(0.0, SUNK, 0.0)))

	## Every few seconds: a faint glow in the cracks round it, and warm air out of them.
	func _breathe(delta: float) -> void:
		_breath -= delta
		if _breath <= 0.0:
			_breath = _rng.randf_range(4.5, 6.5)
			_glow = 0.0
			GuardianFx._play(world, "guardian_cracks", {"position": to_global(MIDDLE), "radius": 7.4 * _big, "grow": 1.5,
				"hold": 0.5, "color": BREATH})
			var motes := FxMotes.of(world.fx_root())
			for i in 16:
				var a := _rng.randf() * TAU
				var out := Vector3(sin(a), 0.0, cos(a))
				var from := to_global(MIDDLE + out * _rng.randf_range(2.2, 4.6) + Vector3(0.0, 0.5, 0.0))
				motes.puff(from, Vector3(out.x * 0.3, _rng.randf_range(0.6, 1.4), out.z * 0.3), Color(0.55, 0.33, 0.22, 0.34),
					_rng.randf_range(2.0, 3.4), 0.4, _rng.randf_range(1.8, 3.0), 1.2, 0.4, 0.35, _rng.randf() * 0.8)
				motes.spark(from, Vector3(out.x * 0.3, _rng.randf_range(0.8, 2.4), out.z * 0.3), GuardianFx.EMBER,
					_rng.randf_range(0.8, 1.8), 0.06, 0.06, -0.6, 1.0, _rng.randf() * 1.2)
		_glow += delta
		# In and out; a trace of it stays between the breaths.
		var breath := maxf(sin(clampf(_glow / 3.0, 0.0, 1.0) * PI), 0.0)
		_seams.albedo_color.a = 0.2 + 0.8 * breath
		for i in _lights.size():
			_lights[i].light_energy = (0.25 + 3.2 * breath) * (1.0 if i > 0 else 0.7)

	## The waking, as the sleeper heaves: the chains snap one after another and the loose paving is thrown off.
	func _get_up(delta: float) -> void:
		# The cracks blaze as it strains, and go out as the stones leave.
		_seams.albedo_color.a = clampf(woken * 1.6, 0.0, 1.0) * clampf(2.6 - woken, 0.0, 1.0)
		for light in _lights:
			light.light_energy = 5.0 * _seams.albedo_color.a
		for i in _chains.size():
			var chain: Dictionary = _chains[i]
			if not chain.snapped and woken >= SNAPS[i]:
				_snap(chain)
			if chain.snapped:
				_fall(chain, delta)
		for slab: Dictionary in _slabs:
			if woken < slab.leaves or not is_instance_valid(slab.node):
				continue
			var node: MeshInstance3D = slab.node
			var at := node.global_position
			var velocity: Vector3 = slab.velocity
			if woken > 9.0:  # and the square takes them back
				node.global_position.y = at.y - delta * 0.25
				if at.y < float(slab.floor) - 0.8 * _big:
					node.queue_free()
				continue
			if velocity.is_zero_approx():
				continue
			velocity.y -= 20.0 * delta
			at += velocity.rotated(Vector3.UP, rotation.y) * delta
			if velocity.y < 0.0 and at.y <= float(slab.floor) + 0.12 * _big:
				at.y = float(slab.floor) + 0.12 * _big
				velocity = Vector3.ZERO
			else:
				var spin: Vector3 = slab.spin
				node.global_basis = Basis(spin.normalized(), spin.length() * delta) * node.global_basis
			node.global_position = at
			slab.velocity = velocity

	## It parts near the hump: that end whips up and is gone under it, the rest recoils to its ring and lies.
	func _snap(chain: Dictionary) -> void:
		chain.snapped = true
		var links: Array = chain.links
		var cut := 6 + _rng.randi() % 3
		var at := to_global(links[mini(cut, links.size() - 1)].at)
		Sfx.play_at("guardian_snap", at, -2.0)
		Sfx.play_at("guardian_chain", at, -3.0)
		var motes := FxMotes.of(world.fx_root())
		for i in 14:
			motes.spark(at, Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(2.0, 9.0), _rng.randf_range(-6.0, 6.0)),
				GuardianFx.EMBER, _rng.randf_range(0.2, 0.5), 0.06, 0.07)
		var out: Vector3 = (links[-1].at - links[0].at) * Vector3(1.0, 0.0, 1.0)
		out = out.normalized()
		for k in links.size():
			var link: Dictionary = links[k]
			link.loose = true
			if k < cut:
				link.hump = true
				link.velocity = Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(4.0, 10.0), _rng.randf_range(-2.0, 2.0)) \
					- out * _rng.randf_range(0.0, 2.0)
			else:
				var near := 1.0 - float(k - cut) / maxf(links.size() - cut, 1.0)
				link.velocity = out * near * _rng.randf_range(2.0, 6.0) \
					+ Vector3(_rng.randf_range(-2.5, 2.5), near * _rng.randf_range(2.0, 7.0), _rng.randf_range(-2.5, 2.5)) * near

	func _fall(chain: Dictionary, delta: float) -> void:
		var mesh: MultiMesh = chain.mesh
		var links: Array = chain.links
		for k in links.size():
			var link: Dictionary = links[k]
			if not link.loose:
				continue
			var velocity: Vector3 = link.velocity
			velocity.y -= 22.0 * delta
			var at: Vector3 = link.at + velocity * delta
			var gone: bool = link.has("hump")
			# The hump's end drops into the hole that opens under it.
			var floor_y: float = float(link.floor) - (3.0 if gone else 0.0)
			if at.y <= floor_y:
				at.y = floor_y
				velocity = Vector3.ZERO
				link.loose = false
			link.velocity = velocity
			link.at = at
			mesh.set_instance_transform(k, Transform3D(link.basis if link.loose or not gone else Basis.from_scale(Vector3.ZERO),
				at))
