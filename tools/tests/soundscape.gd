extends Node
## The sound of the place: the base game's layers and their sounds, what surrounds a listener on a built level, the
## mix over a simulated 20-minute run (calls rarer as the planet is spent, silent in a fight and after the boss,
## never the same twice in a row), a mod's layers and hooks, and the Soundscape node playing on the dummy driver.
## Prints what was heard in the simulated run. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/soundscape.gd

const STEP := 0.25
## Every place at once, so that every call has a chance.
const EVERYWHERE := {"open": 1.0, "growth": 1.0, "water": 1.0, "ruins": 1.0, "height": 1.0, "border": 1.0}


## What Soundscape reads of a World.
class FakeWorld extends Node:
	var run_over := false
	var paused := false
	var loading_level := false
	var difficulty := 1.0
	var run_time := 0.0
	var level: Level
	var player := Node3D.new()
	var enemy_view := FakeEnemies.new()
	var boss_view := FakeState.new("idle")
	var evacuation_view := FakeState.new("none")

	var away := false

	func planet_left() -> bool:
		return away

	func _init() -> void:
		add_child(player)

	func view_player() -> Node3D:
		return player


class FakeEnemies extends RefCounted:
	var cur: Dictionary = {}

	func is_ally(_slot: int) -> bool:
		return false

	func around(_point: Vector3, _radius: float) -> Dictionary:
		return cur


class FakeState extends RefCounted:
	var state: Dictionary
	## As BossView's: a boss besides the main one.
	var other := false
	var fallen := 0

	func _init(stage: String) -> void:
		state = {"stage": stage}

	func any_running() -> bool:
		return other or state.stage in ["arriving", "fight"]


var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the base game has no problems", Mods.problems, [])
	_check_definitions()
	_check_filters()
	_check_run()
	_check_silence()
	await _check_places()
	_check_node()
	_check_mods()
	print("[test] soundscape: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_definitions() -> void:
	var wrong: Array = []
	for def: AmbienceDef in Content.ambiences.values():
		var sound: SoundDef = Content.sounds.get(def.sound)
		if sound == null or sound.bus != "Ambience" or sound.loop != (def.kind == AmbienceDef.LOOP):
			wrong.append(def.id)
		elif def.kind == AmbienceDef.CALL and sound.files.size() < 3:
			wrong.append(def.id)
		for place in def.places:
			if place not in AmbienceDef.PLACES:
				wrong.append(def.id + ": " + place)
	_check("every layer has its sound on the Ambience bus, calls three takes or more", wrong, [])
	var places := {}
	for def: AmbienceDef in Content.ambiences.values():
		if def.kind == AmbienceDef.LOOP:
			for place in def.places:
				places[place] = true
	_check("every place has a loop of its own", AmbienceDef.PLACES.filter(func(p: String) -> bool:
		return not places.has(p)), [])
	Settings.apply()
	_check("there is a volume slider of its own", Settings.BUSES.get("ambience_volume"), "Ambience")
	_check("... with its bus and its name", [AudioServer.get_bus_index("Ambience") >= 0,
		tr("SETTING_AMBIENCE_VOLUME") != "SETTING_AMBIENCE_VOLUME"], [true, true])


func _check_filters() -> void:
	var def := AmbienceDef.new({"id": "x", "planets": [""], "weather": ["rain"], "min_difficulty": 2.0,
		"max_difficulty": 3.0, "places": ["water", "ruins"]})
	_check("its planet, weather and difficulty", def.belongs("", [], "rain", 2.5), true)
	_check("... another planet", def.belongs("ash", [], "rain", 2.5), false)
	_check("... another weather", def.belongs("", [], "clear", 2.5), false)
	_check("... too early and too late", [def.belongs("", [], "rain", 1.0), def.belongs("", [], "rain", 3.5)],
		[false, false])
	_check("a planet's own list takes it from anywhere", def.belongs("ash", ["x"], "rain", 2.5), true)
	_check("... and keeps the rest out", def.belongs("ash", ["y"], "rain", 2.5), false)
	_check("... but for what names that planet", def.belongs("", ["y"], "rain", 2.5), true)
	_check("it is as loud as the most there is of its places", def.presence({"water": 0.2, "ruins": 0.7}), 0.7)


## Twenty minutes: the difficulty grows from 1 to 5, a fight of 40 s every 2 minutes, the boss at 17 minutes.
func _check_run() -> void:
	var mix := AmbienceMix.new(7)
	var slices: Array = []
	var last := ""
	var repeats := 0
	var in_fight := 0
	var soon_after := 0
	var after_boss := 0
	var kills := 0.0
	var t := 0.0
	var living := {"beast": true, "bird": true, "surfacing": true}
	var late_living := 0
	while t < 1200.0:
		t += STEP
		var fighting := fmod(t, 120.0) > 80.0
		if fighting:
			kills += STEP * 1.5
		var boss_dead := t > 1140.0
		if t > 1140.0 and t - STEP <= 1140.0:
			mix.silence_for()
		var difficulty := 1.0 + t / 300.0
		var spent := AmbienceMix.toll(difficulty, int(kills), boss_dead)
		var heard := mix.step(STEP, {"places": EVERYWHERE, "planet": "", "own": [], "weather": "clear",
			"difficulty": difficulty, "toll": spent, "fight": 1.0 if fighting else 0.0})
		var slice := int(t / 300.0 - 0.0001)
		while slices.size() <= slice:
			slices.append({"calls": {}, "toll": 0.0, "n": 0})
		slices[slice].toll += spent
		slices[slice].n += 1
		if heard == "":
			continue
		slices[slice].calls[heard] = slices[slice].calls.get(heard, 0) + 1
		if heard == last:
			repeats += 1
		last = heard
		if fighting:
			in_fight += 1
		elif fmod(t, 120.0) < AmbienceMix.CALM + 10.0 and t > 120.0:
			soon_after += 1
		if t > 1140.0 and t < 1140.0 + AmbienceMix.SILENCE + AmbienceMix.RECOVER:
			after_boss += 1
		if spent >= 0.95 and living.has(heard):
			late_living += 1
	var totals: Array = []
	for i in slices.size():
		var total := 0
		for n: int in slices[i].calls.values():
			total += n
		totals.append(total)
		print("  minutes %2d-%2d: toll %.2f, %2d calls %s" % [i * 5, i * 5 + 5, slices[i].toll / slices[i].n, total,
			slices[i].calls])
	_check("calls get rarer as the run goes on", totals[0] > totals[2] and totals[2] >= totals[3], true)
	_check("... several a minute at most at first", totals[0] >= 6 and totals[0] <= 15, true)
	_check("never the same one twice in a row", repeats, 0)
	_check("none in a fight", in_fight, 0)
	_check("none right after it either", soon_after, 0)
	_check("a silence after the boss", after_boss, 0)
	_check("nothing living calls once the planet is spent", late_living, 0)
	var wind: AmbienceDef = Content.ambiences["height"]
	var insects: AmbienceDef = Content.ambiences["insects"]
	_check("the wind grows as the living goes", wind.fades < 0.0 and insects.fades >= 1.0, true)


func _check_silence() -> void:
	var mix := AmbienceMix.new(3)
	var ctx := {"places": EVERYWHERE, "planet": "", "own": [], "weather": "clear", "difficulty": 1.0, "toll": 0.0, "fight": 0.0}
	for i in 40:
		mix.step(STEP, ctx)
	_check("the loops come in", [mix.levels["planet"], mix.levels["water"]], [1.0, 1.0])
	_check("... under water only what is of it at full", mix.levels["underwater"], 0.0)
	ctx.places = {"water": 1.0, "underwater": 1.0}
	for i in 40:
		mix.step(STEP, ctx)
	_check("under water the rest is faint", [snappedf(mix.levels["planet"], 0.01), mix.levels["underwater"]], [0.15, 1.0])
	ctx.fight = 1.0
	for i in 40:
		mix.step(STEP, ctx)
	_check("a fight hushes the insects, not the wind", [mix.levels["insects"] < 0.25, mix.levels["underwater"]], [true, 1.0])
	ctx.fight = 0.0
	for i in 8:
		mix.step(STEP, ctx)
	_check("they stay hushed a while", mix.hush, 1.0)
	mix.silence_for(2.0)
	for i in 8:
		mix.step(STEP, ctx)
	_check("the silence takes everything", mix.levels.values().max(), 0.0)
	for i in int((AmbienceMix.RECOVER + 10.0) / STEP):
		mix.step(STEP, ctx)
	_check("... and then it comes back", [mix.silence, mix.levels["underwater"]], [0.0, 1.0])
	_check("difficulty and kills spend the planet", [AmbienceMix.toll(1.0, 0), AmbienceMix.toll(4.0, 500),
		AmbienceMix.toll(1.0, 0, true)], [0.0, 1.0, 1.0])
	_check("heavy music is a fight too", [AmbienceMix.fight(0, 0.2), AmbienceMix.fight(0, 0.8),
		AmbienceMix.fight(AmbienceMix.FIGHT_FULL, 0.0)], [0.0, 1.0, 1.0])


## A real level: what is told apart at places found on it.
func _check_places() -> void:
	var level := Level.new()
	add_child(level)
	await level.build(12345, true)
	var places := AmbiencePlaces.new(level)
	var layout := level.layout
	var half := int(level.map_half) - 2
	var found := {"water": Vector3.INF, "open": Vector3.INF, "growth": Vector3.INF}
	for x in range(-half + 30, half - 30, 3):
		for z in range(-half + 30, half - 30, 3):
			var p := Vector3(x, layout.terrain_at(x, z), z)
			if found.water == Vector3.INF and layout.is_water(x, z):
				found.water = p
			var near: Dictionary = places.around(p, p + Vector3.UP * 1.6)
			if found.open == Vector3.INF and near.open > 0.9:
				found.open = p
			if found.growth == Vector3.INF and near.growth > 0.9:
				found.growth = p
	_check("the level has water, open ground and tall growth", found.values().has(Vector3.INF), false)
	_check("by the water", places.around(found.water, found.water + Vector3.UP).water, 1.0)
	_check("... and under it", places.around(found.water, found.water - Vector3.UP * 2.0).underwater > 0.9, true)
	var target := level.target_center()
	var ruin: Vector3 = Vector3.INF
	var pieces := {}
	for piece: LevelPieceDef in Content.level_piece_list():
		pieces[piece.id] = piece
	for placed: Dictionary in layout.placements:
		if pieces.has(placed.id) and pieces[placed.id].is_structure() and maxf(absf(placed.center.x), absf(placed.center.z)) < half:
			ruin = placed.center
			break
	_check("among the ruins", places.around(ruin, ruin + Vector3.UP).ruins, 1.0)
	var high: Vector3 = found.open + Vector3.UP * 20.0
	_check("high up the wind is full", places.around(high, high).height, 1.0)
	_check("at the border", places.around(Vector3(half, 0.0, 0.0), Vector3(half, 2.0, 0.0)).border, 1.0)
	_check("... not in the middle", places.around(target, target).border, 0.0)
	var started := Time.get_ticks_usec()
	for i in 100:
		places.around(found.open, found.open + Vector3.UP)
	var each := (Time.get_ticks_usec() - started) / 100.0
	print("  looking round takes %.0f us (four times a second)" % each)
	_check("... cheaply", each < 2000.0, true)
	level.free()


func _check_node() -> void:
	Sfx.enabled = true
	var world := FakeWorld.new()
	add_child(world)
	var scape := Soundscape.new(world, 11)
	add_child(scape)
	scape.set_process(false)
	var frames := func(seconds: float) -> void:
		for i in int(seconds / STEP):
			world.run_time += STEP
			scape.step(STEP)
	frames.call(10.0)
	_check("the bed and the open ground sound", [scape._loops.has("planet"), scape._loops.has("field")], [true, true])
	_check("... not what is not there", scape._loops.has("water"), false)
	var planet: AudioStreamPlayer = scape._loops["planet"].player
	_check("... on the Ambience bus, at full", [String(planet.bus), is_equal_approx(planet.volume_linear, scape._loops["planet"].loud)],
		["Ambience", true])
	frames.call(20.0)
	var calls := scape._calls.filter(func(p: AudioStreamPlayer3D) -> bool: return is_instance_valid(p))
	_check("a call has sounded", calls.size() >= 1, true)
	var call: AudioStreamPlayer3D = calls[0]
	_check("... from far off, at its own loudness", [call.attenuation_model, call.position.length() > 9.0],
		[AudioStreamPlayer3D.ATTENUATION_DISABLED, true])
	for i in 8:
		world.enemy_view.cur[i] = [0, 0, Vector3(3.0, 0.0, 0.0)]
	frames.call(5.0)
	_check("enemies close: the call dies away", scape._calls.size(), 0)
	_check("... the wind stays", scape.mix.levels["planet"], 1.0)
	world.enemy_view.cur.clear()
	scape.heard_kill()
	world.boss_view.state.stage = "fight"
	frames.call(1.0)
	world.boss_view.state.stage = "dead"
	frames.call(3.0)
	_check("the boss is dead: silence", [scape.mix.levels["planet"], Music._hush_for > 0.0], [0.0, true])
	var bus := AudioServer.get_bus_index("Ambience")
	var quiet: AudioEffectAmplify = AudioServer.get_bus_effect(bus, Soundscape._effect_index(bus, "AudioEffectAmplify"))
	_check("... of the weather too", quiet.volume_db < -50.0, true)
	var bed: AudioStreamPlayer = scape._loops["planet"].player
	bed.volume_linear = scape._loops["planet"].loud
	world.away = true
	frames.call(0.5)
	_check("the planet is left: the place dies away, not cut", [bed.volume_linear > 0.0,
		bed.volume_linear < scape._loops["planet"].loud], [true, true])
	frames.call(1.0)
	_check("... and is gone", [scape._loops.size(), scape._calls.size()], [0, 0])
	world.away = false
	frames.call(10.0)
	_check("on the next planet it sounds again", scape._loops.has("planet"), true)
	world.run_time = 1.0
	scape.step(STEP)
	_check("a new run forgets it all", [scape.kills, scape.mix.silence], [0, 0.0])
	world.boss_view.state.stage = "idle"
	world.boss_view.fallen = 1
	scape.step(STEP)
	_check("a boss besides the main one falls: silence again", scape.mix.silence > 0.0, true)
	scape.free()
	_check("its bus is left clean", AudioServer.get_bus_effect_count(bus), 0)
	world.free()
	for p in Sfx.get_children():
		p.free()
	Sfx._voices.clear()
	Sfx._count = 0
	Sfx.reset()
	Sfx.enabled = false


func _check_mods() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/test_mod"
	var api := ModApi.new(info)
	api.ambience({"id": "test_hum", "sound": "amb_pillar", "places": ["swamp"]})
	api.planet({"id": "test_ash", "ambience": ["test_hum", "planet"]})
	_check("a planet names its own set", (Content.planets["test_ash"] as PlanetDef).ambience, ["test_hum", "planet"])
	var doubled := func(ctx: Dictionary) -> void:
		ctx.places["swamp"] = 1.0
		ctx.volume["planet"] = 0.5
	Hooks.on("ambience.update", doubled)
	var mix := AmbienceMix.new(5)
	var ctx := {"world": null, "places": {}, "toll": 0.0, "fight": 0.0, "volume": {}, "planet": "test_ash",
		"own": ["test_hum", "planet"], "weather": "clear", "difficulty": 1.0}
	Hooks.emit("ambience.update", ctx)
	for i in 40:
		mix.step(STEP, ctx)
	_check("a mod's own place and volumes, through the hook", [mix.levels["test_hum"], mix.levels["planet"],
		mix.levels["field"]], [1.0, 0.5, 0.0])
	Hooks.off("ambience.update", doubled)
	api.ambience({"id": "test_hum", "sound": ""})
	_check("an empty sound takes a layer away", Content.ambiences.has("test_hum"), false)
	api.ambience({"id": "test_bad", "sound": "amb_pillar", "kind": "song"})
	_check("an unknown kind is reported", Mods.problems.has('test_mod: ambience test_bad: kind is "loop" or "call", not "song"'), true)
	Content.ambiences.erase("test_bad")
	Content.planets.erase("test_ash")


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
