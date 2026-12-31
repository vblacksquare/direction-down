extends Node
## The Holder on its own station (mods/core/threshold_holder.gd): over many seeds its deck is under all it can walk, its
## cover is the deck's own stumps and no other thing stands in them; in "Let go" who does nothing goes over at most once
## and is set back where the pull cannot take them again; a stone's lee holds; nobody far off is drawn; it never leaves
## the deck; what it drops lies on it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threshold_holder_station.gd

const Holder := preload("res://mods/core/threshold_holder.gd")
const Fx := preload("res://mods/core/threshold_holder_fx.gd")
const Site := preload("res://mods/core/threshold_site.gd")

const DT := NetConst.PHYS_DT
const ID := "threshold_holder"
const SEEDS := 20
const SEED := 11
## The kneeling stone, about where it kneels, metres at its size: each side, north and south (measured off the model).
const BODY := Vector3(8.5, 9.5, 5.9)
## Where one takes over, and how far behind a hero their camera may be.
const PLACE := 6.0
const CAMERA := 6.0
## Its body's radius at its size, metres.
const GIRTH := 5.1

var _world: World
var _slot := -1
var _frames := 0
var _failed := 0
var _falls: Array = []


func _ready() -> void:
	Mods.load_all("server")
	InputSetup.apply()


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = Site.ID
		ctx.seed = SEED)
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	# The heroes of the later checks join a run long begun: they are to stand in it, not to watch.
	_world.spectators.late_join_grace = 1.0e9
	Hooks.on("player.swallowed", func(ctx: Dictionary) -> void: _falls.append([_world.run_time, ctx.player.id]))
	_check_seeds()
	_check_pull()
	_check_stays()
	_check_reach()
	_check_two()
	_check_death()
	print("[test] threshold_holder_station: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The geometry of the fight on every station.
func _check_seeds() -> void:
	var bad := {"cover": [], "clash": [], "floor": [], "safe": [], "far": [], "place": [], "rest": [], "through": []}
	var worst := 0.0
	var fewest := 99
	for i in SEEDS:
		var run_seed := 101 + i * 37
		var level := Level.new()
		add_child(level)
		level.build(run_seed, false, {"planet": Site.ID, "stage": 4, "seed": run_seed})
		var home := level.target_center()
		home.y = level.height_at(home.x, home.z)
		var stumps := Fx.land_stumps(level)
		fewest = mini(fewest, stumps.size())
		if stumps.size() < 5:
			bad.cover.append(run_seed)
		for s: Array in stumps:
			for b: Array in level.layout.boxes:
				var apart := Vector2(absf(float(b[0]) - s[0].x) - (float(b[3]) + s[1].x) * 0.5,
					absf(float(b[2]) - s[0].z) - (float(b[5]) + s[1].z) * 0.5)
				var itself := absf(float(b[0]) - s[0].x) < 0.1 and absf(float(b[2]) - s[0].z) < 0.1
				if not itself and apart.x < -0.05 and apart.y < -0.05 and not run_seed in bad.clash:
					bad.clash.append(run_seed)
		# All it may stand on: its leash, a step over it, and its own girth.
		for k in 72:
			var rim := home + Vector3(cos(TAU * k / 72.0), 0.0, sin(TAU * k / 72.0)) * (Holder.LEASH + 3.0 + GIRTH)
			if not level.layout.is_firm(rim.x, rim.z) and not run_seed in bad.floor:
				bad.floor.append(run_seed)
		var safe: Array = Holder.SAFE.map(func(o: Vector2) -> Vector3: return home + Vector3(o.x, 0.0, o.y))
		var at := Holder.clear_of(stumps, safe)
		if not level.layout.is_firm(at.x, at.z, 1.5) or stumps.any(func(s: Array) -> bool:
				return Vector2(at.x - s[0].x, at.z - s[0].z).length() < 3.5):
			bad.safe.append(run_seed)
		# How far anybody on the deck is from still air: the 9 m behind (south of) a stump.
		var far := 0.0
		for x in range(-44, 45, 4):
			for z in range(-44, 45, 4):
				var p := Vector2(home.x + x, home.z + z)
				if Vector2(x, z).length() > 44.0:
					continue
				var near := INF
				for s: Array in stumps:
					var south: float = s[0].z + s[1].z * 0.5
					var off := Vector2(maxf(absf(p.x - s[0].x) - s[1].x * 0.5, 0.0),
						maxf(maxf(south + 0.5 - p.y, p.y - south - EnemyAttacks.LEE_REACH), 0.0))
					near = minf(near, off.length())
				far = maxf(far, near)
		worst = maxf(worst, far)
		_check_rest(level, home, stumps, run_seed, bad)
		if far > 34.0:
			bad.far.append(run_seed)
		level.free()
	print("  note  at the least %d stumps; the farthest spot of the deck is %.1f m from still air" % [fewest, worst])
	_check("on every station: the deck has its own cover (seeds that failed)", bad.cover, [])
	_check("... nothing stands in a stump", bad.clash, [])
	_check("... there is deck under all the Holder may walk", bad.floor, [])
	_check("... there is a clear place to set the fallen", bad.safe, [])
	_check("... still air is never too far to run to", bad.far, [])
	_check("... wherever it dies, the place and the cameras round it stay clear of the stone", bad.place, [])
	_check("... which kneels on the deck and in no stump", bad.rest, [])
	_check("... and is never carried through whoever stands at the place", bad.through, [])


## Every spot it can die on (its point, its leash and a step over it, a little farther still).
func _check_rest(level: Level, home: Vector3, stumps: Array, run_seed: int, bad: Dictionary) -> void:
	for ring: float in [0.0, 3.0, 7.0, 10.0, 14.0, 17.0, 24.0]:
		for k in 24:
			var at := home + Vector3(cos(TAU * k / 24.0), 0.0, sin(TAU * k / 24.0)) * ring
			var rest := Fx.rest_spot(home, at, stumps)
			var nearest := Vector2(maxf(absf(home.x - rest.x) - BODY.x, 0.0),
				maxf(maxf(rest.z - BODY.y - home.z, home.z - rest.z - BODY.z), 0.0)).length()
			if nearest < PLACE + CAMERA and not run_seed in bad.place:
				bad.place.append(run_seed)
			var on := level.layout.is_firm(rest.x, rest.z, GIRTH) and absf(level.height_at(rest.x, rest.z) - home.y) < 1.0
			if (not on or stumps.any(func(s: Array) -> bool: return Fx.kneels_into(rest, s))) \
					and not run_seed in bad.rest:
				bad.rest.append(run_seed)
			# Grown by half again (a mutation, a mod), it kneels as much farther, so the place stays as clear.
			var large := Fx.rest_spot(home, at, stumps, 1.5)
			if maxf(home.z - large.z - BODY.z * 1.5, 0.0) < PLACE + CAMERA and ring < 30.0 and not run_seed in bad.place:
				bad.place.append(run_seed)
			# While it is carried: over the place only when it is over heads there.
			var far := Vector2(rest.x - at.x, rest.z - at.z).length()
			for i in 60:
				var way := Fx.Remnant.carried(i * 0.05, far)
				var there := at.lerp(rest, way.x)
				var body := Vector2(there.x - home.x, there.z - home.z).length()
				# Over the place in mid-way (it died or comes to rest there at the ends), low enough to hit a head.
				if way.x > 0.02 and way.x < 0.98 and body < PLACE and way.y < 4.0 and ring > PLACE \
						and not run_seed in bad.through:
					bad.through.append(run_seed)


func _check_pull() -> void:
	var home := _world.boss_fight.point()
	var lee := Fx.land_stumps(_world.level)
	_slot = _spawn(home)
	# Three heroes who do nothing: one near the far edge, one at the boss point, one behind a stone, and one at the dock.
	var edge := _player(1, home + Vector3(-6.0, 0.0, -34.0))
	var middle := _player(2, _open(lee, home + Vector3(8.0, 0.0, 6.0)))
	var stone: Array = lee[0]
	var behind := _player(3, Vector3(stone[0].x, home.y, stone[0].z + stone[1].z * 0.5 + 2.5))
	var dock := _world.level.player_spawn_point(_world.rng)
	var away := _player(4, dock)
	var stood := [edge.position, middle.position, behind.position, away.position]
	_falls.clear()
	var full := float(edge.stats["max_health"])
	_cast("holder_letgo")
	var began := -1.0
	var rock := 0.0
	for k in roundi(13.0 / DT):
		# (The blocks and the ring at the end are blows of their own, told apart here.)
		for c: Dictionary in _world.enemy_attacks.casts.duplicate():
			if c.def.id == "holder_block" or c.def.id == "holder_haulback":
				_world.enemy_attacks.end_casts_of(c.slot, c.telegraph.id)
		if began < 0.0 and _casting("holder_pull_1"):
			began = _world.run_time
		_tick()
		rock = maxf(rock, behind.position.distance_to(stood[2]))
	var fell: Array = _falls.filter(func(f: Array) -> bool: return f[1] == 1)
	_check("on the station it raises no stumps of its own", [Holder.stumps(_world).size(), lee.size() >= 5,
		Holder.lee_boxes(_world).size()], [0, true, lee.size()])
	_check("who does nothing by the edge goes over once, not again and again", fell.size(), 1)
	_check("... after the warning and a few seconds of the pull", fell.size() == 1 and fell[0][0] - began > 1.5, true)
	_check("... for a fifth of their health", snappedf(full - edge.hp, 1.0), snappedf(full * 0.2, 1.0))
	# One so far from the edge that the fall lands after the pull has stopped is set inboard too (below).
	_check("... and stands inboard after it", [edge.position.z > home.z + 5.0,
		_world.level.is_void(edge.position.x, edge.position.z), absf(edge.position.y - home.y) < 1.0],
		[true, false, true])
	if not fell.is_empty():
		print("  note  34 m north of the point: over %.1f s after the pull began" % (fell[0][0] - began))
	_check("who stands by the point is drawn but stays on the deck", [middle.position.z < stood[1].z - 15.0,
		_falls.any(func(f: Array) -> bool: return f[1] == 2), snappedf(middle.hp, 1.0)],
		[true, false, snappedf(full, 1.0)])
	_check("... who stands behind a stone is not moved", rock < 0.5, true)
	_check("... nor who is far off, at the dock", away.position.distance_to(stood[3]) < 0.5, true)
	for p: Player in [edge, middle, behind, away]:
		_leave(p)
	# Far enough in that they reach the edge as the pull ends, and fall after it: still set inboard.
	var last := _player(5, _open(lee, Vector3(home.x - 9.0, home.y, -175.0 + 28.0)))
	_falls.clear()
	_cast("holder_letgo")
	for k in roundi(16.0 / DT):
		for c: Dictionary in _world.enemy_attacks.casts.duplicate():
			if c.def.id == "holder_block" or c.def.id == "holder_haulback" or c.def.id == "holder_stones":
				_world.enemy_attacks.end_casts_of(c.slot, c.telegraph.id)
		_tick()
	_check("who goes over as the pull ends is set inboard as well", [_falls.size(), last.position.z > home.z],
		[1, true])
	_leave(last)


## It never leaves the deck, whatever it walks after.
func _check_stays() -> void:
	var home := _world.boss_fight.point()
	var far := _player(1, home + Vector3(0.0, 0.0, 40.0))
	var out := 0.0
	var over := 0
	var spots: Array[Vector3] = [Vector3(0.0, 0.0, -90.0), Vector3(90.0, 0.0, 0.0), Vector3(-90.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 90.0)]
	for k in roundi(80.0 / DT):
		# Its target is out over the void on each side in turn, and held there.
		var to := home + spots[int(k * DT / 20.0) % 4]
		far.position = Vector3(to.x, home.y, to.z)
		far.velocity = Vector3.ZERO
		far.hp = far.stats["max_health"]
		_tick()
		var at: Vector3 = _world.enemies.pos[_slot]
		out = maxf(out, Vector2(at.x - home.x, at.z - home.z).length())
		if not _world.level.layout.is_firm(at.x, at.z, GIRTH) or at.y < home.y - 1.0:
			over += 1
	_check("it walks after its target, and never past its chain or off the deck", [out > 8.0, out < 18.0, over],
		[true, true, 0])
	_leave(far)


## The pull ends where its deck does, its blocks fly at the deck's height, and one clock times the whole of it.
func _check_reach() -> void:
	var home := _world.boss_fight.point()
	var lee := Fx.land_stumps(_world.level)
	var open := _open(lee, home + Vector3(0.0, 0.0, 20.0))
	# A spot of the deck whose block would start over the void: its lane begins 22 m south of the hero.
	var brink := Vector3.ZERO
	for x in range(-44, 45, 2):
		for z in range(int(home.z) - 20, int(home.z) + 30, 2):
			if brink == Vector3.ZERO and not _world.level.is_void(x, z) and _world.level.is_void(x, z + 22.0) \
					and Vector2(x - home.x, z - home.z).length() < 55.0:
				brink = Vector3(x, _world.level.height_at(x, z), z)
	_check("(there is a spot whose block starts over the void)", brink != Vector3.ZERO, true)
	var p := _player(1, brink)
	var sides: Array[Vector3] = []
	for at: Vector3 in [Vector3(83.0, 0.0, -90.0), Vector3(68.0, 0.0, -99.0), Vector3(-73.0, 0.0, -96.0),
			Vector3(-71.0, 0.0, -109.0)]:
		if Vector2(at.x - home.x, at.z - home.z).length() > Holder.REACH and not _world.level.is_void(at.x, at.z):
			sides.append(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))
	_check("(there are decks beyond its reach)", sides.size() > 0, true)
	_cast("holder_letgo")
	var beside := 0.0
	var near := 0.0
	var lanes: Array = []
	for k in roundi(13.0 / DT):
		p.hp = p.stats["max_health"]
		p.teleport(brink + Vector3(0.0, 0.1, 0.0))
		_tick()
		near = maxf(near, _world.current_at(open).length())
		for at: Vector3 in sides:
			beside = maxf(beside, _world.current_at(at).length())
		for c: Dictionary in _world.enemy_attacks.casts:
			if c.def.id == "holder_block" and not lanes.has(c.telegraph):
				lanes.append(c.telegraph)
	_check("\"Let go\" draws who stands by it, and nobody on the side decks", [near > 4.0, beside], [true, 0.0])
	_check("a block over the void flies at the deck's height all the same", [lanes.size(),
		lanes.all(func(t: Dictionary) -> bool: return absf(t.points[0].y - brink.y) < 1.0)], [3, true])
	_world.enemy_attacks.end_casts()

	p.teleport(open + Vector3(0.0, 0.1, 0.0))
	for dial: float in [0.5, 2.0]:
		_world.set_dial("enemy_time", dial, "test")
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
		_cast("holder_letgo")
		var first := -1
		var last := -1
		var felt := 0
		var most := 0.0
		for k in roundi(26.0 / DT):
			p.hp = p.stats["max_health"]
			p.teleport(open + Vector3(0.0, 0.1, 0.0))
			_tick()
			var strength := _world.current_at(open).length()
			most = maxf(most, strength)
			if strength > 0.1:
				felt += 1
				last = k
				if first < 0:
					first = k
		_check("with the dial at %.1f the pull lasts as long as its blows do, unbroken and never doubled" % dial,
			[absf((last - first) * DT - 9.0 / dial) < 0.6, felt >= (last - first) - 12, most < 5.1], [true, true, true])
		_world.enemy_attacks.end_casts()
		_world.enemies.memories[_slot].erase("holder_pull")
	_world.set_dial("enemy_time", 1.0, "test")

	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	_hush()
	_world.enemy_attacks.cast(Content.enemy_attacks["holder_haulback"], _slot, _world.enemies.pos[_slot])
	_check("its haul comes home with a ring as long as the docs say",
		absf(_world.enemy_attacks.casts[-1].telegraph.length - 36.0) < 1.0, true)
	_world.enemy_attacks.end_casts()
	_leave(p)


## Two of them on one station: they do not pull twice as hard, each ends its own pull, and each leaves its own stone.
func _check_two() -> void:
	var home := _world.boss_fight.point()
	var open := _open(Fx.land_stumps(_world.level), home + Vector3(0.0, 0.0, 20.0))
	var first := _slot
	var second := _spawn(home + Vector3(8.0, 0.0, 0.0))
	var p := _player(1, open)
	_world.enemies.hp[first] = _world.enemies.max_hp[first]
	_cast("holder_letgo")
	_world.enemy_attacks.cast(Content.enemy_attacks["holder_letgo"], second, _world.enemies.pos[second])
	var most := 0.0
	for k in roundi(2.8 / DT):
		p.hp = p.stats["max_health"]
		p.teleport(open + Vector3(0.0, 0.1, 0.0))
		_tick()
		most = maxf(most, _world.current_at(open).length())
	_check("two Holders pull no harder than one", snappedf(most, 0.1), 2.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": second}, 1.0e9, "pure")
	_tick()
	_check("the death of one leaves the other's pull", [snappedf(_world.current_at(open).length(), 0.1),
		_world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id.begins_with("holder_pull"))
		.size()], [2.0, 1])
	_world.enemy_attacks.end_casts()
	_world.enemies.memories[first].erase("holder_pull")
	_slot = first
	_leave(p)

	# Each body is told of by its blow and its mark: twelve metres apart, they stay two, whichever comes first.
	var a := home + Vector3(-6.0, 0.0, 0.0)
	var b := home + Vector3(6.0, 0.0, 0.0)
	# Both were seen alive here.
	var chain: Node3D = Fx.Chain.of(_world)
	chain.marked(7001)
	chain.marked(7002)
	Fx.Remnant.seen(_world, 9001, {"mark": 7001, "from": a, "yaw": 0.0, "stays": a + Vector3(-9.0, 0.0, -20.0)})
	Fx.Remnant.killed(_world, b, 0.0, b + Vector3(9.0, 0.0, -20.0), 1.0)
	Fx.Remnant.killed(_world, a, 0.0, a, 1.0)
	Fx.Remnant.seen(_world, 9002, {"mark": 7002, "from": b, "yaw": 0.0, "stays": b + Vector3(9.0, 0.0, -20.0)})
	Fx.Remnant.seen(_world, 9001, {"mark": 7001, "from": a, "yaw": 0.0, "stays": a + Vector3(-9.0, 0.0, -20.0)})
	var bodies: Array = _world.fx_root().get_children().filter(
		func(n: Node) -> bool: return n.get_script() == Fx.Remnant)
	_check("two that fall leave two bodies, each where it belongs", bodies.map(
		func(n: Node) -> int: return signi(int(n.get("_to").x - home.x))), [-1, 1])
	for n: Node in bodies:
		n.free()
	chain.free()
	_world.solids.clear()


func _check_death() -> void:
	var home := _world.boss_fight.point()
	var p := _player(1, home + Vector3(0.0, 0.0, 20.0))
	_world.enemies.clear()
	_world.enemy_attacks.end_casts()
	# What it drops is a fight's to give: one is called as a boss is.
	var fight := _world.boss_fight.call_boss(ID, home)
	for k in roundi(8.0 / DT):
		p.hp = p.stats["max_health"]
		_world._server_tick(DT)
		if _world.boss_fight.fight(fight).get("slot", -1) >= 0:
			break
	_slot = int(_world.boss_fight.fight(fight).get("slot", -1))
	_check("it arrives at its point as any boss does", _slot >= 0, true)
	_world.enemies.pos[_slot] = home + Vector3(0.0, 0.0, -Holder.LEASH)
	_world.enemies.appearing[_slot] = 0.0
	p.teleport(home + Vector3(0.0, 0.2, 20.0))
	var before := _world.pickups.list.size()
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 1.0e9, "pure")
	for k in 30:
		_tick()
	var over: Array = _world.pickups.list.values().filter(
		func(e: Dictionary) -> bool: return _world.level.is_void(e.pos.x, e.pos.z))
	_check("what it drops comes to the hero or lies on the deck", [_world.pickups.list.size() > before
		or int(p.items.get("holder_link", 0)) > 0, over], [true, []])
	var marks: Array = _world.solids.list.values().filter(
		func(s: Dictionary) -> bool: return (s.data as Dictionary).has(Holder.REMNANT_KEY))
	var stays: Vector3 = marks[0].data.stays if marks.size() == 1 else Vector3.ZERO
	_check("it kneels on the deck, clear of its point and of the stumps", [_world.level.layout.is_firm(stays.x,
		stays.z, GIRTH), home.z - stays.z >= 19.9, Fx.land_stumps(_world.level).all(
		func(s: Array) -> bool: return Vector2(stays.x - s[0].x, stays.z - s[0].z).length() > 5.0)],
		[true, true, true])


func _spawn(at: Vector3) -> int:
	var def: EnemyDef = Content.enemies[ID]
	var slot := _world.enemies.spawn(ID, at, (def.boss.phases[0].items as Dictionary).duplicate(), 1.0)
	_world.enemies.appearing[slot] = 0.0
	_world.enemies.memories[slot].holder_home = at
	_world.enemy_attacks.watch(slot)
	return slot


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._join_player(peer, "T%d" % peer, "")
	p.stats["health_regen"] = 0.0
	p.hp = p.stats["max_health"]
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + 0.1, at.z))
	return p


func _leave(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.queue_free()


## `near`, moved east until no stone's lee has it.
func _open(lee: Array, near: Vector3) -> Vector3:
	var at := near
	for i in 40:
		if not Holder.in_lee(lee, Vector3(at.x, at.y, at.z)) and not Holder.in_lee(lee, at + Vector3(0.0, 0.0, -15.0)) \
				and not Holder.in_lee(lee, at + Vector3(0.0, 0.0, -30.0)):
			return at
		at.x += 1.5 if i % 2 == 0 else -1.5 * (i + 1)
	return near


func _cast(id: String) -> void:
	_hush()
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])


## The thinking head starts nothing of its own.
func _hush() -> void:
	for id: String in ["holder_sweep", "holder_palm", "holder_lash", "holder_stones", "holder_press", "holder_haul",
			"holder_letgo"]:
		_world.enemies.cool_down(_slot, id, 1000.0)
	if _world.enemy_attacks.carriers.has(_slot):
		_world.enemy_attacks.carriers[_slot].wait = 1.0e9


func _casting(id: String) -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.def.id == id)


func _tick() -> void:
	_hush()
	_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
