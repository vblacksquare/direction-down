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
	_check_kept()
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
	var outside := level.distance_outside(altar.pos)
	_check("out in the fog, well past the border of the map", [outside >= Altar.OUT.x, outside <= Altar.OUT.y], [true, true])
	_check("... and short of where the fog lets nobody on", outside + Altar.BEYOND < level.fog_depth(), true)
	_check("its words reach the border, and not far into the map", [Altar.WORDS_REACH > Altar.OUT.y,
		Altar.WORDS_REACH - Altar.OUT.x < 20.0], [true, true])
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
	_check("it takes 30% of their health from everybody, wherever they are", [_health(a), _health(b)],
		[[full * 0.7, full * 0.7], [full * 0.7, full * 0.7]])
	_check("... from the weak their share of it, and from the fallen", [_health(weak), weak.alive, _health(dead)],
		[[3.5, full * 0.7], true, [0.0, full * 0.7]])
	_world.ref_heal({"kind": "player", "id": 1}, 1000.0)
	_check("no healing brings it back", a.hp, full * 0.7)
	_world.set_modifier({"kind": "player", "id": 1}, "test", {"max_health": 100.0})
	_check("... and of what comes later it keeps its share too", a.stats["max_health"], (full + 100.0) * 0.7)
	_world.set_modifier({"kind": "player", "id": 1}, "test", {})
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


## A saved run gives nothing of it back: neither to those who are here already nor to those who come back later.
func _check_kept() -> void:
	var here: Player = _world.players[1]
	var full := float(here.stats["max_health"])
	var save := _world.keeper.gather()
	_check("the save holds what was taken from everybody", save.mod_data.get("core", {}).get(Altar.TAKEN, {}),
		{"T1": 30.0, "T2": 30.0, "T3": 30.0, "T4": 30.0})
	here.modifiers.clear()
	here.restat()
	here.hp = 50.0
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": true})
	_check("a new run knows nothing of it", _world.keeper.gather().mod_data.get("core", {}), {})
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.mod_data))
	data.core[Altar.TAKEN]["T5"] = 30.0
	Hooks.emit("run.load", {"world": _world, "data": data})
	_check("those who are here have it taken again, and keep their health", _health(here), [50.0, full])
	var later := _player(5, Vector3.ZERO)
	later.hp = 50.0
	var joined := {"world": _world, "player": {"kind": "player", "id": 5}, "name": "T5", "returning": true}
	Hooks.emit("player.joined", joined)
	_check("... and so do those who come back later", _health(later), [50.0, full])
	Hooks.emit("player.joined", joined)
	_check("... once", _health(later), [50.0, full])
	_world.players.erase(5)
	later.queue_free()
	here.hp = full
	Hooks.emit("run.load", {"world": _world, "data": {"core": {Altar.TAKEN: {"T1": "much", "nobody": 30.0}}}})
	_check("a broken save does no harm", _health(here), [full, full])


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
	var fallen: Player = _world.players[4]
	_check("the fallen are back, and it is taken from them too", [fallen.alive, fallen.stats["max_health"]],
		[true, (_world.players[1] as Player).stats["max_health"]])
	_check("... from everybody on the next planet as well", Altar.taken_from(fallen.modifiers), 30.0)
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
	_check("a second altar takes its share of what is left", snappedf(Altar.taken_from(_world.players[1].modifiers), 0.01), 51.0)
	_world.run_time += Altar.OPENING
	_world.objects.use(_world.players[1], altar)
	_wait(Altar.READY + 1.0)
	_check("everybody at the altar: a few seconds", _world.stages._asked.get("wanted", {}), {"stage": 8, "planet": END})
	_world.stages.forget_request()


func _health(p: Player) -> Array:
	return [snappedf(p.hp, 0.001), snappedf(float(p.stats["max_health"]), 0.001)]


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
