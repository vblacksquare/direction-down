extends Node
## The journey of the story: the route of planets, the vote to go home, and a run over several planets on a real World:
## what the players keep, who comes back, that nothing of the last planet is left and that nothing piles up stage by
## stage. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/journey.gd

const DT := NetConst.PHYS_DT * NetConst.ENEMY_TICK_EVERY
## The planets of the story here: few, so that the travel comes to each a second time. JOURNEY_POOL=id,id has it go round
## others (the first planet is always one of them).
const POOL := "ashen_coast,native_city"
const DRAWN_START := true
const NOBODY := {"kind": "none", "id": 0}
## Counted after every stage; with the same level each time they have to stay where they are.
const COUNTED := {"objects": Performance.OBJECT_COUNT, "nodes": Performance.OBJECT_NODE_COUNT,
	"resources": Performance.OBJECT_RESOURCE_COUNT}

var _world: World
var _failed := 0
var _ended: Array = []
var _changed: Array = []
## Every level of the travel is the very same one.
var _same_level := false


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	Hooks.on("level.changed", func(ctx: Dictionary) -> void: _changed.append([ctx.stage, ctx.planet]))
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		if _same_level:
			ctx.seed = 7)
	_run()


func _run() -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await _frames(3)
	_check("the story comes to ten planets", Journey.route().size(), 10)
	_only(OS.get_environment("JOURNEY_POOL") if OS.has_environment("JOURNEY_POOL") else POOL)
	if not OS.has_environment("JOURNEY_POOL"):
		_check_route()
	_check_vote_rule()
	await _check_travel()
	await _check_home()
	await _check_alone()
	_check_nobody_left()
	print("[test] journey: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Leaves only these planets and the first one, the only green one, on the story, and no planet where the journey ends:
## round follows round here; the end of the story is in chapter_end.gd and chapter_end_net.gd.
func _only(ids: String) -> void:
	for id in Journey.ends():
		Content.planets.erase(id)
	for def: PlanetDef in Content.planets.values():
		def.green = false
		if not def.id in ids.split(","):
			def.journey_order = -1


func _check_route() -> void:
	_check("the story is a journey", [GameModeDef.now().id, Journey.on()], ["story", true])
	_check("the story comes to the first planet, the coast and the last city", Journey.route(),
		["", "ashen_coast", "native_city"])
	_check("... and draws their order", Journey.drawn(), true)
	var others: Dictionary = Content.planets.duplicate()
	Content.planets.erase("ashen_coast")
	Content.planets.erase("native_city")
	_check("with one planet the route is that one", [Journey.route(), Journey.planet_at(0, 1), Journey.planet_at(5, 1)],
		[[""], "", ""])
	Content.planets.assign(others)
	Content.register_planet(PlanetDef.new({"id": "early", "journey_order": 10}))
	Content.register_planet(PlanetDef.new({"id": "own_mode_only", "journey_order": -1}))
	_check("registered planets join it, by their order", Journey.route(), ["", "early", "ashen_coast", "native_city"])
	var drawn: Array = range(5).map(func(stage: int) -> String: return Journey.planet_at(stage, 1))
	_check("a round has each once, then the first planet again (%s)" % [drawn], [drawn[0], drawn.slice(0, 4).all(
		func(id: String) -> bool: return drawn.count(id) == (2 if id == "" else 1)), drawn[4]], ["", true, ""])
	_check("the next planet is that of the next stage", [Journey.planet_after({"stage": 0, "planet": "", "run": 1}),
		Stages.after({"stage": 3, "planet": drawn[3], "run": 1}).planet], [drawn[1], ""])
	_check("from a planet off the route, the next one of the draw",
		Journey.planet_after({"stage": 1, "planet": "own_mode_only", "run": 1}), drawn[2])
	# Saved before the route changed, or sent there by hand: it stands on what the next stage has.
	_check("a run that stands on the next one already does not come to it again",
		Journey.planet_after({"stage": 1, "planet": drawn[2], "run": 1}), drawn[1])
	var api := ModApi.new(ModInfo.from_file("res://tools/tests/mods/example_journey/mod.json"))
	api.journey(["ashen_coast", "nowhere", ""])
	_check("a mod sets the whole route, unknown planets left out", Journey.route(), ["ashen_coast", ""])
	_check("... and it starts there", _world.stages.choose("run").planet, "ashen_coast")
	_check("... and goes round it", [Journey.drawn(), Journey.planet_at(1, 1), Journey.planet_at(2, 1)],
		[false, "", "ashen_coast"])
	api.journey(["", "early", "ashen_coast"])
	# Saved when the route was another: its third stage now has the coast, and the run stands on it already.
	_check("a run saved on another route goes on from the planet it stands on, not back to it", [
		Journey.planet_after({"stage": 4, "planet": "ashen_coast"}), Stages.after({"stage": 3, "planet": "early"}).planet],
		["", "ashen_coast"])
	Content.journey_route.clear()
	GameModeDef.select("story")
	GameModeDef.current.planet = "ashen_coast"
	_check("a mode's own planet is where it starts, and nothing is drawn", [Journey.drawn(), Journey.planet_at(0, 1),
		Journey.planet_at(1, 1)], [false, "ashen_coast", "native_city"])
	GameModeDef.current.planet = ""
	for id: String in ["early", "own_mode_only"]:
		Content.planets.erase(id)


func _check_vote_rule() -> void:
	_check("nobody voted: on", Evacuation.goes_home([], [1, 2]), false)
	_check("half is not enough", Evacuation.goes_home([1, 2], [1, 2, 3, 4]), false)
	_check("more than half is", Evacuation.goes_home([1, 2, 3], [1, 2, 3, 4]), true)
	_check("alone: one's own vote", Evacuation.goes_home([1], [1]), true)
	_check("votes of those left behind do not count", Evacuation.goes_home([2], [1]), false)


func _check_travel() -> void:
	_same_level = true
	_world.stages.begin(_world.stages.choose("run"))
	await _frames(3)
	var four: Array[Player] = []
	for peer: int in [1, 2, 3, 4]:
		four.append(_join(peer))
	var a := four[0]
	var b := four[1]
	var dead := four[2]
	var late := four[3]
	_world.give_item(a, "skill_sprint", 2)
	a.gold = 123.0
	var items := a.items.duplicate()
	var hooks := _hooks()
	var counts: Array = []
	var planets: Array = []
	# Twice round the three planets, so that what a planet leaves behind is seen the second time.
	for stage in 6:
		await _frames(3)
		var before := _world.level
		a.hp = 37.0
		dead.alive = true
		_world.on_killed(NOBODY, {"kind": "player", "id": dead.peer_id}, {})
		late.alive = false
		late.waiting = true
		_world.saved_players["Gone"] = dead.save_state()
		var time := _world.run_time + 100.0
		_world.run_time = time
		var difficulty := _world._compute_difficulty()
		_kill_boss()
		_check("stage %d: the finale is the way off" % stage, _world.evacuation.stage, "charge")
		_skip(3.1)
		_place(a)
		_place(b)
		_check("... the ship is called", _world.evacuation.try_leave(a), true)
		# Something of every kind to leave behind.
		_world.enemies.spawn(_world.enemies.defs[0].id, _world.level.target_center() + Vector3(30.0, 2.0, 0.0), {}, 1.0)
		_world.projectiles.spawn(Content.projectiles.keys()[0], NOBODY, Vector3(0.0, 30.0, 0.0), Vector3(1.0, 0.0, 0.0), 1.0)
		_world.pickups.list[9999] = {"id": 9999, "item": "skill_sprint", "pos": Vector3.ZERO}
		_world.after(999.0, func() -> void: pass)
		_world.director.credits = 500.0
		(_world.objects.list.values()[0] as Dictionary).used = true
		_world.item_triggers._ready_at[[1, "x"]] = 1.0e9
		_world.item_triggers._memory["x"] = 7
		if stage == 0:
			_check("the natives raise the alarm", _world.director.alarms.raise("natives"), true)
		_world.run_time = _world.evacuation.ends_at - 0.01
		_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
		_check("... the run goes on", [_world.run_over, _ended], [false, []])
		_check("... aboard the ship first", [_world.flight.stage, _world.level == before, a.hp], ["flying", true, 37.0])
		_fly()
		_world._server_tick(NetConst.PHYS_DT)
		await _frames(3)
		_check("... on the next planet", [_world.level != before, _world.stages.info.stage, _world.journey.cleared,
			_world.level_info().cleared], [true, stage + 1, stage + 1, stage + 1])
		planets.append(_world.stages.info.planet)
		_check("... everybody who was out is back", four.map(func(p: Player) -> bool: return p.alive and not p.waiting),
			[true, true, true, true])
		_check("... one who is gone too", [_world.saved_players["Gone"].alive, _world.saved_players["Gone"].waiting],
			[true, false])
		# A shard of a dead star for every boss killed comes aboard, nothing else.
		var kept := a.items.duplicate()
		var shards := int(kept.get("dead_star_shard", 0))
		kept.erase("dead_star_shard")
		_check("... the living keep health and items; the gold became experience", [a.hp, a.gold, kept], [37.0, 0.0, items])
		_check("... and have a shard of a dead star for each boss so far", shards, stage + 1)
		_check("... the fallen come back whole", dead.hp, dead.stats.max_health, 0.01)
		_check("... the clock goes on", _world.run_time >= time, true)
		var harder := _world._compute_difficulty()
		_check("... and it is harder than time alone would make it", harder > difficulty * 1.1, true)
		_check("nothing is left: enemies, shots, throws, attacks, timers", [_world.enemies.alive_count,
			_world.projectiles.count, _world.thrown.flights.size() + _world.thrown.landed.size(),
			_world.enemy_attacks.casts.size(), _world._delayed.size()], [0, 0, 0, 0, 0])
		_check("... loot of the last planet, the director's purse", [_world.pickups.list.has(9999), _world.director.credits],
			[false, 0.0])
		_check("... the boss and the way off", [_world.boss_fight.stage, _world.evacuation.stage,
			_world.evacuation.homeward.size(), _world.evacuation.saved], ["idle", "none", 0, []])
		_check("... no handler more than at the start", _hooks(), hooks)
		var camped := _world.camps.list.filter(func(c: Dictionary) -> bool:
			return c.cache >= 0 and int(_world.objects.list.get(c.cache, {}).get("state", {}).get("camp", -1)) == c.id)
		var guards := 0
		for c: Dictionary in _world.camps.list:
			guards += c.members.size()
		_check("... nests and outposts are the new level's, caches and all", [_world.camps.list.is_empty(),
			camped.size() == _world.camps.list.size(), _world.enemies.posts.size() <= guards], [false, true, true])
		_check("... terminals, altars and chests are fresh",
			_world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.used), [])
		_check("... item cooldowns and counters start over",
			[_world.item_triggers._ready_at.size(), _world.item_triggers._memory.size()], [0, 0])
		var planet: PlanetDef = Content.planets.get(_world.stages.info.planet)
		_check("... the sea comes only where the planet has one", _world.level.tide != null,
			planet != null and not planet.tide.is_empty())
		_check("... the alarm stays raised: the planet's people are warned", _world.director.alarms.raised, ["natives"] as Array[String])
		counts.append(_counts())
		_world.saved_players.clear()
	_check("the stages came in order", _changed.map(func(c: Array) -> int: return c[0]), [1, 2, 3, 4, 5, 6])
	_check("... through the planets this run has drawn", planets,
		range(1, 7).map(func(stage: int) -> String: return Journey.planet_at(stage, _world.run_seed)))
	for name: String in COUNTED:
		var seen: Array = counts.map(func(c: Dictionary) -> int: return c[name])
		# Stages 3 and 6 are on the same planet with the same seed.
		_check("%s do not pile up (%s)" % [name, seen], seen[5] <= seen[2] + 8, true)
	var memory: Array = counts.map(func(c: Dictionary) -> int: return c.memory)
	_check("memory does not grow with the stages (%s)" % [memory], memory[5] - memory[2] < 4 * 1024 * 1024, true)
	_same_level = false
	_world._reset_run()
	await _frames(3)
	_check("a new run starts with no alarm", _world.director.alarms.raised, [] as Array[String])


## Three of four vote for home: the run ends there, won, with the planets counted.
func _check_home() -> void:
	_check("a new run starts at the first planet", [_world.stages.info.stage, _world.stages.info.planet,
		_world.journey.cleared, _world.level_info().cleared], [0, "", 0, 0])
	_ended.clear()
	var crew: Array = _world.players.values()
	# First round: two of four is no majority.
	_kill_boss()
	_skip(3.1)
	for p: Player in crew:
		_place(p)
	_world.evacuation.try_leave(crew[0])
	for p: Player in crew:
		_world.evacuation.try_leave(p)
	_check("who presses with the first one votes for nothing", _world.evacuation.homeward.size(), 0)
	_skip(Evacuation.SAME_WISH + 0.1)
	for p: Player in [crew[0], crew[1]]:
		_world.evacuation.try_leave(p)
	_check("two votes of four", _world.evacuation.homeward.size(), 2)
	_world.evacuation.try_leave(crew[1])
	_check("a vote can be taken back", _world.evacuation.homeward.size(), 1)
	_world.evacuation.try_leave(crew[1])
	_world.run_time = _world.evacuation.ends_at - 0.01
	_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
	_fly()
	_world._server_tick(NetConst.PHYS_DT)
	await _frames(3)
	_check("half the crew does not turn the ship", [_world.run_over, _world.stages.info.stage], [false, 1])
	_kill_boss()
	_skip(3.1)
	for p: Player in crew:
		_place(p)
	_world.evacuation.try_leave(crew[0])
	_skip(Evacuation.SAME_WISH + 0.1)
	for p: Player in [crew[0], crew[1], crew[2]]:
		_world.evacuation.try_leave(p)
	_world.run_time = _world.evacuation.ends_at - 0.01
	_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
	_check("three of four do: home, the run is won", [_world.run_over, _ended], [true, [true]])
	_check("... with both planets counted", [_world.run_summary.planets, _world.run_summary.stage], [2, 1])
	_world.stats.tick(1.0)
	var record := _world.stats.record_for(1, true, true)
	_check("... in the players' records too", record.get("planets"), 2)
	_world._reset_run()
	await _frames(3)


## One player: a second press turns the ship home, and no press at all never holds anything up.
func _check_alone() -> void:
	for id: int in [2, 3, 4]:
		_world.players[id].queue_free()
		_world.players.erase(id)
	_ended.clear()
	var a: Player = _world.players[1]
	_kill_boss()
	_skip(3.1)
	_place(a)
	_world.player_interact(a)
	_world.run_time = _world.evacuation.ends_at - 0.01
	_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
	_fly()
	_world._server_tick(NetConst.PHYS_DT)
	await _frames(3)
	_check("alone and only the departure pressed: on", [_world.run_over, _world.stages.info.stage, a.alive], [false, 1, true])
	_kill_boss()
	_skip(3.1)
	_place(a)
	_world.player_interact(a)
	_skip(Evacuation.SAME_WISH + 0.1)
	_world.player_interact(a)
	_world.run_time = _world.evacuation.ends_at - 0.01
	_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
	_check("... pressed again: home", [_world.run_over, _ended, _world.run_summary.planets], [true, [true], 2])
	_world._reset_run()
	await _frames(3)


func _check_nobody_left() -> void:
	_ended.clear()
	var a: Player = _world.players[1]
	_kill_boss()
	_skip(3.1)
	_place(a)
	_world.player_interact(a)
	a.position += Vector3(40.0, 0.0, 0.0)
	_world.run_time = _world.evacuation.ends_at - 0.01
	_skip(Evacuation.LIFT + float(_world.evacuation.rules.burn) + 0.3)
	_check("nobody aboard: the run is lost, no next planet", [_world.run_over, _ended, _world.journey.cleared],
		[true, [false], 0])


# --- Helpers -------------------------------------------------------------------

func _join(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	return p


## Puts a player in the middle of the landing zone.
func _place(p: Player) -> void:
	var at := _world.boss_fight.point()
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))


func _kill_boss() -> void:
	var fight := _world.boss_fight
	fight.activate(NOBODY)
	fight.step(60.0)
	# A boss whose phases have a gate stops at the edge of each, and for a moment nothing hurts it.
	for i in 4:
		if fight.stage != "fight":
			break
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": fight.slot}, 1.0e7, "pure", 0.0)
		for tick in 10:
			fight.step(1.0)
	_world.enemies.clear()


func _skip(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		_world.evacuation.step(DT)


## Aboard the ship: the hatch opens and everybody jumps (tools/tests/ship_flight.gd has the flight itself).
func _fly() -> void:
	_world.flight.jump()
	_world.run_time += ShipFlight.FALL + 0.01
	_world.flight.step()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _hooks() -> Dictionary:
	var out := {}
	for event: String in Hooks._handlers:
		out[event] = (Hooks._handlers[event] as Array).size()
	return out


func _counts() -> Dictionary:
	var out := {"memory": int(Performance.get_monitor(Performance.MEMORY_STATIC))}
	for name: String in COUNTED:
		out[name] = int(Performance.get_monitor(COUNTED[name]))
	return out


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
