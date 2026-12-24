extends Node
## The opening (IntroScreen): its length and lines, skipping it, when it plays on its own, the menu around it, the
## setting and a mod's own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/intro.gd

var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	_run()


func _run() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var menu := MainMenu.new()
	layer.add_child(menu)
	await _frames(3)
	_check("the game has an opening", Content.intro != null and Content.intro.lines.size() > 0, true)
	_check("the menu offers it again", menu.find_child("Intro", true, false) is Button, true)
	_check_lines()
	await _check_menu(menu)
	await _check_skip(menu)
	_check_due()
	_check_mod()
	print("[test] intro: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_lines() -> void:
	var screen := IntroScreen.new(Content.intro)
	add_child(screen)
	screen.set_process(false)
	var ends := [0]
	screen.finished.connect(func() -> void: ends[0] += 1)
	_check("it is short (%.1f s)" % screen.length, screen.length < IntroScreen.LONGEST, true)
	_check("black first, no words yet", screen.line.text, "")
	var seen: Array = []
	var missing: Array = []
	for entry: Array in Content.intro.lines:
		if tr(entry[0]) == entry[0]:
			missing.append(entry[0])
	while ends[0] == 0 and screen.time < 30.0:
		screen.advance(0.1)
		if screen.line.text != "" and screen.line.text not in seen:
			seen.append(screen.line.text)
	_check("every line is translated", missing, [])
	_check("the lines come one after another", seen, Content.intro.lines.map(func(e: Array) -> String: return tr(e[0])))
	_check("it ends by itself, once", ends[0], 1)
	screen.advance(1.0)
	screen.finish()
	_check("... and stays ended", ends[0], 1)


func _check_menu(menu: MainMenu) -> void:
	menu.play_intro()
	_check("while it plays the buttons are gone", [menu.intro != null, menu._home.visible], [true, false])
	var intro := menu.intro
	menu.play_intro()
	_check("a second one does not start", menu.intro == intro, true)
	await _frames(2)
	var screen: Vector2 = intro.get_viewport_rect().size
	_check("its words have room, its bars and shade are there", [intro.line.size.x > screen.x * 0.5,
		intro.get_children().filter(func(c: Node) -> bool: return c is ColorRect and c.size.x >= screen.x).size()], [true, 3])
	menu.intro.advance(100.0)
	await _frames(2)
	_check("after it the menu is back", [menu.intro, menu._home.visible], [null, true])
	menu.play_intro()
	menu.visible = false
	await _frames(2)
	_check("a match that starts ends it", menu.intro, null)
	menu.visible = true
	await _frames(2)


func _check_skip(menu: MainMenu) -> void:
	var events: Array = [InputEventKey.new(), InputEventMouseButton.new(), InputEventJoypadButton.new()]
	(events[0] as InputEventKey).physical_keycode = KEY_K
	(events[1] as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
	(events[2] as InputEventJoypadButton).button_index = JOY_BUTTON_A
	for event: InputEvent in events:
		menu.play_intro()
		var moved := InputEventMouseMotion.new()
		moved.relative = Vector2(40.0, 0.0)
		Input.parse_input_event(moved)
		await _frames(2)
		var stayed := menu.intro != null
		event.set("pressed", true)
		Input.parse_input_event(event)
		await _frames(3)
		_check("%s skips it, moving the mouse does not" % event.get_class(), [stayed, menu.intro], [true, null])
		var released := event.duplicate()
		released.set("pressed", false)
		Input.parse_input_event(released)
		await _frames(2)


func _check_due() -> void:
	var path := "user://test_intro_%d.json" % OS.get_process_id()
	_check("headless without a profile of its own: not on its own", IntroScreen.due(), false)
	Profile.load_file(path)
	_check("before the first run", IntroScreen.due(), true)
	Profile.data.totals.runs = 1
	_check("not once a run was played", IntroScreen.due(), false)
	Profile.data.totals.runs = 0
	Settings.values.intro = false
	_check("not with the setting off", IntroScreen.due(), false)
	Net.args["intro"] = ""
	_check("--intro forces it", IntroScreen.due(), true)
	Net.args.erase("intro")
	Settings.values.intro = true
	Profile.read_only = true
	_check("on by default", Settings.defaults().intro, true)


func _check_mod() -> void:
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var built: Array = []
	api.intro({"length": 100.0, "build": func(screen: IntroScreen) -> void: built.append(screen)})
	var screen := IntroScreen.new(Content.intro)
	add_child(screen)
	_check("a mod's own replaces it and draws on it", built, [screen])
	_check("no longer than the game allows", screen.length, IntroScreen.LONGEST)
	screen.finish()
	api.intro({"lines": [["only a key"]]})
	_check("a line of the wrong form is refused", Content.intro.lines, [])


# --- Helpers -------------------------------------------------------------------

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
