extends Node
## Settings checks: the file (readable, with a version, bad values), rebinding with swaps, mouse
## buttons, saved bindings of game actions and abilities, and the settings page itself.
## Works on its own file in user://, deleted at the end. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/settings.gd

## Per process, so that parallel runs do not share it.
var _path := "user://test_settings_%d.cfg" % OS.get_process_id()

var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_remove_file()
	_check_file()
	_check_rebinding()
	_check_abilities()
	_check_page()
	_remove_file()
	print("[test] settings: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_file() -> void:
	Settings.load_file(_path)
	_check("no file: the defaults", Settings.values, Settings.defaults())
	Settings.set_value("fov", 95.0)
	Settings.set_value("damage_numbers", false)
	Settings.set_value("mouse_sensitivity", 99.0)
	_check("values stay within their limits", Settings.values.mouse_sensitivity, 5.0)
	Settings.bindings["jump"] = "key:J"
	Settings.save()

	var cfg := ConfigFile.new()
	_check("the file is a readable ConfigFile", cfg.load(_path), OK)
	_check("... with its version", cfg.get_value("meta", "version", 0), Settings.VERSION)
	_check("... and a section per menu part", cfg.get_value("screen", "fov", 0.0), 95.0)

	Settings.values = Settings.defaults()
	Settings.bindings = {}
	Settings.load_file(_path)
	_check("values come back", [Settings.values.fov, Settings.values.damage_numbers], [95.0, false])
	_check("bindings come back", Settings.bindings.get("jump", ""), "key:J")

	cfg.set_value("screen", "fov", "wide")
	cfg.set_value("effects", "hit_flash", 3)
	cfg.set_value("screen", "max_fps", 144.7)
	cfg.save(_path)
	Settings.load_file(_path)
	_check("a broken value gets its default", Settings.values.fov, 80.0)
	_check("so does one of the wrong type", Settings.values.hit_flash, true)
	_check("a fraction for a whole number is cut", Settings.values.max_fps, 144)

	cfg.set_value("meta", "version", 2)
	cfg.set_value("screen", "language", "")
	cfg.save(_path)
	Settings.load_file(_path)
	_check("settings from before the game spoke English keep Russian", Settings.values.language, "ru")
	Settings.values.language = ""
	Settings.save()
	Settings.load_file(_path)
	_check("... later ones may leave it to the system", Settings.values.language, "")
	_check_swapped(cfg)
	# As the next check expects it.
	cfg.save(_path)


## Before version 4 the mage had her fire on the left button and her beam on the right one.
func _check_swapped(cfg: ConfigFile) -> void:
	var old := ConfigFile.new()
	old.parse(cfg.encode_to_text())
	old.set_value("meta", "version", 3)
	var load_with := func(fire: String, beam: String) -> Array:
		old.set_value("keys", "ability_ignition", fire)
		old.set_value("keys", "ability_artery", beam)
		old.save(_path)
		Settings.load_file(_path)
		return [Settings.bindings.ability_ignition, Settings.bindings.ability_artery]
	old.set_value("pad_keys", "ability_ignition", "axis:5:1")
	old.set_value("pad_keys", "ability_artery", "axis:4:1")
	_check("the mage's fire and beam trade the buttons the game gave them", load_with.call("mouse:1", "mouse:2"), ["mouse:2", "mouse:1"])
	_check("... on the gamepad too", [Settings.pad_bindings.ability_ignition, Settings.pad_bindings.ability_artery],
		["axis:4:1", "axis:5:1"])
	_check("... but not the ones a player chose", load_with.call("key:G", "mouse:2"), ["key:G", "mouse:2"])
	Settings.load_file(_path)
	Settings.save()
	Settings.load_file(_path)
	_check("... and only once", [Settings.bindings.ability_ignition, Settings.bindings.ability_artery], ["key:G", "mouse:2"])
	old.set_value("meta", "version", Settings.VERSION)
	_check("... whoever has put them back keeps them", load_with.call("mouse:1", "mouse:2"), ["mouse:1", "mouse:2"])


func _check_rebinding() -> void:
	# The file from _check_file has jump on J.
	Settings.load_file(_path)
	InputSetup.apply()
	_check("a saved binding replaces the default", _bound("jump"), "key:J")
	_check("other actions keep theirs", _bound("interact"), "key:E")

	var other := Binds.rebind("jump", _key(KEY_E))
	_check("taking another action's key swaps them", other, "interact")
	_check("... jump has E", _bound("jump"), "key:E")
	_check("... interact got J", _bound("interact"), "key:J")
	_check("... both are saved", [Settings.bindings.get("jump"), Settings.bindings.get("interact")], ["key:E", "key:J"])
	_check("the key now triggers the action", _key(KEY_E, true).is_action("jump"), true)
	_check("... and not the old one", _key(KEY_E, true).is_action("interact"), false)

	Binds.rebind("interact", _mouse(MOUSE_BUTTON_XBUTTON1))
	_check("mouse buttons can be bound", _bound("interact"), "mouse:8")
	_check("... shown as players number them", Binds.text(Binds.event_of("interact")), "Мышь 4")
	_check("the wheel can't be bound", Binds.bindable(_mouse(MOUSE_BUTTON_WHEEL_UP)), false)
	_check("Esc can't be rebound", "toggle_mouse" in Binds.rebindable(), false)

	InputSetup.reset()
	_check("defaults restore every action", [_bound("jump"), _bound("interact")], ["key:Space", "key:E"])
	_check("... and forget the saved ones", Settings.bindings.has("jump"), false)


func _check_abilities() -> void:
	_check("a weapon takes the button its definition asks for", AbilityBinds.key_text("spear_throw"), "ЛКМ")
	_check("... even one another weapon has", AbilityBinds.key_text("pistol_shot"), "ЛКМ")
	AbilityBinds.order.clear()
	for id in ["spear_throw", "pistol_shot"]:
		InputMap.erase_action(AbilityBinds.action(id))
		Settings.bindings.erase(AbilityBinds.action(id))
	# The dash asks for Q; with jump on Q it gets a default key instead.
	Binds.rebind("jump", _key(KEY_Q))
	_check("a new ability takes the first free default key", AbilityBinds.key_text("dash"), "F")
	_check("... and keeps it", Settings.bindings.get("ability_dash", ""), "key:F")
	# An ability that asks for no key.
	Content.register_ability(AbilityDef.new({"id": "test_roll"}, "test"))
	_check("the next one the next free key", AbilityBinds.key_text("test_roll"), "C")
	Binds.rebind("ability_test_roll", _mouse(MOUSE_BUTTON_XBUTTON2))
	_check("abilities take mouse buttons too", AbilityBinds.key_text("test_roll"), "Мышь 5")
	_check("... and the action follows", _mouse(MOUSE_BUTTON_XBUTTON2, true).is_action(AbilityBinds.action("test_roll")), true)

	# As on the next start: the saved abilities are back before they are met again.
	Settings.save()
	for id in AbilityBinds.order:
		InputMap.erase_action(AbilityBinds.action(id))
	AbilityBinds.order.clear()
	Settings.load_file(_path)
	AbilityBinds.load_saved()
	_check("saved abilities are there at start", AbilityBinds.actions(), ["ability_dash", "ability_test_roll"])
	_check("... with their keys", [AbilityBinds.key_text("dash"), AbilityBinds.key_text("test_roll")], ["F", "Мышь 5"])


func _check_page() -> void:
	var page := SettingsMenu.new()
	add_child(page)
	var sliders := page.find_children("*", "HSlider", true, false).size()
	# The accessibility presets are switches too, but no settings of their own.
	var switches := page.find_children("*", "CheckButton", true, false).filter(
		func(b: CheckButton) -> bool: return not b.has_meta("preset")).size()
	# The graphics preset is a list too, but no setting of its own.
	var lists := page.find_children("*", "OptionButton", true, false).size() - 1
	_check("a slider, a switch or a list for every setting", sliders + switches + lists, Settings.SCHEMA.size())
	var keys := page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
		return not b is CheckButton and not b is OptionButton and b.get_parent() is HBoxContainer and b.get_parent().get_parent() == page.body)
	_check("a key button and a gamepad button for every action and ability", keys.size(), Binds.rebindable().size() * 2)

	page._listen("sprint")
	var ctrl := _key(KEY_CTRL, true)
	ctrl.ctrl_pressed = true
	page._input(ctrl)
	_check("the page binds the next key pressed", _bound("sprint"), "key:Ctrl")
	page._listen("interact")
	page._input(_key(KEY_ESCAPE, true))
	_check("Esc cancels a rebinding", _bound("interact"), "key:E")
	page._input(_key(KEY_ESCAPE, true))
	_check("Esc again leaves the page", page.is_queued_for_deletion(), true)

	page = SettingsMenu.new()
	add_child(page)
	page._reset()
	_check("Defaults puts the values back", Settings.values, Settings.defaults())
	_check("... and the keys", [_bound("sprint"), _bound("jump"), AbilityBinds.key_text("dash")], ["key:Shift", "key:Space", "Q"])
	page.close()


# --- Helpers -------------------------------------------------------------------

func _bound(action: String) -> String:
	return Binds.encode(Binds.event_of(action))


func _key(code: Key, pressed: bool = false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	return e


func _mouse(button: MouseButton, pressed: bool = false) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	return e


func _remove_file() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
