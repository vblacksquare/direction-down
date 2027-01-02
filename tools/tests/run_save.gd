extends Node
## The saved run on real Worlds: saved on arrival, gone on with in a new World with everything as it was, removed when the
## run ends, and never taken from a file that is broken, of another version or of other mods. Exits with code 1 if a
## check fails. The run over processes, with the server killed, is run_save_net.gd.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_save.gd

const DRAWN_START := true
const NOBODY := {"kind": "none", "id": 0}

var _world: World
var _failed := 0
var _path := "user://run_save_test_%d.json" % OS.get_process_id()
var _loads: Array = []
var _done_said := 0
var _started: Array = []
var _bad_mod := false


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	Hooks.on("run.started", func(ctx: Dictionary) -> void: _started.append(ctx.resumed))
	Hooks.on("run.save", func(ctx: Dictionary) -> void:
		ctx.data["test_mod"] = {"fame": 7, "seen": ["a", "b"], "nested": {"yes": true}}
		if _bad_mod:
			ctx.data["bad_mod"] = {"node": self})
	Hooks.on("run.load", func(ctx: Dictionary) -> void: _loads.append(ctx.data.get("test_mod")))
	# A mod's currency and its objectives: set up anew on every planet, filled as it is played.
	ModApi.new(ModInfo.new()).currency({"id": "t_coin", "start": 1.0, "keep": true})
	Hooks.on("level.changed", func(ctx: Dictionary) -> void:
		ctx.world.objectives.set_objective("t_goal", {"text": "T_GOAL", "progress": 0.0, "position": Vector3(1.0, 2.0, 3.0),
			"color": Color.RED, "values": [int(ctx.stage)]})
		ctx.world.objectives.set_objective("t_run", {"text": "T_RUN", "progress": 0.5, "done": true}))
	Hooks.on("objective.done", func(_ctx: Dictionary) -> void: _done_said += 1)
	_run()


func _run() -> void:
	RunSave.remove(_path)
	await _check_saving_and_going_on()
	_check_files()
	_check_writing()
	_check_server_switches()
	await _check_menu()
	for p: String in [_path, _path + ".old", _path + ".tmp"]:
		DirAccess.remove_absolute(p)
	print("[test] run_save: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_saving_and_going_on() -> void:
	GameModeDef.select("trial")
	RunOptions.select({"difficulty": "hard", "modifiers": ["last_life"]})
	_make_world({})
	await _frames(3)
	_world.stages.begin(_world.stages.choose("run"))
	await _frames(3)
	var anna := _join(1, "Anna", "cyborg")
	var boris := _join(2, "Boris", "archer")
	var clara := _join(3, "Clara", "navij")
	_check("nothing is saved before the run has begun", RunSave.exists(_path), false)
	_tick()
	var first := _saved()
	_check("saved at the first tick: stage, players, difficulty", [first.level.stage, first.players.keys(),
		first.level.options.difficulty, first.level.options.modifiers],
		[0, ["Anna", "Boris", "Clara"], "hard", ["last_life"]])

	# A planet is played: loot, gold, wounds, a death, one who drops out.
	_world.give_item(anna, "skill_sprint", 2)
	anna.gold = 123.0
	anna.packs_off = ["vows"]
	boris.packs_off = ["brink"]
	boris.hp = 41.0
	_world.stats.record_of("Anna").kills = 12
	_world.stats.facts.add(anna.peer_id, "elites", 3)
	_world.currencies.add(anna, "t_coin", 6.0)
	_world.on_killed(NOBODY, {"kind": "player", "id": clara.peer_id}, {})
	_check("mid-planet nothing is written", _saved().players.Anna.gold, first.players.Anna.gold)
	_world.director.alarms.raise("natives")
	_world._on_peer_left(boris.peer_id, "Boris")
	_world.paused = false
	_world.run_time = 500.0
	_bad_mod = true
	_world.variations.owe({"dead_star_shard": 1})
	_world.journey.depart(false)
	_fly()
	_tick()
	await _frames(3)
	_bad_mod = false
	var offered := anna.star_offer.duplicate()
	var save := _saved()
	_check("a boss's shard is saved: in the bag with its three, or still owed to who is away",
		[int(save.players.Anna.items.get("dead_star_shard", 0)), Array(save.players.Anna.star_offer), offered.size(),
		int(save.players.Boris.owed.get("dead_star_shard", 0))], [1, Array(offered), 3, 1])
	_check("saved on arriving: the second planet", [save.level.stage, save.level.cleared, save.level.planet],
		[1, 1, Journey.planet_at(1, _world.run_seed)])
	_check("... with those who are away and the fallen", [save.players.keys(), save.players.Clara.alive,
		save.players.Boris.hp], [["Anna", "Clara", "Boris"], false, 41.0])
	_check("... what a mod keeps, and nothing of one that hands over an object", [save.mod_data.has("test_mod"),
		save.mod_data.has("bad_mod")], [true, false])
	_check("... a mod's currency and the objectives of the planet", [save.purses, save.objectives.keys(),
		save.objectives.t_run.done], [{"Anna": {"t_coin": 7.0}}, ["t_goal", "t_run"], true])
	var before := _picture()
	var done_before := _done_said

	# The server dies here. What happened since the arrival is lost with it.
	_world.give_item(anna, "skill_sprint", 5)
	anna.gold = 0.0
	_world.run_time += 100.0
	_drop_world()
	await _frames(3)

	var found := RunSave.load_file(_path)
	_check("the file reads back and fits", [found.error, RunKeeper.unfit(found.save)], ["", ""])
	var loaded: Dictionary = found.save
	RunOptions.forget()
	RunOptions.select(loaded.level.options)
	_started.clear()
	_make_world(loaded)
	await _frames(3)
	var after := _picture()
	for key: String in ["level", "time", "difficulty", "cleared", "alarms", "objects", "stats", "facts", "run_id", "camps"]:
		_check("going on, the same %s" % key, after[key], before[key])
	_check("the run is gone on with", _world.keeper.resuming, true)

	var lobby := Lobby.new()
	add_child(lobby)
	var settings := MatchSettings.new()
	settings.merge({"mode": "trial", "difficulty": "hard", "modifiers": ["last_life"]})
	lobby.setup_server(_world, settings, true, "secret")
	lobby.members[9] = {"character": "", "ready": false, "host": true}
	_check("its settings are not to be changed in the lobby", [lobby.change_settings(9, {"difficulty": "normal"}),
		RunOptions.difficulty, lobby.current_state().resumed], [false, "hard", true])
	# Who comes back has the packs of the run, whatever their game has chosen since; a newcomer has their own.
	Net.accepted_peers[4] = "Anna"
	Net.accepted_peers[8] = "Zoe"
	lobby.join(4, "", "", ["harvest"])
	lobby.join(8, "", "", ["harvest"])
	lobby.set_packs(4, [])
	_check("in the lobby of a saved run one's packs are those of the run", [lobby.packs_of(4), lobby.packs_of(8),
		lobby.current_state().packs, lobby.current_state().held_packs],
		[["vows"], ["harvest"], {4: ["vows"], 8: ["harvest"]}, [4]])
	Net.accepted_peers.erase(4)
	Net.accepted_peers.erase(8)
	lobby.members.clear()
	lobby.start()
	_check("the lobby starts it on the saved level", [_world.stages.info.stage, _world.stages.info.seed],
		[1, save.level.seed])
	remove_child(lobby)
	lobby.queue_free()
	_world.lobby = null
	_world.awaiting_players = false

	# Anna and Clara come back, under their names; Boris does not.
	var again := _join(4, "Anna", "archer")
	var dead := _join(5, "Clara", "archer")
	_check("Anna gets her own back, character and all", _entry(again), save.players.Anna)
	_check("... her packs of cards too", [save.players.Anna.packs_off, again.packs_off, save.players.Boris.packs_off,
		save.players.Clara.packs_off], [["vows"], ["vows"], ["brink"], []])
	_check("... with her mod's currency", _world.currencies.of(again, "t_coin"), 7.0)
	_check("... and stands on the ground of the planet", absf(again.position.y - _world.level.height_at(again.position.x, again.position.z)) < 2.0, true)
	_check("Clara, who was dead, still is", [dead.alive, _entry(dead)], [false, save.players.Clara])
	var written: int = _saved().saved_at
	_tick()
	var goal: Dictionary = _world.objectives.list.get("t_goal", {})
	_check("the objectives come back with their progress and place", [goal.get("position"), goal.get("color"),
		_world.objectives.list.get("t_run", {}).get("progress")], [Vector3(1.0, 2.0, 3.0), Color.RED, 0.5])
	_check("... and nothing is done a second time", _done_said, done_before)
	_check("the mods are told and get their own back", [_started, _loads.size(), _loads[0]],
		[[true], 1, {"fame": 7.0, "seen": ["a", "b"], "nested": {"yes": true}}])
	_check("... and nothing is written anew", [_saved().saved_at, _saved().players], [written, save.players])

	# Somebody new, in time and late.
	var dina := _join(6, "Dina", "cyborg")
	_joined(dina, "Dina")
	_check("a new player who plays joins the save", _saved().players.keys(), ["Anna", "Clara", "Boris", "Dina"])
	_world.run_time += 1000.0
	var egor := _join(7, "Egor", "cyborg")
	_joined(egor, "Egor")
	_check("... one who only watches does not", [egor.waiting, _saved().players.has("Egor")], [true, false])

	_world.journey.depart(false)
	_fly()
	_tick()
	await _frames(3)
	var third := _saved()
	_check("the next arrival: the third planet, Boris still in it", [third.level.stage, third.players.has("Boris"),
		third.players.Boris.hp, third.players.Boris["items"]], [2, true, 41.0, save.players.Boris["items"]])
	var text := RunSave.summary(third)
	_check("the menu's words name the stage, the planet, the difficulty and the players", ["Этап 3" in text,
		PlanetDef.title_of(Content.planets.get(Journey.planet_at(2, _world.run_seed))) in text, "Anna" in text and "Boris" in text, RunOptions.text_of(third.level.options) in text],
		[true, true, true, true])

	# The run ends: nothing to go back to.
	_world._end_run(false)
	_check("a lost run is removed", RunSave.exists(_path), false)
	_world._reset_run()
	await _frames(3)
	_loads.clear()
	_started.clear()
	_tick()
	_check("the next run is saved in its turn, as a new one", [_saved().level.stage, _saved().run_id != third.run_id,
		_started, _loads], [0, true, [false], []])
	_world.journey.depart(true)
	_check("a won run is removed", [_world.run_over, RunSave.exists(_path)], [true, false])
	_world._reset_run()
	await _frames(3)
	_tick()

	# Who else writes to the file.
	var ours := _saved()
	var other := ours.duplicate(true)
	other.run_id = "0123456789abcdef"
	RunSave.write(_path, other)
	_world.journey.depart(false)
	_fly()
	_tick()
	await _frames(3)
	_check("a file that a newer run has taken is left alone", _saved().run_id, other.run_id)
	_world._end_run(false)
	_check("... and is not removed by the old run's end", _saved().run_id, other.run_id)
	_world._reset_run()
	await _frames(3)
	_tick()
	_check("a run that starts over another's save keeps that one aside", [_saved().run_id == _world.stats.run_id,
		RunSave.run_of(_path + ".old")], [true, other.run_id])
	RunSave.remove(_path)
	_world.journey.depart(false)
	_fly()
	_tick()
	await _frames(3)
	_check("a save that was removed is not brought back", RunSave.exists(_path), false)
	_drop_world()
	await _frames(3)


func _check_files() -> void:
	var good := _sample()
	_check("a good file is taken", [_load(good).error, RunKeeper.unfit(_load(good).save)], ["", ""])
	_check("a missing one is no save", RunSave.load_file(_path + ".nothing").error, "none")
	var text := FileAccess.get_file_as_string(_path)
	for cut: int in [0, 1, text.length() / 2, text.length() - 2]:
		_store(_path, text.left(cut))
		_check("a file cut at %d is broken" % cut, RunSave.load_file(_path).error, "broken")
	for junk: String in ["[1,2]", "{}", "null", "{\"format\": 3}", "not json at all", "[".repeat(5000)]:
		_store(_path, junk)
		_check("junk is broken (%s)" % junk.left(12), RunSave.load_file(_path).error, "broken")
	var next := good.duplicate(true)
	next.version = RunSave.VERSION + 1
	_check("another version is said so", _load(next).error, "version")
	# [what, path into the save, the value put there]
	for bad: Array in [["a negative gold", ["players", "Anna", "gold"], -1], ["a text for health", ["players", "Anna", "hp"], "full"],
			["half an item", ["players", "Anna", "items"], {"skill_sprint": 1.5}], ["a list for a player", ["players", "Anna"], []],
			["a text for packs", ["players", "Anna", "packs_off"], "vows"],
			["a number for a pack", ["players", "Anna", "packs_off"], [1]],
			["no players", ["players"], {}], ["a stage below zero", ["level", "stage"], -1], ["no level", ["level"], null],
			["two barriers", ["players", "Anna", "barrier"], [0.0, 0.0]], ["a long name", ["players"], {"x".repeat(200): {}}],
			["a count of kills that is text", ["stats", "Anna", "kills"], "many"], ["an rng that is none", ["objects_rng"], "abc"],
			["a huge time", ["time"], 1.0e300]]:
		var save := good.duplicate(true)
		_put(save, bad[1], bad[2])
		_check("%s is broken" % bad[0], _load(save).error, "broken")
	# From before API 1.26: a mage's items and what they did, some of it written under today's names too.
	var mage := good.duplicate(true)
	_put(mage, ["players", "Anna", "character"], "mage")
	_put(mage, ["players", "Anna", "items"], {"mage_fire": 1, "mage_hoarded": 6, "ruda_hoarded": 2, "armor_plate": 3})
	_put(mage, ["stats", "Anna", "sources"], {"mage_beam": 40.0, "ruda_beam": 2.0})
	_put(mage, ["stats", "Anna", "dot_items"], {"burn": "mage_sea"})
	_put(mage, ["stats", "Anna", "found"], {"mage_fire": true})
	_put(mage, ["facts", "Anna"], {"core:mage_pyre": 1})
	var read := _load(mage)
	_check("a save with the heroes' former ids is taken", [read.error, RunKeeper.unfit(read.save)], ["", ""])
	_check("... and says today's", [read.save.players.Anna.character, read.save.players.Anna.items,
		read.save.stats.Anna.sources, read.save.stats.Anna.dot_items, read.save.stats.Anna.found, read.save.facts.Anna],
		["ruda", {"ruda_fire": 1, "ruda_hoarded": 8, "armor_plate": 3}, {"ruda_beam": 42.0}, {"burn": "ruda_sea"},
		{"ruda_fire": true}, {"core:ruda_pyre": 1}])
	# From before Toll's levy left his debt (0.8.1): [items, raised, the items and the raised of today].
	for toll: Array in [
			[{"toll_blade": 2, "toll_debt": 6}, {"toll_debt": {"share": 1, "back": 4}},
				{"toll_blade": 2, "toll_debt": 6, "toll_levy": 5}, {"toll_debt": {"share": 1, "back": 4}, "toll_levy": {"back": 4}}],
			[{"debt_respite": 3}, {}, {"debt_respite": 3, "toll_levy": 1}, {}],
			[{"debt_eye": 3}, {"debt_eye": {"share": 2}}, {"debt_eye": 3, "toll_debt": 3},
				{"debt_eye": {"share": 2}, "toll_debt": {"share": 2}}],
			[{"toll_debt": 2, "debt_pledge": 1}, {}, {"toll_debt": 2, "debt_pledge": 1}, {}]]:
		var save := good.duplicate(true)
		_put(save, ["players", "Anna", "character"], "toll")
		_put(save, ["players", "Anna", "items"], toll[0])
		_put(save, ["players", "Anna", "raised"], toll[1])
		var loaded_toll := _load(save)
		_check("Toll of a save with %s has both halves of his debt" % [toll[0]], [loaded_toll.error,
			RunKeeper.unfit(loaded_toll.save), loaded_toll.save.players.Anna.items, loaded_toll.save.players.Anna.raised],
			["", "", toll[2], toll[3]])
	# From before Hex's rail and mortar went into its ultimate (0.9.0): the same.
	for hex: Array in [
			[{"hex_guns": 2, "hex_rail": 3, "hex_mortar": 1, "hot_swap": 2, "hex_overrun": 3}, {"hex_rail": {"damage": 2}, "hex_overrun": {"blast": 1, "cooldown": 1}},
				{"hex_guns": 2, "hex_overrun": 3, "hex_stomp": 4}, {"hex_overrun": {"cooldown": 1, "arms": 1}, "hex_stomp": {"damage": 3}}],
			[{"rail_split": 1, "mortar_well": 1, "swap_rain": 1}, {}, {"hex_stomp": 1}, {}],
			[{"hex_rail": 2, "overrun_emp": 3}, {"hex_rail": {"damage": 1}, "overrun_emp": {"damage": 2}}, {"hex_overrun": 3, "stomp_pulse": 2},
				{"hex_overrun": {"arms": 2}, "stomp_pulse": {"damage": 1}}],
			[{"hex_rail": 2, "hex_second_leap": 1}, {"hex_rail": {"damage": 1}}, {"hex_second_leap": 1}, {}],
			[{"hex_stomp": 2, "hex_overrun": 1}, {"hex_stomp": {"radius": 1}}, {"hex_stomp": 2, "hex_overrun": 1}, {"hex_stomp": {"radius": 1}}]]:
		var save := good.duplicate(true)
		_put(save, ["players", "Anna", "character"], "hex")
		_put(save, ["players", "Anna", "items"], hex[0])
		_put(save, ["players", "Anna", "raised"], hex[1])
		var loaded_hex := _load(save)
		_check("Hex of a save with %s has the stomp for them" % [hex[0]], [loaded_hex.error,
			RunKeeper.unfit(loaded_hex.save), loaded_hex.save.players.Anna.items, loaded_hex.save.players.Anna.raised],
			["", "", hex[2], hex[3]])
	var old := good.duplicate(true)
	old.level.mode = "story"
	old.level.options.modifiers = ["last_life"]
	_check("a story saved with modifiers, from before the trials, goes on as a trial",
		[_load(old).save.level.mode, _load(old).save.level.options.modifiers], ["trial", ["last_life"]])
	old.level.options.modifiers = []
	old.level.options.erase("packs_off")
	_check("a save from before packs could be left out has every pack", _load(old).save.level.options.packs_off, [])
	old.level.options.packs_off = ["vows"]
	_check("... and those left out are kept", _load(old).save.level.options.packs_off, ["vows"])
	_check("... one without stays the story", _load(old).save.level.mode, "story")
	var older := good.duplicate(true)
	for pname: String in older.players:
		older.players[pname].erase("packs_off")
	var loaded := _load(older)
	_check("a save from before players had packs of their own loads, with every pack for each", [loaded.error,
		RunKeeper.unfit(loaded.save), loaded.save.players.Anna.packs_off], ["", "", []])
	var gone := good.duplicate(true)
	gone.players.Anna.packs_off = ["vows", "gone", "base"]
	var kept: Dictionary = _load(gone).save
	SaveContent.clean_players(kept, false)
	_check("a player's pack that is gone is forgotten, not the run", kept.players.Anna.packs_off, ["vows"])
	var deep: Variant = 1
	for i in RunSave.MAX_DEPTH + 2:
		deep = [deep]
	var nested := good.duplicate(true)
	nested.mod_data = {"m": deep}
	_check("a mod's data nested too deep is broken", _load(nested).error, "broken")

	for unknown: Array in [["an item", ["players", "Anna", "items"], {"no_such_item": 1}],
			["a character", ["players", "Anna", "character"], "nobody"], ["a planet", ["level", "planet"], "nowhere"],
			["a mode", ["level", "mode"], "nothing"], ["a modifier", ["level", "options", "modifiers"], ["nothing"]],
			["an alarm", ["alarms"], ["nothing"]]]:
		var save := good.duplicate(true)
		_put(save, unknown[1], unknown[2])
		_check("%s the game does not know is broken" % unknown[0], RunKeeper.unfit(_load(save).save), "broken")
	var mods := good.duplicate(true)
	mods.mods.append({"id": "some_mod", "version": "1.0.0", "side": "server"})
	_check("a mod that is not here: said so, by the server", RunKeeper.unfit(_load(mods).save), "mods")
	_check("... a client cannot see the server's own mods", RunSave.mods_match(mods.mods, RunSave.mods_here(), false), true)
	var newer := good.duplicate(true)
	newer.mods[0].version = "9.9.9"
	_check("another version of a mod: said so by both", [RunKeeper.unfit(_load(newer).save),
		RunSave.mods_match(newer.mods, RunSave.mods_here(), false)], ["mods", false])
	for error: String in ["none", "broken", "version", "mods"]:
		var key := RunSave.error_key(error)
		_check("there are words for '%s'" % error, str(TranslationServer.translate(key)) != key, true)

	# A crash while writing leaves the old file; one between removing and renaming leaves the new one beside it.
	_store(_path, JSON.stringify(good))
	_store(_path + ".tmp", "{\"half")
	_check("a half-written new file does not hurt the old one", RunSave.load_file(_path).error, "")
	DirAccess.rename_absolute(_path, _path + ".tmp")
	_check("a whole new file that was not renamed yet is found", RunSave.load_file(_path).error, "")
	RunSave.remove(_path)
	_check("removing takes both", RunSave.exists(_path), false)


## A save the reader would refuse is never written over a good one, and what the game itself holds is made fit.
func _check_writing() -> void:
	var good := _sample()
	RunSave.write(_path, good)
	var bad := good.duplicate(true)
	bad.players.Anna.gold = -1.0
	_check("a save that would not read back is not written", [RunSave.write(_path, bad),
		RunSave.load_file(_path).save.players.Anna.gold], [false, good.players.Anna.gold])
	var state := {"character": "cyborg", "items": {}, "gold": 0.0, "hp": -40.0, "mana": INF, "alive": false,
		"waiting": false, "barrier": [-0.0, 0.0, 2.0], "barrier_time": [-0.01, 0.0, 1.0]}
	var entry := RunKeeper.player_entry(state)
	_check("a killing blow's health and a spent barrier are written as zero", [entry.hp, entry.mana, entry.barrier_time],
		[0.0, RunSave.FULL_HEALTH, [0.0, 0.0, 1.0]])
	var budget := [10]
	_check("the mods share one allowance", [RunSave.plain_copy([1, 2, 3, 4], budget).ok,
		RunSave.plain_copy([1, 2, 3, 4, 5, 6], budget).ok, RunSave.plain_copy([1], budget).ok], [true, false, true])
	RunSave.remove(_path)


func _check_server_switches() -> void:
	_check("a server saves to the ordinary file", RunSave.server_path({"server": "true"}), RunSave.DEFAULT_PATH)
	_check("... a test run nowhere", [RunSave.server_path({"test-boss": "1"}), RunSave.server_path({"quit-after-sec": "9"})],
		["", ""])
	_check("... unless it names a file", RunSave.server_path({"test-boss": "1", "run-save": "user://x.json"}), "user://x.json")
	var settings := MatchSettings.new()
	settings.load_from("user://no_such_server.cfg", {})
	_check("by default a server begins anew", settings.continue_run, false)
	settings.load_from("user://no_such_server.cfg", {"continue": "true"})
	_check("--continue goes on", settings.continue_run, true)
	var cfg := _path + ".cfg"
	_store(cfg, JSON.stringify({"settings": {"continue": true}}))
	var from_file := MatchSettings.new()
	from_file.load_from(cfg, {})
	_check("... and so does \"continue\" in server.cfg", from_file.continue_run, true)
	DirAccess.remove_absolute(cfg)


## The main menu, by gamepad focus, and the lobby's screen.
func _check_menu() -> void:
	Net.args["run-save"] = _path
	RunSave.write(_path, _sample())
	var menu := MainMenu.new()
	get_tree().root.add_child(menu)
	await _frames(2)
	var went: Array = []
	menu.continue_requested.connect(func(pname: String) -> void: went.append(pname))
	_check("a saved run: \"continue\" is there and has the focus", [menu._continue.visible, menu.pad_focus() == menu._continue,
		menu.get_viewport().gui_get_focus_owner() == menu._continue], [true, true, true])
	_check("... with what the save holds under it", "Anna" in menu._save_text.text and "Этап %d" % (_sample().level.stage + 1) in menu._save_text.text, true)
	menu._on_new_run()
	await _frames(2)
	var page: Modal = menu.find_children("*", "", false, false).filter(func(c: Node) -> bool: return c is Modal)[0]
	var focused := menu.get_viewport().gui_get_focus_owner()
	_check("Play asks before a new run takes its place, the focus on \"cancel\"", [menu.select.visible,
		focused != null and page.is_ancestor_of(focused), (focused as Button).text], [false, true, "ОТМЕНА"])
	page.pad_back()
	await _frames(2)
	_check("... gamepad B leaves the question", [is_instance_valid(page), menu.select.visible,
		menu.get_viewport().gui_get_focus_owner() == menu._play], [false, false, true])
	menu._name.text = "Zoya"
	menu._continue.pressed.emit()
	_check("continuing goes on under one's own name", went, ["Zoya"])
	menu.set_failure("")
	var alone := _sample().duplicate(true)
	alone.players = {"Anna": alone.players.Anna}
	RunSave.write(_path, alone)
	menu._continue.pressed.emit()
	_check("... a run played alone under the name it was played under", went.back(), "Anna")
	_store(_path, "{")
	menu.show_home()
	menu._continue.pressed.emit()
	_check("a broken save: said so, nothing starts", [went.size(), menu._save_text.text, menu._status.text],
		[2, str(TranslationServer.translate("REJECT_SAVE_BROKEN")), str(TranslationServer.translate("REJECT_SAVE_BROKEN"))])
	RunSave.remove(_path)
	menu.show_home()
	menu._on_new_run()
	_check("no save: no \"continue\", and Play goes straight on", [menu._continue.visible, menu._save_text.visible,
		menu.select.visible], [false, false, true])
	menu.queue_free()

	var screen := LobbyScreen.new()
	get_tree().root.add_child(screen)
	await _frames(2)
	var settings := MatchSettings.new().to_dict()
	screen.show_state({"open": true, "countdown": 0.0, "settings": settings, "host_known": true,
		"members": [[1, "Anna", "cyborg", false, true]], "resumed": true}, 1)
	_check("the lobby of a saved run: nothing to set, even for the host", [screen.friendly_fire.disabled,
		screen.difficulty_cards.normal.disabled, screen._host_note.text], [true, true,
		str(TranslationServer.translate("LOBBY_RESUMED"))])
	screen.queue_free()
	Net.args.erase("run-save")


# --- Helpers -------------------------------------------------------------------

func _make_world(save: Dictionary) -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(int(save.get("seed", 11)), save)
	_world.set_physics_process(false)
	_world.keeper.path = _path


func _drop_world() -> void:
	remove_child(_world)
	_world.free()
	_world = null


func _join(peer: int, pname: String, character: String) -> Player:
	return _world._join_player(peer, pname, character)


func _joined(p: Player, pname: String) -> void:
	Hooks.emit("player.joined", {"world": _world, "player": {"kind": "player", "id": p.peer_id}, "name": pname,
		"returning": false})


## One: it begins the run, or makes the change of level that was asked for.
func _tick() -> void:
	_world._server_tick(NetConst.PHYS_DT)


func _saved() -> Dictionary:
	var found := RunSave.load_file(_path)
	if found.error != "":
		_check("the save reads", found.error, "")
	return found.save


func _entry(p: Player) -> Dictionary:
	return RunSave.check(JSON.parse_string(JSON.stringify(_wrapped(RunKeeper.player_entry(p.save_state())), "", false,
		true))).save.players.P


## A whole save round one player, so that its entry is read the way a file's is.
func _wrapped(entry: Dictionary) -> Dictionary:
	var save := _sample().duplicate(true)
	save.players = {"P": entry}
	return save


var _kept_sample: Dictionary = {}


## A save as the game writes it, taken from the first World.
func _sample() -> Dictionary:
	if _kept_sample.is_empty():
		_kept_sample = _world.keeper.gather() if _world else {}
	return _kept_sample


## What the players would see of the run, to compare the one before with the one gone on with.
func _picture() -> Dictionary:
	if _kept_sample.is_empty():
		_kept_sample = _world.keeper.gather()
	var objects: Array = []
	for o: Dictionary in _world.objects.list.values():
		objects.append([o.kind, (o.pos as Vector3).snappedf(0.01)])
	var info: Dictionary = _world.level_info()
	var stats := {}
	for pname: String in _world.stats.state():
		var rec: Dictionary = _world.stats.state()[pname]
		stats[pname] = [int(rec.kills), int(rec.deaths), int(rec.picked), snappedf(rec.play_time, 0.001)]
	return {"level": [int(info.seed), int(info.stage), str(info.planet), str(info.mode), RunOptions.state()],
		"time": _world.run_time, "difficulty": _world.difficulty, "cleared": _world.journey.cleared,
		"alarms": _world.director.alarms.raised.duplicate(), "objects": objects, "stats": stats,
		"facts": _world.stats.facts.state(),
		"run_id": _world.stats.run_id, "camps": _world.camps.list.map(func(c: Dictionary) -> Array: return [c.id, c.get("kind", ""), c.get("pos")])}


func _load(save: Dictionary) -> Dictionary:
	_store(_path, JSON.stringify(save, "", false, true))
	return RunSave.load_file(_path)


func _store(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _put(save: Dictionary, keys: Array, value: Variant) -> void:
	var at := save
	for i in keys.size() - 1:
		at = at[keys[i]]
	at[keys.back()] = value


## Aboard the ship: the hatch opens and everybody jumps, in no time (tools/tests/ship_flight.gd has the flight itself).
func _fly() -> void:
	_world.flight.jump()
	_world.flight.jumps_at = _world.run_time
	_world.flight.step()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
