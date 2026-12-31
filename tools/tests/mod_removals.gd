extends Node
## A mod takes away an item, a pack, enemies (the first boss among them), map objects, elites, a planet, a character and
## more (api.remove), and the game goes on: a run is played on a real World, the item browser, the journal, the profile
## page and the character selection open with a profile that names what is gone, and a saved run of an older version of
## the mod goes on after "run.migrate". Exits with code 1 if a check fails or a script error is raised.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_removals.gd

const GONE := {
	"item": ["armor_plate", "ember_heart", "keeper_chain"],
	"pack": ["harvest"],
	"enemy": ["spider", "golem", "rotten_treant"],
	"map object": ["crate", "chest_small", "nest_cache"],
	"elite": ["fiery"],
	"planet": ["ashen_coast", "native_city", "hollow", "salt_waste", "frozen_reach", "storm_roost", "great_roots",
		"warm_mire", "barren_fields"],
	"character": ["cyborg"],
	"camp": ["outpost"],
	"alarm": ["natives"],
	"difficulty": ["hard"],
	"modifier": ["last_life"],
	"weather": ["rain"],
	"sound": ["shotgun_shot"],
	"record": ["briefing"],
	"achievement": ["first_planet"],
}

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_removals_%d" % OS.get_process_id())
var _world: World
var _errors := Errors.new()
var _migrated: Array = []
var _loaded: Array = []


## Every script error raised while it is added.
class Errors extends Logger:
	var lines: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
			type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			lines.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	InputSetup.apply()
	_write_mod()
	Net.args["mods-dir"] = _dir.path_join("packs")
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["mod-dev"] = _dir.path_join("gone")
	Mods.load_all("client")
	OS.add_logger(_errors)
	_run()


func _run() -> void:
	_check_registries()
	await _check_run()
	_check_saves()
	await _check_screens()
	OS.remove_logger(_errors)
	_check("no errors on the way", _errors.lines, [])
	_remove_dir(_dir)
	DirAccess.remove_absolute(_save_path())
	print("[test] mod_removals: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _write_mod() -> void:
	var script := "extends ModBase\n\n\nfunc _mod_init() -> void:\n"
	for kind: String in GONE:
		for id: String in GONE[kind]:
			script += "\tapi.remove(\"%s\", \"%s\")\n" % [kind, id]
	DirAccess.make_dir_recursive_absolute(_dir.path_join("packs"))
	DirAccess.make_dir_recursive_absolute(_dir.path_join("gone"))
	_store(_dir.path_join("gone/mod.json"),
		JSON.stringify({"id": "gone", "version": "2.0.0", "save_from": "1.0", "api": "1.18", "side": "both"}))
	_store(_dir.path_join("gone/main.gd"), script)


func _check_registries() -> void:
	var left: Array = []
	for kind: String in GONE:
		for id: String in GONE[kind]:
			if (Content.get(ContentPatches.KINDS[kind]) as Dictionary).has(id):
				left.append(id)
	_check("everything asked for is gone", left, [])
	_check("... and no typo is reported for it", Mods.check().filter(func(p: String) -> bool: return "unknown" in p), [])
	_check("a removed character's kits and skins go with it",
		[Content.kits.values().filter(func(k: KitDef) -> bool: return k.character == "cyborg"),
		Content.kits.has("archer_cold")], [[], true])
	_check("an elite loses the item it was built from", Content.elites.has("fiery"), false)
	_check("a camp whose cache is gone keeps its guards", [Content.camps.has("nest"), Content.camps.has("outpost"),
		Content.camps["nest"].cache], [true, false, ""])
	_check("... no camp names a removed guard", Content.camps.values().filter(func(c: CampDef) -> bool:
		return c.guards.has("spider") or c.guards.has("golem")), [])
	_check("the cards of a removed pack are not given", Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack == "harvest" and (d.chest_allowed or d.enemy_allowed)), [])
	_check("the pack has no chance in a chest", Content.pack_weights().has("harvest"), false)
	_check("the journey goes without the planet", Journey.route(), [""])
	_check("content that needs what is gone steps aside", [Content.records.has("harbour"),
		Journal.records().any(func(d: RecordDef) -> bool: return d.id == "harbour")], [true, false])
	_check("the removals are listed for the mod", ModLibrary.changed_definitions("gone").filter(
		func(c: Dictionary) -> bool: return c.fields == "").size() >= 20, true)


func _check_run() -> void:
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	GameModeDef.select("story")
	_world = World.new()
	add_child(_world)
	_world.setup_server(11)
	_world.set_physics_process(false)
	_world.keeper.path = _save_path()
	await _frames(3)
	var anna := _world._join_player(1, "Anna", "cyborg")
	var boris := _world._join_player(2, "Boris", "archer")
	_check("a removed character is played as another", [anna.character != "cyborg", Content.characters.has(anna.character)],
		[true, true])
	_world.invulnerable = true
	_world.difficulty_floor = 6.0
	_world.run_time = 600.0
	_world.director.credits = 4000.0
	_world.give_item(anna, "armor_plate")
	_check("a removed item cannot be given", anna.items.has("armor_plate"), false)
	_world.pickups.launch("armor_plate", anna.position, anna)
	_check("... nor thrown out of anything", _world.pickups.list.values().any(func(e: Dictionary) -> bool:
		return e.item == "armor_plate"), false)
	await _play(240)
	_check("enemies came", _world.enemies.alive_count > 0, true)
	var types := {}
	for i in _world.enemies.size:
		if _world.enemies.alive[i]:
			types[_world.enemies.defs[_world.enemies.etype[i]].id] = true
	_check("... none of the removed", types.keys().filter(func(id: String) -> bool: return id in GONE.enemy), [])
	_check("chests stood, none of the removed kinds", [_world.objects.list.size() > 0, _world.objects.list.values().any(
		func(o: Dictionary) -> bool: return o.kind in GONE["map object"])], [true, false])
	var drawn := {}
	for i in 300:
		drawn[_world.objects.roll_item("", {"white": 1.0, "green": 1.0, "red": 1.0})] = true
	_check("chests draw no removed card", drawn.keys().filter(func(id: String) -> bool:
		return id in GONE.item or (Content.items.has(id) and Content.items[id].pack == "harvest")), [])
	# Every object and camp is visited: rewards, caches and ambushes.
	for o: Dictionary in _world.objects.list.values().duplicate():
		anna.gold = 100000.0
		anna.hp = anna.stats.max_health
		anna.teleport(o.pos + Vector3(1.0, 0.2, 0.0))
		_world.objects.use(anna, o)
		await _play(2)
	for camp: Dictionary in _world.camps.list:
		anna.teleport(camp.center + Vector3(2.0, 0.5, 0.0))
		await _play(5)
	await _play(120)
	_check("the first planet has no boss left to call", _world.boss_fight.activate({"kind": "player", "id": 1}), false)
	for i in _world.enemies.size:
		if _world.enemies.alive[i]:
			Combat.deal(_world, {"kind": "player", "id": 2}, {"kind": "enemy", "id": i}, 1.0e9, "pure", 1.0)
	await _play(30)
	_world.on_killed({"kind": "none", "id": 0}, {"kind": "player", "id": boris.peer_id}, {})
	_world.journey.depart(false)
	_fly()
	await _play(5)
	# The only planet left to draw, and then where the journey ends.
	_check("the story goes on to a planet that is there", [_world.stages.info.stage, _world.stages.info.planet],
		[1, "threshold"])
	await _play(120)
	_world.finish_run(false)
	_check("... and ends with a summary", _world.run_summary.players.size(), 2)
	remove_child(_world)
	_world.free()
	_world = null


## Aboard the ship: the hatch opens and everybody jumps, in no time (tools/tests/ship_flight.gd has the flight itself).
func _fly() -> void:
	_world.flight.jump()
	_world.flight.jumps_at = _world.run_time
	_world.flight.step()


func _check_saves() -> void:
	Hooks.on("run.migrate", func(ctx: Dictionary) -> void:
		_migrated.append([ctx.mod, ctx.from, ctx.to, ctx.data.duplicate(true)])
		ctx.data["renamed"] = ctx.data.get("old", 0)
		ctx.data.erase("old")
		for state: Dictionary in ctx.save.players.values():
			if state.items.has("old_boots"):
				state.items["skill_sprint"] = state.items.old_boots
				state.items.erase("old_boots"))
	Hooks.on("run.load", func(ctx: Dictionary) -> void: _loaded.append(ctx.data.get("gone")))
	var mine := RunSave.mods_here()
	var saved := mine.map(func(m: Dictionary) -> Dictionary: return m.duplicate())
	var versions := {"1.0.0": true, "1.5": true, "2.0.0": true, "0.9": false, "2.1": false}
	for old: String in versions:
		for m: Dictionary in saved:
			if m.id == "gone":
				m.version = old
		_check("a save of version %s loads in 2.0.0 (save_from 1.0)" % old, RunSave.mods_match(saved, mine, true),
			versions[old])
	_check("... a client compares the same", [RunSave.mods_match(saved, mine, false),
		RunSave.mods_match([{"id": "core", "version": mine[0].version, "side": "both"}], mine, false)], [false, false])
	for m: Dictionary in saved:
		if m.id == "gone":
			m.version = "1.5.0"
	_check("the changed mods are told apart", RunSave.migrations(saved, mine), [["gone", "1.5.0", "2.0.0"]])

	var player := {"character": "cyborg", "items": {"armor_plate": 3, "old_boots": 2, "never_was": 1, "spear": 1},
		"gold": 5.0, "hp": 50.0, "mana": 0.0, "alive": true, "waiting": false, "own_size": 1.0, "own_time": 1.0,
		"barrier": [0.0, 0.0, 0.0], "barrier_time": [0.0, 0.0, 0.0]}
	var record := {"kills": 1, "damage": 1.0, "taken": 1.0, "deaths": 1, "picked": 1, "sources": {"armor_plate": 4.0},
		"dot_items": {}, "last_hit": {"enemy": "spider", "items": {}}, "killer": {"enemy": "wisp",
		"items": {"ember_heart": 1}, "elite": "fiery"}, "played": true, "play_time": 3.0, "found": {"armor_plate": true},
		"enemies_killed": {"spider": 2}, "bosses_beaten": {}}
	var save := {"format": RunSave.FORMAT, "version": RunSave.VERSION, "run_id": "abc", "saved_at": 1, "seed": 11,
		"objects_rng": "5", "time": 100.0, "difficulty": 2.0, "floor": 1.0, "growth": 0.0, "mods": saved,
		"level": {"seed": 4, "stage": 1, "cleared": 1, "planet": "ashen_coast", "data": {}, "mode": "trial",
			"options": {"difficulty": "hard", "modifiers": ["last_life"]}},
		"settings": {"friendly_fire": false, "max_players": 4, "max_enemies": 100}, "alarms": ["natives"],
		"players": {"Anna": player}, "stats": {"Anna": record}, "facts": {}, "purses": {}, "objectives": {},
		"mod_data": {"gone": {"old": 7}}}
	var read := RunSave.check(JSON.parse_string(JSON.stringify(save)))
	_check("the save reads", read.error, "")
	_check("it fits, though it names what is gone", RunKeeper.unfit(read.save), "")
	_check("... the level first", [read.save.level.planet, read.save.level.options, read.save.alarms],
		["", {"difficulty": "normal", "modifiers": [], "packs_off": []}, []])
	GameModeDef.select("trial")
	_world = World.new()
	add_child(_world)
	_world.setup_server(11, read.save)
	_world.set_physics_process(false)
	_world.keeper.path = _save_path()
	_check("run.migrate was asked once", _migrated, [["gone", "1.5.0", "2.0.0", {"old": 7.0}]])
	var held: Dictionary = _world.saved_players["Anna"]
	_check("... its renaming holds, what is gone is left out", [held.items.keys(), held.character != "cyborg"],
		[["spear", "skill_sprint"], true])
	var kept: Dictionary = _world.stats.state()["Anna"]
	_check("... from the records too", [kept.last_hit, kept.killer.has("elite"), kept.killer.items], [{}, false, {}])
	_world._join_player(1, "Anna", "")
	_world._server_tick(NetConst.PHYS_DT)
	_check("... and \"run.load\" gets what was migrated", _loaded, [{"renamed": 7.0}])
	remove_child(_world)
	_world.free()
	_world = null

	# The same version: a name nobody removed is still a broken file.
	for m: Dictionary in save.mods:
		if m.id == "gone":
			m.version = "2.0.0"
	_check("an unknown item of the same version is not let through",
		RunKeeper.unfit(RunSave.check(JSON.parse_string(JSON.stringify(save))).save), "broken")
	save.players.Anna.items = {"armor_plate": 1}
	_check("... a removed one is", RunKeeper.unfit(RunSave.check(JSON.parse_string(JSON.stringify(save))).save), "")


func _check_screens() -> void:
	# A profile from before the mod: it found, met and played what is gone.
	Profile.load_file(_dir.path_join("profile.json"))
	Profile.data.items_found = ["armor_plate", "fate_core", "keeper_chain"]
	Profile.data.journal.deeds = {"seen:spider": 1, "seen:wisp": 1, "carried:wisp:armor_plate": 1,
		"carried:spider:fate_core": 1, "planet:ashen_coast": 1}
	Profile.data.characters = {"cyborg": {"runs": 3, "wins": 1}}
	Profile.data.enemies_killed = {"spider": 5}
	Profile.data.unlocks = {"first_planet": 1}
	Settings.load_file(_dir.path_join("settings.cfg"))
	var layer := CanvasLayer.new()
	add_child(layer)
	var menu := GameMenu.new()
	layer.add_child(menu)
	var browser := menu.open_items()
	await _frames(2)
	_check("the item browser has no page for the removed pack", browser._pack_cards.has("harvest"), false)
	for id: String in browser._pack_cards:
		browser.show_pack(id)
		for item_id: String in browser._item_cards.keys():
			browser.show_item(item_id)
	_check("... nor a card of a removed item", ItemBrowser.items_of("base").any(
		func(d: ItemDef) -> bool: return d.id == "armor_plate"), false)
	browser.queue_free()
	var journal := JournalScreen.new()
	add_child(journal)
	await _frames(2)
	for tab: String in ["creatures", "places", "records"]:
		journal.show_tab(tab)
		await _frames(1)
		for child: Node in journal._list.get_children():
			if child is Button:
				(child as Button).pressed.emit()
	_check("the journal opens and reads every entry", journal._list.get_child_count() > 0, true)
	journal.queue_free()
	var profile := ProfileScreen.new()
	add_child(profile)
	await _frames(2)
	profile.queue_free()
	var achievements := AchievementsScreen.new()
	add_child(achievements)
	await _frames(2)
	achievements.queue_free()
	var select := CharacterSelect.new()
	add_child(select)
	await _frames(2)
	_check("the character selection offers the rest", [select._ids.has("cyborg"), select._ids.size() > 0], [false, true])
	select.queue_free()
	await _frames(2)


func _play(ticks: int) -> void:
	for i in ticks:
		_world._server_tick(NetConst.PHYS_DT)
		await get_tree().physics_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save_path() -> String:
	return "user://mod_removals_%d.json" % OS.get_process_id()


func _store(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


func _remove_dir(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
