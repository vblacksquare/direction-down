extends Node
## A mod and the screens: the main menu's background replaced ("menu.stage") and its buttons moved and removed
## ("menu.ready"), the kinds of mod pages (api.screen), and a mode's options and friendly fire on the lobby's card.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_menu.gd

var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Settings.load_file("user://mod_menu_settings.cfg")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_menu()
	_check_screens()
	_check_lobby()
	DirAccess.remove_absolute("user://mod_menu_settings.cfg")
	print("[test] mod_menu: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_menu() -> void:
	var scene := Node3D.new()
	scene.name = "ModScene"
	var seen_from := Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 7.0))
	var stage_handler := func(ctx: Dictionary) -> void:
		ctx.scene = scene
		ctx.hero = false
		ctx.camera = seen_from
	var menu_handler := func(ctx: Dictionary) -> void:
		var box: VBoxContainer = ctx.box
		for gone: String in ["Play", "Continue", "Connect", "Quit"]:
			box.get_node(gone).free()
		box.move_child(box.get_node("Settings"), 0)
		box.get_node("Stats").queue_free()
	Hooks.on("menu.stage", stage_handler)
	Hooks.on("menu.ready", menu_handler)
	var menu := MainMenu.new()
	add_child(menu)
	_check("the mod's scene stands on the stage", scene.get_parent(), menu.stage)
	_check("... seen from its camera", menu.stage.camera.transform, seen_from)
	_check("... without the game's sky and hero", [menu.stage.find_children("*", "WorldEnvironment", true, false).size(),
		menu.stage._pivot.visible], [0, false])
	menu.stage._process(0.1)
	_check("... frame after frame", menu.stage.camera.transform, seen_from)
	var box := menu.find_child("Buttons", true, false) as VBoxContainer
	_check("the buttons have names a mod finds them by", [box.get_node_or_null("NameRow") != null,
		box.get_node_or_null("JoinRow") != null, box.get_node_or_null("Items") != null], [true, true, true])
	_check("moved", box.get_child(0).name, &"Settings")
	_check("... and the menu goes on without the removed ones", [menu.pad_focus() != null, box.has_node("Play")],
		[true, false])
	menu.show_home()
	menu.set_failure("x")
	menu.pad_back()
	menu.show_select()
	menu.show_home()
	_check("... through home and selection", menu.pad_focus() != null, true)
	Hooks.off("menu.stage", stage_handler)
	Hooks.off("menu.ready", menu_handler)
	menu.free()
	var plain := MainMenu.new()
	add_child(plain)
	_check("without handlers the menu is the game's", [plain.pad_focus().name,
		plain.stage.find_children("*", "WorldEnvironment", true, false).size()], [&"Play", 1])
	plain.free()


func _check_screens() -> void:
	var api := ModApi.new(ModInfo.from_json('{"id": "t", "version": "1.0.0", "api": "1.18"}', "res://mods/t/mod.json"))
	var build := func(box: VBoxContainer, _data: Dictionary, _screen: ModScreen) -> void:
		var button := Button.new()
		button.name = "Mine"
		box.add_child(button)
	api.screen({"id": "t_panel", "build": build, "kind": "panel", "place": "left"})
	api.screen({"id": "t_full", "build": build, "kind": "full"})
	var before := Mods.problems.size()
	api.screen({"id": "t_bad", "build": build, "kind": "popup"})
	_check("an unknown kind is reported", Mods.problems.size(), before + 1)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mode := Input.mouse_mode
	var panel := ModScreen.open("t_panel")
	_check("a panel takes no focus and no mouse", [panel.is_in_group(PadNav.GROUP), Input.mouse_mode == mode,
		panel.mouse_filter], [false, true, Control.MOUSE_FILTER_IGNORE])
	_check("... and holds what was built", panel.body.get_node_or_null("Mine") != null, true)
	panel.refresh({})
	var full := ModScreen.open("t_full")
	_check("a full page covers the screen with the mod's own", [full.is_in_group(PadNav.GROUP),
		full.anchor_right, full.anchor_bottom, full.find_child("Close", true, false) == null], [true, 1.0, 1.0, true])
	full.pad_back()
	_check("... and B closes it", ModScreen.find("t_full"), null)
	ModScreen.close_screen()
	_check("all closed", ModScreen.find("t_panel"), null)


func _check_lobby() -> void:
	var api := ModApi.new(ModInfo.from_json('{"id": "t", "version": "1.0.0", "api": "1.18"}', "res://mods/t/mod.json"))
	api.setting({"id": "rounds", "type": "number", "min": 1, "max": 9, "step": 1, "default": 3, "server": true})
	api.setting({"id": "hard", "type": "switch", "server": true})
	api.setting({"id": "look", "type": "choice", "choices": ["a", "b"], "server": true})
	api.setting({"id": "own", "type": "switch"})
	api.mode({"id": "duel", "options": ["rounds", "hard", "look"], "friendly_fire": true})
	var screen := LobbyScreen.new()
	add_child(screen)
	var settings := {"max_players": 8, "friendly_fire": false, "max_enemies": 300, "mode": "duel",
		"difficulty": "normal", "modifiers": []}
	var state := {"open": true, "countdown": 0.0, "settings": settings, "host_known": true,
		"members": [[1, "Host", "", false, true]]}
	screen.show_state(state, 1)
	_check("the mode's options stand on the card", screen.option_rows.keys(), ["t.rounds", "t.hard", "t.look"])
	var row := screen.find_child("Mod_t_rounds", true, false)
	var slider := row.find_child("Value", true, false) as HSlider
	_check("the host can change them", [slider.editable, slider.value], [true, 3.0])
	slider.value = 6.0
	_check("... and does", ModSettings.value("t.rounds"), 6.0)
	_check("a mode that says friendly fire shows its word", [screen.friendly_fire.button_pressed,
		screen.friendly_fire.disabled], [true, true])
	ModSettings.match_values["t.rounds"] = 8.0
	ModSettings.revision += 1
	screen._process(0.0)
	_check("a value said by the server is shown", slider.value, 8.0)
	screen.show_state(state, 2)
	slider = screen.find_child("Mod_t_rounds", true, false).find_child("Value", true, false) as HSlider
	_check("a guest only sees them", [slider.editable, screen.option_rows.size()], [false, 3])
	settings.mode = "story"
	screen.show_state(state, 1)
	_check("another mode: no options, the switch is the host's", [screen.option_rows.size(),
		screen.friendly_fire.button_pressed, screen.friendly_fire.disabled], [0, false, false])
	ModSettings.match_values.clear()
	screen.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
