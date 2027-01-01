extends Node
## The planets of a run are drawn from its seed (Journey.planet_at), over a thousand seeds: four different ones a round,
## the first of each a green one, none twice in a row, every planet of the story comes; the same seed gives the same route
## on the server, on a client and in a run gone on with from a save. With the planets the game has, with ten, with
## one and two, and --start-planet=ID. All of it without a planet where the journey ends (PlanetDef.journey_end): that
## is how a game without one goes on; with one, see chapter_end.gd. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/journey_draw.gd

const DRAWN_START := true
const SEEDS := 1000
## Three rounds of four: enough to see how one round follows another.
const STAGES := 12
const TEN: Array[String] = ["", "ashen_coast", "native_city", "hollow", "salt_waste", "frozen_reach", "storm_roost",
	"great_roots", "warm_mire", "barren_fields"]
const GREEN: Array[String] = ["", "great_roots"]

var _world: World
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	# The game's own end is hidden: no ship flies to it, and round follows round.
	var ends := Content.planets.values().filter(func(def: PlanetDef) -> bool: return def.journey_end)
	_check("the game has an end, and the draw never comes to it", [ends.is_empty(), Journey.ends()], [false, []])
	var real: Dictionary = Content.planets.duplicate()
	_check_seeds("the game's own planets", Journey.route(), GREEN)
	_check_order_of_registration()

	# The ten of the plan, whichever of them the game has so far.
	for id: String in TEN.slice(1):
		Content.planets[id] = PlanetDef.new({"id": id, "green": id in GREEN})
	Content.planets["own_mode_only"] = PlanetDef.new({"id": "own_mode_only", "journey_order": -1, "green": true})
	var pool := Journey.route()
	_check("ten planets on the story, and not the one kept off it", [pool.size(), pool.has("own_mode_only")], [10, false])
	_check_seeds("ten planets", pool, GREEN)
	_check_both_sides()
	_check_saved_run()
	_check_ship_chart()
	_check_start_planet()
	_check_words()

	for few: Array in [[], ["ashen_coast"], ["great_roots"], ["ashen_coast", "native_city", "hollow"]]:
		Content.planets.clear()
		for id: String in few:
			Content.planets[id] = PlanetDef.new({"id": id, "green": id in GREEN})
		var green := [""] + few.filter(func(id: String) -> bool: return id in GREEN)
		_check_seeds("%d on the story %s" % [few.size() + 1, few], Journey.route(), green)
	Content.planets.assign(real)

	print("[test] journey_draw: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


static func _route_of(run_seed: int, stages: int = STAGES) -> Array:
	return range(stages).map(func(stage: int) -> String: return Journey.planet_at(stage, run_seed))


## Every rule of the draw, on SEEDS runs.
func _check_seeds(what: String, pool: Array[String], green: Array) -> void:
	var size := mini(Journey.ROUND, pool.size())
	# What went wrong -> the first seed it did with.
	var wrong := {}
	var seen := {}
	var firsts := {}
	var routes := {}
	for run_seed in SEEDS:
		var route := _route_of(run_seed)
		routes[",".join(PackedStringArray(route.slice(0, size)))] = true
		firsts[route[0]] = true
		for stage in STAGES:
			var id: String = route[stage]
			if not pool.has(id):
				wrong.get_or_add("not on the story", run_seed)
			if stage < size:
				seen[id] = true
			if stage % size == 0 and not green.has(id):
				wrong.get_or_add("a round begins on a planet that is not green", run_seed)
			if stage % size > 0 and route.slice(stage - stage % size, stage).has(id):
				wrong.get_or_add("twice in a round", run_seed)
			if stage > 0 and route[stage - 1] == id and pool.size() > 1:
				wrong.get_or_add("twice in a row", run_seed)
			var next := Journey.planet_after({"stage": stage, "planet": id, "run": run_seed})
			if next != Journey.planet_at(stage + 1, run_seed):
				wrong.get_or_add("the next planet is not that of the next stage", run_seed)
		if route != _route_of(run_seed):
			wrong.get_or_add("the same seed, another route", run_seed)
	_check("%s: four different a round, green first, none twice in a row" % what, wrong, {})
	_check("%s: every planet comes in a first round, every green one begins a run" % what,
		[seen.size(), firsts.size()], [pool.size(), green.size()])
	# As many routes as there can be, or as a thousand seeds can show.
	var possible := _routes_possible(pool.size(), green.size())
	_check("%s: the seeds give different routes (%d of %d)" % [what, routes.size(), possible],
		routes.size() >= mini(possible, SEEDS / 2), true)


## How many first rounds there are.
static func _routes_possible(planets: int, green: int) -> int:
	var out := green
	for i in range(1, mini(Journey.ROUND, planets)):
		out *= planets - i
	return out


## Another side may have loaded the mods in another order.
func _check_order_of_registration() -> void:
	var before := range(50).map(func(run_seed: int) -> Array: return _route_of(run_seed))
	var turned: Array = Content.planets.values()
	var real: Dictionary = Content.planets.duplicate()
	turned.reverse()
	Content.planets.clear()
	for def: PlanetDef in turned:
		Content.planets[def.id] = def
	_check("the order the planets were registered in changes nothing",
		range(50).map(func(run_seed: int) -> Array: return _route_of(run_seed)), before)
	Content.planets.assign(real)


## What the server puts into the level's info is all a client needs to name the planets that follow.
func _check_both_sides() -> void:
	var wrong := 0
	for run_seed in 100:
		_world.run_seed = run_seed
		_world.stages.info = {}
		var info := _world.stages.choose("run")
		for stage in 8:
			# As it comes over the line.
			var told: Dictionary = bytes_to_var(var_to_bytes(info))
			var ahead := Stages.after(told)
			_world.stages.info = info
			info = _world.stages.choose("next", {"planet": Journey.planet_after(info)})
			if info.run != run_seed or info.planet != Journey.planet_at(stage + 1, run_seed) \
					or ahead.planet != info.planet or ahead.seed != info.seed:
				wrong += 1
	_check("the client works out the planet and the seed the server chooses", wrong, 0)
	_world.run_seed = 1
	_world.stages.info = {}


func _check_saved_run() -> void:
	var route := _route_of(77)
	var save := {"seed": 77, "time": 500.0, "level": {"seed": 5, "stage": 2, "cleared": 2, "planet": route[2], "mood": "",
		"data": {}, "mode": GameModeDef.STORY, "options": {}}}
	var info := RunKeeper.level_info(save)
	_check("a run gone on with from a save keeps its route", [info.run, Journey.planet_after(info)], [77, route[3]])
	_world.stages.info = info
	_world.journey.reset()
	_world.journey.cleared = 2
	_check("... and knows what it burned before", _world.journey.all_burned(), route.slice(0, 2))
	_world.journey.reset()
	_world.stages.info = {}


## The planets the ship's gyroscope shows ahead are those the run will come to.
func _check_ship_chart() -> void:
	var wrong := 0
	for run_seed in 100:
		var route := _route_of(run_seed)
		_world.stages.info = {"stage": 0, "planet": route[0], "run": run_seed}
		_world.flight.from = route[0]
		_world.flight.to = route[1]
		_world.flight.wanted = {"stage": 1, "planet": route[1]}
		if _world.flight._way().ahead != route.slice(1, 1 + ShipFlight.ROUTE_AHEAD):
			wrong += 1
	_check("the ship's chart shows the planets the run has drawn", wrong, 0)
	_world.stages.info = {}


func _check_start_planet() -> void:
	_world.run_seed = 3
	var route := _route_of(3)
	for id: String in ["hollow", "own_mode_only", ""]:
		Net.args["start-planet"] = id
		var info := _world.stages.choose("run")
		var next := Journey.planet_after(info)
		_check("--start-planet=%s begins there, and the draw goes on" % id,
			[info.planet, next != id, next == route[1] or next == route[0]], [id, true, true])
	Net.args["start-planet"] = "nowhere"
	_check("... an unknown one is left out", _world.stages.choose("run").planet, route[0])
	Net.args.erase("start-planet")
	_world.run_seed = 1


## After the fourth planet the players are on the first stage again, of the next round.
func _check_words() -> void:
	var places := range(9).map(func(stage: int) -> Vector2i: return Journey.place_of(stage))
	_check("four stages a round, then the first again", places, [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2),
		Vector2i(0, 3), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 0)])
	var of := func(stage: int) -> String: return JourneyLabel.text_of({"stage": stage, "cleared": stage})
	var stage_words := Describe.t("HUD_STAGE_CLEARED")
	_check("the label: no round in the first one", [of.call(0), of.call(3)],
		[Describe.t("HUD_STAGE") % 1, stage_words % [4, 3]])
	_check("... and named from the second on", of.call(4), "%s · %s" % [Describe.t("RUN_ROUND") % 2, stage_words % [1, 4]])
	var save := {"time": 60.0, "players": {}, "level": {"stage": 5, "planet": "hollow", "mode": GameModeDef.STORY, "options": {}}}
	_check("a saved run says so too", RunSave.summary(save).begins_with(Describe.t("RUN_ROUND") % 2 + " · "), true)
	Content.journey_route = ["", "hollow"] as Array[String]
	_check("a route a mod has set has no rounds", Journey.place_of(5), Vector2i(0, 5))
	Content.journey_route.clear()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s%s" % ["ok  " if ok else "FAIL", what, "" if ok else ": got %s, want %s" % [got, want]])
