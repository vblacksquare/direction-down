extends Node
## The tools for making mods: a mod's own settings (declared, cleaned, saved, on the settings page, the server's from
## the host), a source folder run and run again while the game runs, errors and hook time by mod, and the checker's
## look at handlers. The second half plays against a real server process. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_tools.gd

const MOD := """extends ModBase

const VERSION := %d
const LIB := preload("lib.gd")


func _mod_init() -> void:
	api.declare("devmod.ping", "`got`")
	api.declare("devmod.boom", "")
	api.on("devmod.ping", func(ctx: Dictionary) -> void: ctx.got.append(VERSION * 10 + LIB.N))
	api.on("devmod.boom", func(_ctx: Dictionary) -> void: push_error("boom on purpose"))
	api.setting({"id": "loud", "type": "switch", "default": true})
	api.setting({"id": "speed", "type": "number", "default": %d, "min": 1, "max": 9, "step": 1, "server": true})
	api.setting({"id": "mode", "type": "choice", "choices": ["calm", "wild"]})
	api.setting({"id": "call", "type": "key", "bind": "K"})
	api.motor_state({"devmod_held": 0.0})
	api.effect({"id": "devmod_fx", "duration": float(VERSION)})
%s
"""
const TEXTS := {"SETTING_DEVMOD_LOUD": "a", "SETTING_DEVMOD_SPEED": "b", "SETTING_DEVMOD_MODE": "c",
	"SETTING_DEVMOD_MODE_CALM": "d", "SETTING_DEVMOD_MODE_WILD": "e", "SETTING_DEVMOD_CALL": "f",
	"ITEM_DEVMOD_PLATE_NAME": "g", "EFFECT_DEVMOD_FX_NAME": "h", "EFFECT_DEVMOD_FX_DESC": "i"}

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_tools_%d" % OS.get_process_id())
var _source := _dir.path_join("devmod")
var _welcomed: Array = []


## Stands in for the console: what the server answers ends up here.
class Answers:
	extends Node
	signal answered(text: String, failed: bool)
	var texts: PackedStringArray = []

	func _init() -> void:
		answered.connect(func(text: String, _failed_: bool) -> void: texts.append(text))


func _ready() -> void:
	TranslationServer.set_locale("ru")
	DirAccess.make_dir_recursive_absolute(_source.path_join("lang"))
	DirAccess.make_dir_recursive_absolute(_dir.path_join("mods"))
	_write("mod.json", '{"id": "devmod", "version": "1.0.0", "api": "1.13", "languages": ["ru"]}')
	_write("lang/ru.json", JSON.stringify(TEXTS))
	_write("lib.gd", "const N := 1\n")
	_write("main.gd", MOD % [1, 4, "\tapi.item({\"id\": \"devmod_plate\", \"pack\": \"base\"})"])
	Net.args["mods-dir"] = _dir.path_join("mods")
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["mod-dev"] = _source
	Net.args["no-lobby"] = "true"
	Settings.load_file(_dir.path_join("settings.cfg"))
	Mods.load_all("client")
	InputSetup.apply()
	InputSetup.apply_mods()
	_run()


func _write(rel: String, text: String) -> void:
	FileAccess.open(_source.path_join(rel), FileAccess.WRITE).store_string(text)


func _run() -> void:
	await get_tree().process_frame
	_check("a source folder runs as a mod", [Mods.is_loaded("devmod"), Mods.find("devmod").source,
		Mods.find("devmod").dir], [true, _source, "res://mods/devmod"])
	_check("... with nothing wrong", Array(Mods.problems), [])
	_check_settings()
	await _check_page()
	await _check_errors()
	_check_takes()
	_check_reload()
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	print("[test] mod_tools: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_settings() -> void:
	var values := func() -> Array:
		return ["loud", "speed", "mode", "call"].map(func(id: String) -> Variant: return ModSettings.value("devmod." + id))
	_check("settings start at their defaults", values.call(), [true, 4.0, "calm", "mod_devmod_call"])
	ModSettings.set_value("devmod.loud", false)
	ModSettings.set_value("devmod.speed", 40)
	ModSettings.set_value("devmod.mode", "no such")
	_check("... are held to their type and limits", values.call().slice(0, 3), [false, 9.0, "calm"])
	ModSettings.set_value("devmod.mode", "wild")
	Settings.save()
	Settings.load_file(_dir.path_join("settings.cfg"))
	_check("... are saved with the player's settings", values.call().slice(0, 3), [false, 9.0, "wild"])
	_check("a key setting is a key to rebind", [InputMap.has_action("mod_devmod_call"),
		"mod_devmod_call" in InputSetup.rebindable()], [true, true])


func _check_page() -> void:
	var page := SettingsMenu.new()
	add_child(page)
	await get_tree().process_frame
	var row: Control = page.body.find_child("Mod_devmod_speed", true, false)
	_check("the settings page has them under the mod", row != null, true)
	var reached := PadNav.focusables(page)
	for id: String in ["loud", "speed", "mode"]:
		var mine: Control = page.body.find_child("Mod_devmod_" + id, true, false)
		_check("... the gamepad reaches %s" % id, reached.any(func(c: Control) -> bool: return mine.is_ancestor_of(c)), true)
	page.free()


func _check_errors() -> void:
	var got: Array = []
	Hooks.emit("devmod.ping", {"got": got})
	Hooks.emit("devmod.boom", {})
	Hooks.emit("devmod.boom", {})
	_check("the handlers run", got, [11])
	var errors: Dictionary = ModErrors.instance.by_mod.get("devmod", {"count": 0, "places": {}})
	_check("an error in a mod is counted to it", [errors.count, errors.places.size()], [2, 1])
	await get_tree().process_frame
	_check("... and reported once", Mods.problems.filter(func(p: String) -> bool: return "boom on purpose" in p).size(), 1)
	_check("hook time is counted by mod", Hooks.costs().get("devmod", {}).get("calls", 0), 3)
	var report: Array = ModDev.report()
	_check("... and in the report", report.any(func(line: Array) -> bool:
		return line[0] == "MODDEV_MOD" and line[1] == "devmod" and line[3] == 2), true)


func _defaults(_ctx: Dictionary, _more: int = 0) -> void:
	pass


func _check_takes() -> void:
	_check("a handler with parameters to spare that have defaults is fine", ModLint.takes(_defaults, 1), true)
	_check("... one that lacks some is not", [ModLint.takes(func(_a: int) -> void: pass, 2),
		ModLint.takes(func(_a: int, _b: int) -> void: pass, 1), ModLint.takes(func(a: int, b: int) -> int: return a + b, 2)],
		[false, false, true])
	_check("... bound arguments are counted off", ModLint.takes(_defaults.bind(1), 1), true)


func _check_reload() -> void:
	Effects.build_table()
	_write("main.gd", MOD % [2, 5, ""])
	_write("lib.gd", "const N := 2\n")
	var lines: Array = ModDev.rerun("devmod")
	var keys: Array = lines.map(func(l: Array) -> String: return l[0])
	_check("a changed mod is run again", keys[0], "MODDEV_RELOADED")
	_check("... and may declare its motor state again", Array(Mods.problems), [])
	_check("... its effects are the new ones", Effects.defs()[Effects.index_of("devmod_fx")].duration, 2.0)
	var got: Array = []
	Hooks.emit("devmod.ping", {"got": got})
	_check("... its hooks once, with the new code, its other files too", got, [22])
	_check("... its settings anew, the player's choice kept", [ModSettings.defs["devmod.speed"].default,
		ModSettings.value("devmod.mode")], [5.0, "wild"])
	_check("... and what it no longer registers is told", lines.filter(func(l: Array) -> bool:
		return l[0] == "MODDEV_STAYS").map(func(l: Array) -> String: return l[2]), ["item devmod_plate"])
	_write("main.gd", MOD % [3, 5, ""])
	_check("a wrong name is guessed at", ModDev.rerun("devmdo")[0], ["MODDEV_UNKNOWN", "devmdo (did you mean \"devmod\"?)"])
	ModDev.rerun("devmod")


## The host's server settings reach the server, which answers with what counts; `reload` and `mods` reach it too.
func _check_match() -> void:
	ModSettings.set_value("devmod.speed", 7)
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.player_name = "Tester"
	var port := Net.find_free_port()
	_check("the server starts", Net.launch_local_server(port), true)
	_check("the client joins", await _connect(port), true)
	if _welcomed.is_empty():
		return
	lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % port))
	await _until(func() -> bool: return ModSettings.match_values.has("devmod.speed"))
	_check("the server takes the host's setting", [ModSettings.value("devmod.speed"), ModSettings.hosting], [7.0, true])
	ModSettings.set_value("devmod.speed", 2)
	await _until(func() -> bool: return ModSettings.match_values.get("devmod.speed") == 2.0)
	_check("... and a change of it", ModSettings.value("devmod.speed"), 2.0)
	var console := Answers.new()
	add_child(console)
	_write("main.gd", MOD % [4, 5, ""])
	ModDev.command(console, "reload", "devmod")
	await _until(func() -> bool: return not console.texts.is_empty())
	_check("reload runs the mod again on the server too", console.texts.size() == 1
		and "devmod" in console.texts[0] and String(TranslationServer.translate("MODDEV_SERVER")) in console.texts[0], true)
	console.texts.clear()
	ModDev.command(console, "mods", "")
	await _until(func() -> bool: return not console.texts.is_empty())
	_check("mods reports for the server too", not console.texts.is_empty() and "devmod" in console.texts[0], true)
	main.free()


func _connect(port: int) -> bool:
	for attempt in 40:
		if Net.connect_to("127.0.0.1", port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
