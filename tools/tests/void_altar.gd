extends Node
## The hidden altar (mods/core/void_altar.gd), the only way to the Threshold: on which planets it stands, where on them,
## what it takes and from whom, and the way through its door on a real server-side World. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/void_altar.gd

const DRAWN_START := true
const Altar := preload("res://mods/core/void_altar.gd")
const END := "threshold"
const DT := 0.1

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check_where()
	_check("none on the first planet of a run", _altar(), {})
	await _to(3)
	_check_place()
	_check_secret()
	_check_blood()
	_check_ship_first()
	await _check_way()
	await _check_everybody_there()
	print("[test] void_altar: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## On the last planet of every round, on the one before by chance, and nowhere else.
func _check_where() -> void:
	var early := 0
	var wrong := {}
	for run_seed in 400:
		for stage in 9:
			var stands := Altar.stands_on({"stage": stage, "planet": Journey.planet_at(stage, run_seed), "run": run_seed})
			if stage == 2:
				early += int(stands)
			if stage % 4 == 3 and not stands:
				wrong.get_or_add("missing on the last of a round", [run_seed, stage])
			if stage % 4 < 2 and stands:
				wrong.get_or_add("too early in a round", [run_seed, stage])
	_check("always on the fourth planet of a round, never on the first two", wrong, {})
	_check("on the third one now and then", early > 80 and early < 160, true)
	_check("the same for the server and every client", range(50).all(func(k: int) -> bool:
		var info := {"stage": 2, "planet": "", "run": k}
		return Altar.stands_on(info) == Altar.stands_on(bytes_to_var(var_to_bytes(info)))), true)
	_check("not at the Threshold itself", Altar.stands_on({"stage": 3, "planet": END, "run": 1}), false)
	Content.journey_route = ["", "ashen_coast"] as Array[String]
	_check("not on a route a mod has set", Altar.stands_on({"stage": 3, "planet": "", "run": 1}), false)
	Content.journey_route.clear()
	var real: PlanetDef = Content.planets[END]
	Content.planets.erase(END)
	_check("not without the Threshold", Altar.stands_on({"stage": 3, "planet": "", "run": 1}), false)
	Content.planets[END] = real


func _check_place() -> void:
	var altar := _altar()
	_check("one on the fourth planet", altar.is_empty(), false)
	var level := _world.level
	_check("on the edge of the map, where the fog begins", [level.distance_outside(altar.pos) >= Altar.OUT.x,
		level.distance_outside(altar.pos) <= Altar.OUT.y], [true, true])
	var def := MapObjects.def_of(altar)
	var front: Vector3 = _world.objects._seat(altar.pos, def).basis.z
	_check("the heap to the map, the altar away from it", [
		level.distance_outside(altar.pos - front * (Altar.OUT.y + Altar.WAY_INSIDE)),
		level.distance_outside(altar.pos + front * 4.0) > level.distance_outside(altar.pos)], [0.0, true])
	_check("... and its body with it", (altar.body as Node3D).transform.basis.z.distance_to(front) < 0.01, true)
	_check("the ground knows it is there", level.height_at(altar.pos.x, altar.pos.z) > altar.pos.y + 1.5, true)
	var again := RandomNumberGenerator.new()
	again.seed = 5
	var same := RandomNumberGenerator.new()
	same.seed = 5
	_check("the same seed, the same place", Altar.spot(level, again, []), Altar.spot(level, same, []))


## Nothing tells of it before it is found.
func _check_secret() -> void:
	var def: MapObjectDef = Content.map_objects[Altar.ID]
	_check("on no map, not heard, not to be marked, bots leave it", [def.mark, def.voice, def.ping, def.bot],
		["", "", "-", false])
	_check("no page of the journal tells of it", Content.places.keys().any(func(id: String) -> bool:
		return id.contains("void_altar")), false)


func _check_blood() -> void:
	var altar := _altar()
	var front: Vector3 = _world.objects._seat(altar.pos, MapObjects.def_of(altar)).basis.z
	var a := _player(1, altar.pos - front * 2.5)
	var b := _player(2, Vector3.ZERO)
	var weak := _player(3, Vector3.ZERO)
	var dead := _player(4, Vector3.ZERO)
	dead.alive = false
	dead.hp = 0.0
	weak.hp = 5.0
	var full := float(a.stats["max_health"])
	a.hp = full
	b.hp = full
	_check("from the map it is a heap of stones: no hint at all", InteractHint.text(_world, a), "")
	var def := MapObjects.def_of(altar)
	_check("but the fog has other words there", [def.words.call(_world, altar) != "", def.words_reach >= 20.0], [true, true])
	_world.objects.use(a, altar)
	_check("... and nothing to call upon", [altar.state.get("open", false), a.hp, b.hp], [false, full, full])
	a.position = altar.pos + front * 2.5
	_check("the hint tells the price", InteractHint.text(_world, a).contains("30%"), true)
	_world.objects.use(a, altar)
	_check("it takes 30% of their health from everybody, wherever they are", [a.hp, b.hp], [full * 0.7, full * 0.7])
	_check("... and never the last of it", [weak.hp, weak.alive, dead.hp], [1.0, true, 0.0])
	_check("the hole is open, and everybody is told", [altar.state.get("open"), altar.used, _world.objects.last_note[1]],
		[true, false, "VOID_ALTAR_OPEN"])
	_check("the words are gone: the hole speaks for itself", def.words.call(_world, altar), "")
	_world.objects.use(a, altar)
	_check("nobody steps in while it still opens", [altar.used, a.hp], [false, full * 0.7])
	_world.run_time += Altar.OPENING
	var hint := InteractHint.text(_world, a)
	_check("then the hint is another one", [hint != "", hint.contains("30%")], [true, false])
	a.position = altar.pos - front * 2.5
	_check("... and the hole is there for everybody, from wherever they come", InteractHint.text(_world, a), hint)


## With the ship already taking them the hole leads nowhere.
func _check_ship_first() -> void:
	var altar := _altar()
	_world.evacuation.stage = "burning"
	_world.objects.use(_world.players[1], altar)
	_check("not once the ship has them", [altar.used, _world.journey.cross(END)], [false, false])
	_world.evacuation.stage = "none"


func _check_way() -> void:
	var altar := _altar()
	var cleared := _world.journey.cleared
	_world.objects.use(_world.players[1], altar)
	_check("the one who steps in starts the seconds", [altar.used, _world.objects.last_note[1]], [true, "VOID_ALTAR_LEAVING"])
	_wait(Altar.LEAVING - 1.0)
	_check("... and the others have their time", _world.stages._asked.is_empty(), true)
	_wait(1.5)
	_check("then the whole party goes", _world.stages._asked.get("wanted", {}), {"stage": 4, "planet": END})
	_check("... once", _world.journey.cross(END), false)
	_world.stages.take_request()
	await _settled()
	var info := _world.stages.info
	_check("to the Threshold, as the fifth stage", [info.planet, info.stage], [END, 4])
	_check("the planet left behind was not burned", [_world.journey.cleared, _world.journey.burned.has(END)],
		[cleared, false])
	_check("the fallen are back", (_world.players[4] as Player).alive, true)
	_check("the journey is over there, and has no altar", [Journey.over_at(info), _altar()], [true, {}])


## With the whole party at the altar nobody is waited for.
func _check_everybody_there() -> void:
	await _to(7)
	var altar := _altar()
	_check("one on the last planet of the second round", altar.is_empty(), false)
	var front: Vector3 = _world.objects._seat(altar.pos, MapObjects.def_of(altar)).basis.z
	for p: Player in _world.players.values():
		p.position = altar.pos + front * 3.0
	_world.objects.use(_world.players[1], altar)
	_world.run_time += Altar.OPENING
	_world.objects.use(_world.players[1], altar)
	_wait(Altar.READY + 1.0)
	_check("everybody at the altar: a few seconds", _world.stages._asked.get("wanted", {}), {"stage": 8, "planet": END})
	_world.stages.forget_request()


func _altar() -> Dictionary:
	for o: Dictionary in _world.objects.list.values():
		if o.kind == Altar.ID:
			return o
	return {}


func _to(stage: int) -> void:
	_world.stages.begin(_world.stages.choose("next", {"stage": stage, "planet": Journey.planet_at(stage, 1)}))
	await _settled()


func _settled() -> void:
	while _world.stages.busy():
		_world.stages.step(DT)
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		_world._run_delayed(DT)


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s%s" % ["ok  " if ok else "FAIL", what, "" if ok else ": got %s, want %s" % [got, want]])
