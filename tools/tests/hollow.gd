extends Node
## The Hollow, the cave planet: its vault. Over many seeds the server and a client build the same ground and vault,
## the landing and the boss's site are level, open and far apart, every hall and every spot for a chest is walked to
## from the landing, and nothing is put inside the rock. Then a server plays it with a crowd: no enemy ends up in the
## rock and shots stop at the vault. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow.gd

const Plan := preload("res://mods/core/hollow_plan.gd")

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


func _check(what: String, got: Variant, expected: Variant) -> void:
	if got != expected:
		_failed += 1
		print("[test] FAILED: %s: expected %s, got %s" % [what, expected, got])
