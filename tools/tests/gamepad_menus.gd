extends Node
## Every menu with a gamepad alone, through the real input path: from where the focus starts, the d-pad reaches
## every control of the screen (the ones it cannot are named), A presses, B goes back, the bumpers change
## sections, lists scroll with the focus, typing works, and the focus is not lost when a screen rebuilds itself.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/gamepad_menus.gd

const DPAD := [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

var _pad: Gamepad
var _layer: CanvasLayer
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://gamepad_menus_test_%d.cfg" % OS.get_process_id())
	Settings.read_only = true
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	TestPad.plug()
	get_window().size = Vector2i(1152, 648)
	_pad = Gamepad.ensure_added(self)
	for id: String in ["spear_throw", "dash", "ghost_grasp"]:
		AbilityBinds.ensure(id)
	_run()


func _run() -> void:
	await _frames(3)
	await _check_main_menu()
	await _check_settings()
	await _check_other_pages()
	await _check_lobby()
	await _check_in_match()
	await _check_intro()
	print("[test] gamepad_menus: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_main_menu() -> void:
	var menu: MainMenu = await _open(MainMenu.new())
	TestPad.tap(JOY_BUTTON_DPAD_DOWN)
	await _walk("main menu", menu)
	menu.show_home()
	await _frames(2)
	_check("the menu starts on Play", _focused_name(), "Play")
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	_check("A on Play chooses a character", menu.select.visible, true)
	var select := menu.select
	await _walk("character choice", select)
	var before := Net.arg("character")
	TestPad.tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	_check("the bumpers change the character", Net.arg("character") != before, true)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("B goes back to the menu", [menu.select.visible, _focused_name() != ""], [false, true])

	# The address line: opened from its button, typed into with the on-screen keyboard.
	var connect_button: Button = menu._connect
	connect_button.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	_check("Connect shows the address", menu._join_row.visible, true)
	await _walk("main menu with the address", menu)
	menu._address.text = ""
	menu._address.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	var keyboard := _pad.nav.top() as PadKeyboard
	_check("A on a text field opens the keyboard", keyboard != null, true)
	if keyboard:
		await _walk("keyboard", keyboard)
		keyboard.pad_focus().grab_focus()
		TestPad.tap(JOY_BUTTON_A)
		TestPad.tap(JOY_BUTTON_DPAD_RIGHT)
		TestPad.tap(JOY_BUTTON_A)
		await _frames(2)
		_check("... which types into it", menu._address.text, "12")
		TestPad.tap(JOY_BUTTON_B)
		await _frames(2)
		_check("... and B closes it", [_pad.nav.top(), _focused()], [menu, menu._address])
	TestPad.tap(JOY_BUTTON_B)
	await _frames(2)
	_check("B puts the address away", menu._join_row.visible, false)
	await _close()


func _check_settings() -> void:
	var menu: MainMenu = await _open(MainMenu.new())
	var opener := menu.find_child("Settings", true, false) as Button
	opener.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	var page := _pad.nav.top() as SettingsMenu
	_check("A opens the settings", page != null, true)
	await _walk("settings", page)

	var headings: Array = page.body.get_children().filter(func(c: Node) -> bool: return c.has_meta("section"))
	var scroll := page.body.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	page.buttons.get_child(0).grab_focus()
	await _frames(2)
	TestPad.tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	var first := scroll.scroll_vertical
	TestPad.tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	_check("the bumpers jump from section to section", [headings.size() > 5, scroll.scroll_vertical > first], [true, true])
	var r := _focused().get_global_rect()
	_check("... and the focus is in sight", scroll.get_global_rect().intersects(r), true)

	# A choice and a slider.
	var slider := page.body.find_children("*", "HSlider", true, false)[0] as HSlider
	slider.grab_focus()
	var value := slider.value
	TestPad.tap(JOY_BUTTON_DPAD_RIGHT)
	_check("left and right move a slider", slider.value > value, true)

	# Rebinding: A on the pad column, then the new button.
	var jump: Button = page._pad_buttons["jump"]
	jump.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(2)
	_check("A on a pad binding waits for a button", page.pad_captures(), true)
	TestPad.tap(JOY_BUTTON_Y)
	await _frames(2)
	_check("... and takes it", [PadGlyphs.text(Binds.pad_of("jump")), page.pad_captures()], ["Y", false])
	TestPad.tap(JOY_BUTTON_A)
	await _frames(2)
	TestPad.tap(JOY_BUTTON_START)
	await _frames(2)
	_check("Menu cancels the wait", [PadGlyphs.text(Binds.pad_of("jump")), page.pad_captures()], ["Y", false])
	InputSetup.reset()
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("B leaves the settings", _pad.nav.top(), menu)
	_check("... back on the button that opened them", _focused(), opener)
	await _close()


func _check_other_pages() -> void:
	var menu: MainMenu = await _open(MainMenu.new())
	for pair: Array in [["Mods", "mods"], ["Stats", "statistics"], ["Items", "item browser"],
			["Servers", "server list"], ["Achievements", "achievements"], ["Journal", "journal"]]:
		var opener := menu.find_child(pair[0], true, false) as Button
		opener.grab_focus()
		TestPad.tap(JOY_BUTTON_A)
		await _frames(3)
		var page := _pad.nav.top() as Modal
		_check("A opens the " + pair[1], page != null, true)
		if page == null:
			continue
		await _walk(pair[1], page)
		if page is ItemBrowser:
			var browser := page as ItemBrowser
			var pack := browser._pack
			TestPad.tap(JOY_BUTTON_RIGHT_SHOULDER)
			await _frames(3)
			_check("the bumpers change the pack", [browser._pack != pack, browser._item_cards.values().has(_focused())],
				[browser._pack_cards.size() > 1, true])
		TestPad.tap(JOY_BUTTON_B)
		await _frames(3)
		_check("B leaves the " + pair[1], [_pad.nav.top(), _focused()], [menu, opener])

	var dialog := menu.open_join_dialog({"missing": [], "download": [{"id": "x", "version": "1.0.0", "repo": "a/b"}],
		"enable": [], "disable": [], "mod_set": []})
	await _frames(3)
	await _walk("join dialog", dialog)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("B cancels the dialog", _pad.nav.top(), menu)
	await _close()


func _check_lobby() -> void:
	var screen := LobbyScreen.new()
	screen.addresses = PackedStringArray(["192.168.1.20:27100"])
	screen.server_mods = [{"id": "core", "name": "Core", "version": "1.0.0", "side": "both"}]
	await _open(screen)
	var state := {"open": true, "countdown": 0.0, "host_known": true,
		"members": [[1, "Me", "", false, true], [2, "Friend", "", true, false]],
		"settings": {"max_players": 8, "friendly_fire": false, "max_enemies": 300, "mode": "story"}}
	screen.show_state(state, 1)
	await _frames(3)
	TestPad.tap(JOY_BUTTON_DPAD_UP)
	await _walk("lobby", screen)
	var asked: Array = []
	screen.settings_changed.connect(func(v: Dictionary) -> void: asked.append(v))
	screen.mode_button.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	var modes := screen.mode_picker
	_check("the choice of modes opens in the lobby, on the chosen one", [_pad.nav.top(), _focused()],
		[modes, modes.mode_cards.story])
	await _walk("lobby's choice of modes", modes)
	TestPad.tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	_check("the bumpers go to the other tab, which only looks", [modes.tab, asked, _focused()],
		["trial", [], modes.tab_cards.trial])
	TestPad.tap(JOY_BUTTON_DPAD_DOWN)
	await _frames(2)
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	_check("A on a card chooses it and goes back", [asked, screen.mode_picker, _focused()],
		[[{"mode": "trial"}], null, screen.mode_button])
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("B closes the choice of modes", [screen.mode_picker, _focused(), asked.size()], [null, screen.mode_button, 1])
	var left := [0]
	screen.leave_requested.connect(func() -> void: left[0] += 1)
	screen.ready_button.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(2)
	_check("a button waiting for the server keeps the focus", _focused(), screen.ready_button)
	screen.show_state(state, 1)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(2)
	_check("B goes to Leave first", [_focused(), left[0]], [screen.leave_button, 0])
	TestPad.tap(JOY_BUTTON_B)
	await _frames(2)
	_check("... and leaves from there", left[0], 1)
	screen.character_button.grab_focus()
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	_check("the character choice opens in the lobby", _pad.nav.top(), screen.select)
	await _walk("lobby's character choice", screen.select)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("B closes it", screen.select, null)
	await _close()


func _check_in_match() -> void:
	var menu: GameMenu = await _open(GameMenu.new())
	var resumed := [0]
	menu.resume_requested.connect(func() -> void: resumed[0] += 1)
	await _walk("in-game menu", menu)
	TestPad.tap(JOY_BUTTON_B)
	_check("B goes back to the game", resumed[0], 1)
	_check("... and the hero gets no crouch out of it", Gamepad.taken("crouch"), true)
	var settings := menu.open_settings()
	await _frames(3)
	_check("its settings are on top", _pad.nav.top(), settings)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(3)
	_check("... and B returns to it", _pad.nav.top(), menu)
	await _close()

	var summary: RunSummaryScreen = await _open(RunSummaryScreen.new())
	summary.lobby_button.visible = true
	summary.show_summary({"won": false, "time": 100.0, "difficulty": 1.0, "players": [], "lines": []})
	await _frames(3)
	TestPad.tap(JOY_BUTTON_DPAD_LEFT)
	_check("the end screen waits before a pad can press", _focused() == null, true)
	summary._shown_for = RunSummaryScreen.PAD_ARM
	await _frames(3)
	_check("... then starts on the next run", _focused(), summary.again_button)
	await _walk("end screen", summary)
	await _close()

	var console := Console.new()
	add_child(console)
	var window := ConsoleWindow.new(console)
	add_child(window)
	window.open()
	await _frames(3)
	TestPad.tap(JOY_BUTTON_B)
	await _frames(2)
	_check("B closes the console", window.is_open(), false)
	window.queue_free()
	console.queue_free()
	await _frames(2)


## The opening over the main menu: a button skips it and presses nothing behind it.
func _check_intro() -> void:
	var menu: MainMenu = await _open(MainMenu.new())
	menu.show_home()
	var over := CanvasLayer.new()
	over.layer = _layer.layer + 1
	add_child(over)
	var intro := IntroScreen.new(Content.intro)
	var finished := [0]
	intro.finished.connect(func() -> void: finished[0] += 1)
	over.add_child(intro)
	await _frames(3)
	TestPad.tap(JOY_BUTTON_A)
	await _frames(3)
	_check("A skips the intro", finished[0], 1)
	_check("... and presses nothing behind it", menu.select.visible, false)
	over.queue_free()
	await _close()


# --- Helpers -------------------------------------------------------------------

## Puts a screen on a layer of its own, as the game does.
func _open(screen: Control) -> Control:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_layer.add_child(screen)
	await _frames(3)
	return screen


func _close() -> void:
	_layer.queue_free()
	await _frames(3)


## From where the focus is, presses the d-pad every way from every control found, and names what of the screen
## it never got to.
func _walk(what: String, screen: Node) -> void:
	await _frames(2)
	if _focused() == null:
		TestPad.tap(JOY_BUTTON_DPAD_DOWN)
		await _frames(2)
	var start := _focused()
	_check("%s: something is focused" % what, start != null and screen.is_ancestor_of(start), true)
	if start == null:
		return
	var seen: Array[Control] = [start]
	var i := 0
	while i < seen.size():
		var from := seen[i]
		i += 1
		if not is_instance_valid(from) or not from.is_visible_in_tree():
			continue
		for dir: JoyButton in DPAD:
			# Left and right change a slider or a choice instead of moving.
			if (from is Range or from is OptionButton) and dir in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				continue
			from.grab_focus()
			var list := PadNav._scroll_of(from, screen)
			if list:
				list.ensure_control_visible(from)
			await get_tree().process_frame
			TestPad.tap(dir)
			await get_tree().process_frame
			var to := _focused()
			if to and screen.is_ancestor_of(to) and not to in seen:
				seen.append(to)
	var missed: PackedStringArray = []
	var all: Array[Control] = []
	_usable(screen, screen, all)
	for c in all:
		if not c in seen:
			missed.append("%s \"%s\" %s" % [c.get_class(), c.get("text") if "text" in c else "", c.get_global_rect()])
	_check("%s: every control is reached (%d)" % [what, all.size()], "\n".join(missed), "")


## Everything on a screen a mouse could work with, whether or not it takes the focus.
func _usable(node: Node, screen: Node, out: Array[Control]) -> void:
	if node != screen and node.is_in_group(PadNav.GROUP):
		return
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if (node is BaseButton and not (node as BaseButton).disabled) or node is HSlider \
			or (node is LineEdit and (node as LineEdit).editable):
		out.append(node)
	for child in node.get_children():
		_usable(child, screen, out)


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focused_name() -> String:
	var c := _focused()
	return String(c.name) if c else ""


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if typeof(got) != typeof(want) or got != want:
		_failed += 1
		printerr("[test] gamepad_menus: %s: got %s, want %s" % [what, got, want])
