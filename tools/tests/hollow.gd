extends Node
## The Hollow, the cave planet: its vault. Over many seeds the server and a client build the same ground and vault,
## the landing and the boss's site are level, open and far apart, every hall and every spot for a chest is walked to
## from the landing, and nothing is put inside the rock. Then a server plays it with a crowd: no enemy ends up in the
## rock and shots stop at the vault. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow.gd

const Plan := preload("res://mods/core/hollow_plan.gd")
const Teeth := preload("res://mods/core/hollow_teeth.gd")

const ID := "hollow"
const SEEDS := [2, 11, 20, 29, 47, 88, 131, 700, 1234, 5000, 9001, 31337]
const SPOTS := 200
const DT := 1.0 / 30.0
const CROWD := 200
const TICKS := 900

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEEDS[0])
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEEDS[0])
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(Content.planets[ID]) != "",
		PlanetDef.line_of(Content.planets[ID]) != ""], [true, true])
	for s: int in SEEDS:
		_check_seed(s)
	_check_crowd()
	_check_teeth()
	_check_well()
	_check_flight()
	_check_departure()
	print("[test] hollow: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var other := Level.new()
	add_child(other)
	other.build(s, true, {"planet": ID})
	_check(tag + "the server and a client have the same ground and vault",
		[level.heights == other.heights, level.vault == other.vault, level.layout.boxes == other.layout.boxes],
		[true, true, true])
	other.free()
	_check(tag + "there is a vault", level.has_vault(), true)
	var once := {}
	for pl: Dictionary in level.layout.placements:
		if String(pl.id).begins_with("hw_g_"):
			once[pl.id] = once.get(pl.id, 0) + 1
	_check(tag + "the giants stand, each once (%d of them)" % once.size(),
		[once.size() >= 7, once.values().all(func(n: int) -> bool: return n == 1)], [true, true])

	var plan := Plan.draw(s)
	var from := level.spawn_rect.get_center()
	var to := level.target_rect.get_center()
	_check(tag + "the landing and the boss's site are far apart", from.distance_to(to) > 250.0, true)
	_check(tag + "the way leads down", level.height_at(from.x, from.y) - level.height_at(to.x, to.y) > 35.0, true)
	for spot: Array in [["landing", from], ["boss's site", to]]:
		var middle: Vector2 = spot[1]
		var lowest := INF
		var highest := -INF
		var room := INF
		for dz in range(-14, 15):
			for dx in range(-14, 15):
				if dx * dx + dz * dz > 196:
					continue
				var h := level.height_at(middle.x + dx, middle.y + dz)
				lowest = minf(lowest, h)
				highest = maxf(highest, h)
				room = minf(room, level.room(middle.x + dx, middle.y + dz))
		_check(tag + "the %s is level (%.2f m)" % [spot[0], highest - lowest], highest - lowest < 0.3, true)
		_check(tag + "... and open above (%.1f m)" % room, room > 7.0, true)

	var open := level.open_spots()
	var reached := {}
	for p in open:
		reached[Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))] = true
	var cut_off: Array[String] = []
	for id: String in plan.halls:
		var hall: Plan.Hall = plan.halls[id]
		var found := false
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				found = found or reached.has(Vector2i(floori(hall.at.x / 4.0) + dx, floori(hall.at.y / 4.0) + dz))
		if not found:
			cut_off.append(id)
	_check(tag + "every hall is walked to from the landing", cut_off, [] as Array[String])
	# The same with what stands on the floor in the way.
	var walked := _walk(level, from)
	var blocked: Array[String] = []
	for id: String in plan.halls:
		if not _reached(level, walked, (plan.halls[id] as Plan.Hall).at, 8):
			blocked.append(id)
	_check(tag + "no piece shuts a way", blocked, [] as Array[String])
	_check(tag + "... nor the way to the boss's site", _reached(level, walked, to, 1), true)
	_check(tag + "pieces stand about (%d)" % level.layout.placements.filter(_piece).size(),
		level.layout.placements.filter(_piece).size() > 120, true)
	_check(tag + "the Well is deep, and no chest is put in it by chance",
		[level.height_at(plan.well.x, plan.well.y) < plan.halls.low.floor_y - 10.0, level.is_open(plan.well.x, plan.well.y)],
		[true, false])

	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var in_rock := 0
	var shut := 0
	for i in SPOTS:
		var p := level.chest_point(rng)
		if level.room(p.x, p.z) < Level.HEADROOM:
			in_rock += 1
		if not Reachability.from_ground(level, p):
			shut += 1
	_check(tag + "no spot for a chest is in the rock", in_rock, 0)
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", shut <= SPOTS / 100, true)
	var spawn := level.player_spawn_point(rng)
	_check(tag + "a hero appears on the ground at the landing", [Vector2(spawn.x, spawn.z).distance_to(from) < 12.0,
		absf(spawn.y - level.height_at(spawn.x, spawn.z)) < 0.5, level.room(spawn.x, spawn.z) > 7.0], [true, true, true])
	level.free()


func _piece(pl: Dictionary) -> bool:
	return pl.kind == "piece" and String(pl.id).begins_with("hw_")


## Cells (1 m) walked to from `from`, up by no more than a jump, over the ground and what stands on it.
func _walk(level: Level, from: Vector2) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	var shut := PackedByteArray()
	heights.resize(side * side)
	shut.resize(side * side)
	for j in side:
		for i in side:
			var x := -half + i + 0.5
			var z := -half + j + 0.5
			heights[j * side + i] = level.height_at(x, z)
			shut[j * side + i] = 1 if level.room(x, z) < Level.PASSAGE else 0
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([int(from.y + half) * side + int(from.x + half)])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var up := heights[k] + Reachability.STEP
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1 or shut[n] == 1 or heights[n] > up:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector2, about: int) -> bool:
	var side := int(level.map_half * 2.0)
	for dj in range(-about, about + 1):
		for di in range(-about, about + 1):
			var i := clampi(floori(p.x + level.map_half) + di, 0, side - 1)
			var j := clampi(floori(p.y + level.map_half) + dj, 0, side - 1)
			if seen[j * side + i] == 1:
				return true
	return false


## A crowd chases a hero about the landing for half a minute.
func _check_crowd() -> void:
	var p := _world._join_player(1, "P1", "")
	p.set_process(false)
	p.set_physics_process(false)
	_world.ready_peers[1] = true
	_world.director.bench_enemies = CROWD
	_world.director.max_enemies = CROWD
	var level := _world.level
	var e := _world.enemies
	var start := p.position
	var buried := 0
	var seen_most := 0
	for n in TICKS:
		_world.tick = n * NetConst.ENEMY_TICK_EVERY
		_world.run_time += DT
		var a := n * DT * 0.2
		var at := start + Vector3(cos(a), 0.0, sin(a)) * 10.0
		at.y = level.height_at(at.x, at.z)
		p.position = at
		p.alive = true
		e.step(DT)
		_world.enemy_attacks.step(DT)
		_world.enemy_roles.step(DT)
		_world.projectiles.step(DT)
		_world.thrown.step(DT)
		_world.director.step(DT)
		_world.events = []
		if n % 30 != 0:
			continue
		seen_most = maxi(seen_most, e.alive_count)
		for i in e.size:
			if e.alive[i] != 1:
				continue
			var q := e.pos[i]
			var room := level.room(q.x, q.z)
			# Under the ground, over the vault or where the two have met.
			if room < 0.5 or q.y > level.ceiling(q.x, q.z, q.y - 0.5) + 0.5 \
					or q.y < level.height_at(q.x, q.z) - 1.5:
				buried += 1
	_check("a crowd came (%d)" % seen_most, seen_most > CROWD / 2, true)
	_check("no enemy was found in the rock", buried, 0)
	var mouth := level.spawn_rect.get_center()
	var over := Vector3(mouth.x + 40.0, 0.0, mouth.y)
	over = level.into_open(Vector3(over.x, level.height_at(over.x, over.z), over.z), 3.0)
	_check("the rock over a passage is solid", level.in_roof(Vector3(over.x, over.y + 60.0, over.z)), true)


## A stalactite let go by a hero's blow and one by a shot: both fall, the first strikes who stands under it and stays.
func _check_teeth() -> void:
	var fangs := _objects(Teeth.OBJECT)
	_check("stalactites hang (%d)" % fangs.size(), fangs.size() > 15, true)
	if fangs.size() < 2:
		return
	_world.director.bench_enemies = 0
	_world.enemies.clear()
	_tick_run(1.0)
	var level := _world.level
	var low := fangs.filter(func(o: Dictionary) -> bool:
		return o.pos.y - float(o.state.get("floor", INF)) < Teeth.CLEAR - Teeth.LENGTH - 0.1)
	_check("every one knows its floor and hangs clear of it", low.size(), 0)

	var p: Player = _world.players[1]
	var o: Dictionary = fangs[0]
	var floor_at := Vector3(o.pos.x, float(o.state.floor), o.pos.z)
	p.position = floor_at + Vector3(1.0, 0.0, 0.0)
	p.alive = true
	p.hp = float(p.stats["max_health"])
	p.motor["invuln_time"] = 0.0
	_world.invulnerable = false
	var golem := _world.director.put("golem", floor_at)
	var had: float = _world.enemies.hp[golem]
	var solids := _solids()
	var used: int = _world.counters.objects_used
	_world.objects.use(p, o)
	_check("a blow brings it down", [o.used, o.state.get("fell", false)], [true, true])
	_check("... and counts as no use of an object", _world.counters.objects_used, used)
	_check("... it has not landed yet", _solids(), solids)
	_tick_run(3.0)
	_check("it strikes the hero under it", p.hp < float(p.stats["max_health"]), true)
	_check("... and the enemy", _world.enemies.alive[golem] != 1 or _world.enemies.hp[golem] < had, true)
	_check("... and stays as cover", _solids(), solids + 1)
	_world.invulnerable = true

	var other: Dictionary = fangs[1]
	_tick_run(1.0)
	var shot: String = _world.projectiles.type_of.keys()[0]
	_world.projectiles.spawn(shot, {"kind": "none"}, other.pos + Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 1.0)
	_tick_run(0.05)
	_check("a shot of no player's leaves it hanging", other.used, false)
	var hero := {"kind": "player", "id": _world.players.keys()[0]}
	_world.projectiles.spawn(shot, hero, other.pos + Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 1.0)
	_tick_run(0.05)
	_check("a hero's shot brings one down too", other.used, true)


## Down the Well a pack wakes; once it is dead, steps lead out.
## A hero who flies (Ruda) rises no higher over the floor under the Mouth than over any floor: not out of the cave.
func _check_flight() -> void:
	var level := _world.level
	var middle := level.spawn_rect.get_center()
	var floor_y := level.height_at(middle.x, middle.y)
	var body := CharacterBody3D.new()
	_world.add_child(body)
	var stats: Dictionary = {"flight_over_land": 1.0, "flight_ceiling": 36.0}
	var state := {"land_top": level.layout.land_top}
	for height: Array in [[30.0, false], [40.0, true]]:
		body.position = Vector3(middle.x, floor_y + float(height[0]), middle.y)
		_check("%.0f m over the floor under the Mouth is too high" % height[0],
			PlayerMotor._too_high(body, stats, state), height[1])
	body.free()


## The departure camera takes its place once, as the ship leaves, and stays there however the view is turned.
func _check_departure() -> void:
	var view := EvacuationView.new()
	view.world = _world
	var target := _world.level.target_rect.get_center()
	view.state.merge({"stage": "burning", "saved": [1], "ends_at": 10.0,
		"center": Vector3(target.x, _world.level.height_at(target.x, target.y), target.y)}, true)
	view.clock = view.state.ends_at + Evacuation.LIFT + 1.0
	var player: Player = _world.players[1]
	var places := {}
	for k in 24:
		var own := Transform3D(Basis(Vector3.UP, TAU * k / 24.0), player.position)
		places[view.camera_from(own, player).origin.snapped(Vector3.ONE * 0.01)] = true
	_check("the departure camera stays where it went", places.size(), 1)
	view.free()


func _check_well() -> void:
	var chests := _objects("hw_well_chest")
	_check("the Well has its chest", chests.size(), 1)
	var level := _world.level
	var notes := level.layout.notes
	if chests.is_empty() or not notes.has("well"):
		return
	var at: Vector3 = chests[0].pos
	var middle: Vector2 = notes.well
	_check("... at its bottom", at.y < float(notes.well_top) - 10.0, true)
	# Whatever still falls lands first, with the hero away from the Well.
	var p: Player = _world.players[1]
	var landing := level.spawn_rect.get_center()
	p.position = Vector3(landing.x, level.height_at(landing.x, landing.y), landing.y)
	_tick_run(5.0)
	_world.enemies.clear()
	var solids := _solids()
	p.position = at + Vector3(3.0, 0.1, 0.0)
	p.alive = true
	_tick_run(1.0)
	var pack: Array = []
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1 and Vector2(_world.enemies.pos[i].x, _world.enemies.pos[i].z) \
				.distance_to(middle) < float(notes.well_radius):
			pack.append(i)
	_check("a pack wakes below (%d)" % pack.size(), pack.size() >= 9, true)
	_tick_run(1.0)
	_check("no steps while it lives", _solids(), solids)
	for i: int in pack:
		Combat.deal(_world, {"kind": "none"}, {"kind": "enemy", "id": i}, 1.0e9, "physical", 0.0, {})
	_tick_run(1.0)
	_check("steps come out once it is dead", _solids() > solids + 8, true)
	var walked := _walk(level, middle)
	var out := middle + Vector2(float(notes.well_radius) + 5.0, 0.0)
	var climbed := false
	for k in 8:
		out = middle + Vector2.from_angle(TAU * k / 8.0) * (float(notes.well_radius) + 5.0)
		climbed = climbed or _reached(level, walked, out, 1)
	_check("... and lead out of the Well", climbed, true)


func _objects(kind: String) -> Array:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == kind)


func _solids() -> int:
	return _world.solids.list.size()


func _tick_run(seconds: float) -> void:
	_world.run_time += seconds
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


func _check(what: String, got: Variant, expected: Variant) -> void:
	if got != expected:
		_failed += 1
		print("[test] FAILED: %s: expected %s, got %s" % [what, expected, got])
