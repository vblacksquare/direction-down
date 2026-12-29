extends Node
## The journal: the base game's records, places and creature texts, the stone of the ancients on the map, what the
## server tells a player of what happens, what the profile keeps and which records that finds, and the journal's
## page. Works on its own files in user://, deleted at the end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/journal.gd

var _dir := "user://test_journal_%d" % OS.get_process_id()
var _path := _dir + "/profile.json"

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	var real := _real_state()
	DirAccess.make_dir_recursive_absolute(_dir)
	_check("the mods load without complaints", [Mods.problems, Mods.check()], [[], []])
	_check_texts()
	_check_stone()
	_check_profile()
	_check_server()
	await _check_screen()
	_check("the real profile was not touched", _real_state(), real)
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)
	print("[test] journal: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _real_state() -> Array:
	var p := Profile.DEFAULT_PATH
	return [FileAccess.file_exists(p), FileAccess.get_modified_time(p) if FileAccess.file_exists(p) else 0]


func _check_texts() -> void:
	var records := Content.records.values()
	_check("fifteen to forty five records", records.size() >= 15 and records.size() <= 45, true)
	var sentence := RegEx.create_from_string("[.!?](\\s|$)")
	var wrong: Array = []
	for def: RecordDef in records:
		var sentences := sentence.search_all(Describe.t(def.text_key)).size()
		if Describe.t(def.title_key) == def.title_key or Describe.t(def.text_key) == def.text_key \
				or sentences < 2 or sentences > 5:
			wrong.append("%s (%d sentences)" % [def.id, sentences])
	_check("each with a title and two to five sentences", wrong, [])
	var places: Array = []
	for def: PlaceDef in Content.places.values():
		if Describe.t(def.name_key) == def.name_key or Describe.t(def.desc_key) == def.desc_key:
			places.append(def.id)
	_check("every place is named and described", places, [])
	_check("every creature has its lines", Content.enemies.values().filter(func(d: EnemyDef) -> bool:
		return Describe.t(d.name_key + "_LORE") == d.name_key + "_LORE").map(
		func(d: EnemyDef) -> String: return d.id), [])
	_check("a record about content that is not there is left out", [Content.records.has("harbour"),
		Journal.records().any(func(d: RecordDef) -> bool: return d.id == "harbour")],
		[true, Content.planets.has("ashen_coast")])


func _check_stone() -> void:
	var stones := _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == "record_stone")
	_check("one stone stands on the map", stones.size(), 1)
	if stones.is_empty():
		return
	var at: Vector3 = stones[0].pos
	_check("... far from the landing", Vector2(at.x, at.z).length() > _world.level.map_half * 0.4, true)
	_check("... with a model", ModFiles.exists(Content.map_objects.record_stone.model) \
		or ResourceLoader.exists(Content.map_objects.record_stone.model), true)


func _check_profile() -> void:
	Profile.load_file(_path)
	_check("an empty journal", Profile.data.journal, {"deeds": {}, "records": {}})
	_check("the landing is the first record", Profile.add_journal(["planet:first"]), ["briefing"] as Array[String])
	_check("... once", Profile.add_journal(["planet:first"]), [] as Array[String])
	var read: Array[String] = []
	# A planet may add a stone record of its own, after the story's ten.
	var stones := Content.records.values().filter(func(d: RecordDef) -> bool: return d.found_by == "object:record_stone")
	for i in stones.size() + 2:
		read.append_array(Profile.add_journal(["object:record_stone"]))
	_check("each stone read gives the next, until there are no more", [read.size(), read[0], read[1], read[9]],
		[stones.size(), "stone_first", "stone_root", "stone_last"])
	_check("a deed for one record", Profile.add_journal(["cleared:1", "died"]), ["order", "scout"] as Array[String])
	_check("junk is left out", Profile.add_journal([7, "", null, "x".repeat(200), "seen:spider",
		"carried:spider:armor_plate", "carried:spider:nothing"]), [] as Array[String])
	_check("the deeds are kept", [Journal.seen("spider"), Journal.seen("golem"), Journal.carried("spider")],
		[true, false, ["armor_plate"] as Array[String]])
	Profile.load_file(_path)
	_check("... in the file", [Journal.has_record("stone_last"), Journal.did("died"), Journal.did("")],
		[true, true, false])
	var old := Profile.migrate({"version": 1, "journal": {"deeds": {"died": 1}, "records": "x"},
		"enemies_killed": {"golem": 2}})
	_check("a broken part of the journal costs only itself", old.journal, {"deeds": {"died": 1}, "records": {}})


func _check_server() -> void:
	var p := _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	var q := _world._create_player(2, "T2", false, Vector3(90.0, 0.1, 0.0))
	var journal := _world.stats.journal
	_world.enemies.spawn("spider", Vector3(10.0, 0.0, 0.0), {}, 1.0)
	_world.enemies.spawn("golem", Vector3(60.0, 0.0, 0.0), {}, 1.0)
	journal._pending.clear()
	journal.look()
	var planet: String = _world.stages.info.planet
	var landed := "planet:" + (planet if planet != "" else "first")
	_check("what is near has been seen, and the planet", journal._pending.get(1), [landed, "seen:spider"])
	_check("... each by those near it", journal._pending.get(2), [landed, "seen:golem"])
	journal._pending.clear()
	journal.look()
	_check("... said once", journal._pending, {})
	var slot: int = _world.enemies.spawn("wisp", Vector3(5.0, 1.0, 0.0), {"armor_plate": 2}, 1.0)
	Hooks.emit("enemy.killed", {"world": _world, "attacker": {"kind": "player", "id": 1}, "enemy": slot,
		"def_id": "wisp", "position": Vector3(5.0, 1.0, 0.0), "tags": {}, "elite": ""})
	_check("what a creature carried is learnt as it dies", journal._pending.get(1),
		["seen:wisp", "carried:wisp:armor_plate"])
	journal._pending.clear()
	Hooks.emit("camp.cleared", {"world": _world, "id": 1, "camp": "nest", "position": Vector3.ZERO})
	ModApi.new(ModInfo.new()).deed(1, "test:found")
	_world.journey.reset()
	_world.journey.clear_planet()
	_check("deeds of the team, and a mod's own", journal._pending.get(1), ["camp:nest", "test:found", "cleared:1"])
	_check("... each player its own", journal._pending.get(2), ["camp:nest", "cleared:1"])
	journal._pending.clear()
	var stone: Dictionary = _world.objects.list.values().filter(
		func(o: Dictionary) -> bool: return o.kind == "record_stone")[0]
	var had := [p.gold, p.items.duplicate()]
	_world.objects.use(p, stone)
	_check("the stone is read for the whole team, once", [journal._pending.get(1), journal._pending.get(2),
		stone.used], [["object:record_stone"], ["object:record_stone"], true])
	_check("... and gives no loot", [p.gold, p.items], had)
	journal.send()
	_check("a peer still loading keeps its deeds", journal._pending.size(), 2)
	journal.clear()
	journal.look()
	_check("a new run says them anew", "seen:spider" in journal._pending.get(1, []), true)
	p.waiting = true
	q.waiting = true
	journal.clear()
	journal.look()
	_check("who only watches learns nothing", journal._pending, {})


func _check_screen() -> void:
	Profile.load_file(_path)
	var page := JournalScreen.new()
	add_child(page)
	await get_tree().process_frame
	_check("creatures: a line each, the unmet blank", [_entry(page, "spider").text != JournalScreen.BLANK,
		_entry(page, "golem").text, _entry(page, "spider").focus_mode], [true, JournalScreen.BLANK, Control.FOCUS_ALL])
	_entry(page, "spider").pressed.emit()
	_check("... with its lines and what it carries", [_said(page, "рыхлил"), _said(page, "Бронепластина")],
		[true, true])
	await _stood(page)
	_check("... and itself on the stage, moving", [page._stage.shown, page._stage.is_standing(), _moves(page._stage)],
		["enemy:spider", true, true])
	_check_turning(page)
	_entry(page, "golem").pressed.emit()
	_check("... nothing of the unmet", [_said(page, "Камень"), _said(page, Describe.t("JOURNAL_UNKNOWN"))],
		[false, true])
	await _stood(page)
	_check("... but its dark shape", [page._stage.shown, page._stage.is_standing(), page._stage._known],
		["enemy:golem", true, false])
	page.show_tab("records")
	_entry(page, "briefing").pressed.emit()
	_check("records are read", _said(page, "Объект не разумен"), true)
	_check("... with no stage", page._stage.visible, false)
	_check("... an unfound one is blank", _entry(page, "return").text, JournalScreen.BLANK)
	page.show_tab("creatures")
	page.pad_tab(-1)
	_check("the shoulder buttons go round the tabs, past the cards", page.tab, "records")
	page.pad_tab(1)
	_check("... and back, the tab lit and focused", [page.tab, page.get_viewport().gui_get_focus_owner().text],
		["creatures", (page._tabs.creatures as Button).text])
	page.show_tab("places")
	_check("places: planets by themselves", [_entry(page, "planet_first").text, _entry(page, "altar_blood").text],
		["Тихие Равнины", JournalScreen.BLANK])
	_entry(page, "altar_blood").pressed.emit()
	await _stood(page)
	_check("a place raises its structure", [page._stage.shown, page._stage.is_standing()],
		["object:altar_blood", true])
	var cards := page.open_cards()
	_check("cards are the item browser", cards is ItemBrowser, true)
	page.queue_free()


## The right stick and the triggers, a drag and the wheel.
func _check_turning(page: JournalScreen) -> void:
	await _check_landscapes(page._stage)
	var stage := page._stage
	var yaw := stage._yaw
	page.pad_look(Vector2(1, 0), 0.0, 0.1)
	_check("the right stick turns it", stage._yaw > yaw, true)
	var near := stage._zoom
	page.pad_look(Vector2.ZERO, 1.0, 0.1)
	_check("... a trigger brings it closer", stage._zoom < near, true)
	yaw = stage._yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	stage._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(40, 0)
	stage._gui_input(drag)
	_check("a drag turns it", stage._yaw > yaw, true)
	press.pressed = false
	stage._gui_input(press)
	yaw = stage._yaw
	stage._gui_input(drag)
	_check("... and lets go with the button", stage._yaw == yaw, true)


## The stage reads off the main thread: a few seconds at most.
func _stood(page: JournalScreen) -> void:
	var until := Time.get_ticks_msec() + 5000
	while not page._stage.is_standing() and Time.get_ticks_msec() < until:
		await get_tree().process_frame


## The baked animation plays: the frames the shown creature is drawn at change.
## Every planet of the game is a landscape on the stage, not a globe; one without a picture still has its globe.
func _check_landscapes(stage: JournalStage) -> void:
	var drawn: Array = []
	for id: String in ["first", "ashen_coast", "native_city"]:
		stage.show_planet(Content.planets.get(id), id, true)
		drawn.append(stage.is_standing() and stage._picture.visible)
	_check("each planet of the game is its landscape", drawn, [true, true, true])
	var bare := PlanetDef.new({"id": "bare"}, "test")
	stage.show_planet(bare, "bare", true)
	await _stands(stage)
	_check("one without a picture is a globe", [stage.is_standing(), stage._picture.visible], [true, false])


func _stands(stage: JournalStage) -> void:
	var until := Time.get_ticks_msec() + 20000
	while not stage.is_standing() and Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _moves(stage: JournalStage) -> bool:
	var made: Dictionary = stage._made.get(stage.shown, {})
	var anim: EnemyAnim = made.get("anim")
	return anim != null and anim.idle.frames_at(0.0) != anim.idle.frames_at(0.5)


func _entry(page: JournalScreen, id: String) -> Button:
	for child in page._list.get_children():
		if child is Button and child.name == id:
			return child
	return null


func _said(page: JournalScreen, part: String) -> bool:
	return page._details.get_children().any(func(c: Node) -> bool: return c is Label and part in (c as Label).text)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
