extends Node
## The second planet of the base game, the Ashen Coast, and its tide: the planet is registered whole; levels of several
## seeds can be walked on (the boss's site and every spot a chest may take are reached from the spawn with the default
## jump); the sea comes and goes by the clock alone, is announced first, and slows heroes and enemies standing in it;
## a client builds the same ground and shows the sea. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ashen_coast.gd

const ID := "ashen_coast"
const SEEDS := [2, 11, 29]
const SPOTS := 300
const PLACEMENT_SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234]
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
	# Its enemy walks straight at the hero.
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	_check_clock()
	for s: int in SEEDS:
		_check_seed(s)
	_check_placements()
	_check_slows()
	_check_client()
	print("[test] ashen_coast: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Пепельное Взморье", true])
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("ac_")), true)
	_check("... enough of them", own.size() >= 40, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("ac_")), false)
	PlanetDef.current = _planet
	var textures: Dictionary = PlanetDef.dress("textures").terrain
	_check("its own ground, the ancients' slabs from the first", [str(textures.grass.albedo).contains("ashen_coast"),
		str(textures.relic.albedo).contains("planet1")], [true, true])
	_check("its own scatter and horizon", [str(PlanetDef.dress("scatter").bush[0]).contains("ashen_coast"),
		str(PlanetDef.dress("vista")[0].path).contains("ashen_coast")], [true, true])
	_check("weather of its own odds", WeatherClock.chances(_planet).storm > WeatherClock.chances(null).storm, true)
	var heard := Content.ambiences.values().filter(func(d: AmbienceDef) -> bool:
		return d.belongs(ID, _planet.ambience, "clear", 3.0)).map(func(d: AmbienceDef) -> String: return d.id)
	var living := Content.ambient_life.values().filter(func(d: LifeDef) -> bool:
		return d.belongs(ID, _planet.ambient_life, "clear", 3.0)).map(func(d: LifeDef) -> String: return d.id)
	_check("it sounds of the sea, the wind and the harbours",
		["coast_surf", "coast_wind", "coast_harbour"].filter(func(i: String) -> bool: return i not in heard), [])
	_check("... and has spray and its shells", ["coast_spray", "shellback"].filter(func(i: String) -> bool:
		return i not in living), [])
	_check("no meadow by the sea: no insects, grass, moths or midges",
		["field", "growth", "insects"].filter(func(i: String) -> bool: return i in heard)
		+ ["midges", "spores", "hopper", "duskmoth"].filter(func(i: String) -> bool: return i in living), [])
	_check("the first planet hears none of the coast's",
		Content.ambiences["coast_surf"].belongs("", [], "clear", 3.0), false)


func _check_clock() -> void:
	var clock := TideClock.new(5, 100.0, _planet.tide)
	var phases: Array[String] = []
	var heights := {}
	var t := 100.0
	while t < 600.0:
		var now := clock.at(t)
		if phases.is_empty() or phases.back() != now.phase:
			phases.append(now.phase)
		heights[now.phase] = now.height
		t += 0.25
	_check("the sea is out, announced, rises, stays and falls", phases.slice(0, 6),
		[TideClock.LOW, TideClock.WARNING, TideClock.RISING, TideClock.HIGH, TideClock.FALLING, TideClock.LOW] as Array[String])
	_check("low, then high", [snappedf(heights.low, 0.01), snappedf(heights.high, 0.01)],
		[float(_planet.tide.low), float(_planet.tide.high)])
	var again := TideClock.new(5, 100.0, _planet.tide)
	_check("a late joiner has the same sea", [again.at(433.0), again.at(212.0)], [clock.at(433.0), clock.at(212.0)])
	_check("another seed, another time of it", TideClock.new(6, 100.0, _planet.tide).at(170.0) == clock.at(170.0), false)
	_check("the deeper, the slower, up to a limit", [clock.share(0.0), snappedf(clock.share(0.25), 0.01), clock.share(2.0)],
		[1.0, 0.8, 0.6])


## One seed: the ground the sea covers, and that everything that matters can be walked to.
func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var layout := level.layout
	var high := float(level.tide.clock.rules.high)
	var half := level.map_half
	var flooded := 0
	var lowest := 0.0
	var total := 0
	var x := -half
	while x < half:
		var z := -half
		while z < half:
			var y := layout.terrain_at(x, z)
			total += 1
			lowest = minf(lowest, y)
			if y < high - 0.2:
				flooded += 1
			z += 4.0
		x += 4.0
	_check(tag + "the sea covers a good share of the map, not most of it", flooded > total / 8 and flooded < total / 2, true)
	_check(tag + "... nowhere too deep to wade", high - lowest <= LevelPieceDef.MAX_WADE, true)
	_check(tag + "it opens on one side", layout.sea.length(), 1.0)
	_check(tag + "the spawn and the boss's site stay dry", [level.tide.floods(Vector3(0.0, layout.terrain_at(0.0, 0.0), 0.0)),
		level.tide.floods(_target(level))], [false, false])

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	var wet := 0
	for i in SPOTS:
		var p := level.chest_point(rng)
		if not _reached(level, seen, p):
			lost += 1
		if level.tide.floods(p):
			wet += 1
	# A few spots sit in pockets of rock nobody can walk into: the game can drop a chest there on any planet.
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost <= SPOTS / 100, true)
	_check(tag + "... and dry", wet, 0)
	level.free()


## Chests, terminals, the exchanger, altars, nests and outposts: nothing is put where the sea comes.
func _check_placements() -> void:
	var server := _world.level
	var kinds := {}
	var camps := 0
	var wet: Array[String] = []
	for s: int in PLACEMENT_SEEDS:
		var level := Level.new()
		_world.add_child(level)
		level.build(s, false, {"planet": ID})
		_world.level = level
		_world.rng.seed = s
		_world.stages.info.seed = s
		_world.objects.spawn()
		_world.camps.plan()
		for o: Dictionary in _world.objects.list.values():
			kinds[o.kind] = true
			if level.tide.floods(o.pos):
				wet.append("seed %d: %s at %s" % [s, o.kind, o.pos])
		for camp: Dictionary in _world.camps.list:
			camps += 1
			var def: CampDef = Content.camps[camp.kind]
			for k in Camps.RING_CHECKS:
				var at: Vector3 = camp.center + Vector3(def.radius, 0.0, 0.0).rotated(Vector3.UP, TAU * k / Camps.RING_CHECKS)
				at.y = level.height_at(at.x, at.z)
				if level.tide.floods(at):
					wet.append("seed %d: the ring of %s at %s" % [s, camp.kind, at])
		_world.objects.spawn()
		_world.camps.clear()
		_world.level = server
		level.free()
	_world.stages.info.seed = SEEDS[0]
	_world.objects.spawn()
	_world.camps.plan()
	_check("the terminals, the exchanger and the altars were looked at",
		["terminal", "exchanger", "altar_blood", "altar_chance", "altar_challenge"].filter(func(k: String) -> bool: return not kinds.has(k)), [])
	_check("... and nests and outposts", camps > 0, true)
	_check("none of it stands where the sea comes", wet, [] as Array[String])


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


## On the server: the sea holds a hero and an enemy standing in it, and says when it turns.
func _check_slows() -> void:
	var level := _world.level
	var turns: Array[String] = []
	var heard := func(ctx: Dictionary) -> void: turns.append(ctx.phase)
	Hooks.on("tide.changed", heard)
	var t := 0.0
	var high_at := -1.0
	while t < 260.0:
		level.tide.advance(t)
		if high_at < 0.0 and level.tide.phase == TideClock.HIGH:
			high_at = t + 1.0
		t += 0.5
	Hooks.off("tide.changed", heard)
	_check("mods hear every turn of the sea", turns.slice(0, 4),
		[TideClock.WARNING, TideClock.RISING, TideClock.HIGH, TideClock.FALLING] as Array[String])

	var spot := _wet_stretch(level)
	_check("there is a stretch of flats to stand in", spot != Vector3.INF, true)
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	_world.enemies_frozen = true
	var dry := _run_hero(p, spot, 0.0)
	var wet := _run_hero(p, spot, high_at)
	_check("a hero in the sea is slowed", [p.motor.ground_mult < 0.75, wet < dry * 0.8], [true, true])
	_world.enemies_frozen = false

	var enemy_dry := _run_enemy(p, spot, 0.0)
	var enemy_wet := _run_enemy(p, spot, high_at)
	_check("an enemy walks over the flats", enemy_dry > 2.0, true)
	_check("... and is slowed by the sea", enemy_wet < enemy_dry * 0.85, true)


## A spot with flat flooded ground for 14 m towards +z.
func _wet_stretch(level: Level) -> Vector3:
	var high := float(level.tide.clock.rules.high)
	var reach := int(level.map_half) - 30
	for x in range(-reach, reach, 3):
		for z in range(-reach, reach, 3):
			var good := true
			for k in range(-1, 15):
				for side: float in [-1.0, 0.0, 1.0]:
					var y := level.layout.terrain_at(x + side, z + k)
					if y > high - 0.45 or absf(level.height_at(x + side, z + k) - y) > 0.15:
						good = false
						break
				if not good:
					break
			if good:
				return Vector3(x, level.layout.terrain_at(x, z), z)
	return Vector3.INF


## Metres a hero gets in a second running towards +z from `spot` at `time` of the run.
func _run_hero(p: Player, spot: Vector3, time: float) -> float:
	_world.level.tide.advance(time)
	p.position = spot + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	for i in 30:
		p._simulate([0, 0.0, 0.0, PI, 0.0, 0, [], 0], NetConst.PHYS_DT)
	var from := p.position
	for i in 60:
		p._simulate([0, 0.0, -1.0, PI, 0.0, 0, [], 0], NetConst.PHYS_DT)
	return Vector2(p.position.x - from.x, p.position.z - from.z).length()


## Metres a spider gets in a second towards a hero 14 m away.
func _run_enemy(p: Player, spot: Vector3, time: float) -> float:
	_world.level.tide.advance(time)
	p.position = Vector3(spot.x, _world.level.height_at(spot.x, spot.z + 13.0), spot.z + 13.0)
	p.velocity = Vector3.ZERO
	var enemies := _world.enemies
	var i := enemies.spawn("spider", spot, {}, 1.0)
	for k in 15:
		enemies.step(DT)
	var from := enemies.pos[i]
	for k in 30:
		enemies.step(DT)
	var went := Vector2(enemies.pos[i].x - from.x, enemies.pos[i].z - from.z).length()
	enemies.hp[i] = 0.0
	enemies.alive[i] = 0
	enemies.alive_count -= 1
	return went


func _check_client() -> void:
	# The bodies of the structures are part of the ground as well; a client puts them there with the objects.
	_world.objects._clear()
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes],
		[true, true])
	_check("its air is the planet's", level.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
	var view: TideView = level.get_node_or_null("Tide")
	_check("it has the sea", view != null, true)
	if view == null:
		return
	var t := 0.0
	while level.tide.phase != TideClock.WARNING and t < 200.0:
		t += 0.5
		level.update_local(Vector3.ZERO, 0.5, t)
	_check("the tide is announced before it comes", view.words(), tr("TIDE_WARNING"))
	_check("... while the sea is still out", level.tide.height, float(_planet.tide.low))
	_check("... its words go under what stands above them, and the messages under them", view.under(300.0) > 340.0, true)
	# While the next planet is built the old level is out of the tree, and the HUD still asks its sea.
	var holder := level.get_parent()
	holder.remove_child(level)
	_check("... and out of the tree they take no room", view.under(300.0), 300.0)
	holder.add_child(level)
	while level.tide.phase != TideClock.HIGH and t < 300.0:
		t += 0.5
		level.update_local(Vector3.ZERO, 0.5, t)
	_check("the sea it shows stands at the tide's height", snappedf(view.get_node("Sea").position.y, 0.001), float(_planet.tide.high))
	var ground: ShaderMaterial = level.get_node("Terrain").terrain_material()
	_check("... and wets the ground up to it", snappedf(ground.get_shader_parameter("sea_mark"), 0.001), float(_planet.tide.high))
	while level.tide.phase != TideClock.LOW and t < 400.0:
		t += 0.5
		level.update_local(Vector3.ZERO, 0.5, t)
	_check("... which stays wet for a while once the sea has gone",
		float(ground.get_shader_parameter("sea_mark")) > level.tide.height + 0.3, true)
	level.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
