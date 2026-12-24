extends Node
## The end of a run (EndingDef, EndingScreen): which lines what happened in a run brings, how long it takes, skipping
## it, and a mod's own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/endings.gd

var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_run()


func _run() -> void:
	_check_home()
	_check_lost()
	_check_words()
	_check_screen()
	await _check_skip()
	_check_mods()
	print("[test] endings: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What the game knows of a won run of one player on one planet, changed by `other`.
func _facts(other: Dictionary = {}) -> Dictionary:
	var facts := {"won": true, "journey": true, "teams": false, "mode": "story", "planet": "", "burned": [""],
		"planets": 1, "lost": [], "players": 1, "last": "", "time": 1500.0}
	facts.merge(other, true)
	return facts


func _keys(facts: Dictionary) -> Array:
	var def := EndingDef.choose(Content.endings.values(), facts)
	return def.said(facts).map(func(e: Array) -> String: return e[0]) if def else []


func _check_home() -> void:
	_check("one planet, alone", _keys(_facts()), ["END_HOME_ONE", "END_HOME_ALONE", "END_HOME_COURSE"])
	_check("the last city among the burned", _keys(_facts({"planets": 3, "burned": ["", "ashen_coast", "native_city"],
		"players": 4}))[0], "END_HOME_CITY")
	_check("planets without it", _keys(_facts({"planets": 2, "burned": ["", "ashen_coast"]}))[0], "END_HOME_NOTHING")
	_check("all came back", _keys(_facts({"players": 4}))[1], "END_HOME_ALL")
	_check("one did not", _keys(_facts({"players": 4, "lost": ["Ruda"]}))[1], "END_HOME_LOST_ONE")
	_check("some did not", _keys(_facts({"players": 4, "lost": ["a", "b"]}))[1], "END_HOME_LOST_FEW")
	_check("many did not", _keys(_facts({"players": 6, "lost": ["a", "b", "c", "d"]}))[1], "END_HOME_LOST_MANY")
	_check("a short run", _keys(_facts({"time": 600.0}))[2], "END_HOME_QUICK")
	_check("a long one", _keys(_facts({"time": 3600.0}))[2], "END_HOME_LONG")
	_check("teams against each other keep their table", _keys(_facts({"teams": true})), [])
	_check("a mode without a way home has none", _keys(_facts({"journey": false})), [])


func _check_lost() -> void:
	var lost := {"won": false, "planets": 0, "burned": []}
	_check("lost on the first planet, alone", _keys(_facts(lost)), ["END_LOST_ALONE"])
	_check("... with others", _keys(_facts(lost.merged({"players": 3}))), ["END_LOST_PLAINS"])
	_check("lost on the coast", _keys(_facts(lost.merged({"planet": "ashen_coast"}))), ["END_LOST_COAST"])
	_check("lost in the last city", _keys(_facts(lost.merged({"planet": "native_city"}))), ["END_LOST_CITY"])
	_check("lost on a mod's planet", _keys(_facts(lost.merged({"planet": "elsewhere"}))), ["END_LOST_ANYWHERE"])


func _check_words() -> void:
	var keys: Array = []
	for def: EndingDef in Content.endings.values():
		for entry: Array in def.lines:
			var group: Array = entry if entry[0] is Array else [entry]
			keys.append_array(group.map(func(e: Array) -> String: return e[0]))
	_check("a dozen lines or so", keys.size() >= 12, true)
	for locale: String in ["ru", "en"]:
		TranslationServer.set_locale(locale)
		_check("every line is there in %s" % locale, keys.filter(func(k: String) -> bool: return tr(k) == k), [])
		_check("... and none shouts", keys.filter(func(k: String) -> bool: return tr(k).contains("!")), [])
	TranslationServer.set_locale("ru")
	_check("the names are said", EndingDef.worded("{names} — там, внизу.", _facts({"lost": ["Ruda", "Hex"]})),
		"Ruda, Hex — там, внизу.")


func _check_screen() -> void:
	for won: bool in [true, false]:
		var facts := _facts({"won": won, "players": 2})
		var screen := EndingScreen.new(EndingDef.choose(Content.endings.values(), facts), facts)
		add_child(screen)
		screen.set_process(false)
		var takes := EndingScreen.SHIP_TAKES if won else EndingScreen.WORLD_TAKES
		var what := "the way home" if won else "a lost run"
		_check("%s takes its time (%.1f s)" % [what, screen.length], screen.length >= takes.x and screen.length <= takes.y, true)
		var ends := [0]
		screen.finished.connect(func() -> void: ends[0] += 1)
		_check("... with no words at once", screen.line.text, "")
		var seen: Array = []
		while ends[0] == 0 and screen.time < 40.0:
			screen.advance(0.1)
			if screen.line.text != "" and screen.line.text not in seen:
				seen.append(screen.line.text)
		_check("... its lines one after another", seen, screen.said.map(func(e: Array) -> String: return e[0]))
		screen.finish()
		_check("... ends by itself, once", ends[0], 1)


func _screen() -> EndingScreen:
	var facts := _facts()
	var screen := EndingScreen.new(EndingDef.choose(Content.endings.values(), facts), facts)
	add_child(screen)
	screen.set_process(false)
	return screen


func _press(event: InputEvent) -> void:
	event.set("pressed", true)
	Input.parse_input_event(event)
	await _frames(3)
	var released := event.duplicate()
	released.set("pressed", false)
	Input.parse_input_event(released)
	await _frames(2)


func _check_skip() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	for event: InputEvent in [key, click, pad]:
		var screen := _screen()
		var ended := [false]
		screen.finished.connect(func() -> void: ended[0] = true)
		await _press(event.duplicate())
		var at_once: bool = ended[0]
		screen.advance(EndingScreen.DEAF + 0.1)
		var moved := InputEventMouseMotion.new()
		moved.relative = Vector2(40.0, 0.0)
		Input.parse_input_event(moved)
		await _frames(2)
		var by_moving: bool = ended[0]
		await _press(event.duplicate())
		_check("%s skips it, but not the fight's last press nor moving the mouse" % event.get_class(),
			[at_once, by_moving, ended[0]], [false, false, true])
		await _frames(2)
	var held := _screen()
	var menu_open := [true]
	held.held = func() -> bool: return menu_open[0]
	held.advance(1.0)
	await _press(key.duplicate())
	_check("a press in the menu over it is the menu's", held._done, false)
	menu_open[0] = false
	var chat := LineEdit.new()
	add_child(chat)
	chat.grab_focus()
	await _press(key.duplicate())
	_check("... and typing to the others does not skip", held._done, false)
	chat.queue_free()
	await _frames(2)
	await _press(key.duplicate())
	_check("... then it does", is_instance_valid(held) and not held._done, false)


func _check_mods() -> void:
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var built: Array = []
	api.ending({"id": "crowd", "won": true, "priority": 1, "picture": "", "length": 100.0,
		"when": func(facts: Dictionary) -> bool: return facts.players > 2,
		"lines": [["MINE", 3.0]], "build": func(screen: EndingScreen) -> void: built.append(screen)})
	_check("a mod's own, when its condition holds", _keys(_facts({"players": 3})), ["MINE"])
	_check("... and the game's when it does not", _keys(_facts())[0], "END_HOME_ONE")
	var facts := _facts({"players": 3})
	var screen := EndingScreen.new(EndingDef.choose(Content.endings.values(), facts), facts)
	add_child(screen)
	_check("no longer than the game allows", screen.length, EndingScreen.LONGEST)
	screen.finish()
	api.ending({"id": "lost", "won": false, "lines": [["MINE_LOST", 2.0]]})
	_check("a mod replaces the game's", _keys(_facts({"won": false})), ["MINE_LOST"])
	ContentPatches.undo()
	ContentPatches.clear()
	api.patch("ending", "home", func(def: EndingDef) -> void: def.priority = 2)
	ContentPatches.apply(["test"])
	_check("... changes it", (Content.endings.home as EndingDef).priority, 2)
	ContentPatches.undo()
	ContentPatches.clear()
	api.remove("ending", "home")
	ContentPatches.apply(["test"])
	_check("... or takes it away", Content.endings.has("home"), false)
	api.ending({"id": "bad", "won": true, "lines": [["only a key"]], "when": {"weather": "rain"}})
	# Kept without its broken condition it would be said after every won run, instead of the game's own.
	_check("an ending with a line or a condition of the wrong form is refused, not said after every run",
		[Content.endings.has("bad"), EndingDef.choose(Content.endings.values(), _facts())], [false, null])


# --- Helpers -------------------------------------------------------------------

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
