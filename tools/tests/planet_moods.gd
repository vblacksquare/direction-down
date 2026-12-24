extends Node
## The moods of the planets (PlanetMoodDef): three to each planet, picked by the level's seed, the same for everybody
## and in a saved run; a hook may name one; each has its own weather odds and fits the atmosphere. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/planet_moods.gd

const PLANETS := ["", "ashen_coast", "native_city"]
const SEED := 4

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the mods have no problems", Mods.check(), [])
	_check_registry()
	_check_pick()
	_check_air()
	_check_weather()
	_check_level()
	_check_save()
	print("[test] planet_moods: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _of(planet: String) -> Array:
	return Content.planet_moods.values().filter(func(m: PlanetMoodDef) -> bool: return m.planet == planet)


func _check_registry() -> void:
	for planet: String in PLANETS:
		_check("'%s' has three moods" % planet, _of(planet).size(), 3)
		for mood: PlanetMoodDef in _of(planet):
			for id: String in mood.weather:
				_check("%s: its weather %s exists" % [mood.id, id], Content.weathers.has(id), true)


func _check_pick() -> void:
	for planet: String in PLANETS:
		var seen := {}
		var same := true
		for s in 300:
			var picked := PlanetMoodDef.pick(planet, s)
			same = same and picked == PlanetMoodDef.pick(planet, s)
			seen[picked] = true
		_check("'%s': the seed picks the same every time" % planet, same, true)
		_check("'%s': all three come, and no other" % planet, [seen.size(), seen.keys().all(func(id: String) -> bool:
			return PlanetMoodDef.named(planet, id) != null)], [3, true])
	_check("a planet without moods takes none", PlanetMoodDef.pick("nowhere", 3), "")
	_check("a mood of another planet is not taken", PlanetMoodDef.named("", "coast_ash"), null)
	Content.planet_moods["hidden"] = PlanetMoodDef.new({"id": "hidden", "planet": "", "weight": 0.0})
	_check("one of weight 0 is never drawn", range(300).any(func(s: int) -> bool:
		return PlanetMoodDef.pick("", s) == "hidden"), false)
	_check("... but can be named", PlanetMoodDef.named("", "hidden") != null, true)
	Content.planet_moods.erase("hidden")


func _check_air() -> void:
	for mood: PlanetMoodDef in Content.planet_moods.values():
		var wrong := mood.air.keys().filter(func(k: String) -> bool:
			return not LevelAtmosphere.DEFAULTS.has(k) or not LevelAtmosphere.fits(k, mood.air[k]))
		_check("%s: the air fits" % mood.id, wrong, [])
	var coast: PlanetDef = Content.planets["ashen_coast"]
	var air := PlanetMoodDef.air_of(coast, "coast_ash")
	_check("a mood lies over its planet's air", [air.sun_pitch, air.meadow_moss],
		[Content.planet_moods["coast_ash"].air.sun_pitch, coast.atmosphere.meadow_moss])
	_check("... and no mood leaves it as it is", PlanetMoodDef.air_of(coast, ""), coast.atmosphere)
	_check("... the first planet's too", PlanetMoodDef.air_of(null, "plains_cold_day"), {})


func _check_weather() -> void:
	var coast: PlanetDef = Content.planets["ashen_coast"]
	var ash := PlanetMoodDef.named("ashen_coast", "coast_ash")
	_check("no ash without its mood", WeatherClock.chances(coast).get("ash"), 0.0)
	var odds := WeatherClock.chances(coast, ash)
	_check("under it only ash comes", odds.keys().filter(func(id: String) -> bool: return odds[id] > 0.0), ["ash"])
	var clock := WeatherClock.new(9, {"planet": "ashen_coast", "mood": "coast_ash"})
	_check("... on the clock too", [clock.at(0.0).weather, clock.at(2000.0).weather], ["ash", "ash"])


func _check_level() -> void:
	var info := _world.stages.info
	_check("a level has the mood of its seed", info.mood, PlanetMoodDef.pick("", SEED))
	_check("... and is the one asked for again", _world.stages.is_current(_world.stages.choose("run")), true)
	var name_one := func(ctx: Dictionary) -> void: ctx.mood = "plains_mist"
	Hooks.on("level.choose", name_one)
	_check("a mod names one", _world.stages.choose("run").mood, "plains_mist")
	Hooks.off("level.choose", name_one)
	_check("one of another planet is not taken", _world.stages.choose("run", {"mood": "coast_ash"}).mood, info.mood)


func _check_save() -> void:
	var level := {"seed": SEED, "stage": 0, "cleared": 0, "planet": "", "mood": "plains_mist", "data": {},
		"mode": "story", "options": {}}
	_check("a saved run keeps its mood", RunKeeper.level_info({"level": level, "time": 0.0}).mood, "plains_mist")
	level.mood = "gone_with_its_mod"
	_check("a mood no mod has is replaced by the seed's", RunKeeper.level_info({"level": level, "time": 0.0}).mood,
		PlanetMoodDef.pick("", SEED))
	level.erase("mood")
	_check("a save from before moods takes the seed's", RunKeeper.level_info({"level": level, "time": 0.0}).mood,
		PlanetMoodDef.pick("", SEED))


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
