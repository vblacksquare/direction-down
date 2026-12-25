extends Node
## The local player profile: the file (saving, migration, broken files, atomic writing), a run counted
## once however often it is recorded, what the server records for a player, the client crediting it, the
## real profile left alone by tests, mods' data, and the statistics page's layout at several sizes.
## Works on its own files in user://, deleted at the end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/profile.gd

const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1280, 960), Vector2i(1920, 1080),
	Vector2i(2560, 1080)]

## Per process, so that parallel runs do not share it.
var _dir := "user://test_profile_%d" % OS.get_process_id()
var _path := _dir + "/profile.json"

var _world: World
var _frames_passed := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames_passed += 1
	if _frames_passed == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	var real := _real_state()
	_check_protection()
	_check_file()
	_check_migration()
	_check_broken()
	_check_once()
	_check_server_record()
	_check_client()
	_check_mods()
	await _check_page()
	_check("the real profile was not touched", _real_state(), real)
	_remove_files()
	print("[test] profile: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _real_state() -> Array:
	var p := Profile.DEFAULT_PATH
	return [FileAccess.file_exists(p), FileAccess.get_modified_time(p) if FileAccess.file_exists(p) else 0]


func _check_protection() -> void:
	_check("never loaded: nothing is written", Profile.read_only, true)
	for switch: String in ["bot", "autoplay"]:
		_check("--%s keeps off the real profile" % switch, Profile.is_protected({switch: "true"}, false, false), true)
		_check("... but --profile picks another", Profile.is_protected({switch: "true", "profile": "x"}, false, false), false)
	_check("so does a movie recording", Profile.is_protected({}, true, false), true)
	_check("and a headless run", Profile.is_protected({}, false, true), true)
	_check("a player's game does not", Profile.is_protected({}, false, false), false)
	Profile.load_file()
	_check("loading in a test is read-only", Profile.read_only, true)
	_check("... and empty", Profile.data, Profile.empty())
	_check("... records nothing", Profile.record_run(_record("x")), false)
	Profile.set_choice("Test", "nobody")
	_check("... and saves nothing", Profile.save(), false)


func _record(run_id: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"run_id": run_id, "over": false, "won": false, "played": true, "time": 100.0,
		"difficulty": 2.0, "character": "navij", "play_time": 90.0, "kills": 5, "damage": 200,
		"deaths": 1, "items_found": ["spear"], "enemies_killed": {"spider": 4, "golem": 1},
		"bosses_beaten": {}}
	out.merge(extra, true)
	return out


func _fresh() -> void:
	_remove_files()
	Profile.load_file(_path)


func _remove_files() -> void:
	var dir := DirAccess.open(_dir)
	if dir:
		for f in dir.get_files():
			dir.remove(f)
		DirAccess.remove_absolute(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)


func _write(p: String, text: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _json(p: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary else {}


func _check_file() -> void:
	_fresh()
	_check("no file: an empty profile", Profile.data, Profile.empty())
	Profile.set_choice("Денис", "navij")
	_check("a choice is saved", [_json(_path).name, _json(_path).character], ["Денис", "navij"])
	Profile.record_run(_record("a"))
	_check("the file has its version", int(_json(_path).version), Profile.VERSION)
	_check("... is readable text", FileAccess.get_file_as_string(_path).contains("\n\t\"totals\""), true)
	_check("... keeps the state before as a backup", _json(_path + ".bak").totals.runs, 0.0)
	_check("... and no temporary file", FileAccess.file_exists(_path + ".tmp"), false)
	var saved := Profile.snapshot()
	Profile.load_file(_path)
	_check("it comes back", [Profile.data.name, Profile.data.totals, Profile.data.best, Profile.data.items_found],
		[saved.name, saved.totals, saved.best, saved.items_found])
	_check("counts stay whole numbers", typeof(Profile.data.totals.kills), TYPE_INT)

	_write(_path + ".tmp", "{\"name\": \"half")
	Profile.load_file(_path)
	_check("a write cut short leaves the profile", Profile.data.name, "Денис")
	DirAccess.remove_absolute(_path)
	_write(_path + ".tmp", JSON.stringify({"version": 1, "name": "Tmp"}))
	Profile.load_file(_path)
	_check("a finished file not yet renamed is used", Profile.data.name, "Tmp")


func _check_migration() -> void:
	_fresh()
	_write(_path, JSON.stringify({"runs": 3, "kills": 40, "name": "Old", "future": {"a": 1},
		"unlocks": {"mymod:hat": true}}))
	Profile.load_file(_path)
	_check("an unversioned file is migrated", [Profile.data.version, Profile.data.totals.runs,
		Profile.data.totals.kills, Profile.data.name], [Profile.VERSION, 3, 40, "Old"])
	Profile.record_run(_record("m"))
	var d := _json(_path)
	_check("... and written as the current version", [int(d.version), int(d.totals.runs)], [Profile.VERSION, 4])
	_check("unknown keys and unlocks are kept", [d.has("future"), d.unlocks.get("mymod:hat")], [true, true])

	_write(_path, JSON.stringify({"version": 1, "totals": {"runs": "many", "kills": -4}, "items_found": "spear",
		"characters": {"navij": 3}}))
	Profile.load_file(_path)
	_check("broken values are dropped", [Profile.data.totals.runs, Profile.data.totals.kills,
		Profile.data.items_found, Profile.data.characters.navij], [0, 0, [], {"runs": 0, "wins": 0}])

	# The heroes had other ids before API 1.26; an older game may have written them beside the new ones since.
	_write(_path, JSON.stringify({"version": Profile.VERSION, "character": "mage",
		"characters": {"walker": {"runs": 4, "wins": 1}, "hex": {"runs": 2, "wins": 1}, "cyborg": {"runs": 1, "wins": 0}},
		"loadout": {"walker": {"skin": "walker_lichen"}, "hex": {"skin": "walker_bleached"}, "spearman": {"skin": "ash"},
			"mage": {"kit": "mage_thirst"}},
		"items_found": ["mage_fire", "ruda_fire", "walker_guns", "armor_plate"],
		"unlocks": {"win_spearman": 5, "mage_pyre": 7, "win_navij": 6, "mymod:mage_hat": 1},
		"facts": {"core:mage_hoard": 30, "core:ruda_hoard": 4, "elites": 2}, "facts_best": {"core:mage_hoard": 20, "core:ruda_hoard": 4},
		"recent_runs": [{"id": "r", "won": false, "character": "spearman", "facts": {"core:mage_pyre": 1}}], "best_run": {"id": "r", "character": "walker"}}))
	Profile.load_file(_path)
	_check("the heroes go by their names in an older profile", [Profile.data.character, Profile.data.characters,
		Profile.data.recent_runs[0].character, Profile.data.best_run.character],
		["ruda", {"hex": {"runs": 6, "wins": 2}, "cyborg": {"runs": 1, "wins": 0}}, "navij", "hex"])
	_check("... and keep their looks, the newer choice first", Profile.data.loadout,
		{"hex": {"skin": "hex_bleached"}, "navij": {"skin": "ash"}, "ruda": {"kit": "ruda_thirst"}})
	_check("... what was found and earned", [Profile.data.items_found, Profile.data.unlocks],
		[["ruda_fire", "hex_guns", "armor_plate"], {"win_navij": 6.0, "ruda_pyre": 7.0, "mymod:mage_hat": 1.0}])
	_check("... and counted", [Profile.data.facts, Profile.data.facts_best, Profile.data.recent_runs[0].facts],
		[{"core:ruda_hoard": 34, "elites": 2}, {"core:ruda_hoard": 20}, {"core:ruda_pyre": 1.0}])

	var newer := JSON.stringify({"version": Profile.VERSION + 1, "name": "Next", "totals": {"runs": 9}})
	_write(_path, newer)
	Profile.load_file(_path)
	_check("a newer file is shown", [Profile.newer, Profile.data.totals.runs], [true, 9])
	_check("... and not recorded into", Profile.record_run(_record("n")), false)
	Profile.set_choice("Other", "")
	_check("... nor overwritten", FileAccess.get_file_as_string(_path), newer)


func _broken_files() -> int:
	var found := 0
	for f in DirAccess.get_files_at(_dir):
		if f.contains(".broken-"):
			found += 1
	return found


func _check_broken() -> void:
	_fresh()
	Profile.record_run(_record("a"))
	Profile.record_run(_record("b"))
	_write(_path, "{\"totals\": {\"runs\": 2")
	Profile.load_file(_path)
	_check("a broken file is put aside", _broken_files(), 1)
	_check("... and the backup is used", Profile.data.totals.runs, 1)
	_check("... and written back", int(_json(_path).totals.runs), 1)

	_fresh()
	_write(_path, "[1, 2]")
	Profile.load_file(_path)
	_check("no backup: an empty profile", [Profile.data, _broken_files()], [Profile.empty(), 1])
	Profile.record_run(_record("c"))
	_check("... which works", int(_json(_path).totals.runs), 1)


func _check_once() -> void:
	_fresh()
	Profile.record_run(_record("a"))
	_check("the same record again changes nothing", Profile.record_run(_record("a")), false)
	Profile.record_run(_record("a", {"over": true, "won": true, "time": 300.0, "play_time": 290.0, "kills": 8,
		"enemies_killed": {"spider": 6, "golem": 2}, "bosses_beaten": {"boss": 1}, "items_found": ["spear", "pistol"]}))
	var t: Dictionary = Profile.data.totals
	_check("a run counts once", [t.runs, t.wins, t.kills, t.deaths, t.damage, t.play_time], [1, 1, 8, 1, 200, 290.0])
	_check("... also by enemy and boss", [Profile.data.enemies_killed, Profile.data.bosses_beaten],
		[{"spider": 6, "golem": 2}, {"boss": 1}])
	_check("... and per character", Profile.data.characters, {"navij": {"runs": 1, "wins": 1}})
	_check("items found are a set", Profile.data.items_found, ["spear", "pistol"])
	Profile.load_file(_path)
	Profile.record_run(_record("a", {"over": true, "won": true, "time": 300.0, "kills": 8}))
	_check("... still once after a restart", [Profile.data.totals.runs, Profile.data.totals.wins,
		Profile.data.totals.kills], [1, 1, 8])

	Profile.record_run(_record("b", {"over": true, "won": true, "time": 200.0, "difficulty": 4.5, "character": "other"}))
	Profile.record_run(_record("c", {"time": 900.0, "difficulty": 1.5}))
	_check("best results", Profile.data.best,
		{"longest_run": 900.0, "highest_difficulty": 4.5, "fastest_win": 200.0, "most_planets": 0.0})
	_check("a run left early is no win", [Profile.data.totals.runs, Profile.data.totals.wins], [3, 2])
	_check("who only watched has no run", Profile.record_run(_record("d", {"played": false})), false)
	for i in Profile.RECENT_RUNS + 3:
		Profile.record_run(_record("r%d" % i))
	_check("only the last runs are remembered", Profile.data.recent_runs.size(), Profile.RECENT_RUNS)
	_check("... but the best one stays: the quickest win came first", [Profile.data.best_run.id,
		Profile.data.best_run.won, Profile.data.best_run.kills], ["a", true, 8])
	Profile.load_file(_path)
	_check("... also after a restart", [Profile.data.best_run.id, Profile.data.best_run.won,
		Profile.data.best_run.kills], ["a", true, 8])


func _check_server_record() -> void:
	var a := _player(1, "P1")
	a.items = {"spear": 1, "armor_plate": 1}
	var late := _player(2, "Late")
	late.alive = false
	late.waiting = true
	_check("nothing to record before playing", _world.stats.record_for(1, false, false), {})
	_world.run_time = 30.0
	_world.stats.tick(2.0)
	var spider := _world.enemies.spawn("spider", Vector3(20.0, 1.0, 20.0), {}, 1.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": spider}, 1000.0, "pure", 0.0)
	_world.give_item(a, "leg_servos", 2)
	Hooks.emit("item.taken", {"world": _world, "player": {"kind": "player", "id": 1}, "item": "nanobots"})
	Hooks.emit("boss.killed", {"world": _world, "enemy": 0, "def_id": "test_boss"})
	var rec := _world.stats.record_for(1, true, true)
	_check("the player's own run", [rec.run_id, rec.over, rec.won, rec.time, rec.play_time, rec.kills],
		[_world.stats.run_id, true, true, 30.0, 2.0, 1])
	_check("... its kills by type", rec.enemies_killed, {"spider": 1})
	_check("... items found: picked, taken and held, but no weapon", rec.items_found, ["leg_servos", "nanobots", "armor_plate"])
	_check("... and the boss", rec.bosses_beaten, {"test_boss": 1})
	_check("... and the character", rec.character, a.character)
	_check("a late joiner who watches has none", _world.stats.record_for(2, true, true), {})
	_world.stats.summary(true)
	_check("... also after the summary", _world.stats.record_for(2, true, true), {})
	var id := _world.stats.run_id
	_world.stats.clear()
	_check("the next run has its own id", _world.stats.run_id != id, true)
	_world.players.erase(1)
	_world.players.erase(2)
	a.queue_free()
	late.queue_free()


func _player(peer: int, pname: String) -> Player:
	var p := _world._create_player(peer, pname, false, Vector3(peer * 2.0, 0.1, 0.0))
	p.recompute_stats()
	p.hp = p.stats.max_health
	return p


## The client's side of World, without a server: what it does with the records it gets.
func _check_client() -> void:
	_fresh()
	var seen: Array = []
	var handler := func(ctx: Dictionary) -> void: seen.append(ctx.run.run_id)
	Hooks.on("profile.recorded", handler)
	# With nothing left to earn from it (earning records a run at once, see the unlocks test).
	Profile.data.unlocks = {"first_blood": 1}
	Profile.save()
	var client := World.new()
	add_child(client)
	client._s_run_record(_record("e"))
	_check("a run going on is not yet written", Profile.data.totals.runs, 0)
	remove_child(client)
	client.free()
	_check("leaving early records what is known", [Profile.data.totals.runs, Profile.data.totals.kills], [1, 5])

	client = World.new()
	add_child(client)
	client._s_run_record(_record("f", {"over": true, "won": true}))
	_check("the end of a run records it", [Profile.data.totals.runs, Profile.data.totals.wins], [2, 1])
	remove_child(client)
	client.free()
	_check("... once, leaving after it too", [Profile.data.totals.runs, seen], [2, ["e", "f"]])
	Hooks.off("profile.recorded", handler)


func _check_mods() -> void:
	_fresh()
	var info := ModInfo.new()
	info.id = "testmod"
	var api := ModApi.new(info)
	_check("a mod has no data at first", api.profile_data(), {})
	_check("a mod stores its own", api.set_profile_data({"seen": ["a"], "n": 2}), true)
	Profile.load_file(_path)
	_check("... under its id", [_json(_path).mods.keys(), api.profile_data().seen], [["testmod"], ["a"]])
	var copy := api.profile()
	copy.totals.runs = 99
	_check("the profile is read as a copy", Profile.data.totals.runs, 0)
	_check("only JSON is stored", api.set_profile_data({"at": Vector3.ZERO}), false)
	_check("... of a limited size", api.set_profile_data({"big": "x".repeat(Profile.MOD_DATA_LIMIT)}), false)
	_check("... and the old data stays", api.profile_data().n, 2.0)


func _check_page() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var items: Array = Content.items.values().filter(func(d: ItemDef) -> bool: return not d.hidden and not d.archived)
	for filled: bool in [false, true]:
		_fresh()
		if filled:
			var enemies := {}
			for id: String in Content.enemies:
				enemies[id] = 123456
			enemies["gone_mod_enemy_with_a_long_name"] = 1
			Profile.record_run(_record("p", {"over": true, "won": true, "time": 4000.0, "kills": 99999999,
				"items_found": [items[0].id, items[1].id], "enemies_killed": enemies, "bosses_beaten": enemies,
				"character": "gone_character"}))
		var page := ProfileScreen.new()
		layer.add_child(page)
		var flow := page.body.get_node("Items") as HFlowContainer
		var silhouettes := flow.get_children().filter(func(c: Node) -> bool: return c is ProfileScreen.Silhouette)
		_check("every item is shown", flow.get_child_count(), items.size())
		_check("... unfound ones as silhouettes", silhouettes.size(), items.size() - (2 if filled else 0))
		for size in SIZES:
			get_window().size = size
			get_window().content_scale_size = Vector2i.ZERO
			await _frames(3)
			var what := "%s page at %s" % ["filled" if filled else "empty", size]
			var screen := page.get_viewport_rect().grow(0.5)
			var scroll := page.body.get_parent() as ScrollContainer
			_check("%s: the scrolled part is on screen" % what, screen.encloses(scroll.get_global_rect()), true)
			_check("... so are the buttons", screen.encloses(page.buttons.get_global_rect()), true)
			var across := scroll.get_global_rect().grow(0.5)
			var wide: PackedStringArray = []
			for c: Control in page.body.find_children("*", "Control", true, false):
				var r := c.get_global_rect()
				if r.position.x < across.position.x or r.end.x > across.end.x:
					wide.append("%s %s" % [c.get_class(), r])
			_check("... and nothing is wider than it", ", ".join(wide), "")
		page.queue_free()
		await _frames(1)

	var menu := MainMenu.new()
	layer.add_child(menu)
	var opened := menu.open_stats()
	await _frames(2)
	_check("the menu opens the page", opened.is_inside_tree(), true)
	layer.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
