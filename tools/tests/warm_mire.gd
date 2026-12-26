extends Node
## The Warm Mire, a planet of the base game: levels of many seeds are the same on server and client; the landing and
## the boss's site are level and dry; the bog is wadeable and holds who stands in it; the paths, the boss's site, the
## spots a chest may take and every end of a light's way are walked to from the spawn; the lights keep their ways by the
## run's clock, a true one leads to a cache that opens, a false one waits and springs its ambush. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warm_mire.gd

const TIME_LIMIT := 600.0
const ID := "warm_mire"
const Land := preload("res://mods/core/warm_mire_land.gd")
const Lights := preload("res://mods/core/warm_mire_lights.gd")
const View := preload("res://mods/core/warm_mire_light_view.gd")
const DT := 1.0 / 60.0
const SEEDS := [2, 11, 29, 47, 88, 131, 256, 700, 1234, 4096, 9001, 31337]
const SPOTS := 150

var _frames := 0
var _failed := 0
var _world: World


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


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	for s: int in SEEDS:
		_check_seed(s)
	_check_lights()
	print("[test] warm_mire: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	var planet: PlanetDef = Content.planets[ID]
	_check("it has a name and a line", [PlanetDef.title_of(planet), PlanetDef.line_of(planet) != ""], ["Тёплая Топь", true])
	_check("it is not on the journey yet", planet.journey_order < 0, true)
	_check("three moods", Content.planet_moods.values().filter(func(m: PlanetMoodDef) -> bool: return m.planet == ID)
		.size(), 3)
	for id: String in ["warm_water", "stone_mire_lights"]:
		var record: RecordDef = Content.records.get(id)
		_check("record %s has its words" % id, record != null and tr(record.text_key) != record.text_key \
			and tr(record.title_key) != record.title_key, true)


func _level(s: int, visuals: bool = false) -> Level:
	var level := Level.new()
	add_child(level)
	level.build(s, visuals, {"planet": ID})
	return level


func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var started := Time.get_ticks_msec()
	var level := _level(s)
	var layout := level.layout
	print("[test] seed %d built in %d ms" % [s, Time.get_ticks_msec() - started])
	var again := _level(s)
	_check(tag + "the same seed, the same ground", again.layout.terrain == layout.terrain and again.heights == level.heights, true)
	_check(tag + "... and the same ways of the lights", str(again.layout.get_meta("mire")), str(layout.get_meta("mire")))
	again.free()
	var client := _level(s, true)
	_check(tag + "a client builds the same ground", client.layout.terrain == layout.terrain, true)
	client.free()

	var half := level.map_half
	var wet := 0
	var total := 0
	var lowest := 0.0
	var x := -half
	while x < half:
		var z := -half
		while z < half:
			var y := layout.terrain_at(x, z)
			total += 1
			lowest = minf(lowest, y)
			if y < Land.LEVEL - 0.1:
				wet += 1
			z += 4.0
		x += 4.0
	_check(tag + "more bog than path, and paths enough (%d %% wet)" % (wet * 100 / total),
		wet > total * 4 / 10 and wet < total * 75 / 100, true)
	_check(tag + "the bog is never too deep to wade", Land.LEVEL - lowest <= LevelPieceDef.MAX_WADE, true)
	_check(tag + "the landing is level and dry", _level_and_dry(level, level.spawn_rect.grow(-2.0)), true)
	_check(tag + "the boss's site is level and dry", _level_and_dry(level, level.target_rect), true)

	var mire: Dictionary = layout.get_meta("mire")
	var trails: Array = mire.trails
	_check(tag + "three true lights and three false", [trails.filter(func(t: Dictionary) -> bool: return t.honest).size(),
		trails.size()], [3, 6])

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	var lost_ends := 0
	for t: Dictionary in trails:
		var end: Vector2 = t.path[t.path.size() - 1]
		var at := Vector3(end.x, level.height_at(end.x, end.y), end.y)
		if not _reached(level, seen, at):
			lost_ends += 1
		if t.honest:
			_check(tag + "a cache's islet is dry", level.tide.floods(at), false)
		else:
			_check(tag + "an ambush lies in the water", level.tide.floods(at), true)
	_check(tag + "every end of a light's way is walked to", lost_ends, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	var drowned := 0
	for i in SPOTS:
		var p := level.chest_point(rng)
		if not _reached(level, seen, p):
			lost += 1
		if level.tide.floods(p):
			drowned += 1
	_check(tag + "spots for chests are reached (lost at most 2 in 100)", lost <= SPOTS / 50, true)
	_check(tag + "... and dry", drowned, 0)
	_check(tag + "the paths reach every islet of the net dry", _dry_net(level, mire), true)
	level.free()


## On the server: the six lights and the three caches are there; a true light goes by the clock to its cache and is
## over once that is opened; a false one waits, leads, and springs its ambush.
func _check_lights() -> void:
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	p.god = true
	_world.enemies_frozen = true
	_world._physics_process(DT)
	var lights := _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == Lights.WISP)
	var caches := _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == Lights.CACHE)
	_check("six lights and three caches", [lights.size(), caches.size()], [6, 3])
	var honest := lights.filter(func(e: Dictionary) -> bool: return e.state.honest)
	var false_ones := lights.filter(func(e: Dictionary) -> bool: return not e.state.honest)
	if honest.size() != 3 or false_ones.size() != 3 or caches.size() != 3:
		return

	var e: Dictionary = honest[0]
	_check("the same light for everybody", Lights.where(e.state.duplicate(true), 77.7), Lights.where(e.state, 77.7))
	var cache: Dictionary = _world.objects.list[e.memory.cache]
	var over := false
	var far := 0.0
	var first: Vector3 = Lights.where(e.state, 0.0).at
	for k in 1200:
		var now := Lights.where(e.state, k * 0.1)
		var flat := Vector2(now.at.x - cache.pos.x, now.at.z - cache.pos.z).length()
		over = over or (flat < 1.0 and float(now.shown) > 0.9)
		if now.shown > 0.5:
			far = maxf(far, (now.at as Vector3).distance_to(first))
	_check("a true light goes on whether followed or not, and stands over its cache", [over, far > 25.0], [true, true])

	var tick: Callable = Content.entities[Lights.WISP].tick
	var f: Dictionary = false_ones[0]
	var start: Vector3 = f.state.path[0]
	_stand(p, start + Vector3(Lights.FORGET - 5.0, 0.0, 0.0))
	_step(f, tick, 3.0)
	_check("a false light waits for somebody to come near", [f.state.going, Lights.led(f.state, _world.run_time)],
		[false, 0.0])
	_stand(p, start + Vector3(6.0, 0.0, 0.0))
	_step(f, tick, DT)
	_check("... and then leads on", f.state.going, true)
	# Left behind: it goes on until they are far enough, then hangs.
	_step(f, tick, 12.0)
	var waits := Lights.led(f.state, _world.run_time)
	_check("... stops when left behind", [f.state.going, waits > 0.0, waits < Lights.length_of(f.state.path)],
		[false, true, true])
	_stand(p, start + Vector3(Lights.FORGET + 200.0, 0.0, 0.0))
	_step(f, tick, Lights.FORGET_AFTER + 1.0)
	_check("... and goes back when nobody has been near for long", Lights.led(f.state, _world.run_time), 0.0)

	var before := _world.enemies.alive_count
	var shown: Vector3
	for k in 3600:
		shown = Lights.along(f.state.path, Lights.led(f.state, _world.run_time))
		_stand(p, shown + Vector3(4.0, 0.0, 0.0))
		_step(f, tick, DT)
		if f.state.has("sprung"):
			break
	_check("followed to the end, it goes out", [f.state.has("sprung"),
		Lights.where(f.state, _world.run_time + 3.0).shown], [true, 0.0])
	_check("... and the bog gets up round them", _world.enemies.alive_count - before >= 4, true)
	var risen := _world.enemies.alive_count
	_step(f, tick, 2.0)
	_check("... only once", _world.enemies.alive_count, risen)

	_stand(p, cache.pos + Vector3(1.6, 0.0, 0.0))
	_world.objects.use(p, cache)
	_check("its cache opens for nothing", cache.used, true)
	_check("... and that light is not seen again", [e.state.has("out"),
		Lights.where(e.state, _world.run_time + 3.0).shown, honest[1].state.has("out")], [true, 0.0, false])

	_world.entities.clear(false)
	Hooks.emit("run.started", {"world": _world, "seed": _world.run_seed, "resumed": true})
	_check("a run gone on with from a save has its lights too", _world.entities.list.values().filter(
		func(other: Dictionary) -> bool: return other.def == Lights.WISP).size(), 6)

	for entity: Dictionary in [e, f]:
		var view := View.light(entity)
		_world.entities.add_child(view)
		view._process(DT)
		view.free()


func _stand(p: Player, at: Vector3) -> void:
	p.position = Vector3(at.x, _world.level.height_at(at.x, at.z), at.z)


## Runs a light on for `seconds`, a server tick at a time.
func _step(e: Dictionary, tick: Callable, seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.run_time += DT
		tick.call(_world, e, DT)


func _level_and_dry(level: Level, rect: Rect2) -> bool:
	var x := rect.position.x
	while x <= rect.end.x:
		var z := rect.position.y
		while z <= rect.end.y:
			var y := level.layout.terrain_at(x, z)
			if absf(y) > 0.05:
				return false
			z += 2.0
		x += 2.0
	return true


## Every islet of the net is reached from the spawn over ground no deeper than the sunk crossings.
func _dry_net(level: Level, mire: Dictionary) -> bool:
	var seen := _walk(level, Land.SUNK - 0.04)
	var missed := 0
	for n: Vector3 in mire.nodes:
		if maxf(absf(n.x), absf(n.y)) < level.map_half - 15.0 \
				and not _reached(level, seen, Vector3(n.x, level.height_at(n.x, n.y), n.y), 6):
			missed += 1
	# Paths may leave the map and come back; an islet at its edge may only be reached that way.
	return missed <= 3


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


## Cells (1 m) walked to from the spawn: up by no more than a jump, down by anything, never under `floor_at`.
func _walk(level: Level, floor_at: float = -100.0) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-half + i + 0.5, -half + j + 0.5)
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var up := heights[k] + Reachability.STEP
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1 or heights[n] > up or heights[n] < floor_at:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector3, around: int = 1) -> bool:
	var side := int(level.map_half * 2.0)
	var i := clampi(floori(p.x + level.map_half), 0, side - 1)
	var j := clampi(floori(p.z + level.map_half), 0, side - 1)
	for dj in range(-around, around + 1):
		for di in range(-around, around + 1):
			if seen[clampi(j + dj, 0, side - 1) * side + clampi(i + di, 0, side - 1)] == 1:
				return true
	return false


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) != str(want):
		_failed += 1
		printerr("[test] FAIL %s: got %s, want %s" % [what, got, want])
