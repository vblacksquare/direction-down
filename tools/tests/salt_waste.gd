extends Node
## The Salt Waste: the planet is registered whole; over a dozen seeds its level has the court, both plates far apart,
## the boss's site and the landing level, everything walked to from the landing, and open ground between the islands of
## cover; the server and a client build the same of a seed. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_waste.gd

const TIME_LIMIT := 400.0
const Plan := preload("res://mods/core/salt_plan.gd")
const Seal := preload("res://mods/core/salt_seal.gd")

const ID := "salt_waste"
const SEEDS := [2, 11, 29, 47, 88, 131, 317, 700, 1234, 4321, 9001, 65537]
const SPOTS := 300
const DT := 1.0 / 30.0

var _world: World
var _frames := 0
var _failed := 0
var _planet: PlanetDef


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]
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
	_check_many_plans()
	_check_client()
	_check_device()
	_check_gale()
	print("[test] salt_waste: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Соляная Пустошь", true])
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("sw_")), true)
	_check("... fifty of them or more (%d)" % own.size(), own.size() >= 50, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("sw_")), false)
	PlanetDef.current = _planet
	var textures: Dictionary = PlanetDef.dress("textures").terrain
	_check("its own ground, the ancients' slabs from the first", [str(textures.grass.albedo).contains("salt_waste"),
		str(textures.relic.albedo).contains("planet1")], [true, true])
	_check("its own scatter and horizon", [str(PlanetDef.dress("scatter").bush[0]).contains("salt_waste"),
		str(PlanetDef.dress("vista")[0].path).contains("salt_waste")], [true, true])
	_check("clear weather only, the gale is called", [WeatherClock.chances(_planet).clear > 0.0,
		WeatherClock.chances(_planet).salt_gale, WeatherClock.chances(null).salt_gale], [true, 0.0, 0.0])


func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var began := Time.get_ticks_msec()
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var took := Time.get_ticks_msec() - began
	var layout := level.layout
	var again := Plan.generate(s, PlanetDef.pieces_of(_planet), level.rules)
	_check(tag + "the same plan again", [again.terrain == layout.terrain, again.boxes == layout.boxes,
		var_to_str(again.placements) == var_to_str(layout.placements)], [true, true, true])

	var sites := {"salt_court": [], "salt_plate": [], "salt_skull": [], "salt_work": []}
	var covered := {}
	for pl: Dictionary in layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind != "piece" or piece == null:
			continue
		for t: String in sites:
			if piece.has_tag(t):
				sites[t].append(pl.center)
		for z in range(pl.cell.y, pl.cell.y + pl.size.y):
			for x in range(pl.cell.x, pl.cell.x + pl.size.x):
				covered[Vector2i(x, z)] = true
	_check(tag + "one court, two plates, the great works", [sites.salt_court.size(), sites.salt_plate.size(),
		sites.salt_work.size() >= 3, sites.salt_skull.size()], [1, 2, true, 1])
	if sites.salt_plate.size() == 2 and sites.salt_court.size() == 1:
		var a: Vector3 = sites.salt_plate[0]
		var b: Vector3 = sites.salt_plate[1]
		var c: Vector3 = sites.salt_court[0]
		var apart := Vector2(a.x - b.x, a.z - b.z).length()
		_check(tag + "the plates are far apart (%.0f m)" % apart, apart > 75.0 and apart < 150.0, true)
		_check(tag + "... and away from the court", [Vector2(a.x - c.x, a.z - c.z).length() > 40.0,
			Vector2(b.x - c.x, b.z - c.z).length() > 40.0], [true, true])
		_check(tag + "the court is level", _level_round(level, c, 7.0) < 0.3, true)
		_check(tag + "... and so are the plates", maxf(_level_round(level, a, 2.5), _level_round(level, b, 2.5)) < 0.2, true)

	# Open ground: most blocks of the map have nothing on them.
	var bare := 0
	for z in range(layout.ring_blocks, layout.total - layout.ring_blocks):
		for x in range(layout.ring_blocks, layout.total - layout.ring_blocks):
			if not covered.has(Vector2i(x, z)):
				bare += 1
	var share := float(bare) / (layout.map_blocks * layout.map_blocks)
	_check(tag + "more than half of the floor is bare (%.0f %%), but not all of it" % (share * 100.0),
		share > 0.55 and share < 0.85, true)
	_check_framed(layout, tag)

	var target := _target(level)
	_check(tag + "the boss's site and the landing are level",
		[_level_round(level, target, 12.0) < 0.3, _level_round(level, Vector3.ZERO, 12.0) < 0.3], [true, true])
	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, target), true)
	for t: String in ["salt_court", "salt_plate"]:
		for at: Vector3 in sites[t]:
			_check(tag + "%s is walked to" % t, _reached(level, seen, at + Vector3(1.0, 0.0, 1.0)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	var highest := 0.0
	for i in SPOTS:
		var p := level.chest_point(rng)
		highest = maxf(highest, p.y)
		if not _reached(level, seen, p):
			lost += 1
	_check(tag + "spots for chests are reached (lost %d, at most 1 in 100)" % lost, lost <= SPOTS / 100, true)
	print("      built in %d ms, %d placements, %d boxes" % [took, layout.placements.size(), layout.boxes.size()])
	level.free()


## The flat is framed: a giant in every quarter of the sky round the landing, every giant once, the dried shore, and
## the river's bed with brine in it.
func _check_framed(layout: LevelGenerator.Layout, tag: String) -> void:
	var quarters := {}
	var giants := {}
	var cliffs := 0
	for pl: Dictionary in layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind != "piece" or piece == null:
			continue
		var at := Vector2(pl.center.x, pl.center.z)
		cliffs += 1 if piece.has_tag("salt_cliff") else 0
		for t: String in Plan.GIANTS:
			if not piece.has_tag(t):
				continue
			giants[t] = int(giants.get(t, 0)) + 1
			if at.length() < 170.0:
				quarters[(1 if at.x > 0.0 else 3) if absf(at.x) > absf(at.y) else (2 if at.y > 0.0 else 0)] = true
	_check(tag + "a giant in every quarter round the landing", quarters.size(), 4)
	_check(tag + "no giant twice, five or more of them", [giants.values().all(func(n: int) -> bool: return n == 1),
		giants.size() >= 5], [true, true])
	_check(tag + "the cliffs of a dried shore (%d)" % cliffs, cliffs >= 5, true)
	var wet := 0
	for w: float in layout.water:
		wet += 1 if w > LevelGenerator.WATER_NONE else 0
	_check(tag + "brine lies on the floor", wet > 200, true)


## Over many seeds, the plan alone (no terrain): what only a rare seed gets wrong.
func _check_many_plans() -> void:
	var by_tag := {}
	var sorted := PlanetDef.pieces_of(_planet).duplicate()
	sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
	for p: LevelPieceDef in sorted:
		for t: String in p.tags:
			if p.weight > 0.0:
				by_tag.get_or_add(t, []).append(p)
	var bare: Array[int] = []
	var crossed: Array[int] = []
	var broken: Array[int] = []
	# The last four had a giant slid out of its quarter: rarer than one seed in two thousand.
	for s: int in range(500) + [3893016, 37820759, 63749841, 6848799]:
		var plan := Plan._Plan.new()
		plan.rng.seed = s ^ Plan.SALT
		plan.layout = LevelGenerator.blank(Plan.MAP_BLOCKS, Plan.RING_BLOCKS)
		plan.layout.placements.clear()
		plan.by_tag = by_tag
		plan.sites()
		plan.backbone()
		plan.court_and_plates()
		plan.between()
		var quarters := {}
		for pl: Dictionary in plan.layout.placements:
			var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
			var at := Vector2(pl.center.x, pl.center.z)
			if pl.kind == "piece" and piece != null and at.length() < 170.0 \
					and Plan.GIANTS.any(func(t: String) -> bool: return piece.has_tag(t)):
				quarters[(1 if at.x > 0.0 else 3) if absf(at.x) > absf(at.y) else (2 if at.y > 0.0 else 0)] = true
		if quarters.size() < 4:
			bare.append(s)
		var rect: Rect2 = plan.layout.target_rect
		var sites: Array[Vector2] = [plan.court]
		sites.append_array(plan.plates)
		for p: Vector2 in plan.river:
			if rect.grow(8.0).has_point(p) or sites.any(func(q: Vector2) -> bool: return p.distance_to(q) < 15.0):
				crossed.append(s)
				break
		# Nothing stands in its way, and it never jumps.
		var stood := {}
		for pl: Dictionary in plan.layout.placements:
			if pl.kind == "piece":
				for z in int(pl.size.y):
					for x in int(pl.size.x):
						stood[Vector2i(pl.cell) + Vector2i(x, z)] = true
		for k in range(1, plan.river.size()):
			var mid: Vector2 = (plan.river[k - 1] + plan.river[k]) * 0.5
			if plan.river[k - 1].distance_to(plan.river[k]) > 8.0 or (absf(mid.x) < 200.0 and absf(mid.y) < 200.0
					and stood.has(plan.cell_at(mid, Vector2i.ONE))):
				broken.append(s)
				break
	_check("500 plans: a giant in every quarter of each", bare.slice(0, 5), [])
	_check("500 plans: the river keeps off the boss's ground, the court and the plates", crossed.slice(0, 5), [])
	_check("500 plans: the river runs unbroken, nothing put into its bed", broken.slice(0, 5), [])


## How far the ground differs in height within `reach` metres of `at`.
func _level_round(level: Level, at: Vector3, reach: float) -> float:
	var low := INF
	var high := -INF
	var x := -reach
	while x <= reach:
		var z := -reach
		while z <= reach:
			var y := level.layout.terrain_at(at.x + x, at.z + z)
			low = minf(low, y)
			high = maxf(high, y)
			z += 1.0
		x += 1.0
	return high - low


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


## Cells (1 m) walked to from the spawn: up by no more than a jump, down by anything.
func _walk(level: Level) -> PackedByteArray:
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
			if n < 0 or n >= side * side or seen[n] == 1 or heights[n] > up:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector3) -> bool:
	var side := int(level.map_half * 2.0)
	var i := clampi(floori(p.x + level.map_half), 0, side - 1)
	var j := clampi(floori(p.z + level.map_half), 0, side - 1)
	for dj in [0, -1, 1]:
		for di in [0, -1, 1]:
			if seen[clampi(j + dj, 0, side - 1) * side + clampi(i + di, 0, side - 1)] == 1:
				return true
	return false


func _check_client() -> void:
	_world.objects._clear()
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes],
		[true, true])
	_check("its air is the planet's", level.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
	level.free()


## The plates and the seal on the server: one alone opens it, the pair comes, and the hoard is left when both are dead.
func _check_device() -> void:
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	_world.enemies_frozen = true
	_world.objects.spawn()
	Hooks.emit("run.started", {"world": _world, "seed": SEEDS[0], "resumed": false})
	var plates := _entities(Seal.PLATE)
	var seals := _entities(Seal.SEAL)
	_check("two plates and the shut work stand", [plates.size(), seals.size()], [2, 1])
	if plates.size() != 2 or seals.size() != 1:
		return
	Hooks.emit("level.changed", {"world": _world})
	_check("... once only", [_entities(Seal.PLATE).size(), _entities(Seal.SEAL).size()], [2, 1])
	var a: Dictionary = plates[0]
	var b: Dictionary = plates[1]
	var seal: Dictionary = seals[0]
	var at: Vector3 = seal.position
	var linger := float(a.state.linger)
	var apart := Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length()
	# 7.5 m/s is a sprint of the plain hero: there is time to spare.
	_check("a plate stays down longer than the run to the other (%.0f s for %.0f m)" % [linger, apart],
		linger > apart / 7.5 + 4.0, true)
	var under: Array[String] = []
	for o: Dictionary in _world.objects.list.values():
		for spot: Vector3 in [at, a.position, b.position]:
			if Vector2(o.pos.x - spot.x, o.pos.z - spot.z).length() < 2.9:
				under.append(o.kind)
	_check("nothing of the level's lies on a plate or under the work", under, [] as Array[String])

	p.position = a.position
	_tick(0.5)
	_check("a hero holds a plate down", [a.state.held, b.state.held], [true, false])
	p.position = at + Vector3(10.0, 0.0, 0.0)
	_tick(0.5)
	_check("... and left, it stays down a while", [a.state.held, float(a.state.until) > _world.run_time], [false, true])
	_tick(linger + 1.0)
	_check("... then rises", float(a.state.until) < _world.run_time, true)
	p.position = b.position
	_tick(0.5)
	_check("one plate alone opens nothing", [_entities(Seal.SEAL).size(), _entities(Seal.OPENED).size()], [1, 0])

	# Alone: onto one, then off to the other inside the time.
	p.position = a.position
	_tick(0.5)
	p.position = at + Vector3(10.0, 0.0, 0.0)
	_tick(apart / 7.0)
	p.position = b.position
	_tick(0.5)
	_check("the run from one to the other opens it", [_entities(Seal.SEAL).size(), _entities(Seal.OPENED).size()], [0, 1])
	_check("... and the plates stay down", [a.state.open, b.state.open], [true, true])
	_check("no hoard yet", _objects(Seal.HOARD), 0)
	p.position = at + Vector3(30.0, 0.0, 0.0)
	_world._run_delayed(Seal.RISE + 0.1)
	var fights := _world.boss_fight.fights()
	_check("two strong ones rise at once", fights.size(), 2)
	var names: Array[String] = []
	for f: int in fights:
		names.append(str(_world.boss_fight.fight(f).def_id))
	names.sort()
	_check("... the warden and the lamp", names, ["salt_lantern", "salt_warden"] as Array[String])
	_world.boss_fight.step(DT)
	for i in fights.size():
		var slot := int(_world.boss_fight.fight(fights[i]).slot)
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e9, "pure", 0.0)
		_world.enemies.step(DT)
		_check("hoard after %d of them" % (i + 1), _objects(Seal.HOARD), 0 if i == 0 else 1)
	_world.enemies_frozen = false


## The server's clock of gales, run for longer than two of them can take.
func _check_gale() -> void:
	var seen: Array[String] = []
	for second in 500:
		Hooks.emit("run.tick", {"world": _world, "delta": 1.0, "time": _world.run_time + second})
		var now := str(_world.level.weather.called.get("weather", ""))
		if seen.is_empty() or seen.back() != now:
			seen.append(now)
	_check("a gale comes, passes and comes again", seen.slice(0, 4), ["", "salt_gale", "", "salt_gale"])


func _entities(def_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in _world.entities.list.values():
		if e.def == def_id:
			out.append(e)
	return out


func _objects(kind: String) -> int:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == kind).size()


## Lets the run's clock go on by `seconds`, the entities ticking.
func _tick(seconds: float) -> void:
	var t := 0.0
	while t < seconds - 0.001:
		_world.run_time += DT
		_world.tick += 1
		_world.entities.step(DT)
		t += DT


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
