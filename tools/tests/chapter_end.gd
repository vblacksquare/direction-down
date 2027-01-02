extends Node
## The journey's end (PlanetDef.journey_end). The game's, the Threshold, is hidden (journey_hidden): the ship never flies
## there, the fifth stage is a planet like the others (the way there is the altar, see void_altar.gd). With an end on
## the ship's way, as a mod may have it: over a thousand seeds four different planets and then the end, always; nothing
## is flown to from it. Without such a planet round follows round as before, a mod's route and a mode with a planet of
## its own go on as before, runs saved under the old rounds come to the end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chapter_end.gd

const DRAWN_START := true
const SEEDS := 1000
const END := "threshold"

var _failed := 0
var _world: World


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_check_hidden()
	# From here on the Threshold stands for an end the ship flies to.
	(Content.planets[END] as PlanetDef).journey_hidden = false
	_check("an end on the ship's way", Journey.ends(), [END] as Array[String])
	_check("... which is not drawn among the planets", Journey.route().has(END), false)
	_check_every_seed()
	_check_server_walk()
	_check_old_saves()
	_check_words()
	_check_ship_chart()
	_check_start_planet()
	_check_without_end()
	_check_other_ends()
	_check_fixed_routes()
	_check_endings()
	_check_music()
	print("[test] chapter_end: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The game as it is: no ship goes to the Threshold, and nothing goes on from it.
func _check_hidden() -> void:
	_check("the game's end is not on the ship's way", [Journey.ends(), Journey.route().has(END)],
		[[] as Array[String], false])
	var pool := Journey.route()
	var wrong := {}
	for run_seed in SEEDS:
		var route := _route_of(run_seed, 9)
		if route.any(func(id: String) -> bool: return not pool.has(id)):
			wrong.get_or_add("not a planet of the story", run_seed)
		if route[4] == route[3] or route[4] != "" and not (Content.planets[route[4]] as PlanetDef).green:
			wrong.get_or_add("the fifth is not a green planet other than the fourth", run_seed)
		for stage in 8:
			var info := {"stage": stage, "planet": route[stage], "run": run_seed}
			if not Journey.goes_on(info) or Journey.next_is_end(info) or Journey.planet_after(info) != route[stage + 1]:
				wrong.get_or_add("the ship does not fly on to the next planet", run_seed)
	_check("%d seeds: the fifth stage is a planet like the others, and so on" % SEEDS, wrong, {})
	var there := {"stage": 4, "planet": END, "run": 1, "cleared": 3}
	_check("at the Threshold the journey is over all the same", [Journey.over_at(there), Journey.goes_on(there)],
		[true, false])
	_check("... and it belongs to no round", [Journey.place_of(4, null, END), JourneyLabel.text_of(there)],
		[Vector2i(0, 4), Describe.t("HUD_STAGE_CLEARED") % [5, 3]])
	_check("... unlike the fifth planet", Journey.place_of(4), Vector2i(1, 0))


static func _route_of(run_seed: int, stages: int) -> Array:
	return range(stages).map(func(stage: int) -> String: return Journey.planet_at(stage, run_seed))


func _check_every_seed() -> void:
	var pool := Journey.route()
	var wrong := {}
	for run_seed in SEEDS:
		var route := _route_of(run_seed, 7)
		var first := route.slice(0, 4)
		if first.any(func(id: String) -> bool: return not pool.has(id) or first.count(id) > 1):
			wrong.get_or_add("not four different planets of the story", run_seed)
		if route[0] != "" and not (Content.planets[route[0]] as PlanetDef).green:
			wrong.get_or_add("does not begin on a green one", run_seed)
		if route.slice(4) != [END, END, END]:
			wrong.get_or_add("the end does not follow the fourth", run_seed)
		# As the game walks it: from level to level.
		var info := {"stage": 0, "planet": route[0], "run": run_seed}
		for stage in 4:
			if Journey.over_at(info) or not Journey.goes_on(info):
				wrong.get_or_add("over too soon", run_seed)
			if Journey.next_is_end(info) != (stage == 3):
				wrong.get_or_add("the last flight is not the one from the fourth planet", run_seed)
			info = {"stage": stage + 1, "planet": Journey.planet_after(info), "run": run_seed}
		if info.planet != END or not Journey.over_at(info) or Journey.goes_on(info) or Journey.next_is_end(info):
			wrong.get_or_add("the journey is not over at the end", run_seed)
		if Journey.planet_after(info) != END:
			wrong.get_or_add("something follows the end", run_seed)
	_check("%d seeds: four planets and then the end" % SEEDS, wrong, {})


## The same as the server chooses its levels and a client works out the next one.
func _check_server_walk() -> void:
	var wrong := 0
	for run_seed in 50:
		_world.run_seed = run_seed
		_world.stages.info = {}
		var info := _world.stages.choose("run")
		for stage in 4:
			var ahead := Stages.after(bytes_to_var(var_to_bytes(info)))
			_world.stages.info = info
			info = _world.stages.choose("next", {"planet": Journey.planet_after(info)})
			if ahead.planet != info.planet or ahead.seed != info.seed:
				wrong += 1
		if info.stage != 4 or info.planet != END:
			wrong += 1
	_check("the server's fifth level is the Threshold, and a client knows it ahead", wrong, 0)
	_world.run_seed = 1
	_world.stages.info = {}


## A run saved under the old rounds, on any stage, flies to the end after the planet it stands on.
func _check_old_saves() -> void:
	var pool := Journey.route()
	for stage: int in [0, 2, 3, 4, 5, 9]:
		var planet: String = pool[stage % pool.size()] if stage >= 3 else Journey.planet_at(stage, 77)
		var save := {"seed": 77, "time": 500.0, "level": {"seed": 5, "stage": stage, "cleared": stage, "planet": planet,
			"mood": "", "data": {}, "mode": GameModeDef.STORY, "options": {}}}
		var info := RunKeeper.level_info(save)
		_check("saved on stage %d: the end comes after %s" % [stage + 1, "the fourth" if stage < 3 else "this planet"],
			[Journey.over_at(info), Journey.planet_after(info) == END], [false, stage >= 3])
		_world.stages.info = info
		_world.journey.reset()
		_world.journey.cleared = stage
		var burned := _world.journey.all_burned()
		_check("... and it has not burned the end already", [burned.size(), burned.has(END)], [stage, false])
	_world.journey.reset()
	_world.stages.info = {}


func _check_words() -> void:
	var places := range(6).map(func(stage: int) -> Vector2i: return Journey.place_of(stage))
	_check("no rounds with an end: stages are counted on", places, range(6).map(func(stage: int) -> Vector2i:
		return Vector2i(0, stage)))
	_check("the label names stage 5", JourneyLabel.text_of({"stage": 4, "cleared": 4}),
		Describe.t("HUD_STAGE_CLEARED") % [5, 4])
	var save := {"time": 60.0, "players": {}, "level": {"stage": 4, "planet": END, "mode": GameModeDef.STORY,
		"options": {}}}
	var text := RunSave.summary(save)
	_check("a saved run says where it stands", [text.contains(Describe.t("PLANET_THRESHOLD")), text.contains("5"),
		text.contains(Describe.t("RUN_ROUND") % 2)], [true, true, false])


## The gyroscope of the flight shows nothing past the end.
func _check_ship_chart() -> void:
	var route := _route_of(5, 5)
	_world.stages.info = {"stage": 3, "planet": route[3], "run": 5}
	_world.flight.from = route[3]
	_world.flight.to = END
	_world.flight.wanted = {"stage": 4, "planet": END}
	_check("on the last flight only the Threshold is ahead", _world.flight._way().ahead, [END])
	_world.stages.info = {"stage": 2, "planet": route[2], "run": 5}
	_world.flight.to = route[3]
	_world.flight.wanted = {"stage": 3, "planet": route[3]}
	_check("... on the one before it, the fourth planet and the Threshold", _world.flight._way().ahead, [route[3], END])
	var chart := RouteChart.new()
	add_child(chart)
	chart.setup(ShipBayView.LOOK.duplicate(), {"done": route.slice(0, 4), "ahead": [END]})
	var dark := chart.get_children().filter(func(n: Node) -> bool:
		return n is MeshInstance3D and (n as MeshInstance3D).material_override is StandardMaterial3D)
	_check("... and it is drawn as a hole, not as a planet", dark.size(), 1)
	chart.free()
	_world.stages.info = {}


func _check_start_planet() -> void:
	Net.args["start-planet"] = END
	var info := _world.stages.choose("run")
	Net.args.erase("start-planet")
	_check("--start-planet=threshold begins and ends there", [info.planet, info.stage, Journey.over_at(info)],
		[END, 0, true])


func _check_without_end() -> void:
	var real: Dictionary = Content.planets.duplicate()
	var four := range(100).map(func(run_seed: int) -> Array: return _route_of(run_seed, 4))
	Content.planets.erase(END)
	_check("without such a planet the first round is drawn as before",
		range(100).map(func(run_seed: int) -> Array: return _route_of(run_seed, 4)), four)
	var wrong := 0
	for run_seed in 100:
		var route := _route_of(run_seed, 12)
		var info := {"stage": 3, "planet": route[3], "run": run_seed}
		if Journey.over_at(info) or Journey.next_is_end(info) or Journey.planet_after(info) != route[4] \
				or (route[4] != "" and not (Content.planets[route[4]] as PlanetDef).green):
			wrong += 1
	_check("... and round follows round", [Journey.ends(), wrong, Journey.place_of(4)],
		[[] as Array[String], 0, Vector2i(1, 0)])
	Content.planets.assign(real)


## A mod brings an end of its own: beside the game's, the seed draws one.
func _check_other_ends() -> void:
	Content.planets["own_end"] = PlanetDef.new({"id": "own_end", "journey_end": true})
	_check("an end is not in the draw, whatever its journey_order", Journey.route().has("own_end"), false)
	var drawn := {}
	var wrong := 0
	for run_seed in 100:
		var last := Journey.planet_at(4, run_seed)
		drawn[last] = true
		if last != Journey.planet_at(4, run_seed) or last != Journey.planet_at(9, run_seed):
			wrong += 1
	var both: Array = drawn.keys()
	both.sort()
	_check("with two ends each comes to some runs, the same to one run", [both, wrong], [["own_end", END], 0])
	Content.planets.erase("own_end")


## A mod's route and a mode with a planet of its own go on as they always did, the Threshold or not.
func _check_fixed_routes() -> void:
	Content.journey_route = ["", END, "ashen_coast"] as Array[String]
	var info := {"stage": 1, "planet": END, "run": 1}
	_check("a route a mod has set goes on from the Threshold", [Journey.over_at(info), Journey.goes_on(info),
		Journey.planet_after(info), Journey.planet_at(4, 1)], [false, true, "ashen_coast", END])
	Content.journey_route.clear()
	Content.modes["from_here"] = GameModeDef.new({"id": "from_here", "planet": "ashen_coast", "journey": true})
	var story := GameModeDef.current
	GameModeDef.current = Content.modes["from_here"]
	_check("a mode with a planet of its own has no end", [Journey.over_at({"planet": END}),
		range(8).any(func(stage: int) -> bool: return Journey.planet_at(stage, 1) == END)], [false, false])
	GameModeDef.current = story
	Content.modes.erase("from_here")


## The two victories and the Threshold's own loss, chosen by the facts of the run.
func _check_endings() -> void:
	var facts := {"won": true, "journey": true, "teams": false, "mode": "story", "planet": END, "burned": [],
		"planets": 4, "lost": [], "held": [], "players": 4, "time": 1500.0}
	var order := _ending(facts)
	_check("won with nobody left behind: the last order, aboard", [order.id, order.picture], ["last_order", "ship"])
	_check("... four lines", order.said(facts).map(func(l: Array) -> String: return l[0]),
		["END_ORDER_DONE", "END_ORDER_CHAIN", "END_ORDER_NOBODY", "END_ORDER_EVENING"])
	var alone := facts.merged({"players": 1}, true)
	var short := facts.merged({"lost": ["b", "c"]}, true)
	_check("... told alone, and with some who did not make it", [order.said(alone)[2][0], order.said(short)[2][0],
		EndingDef.worded("{names}", short)], ["END_ORDER_ALONE", "END_ORDER_LOST", "b, c"])
	var stayed := facts.merged({"held": ["a"]}, true)
	var relief := _ending(stayed)
	_check("won with somebody left on watch: the relief, in the hold", [relief.id, relief.picture], ["relief", "hold"])
	_check("... who stayed is named", EndingDef.worded("{held}", stayed), "a")
	_check("... the others fly home", relief.said(stayed)[2][0], "END_RELIEF_HOME")
	_check("... or nobody does", relief.said(facts.merged({"held": ["a"], "lost": ["b", "c", "d"]}, true))[2][0],
		"END_RELIEF_EMPTY")
	_check("... or somebody did not make it", relief.said(facts.merged({"held": ["a"], "lost": ["b"]}, true))[2][0],
		"END_ORDER_LOST")
	_check("both end at home on the same evening", [order.said(facts)[3][0], relief.said(stayed)[3][0]],
		["END_ORDER_EVENING", "END_RELIEF_EVENING"])
	_check("both fit their picture's time", [order.length <= EndingScreen.HOLD_TAKES.y,
		float(order.said(facts).size()) * 4.6 + EndingScreen.SHIP_LEAD + EndingScreen.TAIL <= order.length],
		[true, true])
	var lost := facts.merged({"won": false}, true)
	_check("lost there: its own line", _ending(lost).said(lost)[0][0], "END_LOST_THRESHOLD")
	_check("flown home from a planet on the way: the way home as ever", _ending(facts.merged({"planet": ""}, true)).id,
		"home")


static func _ending(facts: Dictionary) -> EndingDef:
	return EndingDef.choose(Content.endings.values(), facts)


## Under the last lines and the results the ship's slow track, not the run's; only there and only once it is over.
func _check_music() -> void:
	var here := PlanetDef.current
	var track := func(planet: String, over: bool) -> String:
		PlanetDef.current = Content.planets.get(planet)
		_world.run_over = over
		return str(Hooks.emit("music.update", {"world": _world, "track": "run", "intensity": 0.5}).track)
	_check("the end of the chapter is quiet", [track.call(END, true), track.call(END, false),
		track.call("ashen_coast", true)], ["ship", "run", "run"])
	_check("... and the menu's music is left alone",
		Hooks.emit("music.update", {"world": null, "track": "menu", "intensity": 0.0}).track, "menu")
	_world.run_over = false
	PlanetDef.current = here


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s%s" % ["ok  " if ok else "FAIL", what, "" if ok else ": got %s, want %s" % [got, want]])
