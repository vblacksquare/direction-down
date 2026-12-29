extends SceneTree
## Runs one test: a Node script that checks something and ends with get_tree().quit(code).
## The test is loaded here rather than passed to --script so it can use the autoloads (Mods, Content...).
##
## Usage: HOME=$(mktemp -d) godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/movement.gd
## tools/tests/run_all.sh runs every test, each in a HOME of its own.
##
## Tests write settings, profiles and logs under user://, so this refuses to run while user:// is in the home folder
## of the account: HOME has to point elsewhere.

## A script error stops a test halfway and it never quits: give up after this many seconds.
const TIMEOUT := 120.0


func _initialize() -> void:
	var path := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			path = a
	if _in_own_home():
		printerr("[test] not run: user:// is your real folder (%s).\n" % OS.get_user_data_dir()
			+ "Use tools/tests/run_all.sh <test name>, or put HOME=$(mktemp -d) in front of the command.")
		quit(2)
		return
	var script: Script = load(path) if path != "" else null
	if script == null:
		printerr("usage: --script res://tools/tests/run.gd -- res://tools/tests/<test>.gd")
		quit(2)
		return
	# A long profile asks for more (--timeout=SECONDS), and a test that plays whole planets says so (const TIME_LIMIT).
	var timeout: float = script.get_script_constant_map().get("TIME_LIMIT", TIMEOUT)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--timeout="):
			timeout = float(a.get_slice("=", 1))
	create_timer(timeout).timeout.connect(func() -> void:
		printerr("[test] %s: timed out" % path.get_file().get_basename())
		quit(3))
	# Checks compare the game's Russian texts, whatever language the system speaks.
	TranslationServer.set_locale("ru")
	_begin.call_deferred(script, script.get_script_constant_map().get("DRAWN_START", false))


## Every run of a test begins on the first planet, as most of them reckon with its ground and its creatures, and not on
## whichever green one its seed draws. A test of the draw itself says so (const DRAWN_START := true).
func _begin(script: Script, drawn: bool) -> void:
	var args: Dictionary = root.get_node("Net").args
	if not drawn and not args.has("start-planet"):
		args["start-planet"] = ""
	root.add_child(script.new())


## Godot's data folder follows HOME; the account's own home folder does not.
static func _in_own_home() -> bool:
	var under: String = {"macOS": "Library/Application Support", "Linux": ".local/share"}.get(OS.get_name(), "")
	var out: Array = []
	if under == "" or OS.execute("sh", ["-c", "eval echo \"~$(id -un)\""], out) != 0 or out.is_empty():
		return false
	var home := str(out[0]).strip_edges()
	return home.begins_with("/") and OS.get_data_dir().simplify_path() == home.path_join(under).simplify_path()
