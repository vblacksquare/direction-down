extends Node
## A mod replaces the game's own scripts (overrides/src/...): a class, an autoload and the main script are the mod's in
## a real server process. One that does not compile stops a server with the reason, and a client starts again without
## that mod. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/script_overrides.gd

const REPLACED := ["src/server/combat.gd", "src/autoload/sfx.gd", "src/shared/player_motor.gd", "src/main.gd"]
const MARK := "\n\nconst REPLACED_BY_MOD := true\n"

var _failed := 0
var _work := OS.get_temp_dir().path_join("dd_script_overrides_%d" % OS.get_process_id())


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var good := {}
	for path: String in REPLACED:
		good[path] = FileAccess.get_file_as_string("res://" + path) + MARK
	var tests: Array[Callable] = [_check_replaced.bind(_pack("good", good)),
		_check_broken_server.bind(_pack("broken", {"src/server/combat.gd": "class_name Combat\nfunc oops(:\n"}))]
	tests.append(_check_broken_client.bind(_work.path_join("broken/mods")))
	# A script that compiles by itself, without what the others need of it.
	tests.append(_check_broken_server.bind(_pack("lacking", {"src/game/world.gd": "class_name World\nextends Node3D\n"})))
	# Each waits for processes of its own.
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void: tests[i].call(), tests.size(), tests.size())
	WorkerThreadPool.wait_for_group_task_completion(group)
	_remove(_work)
	print("[test] script_overrides: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_replaced(mods: String) -> void:
	var out := _game(mods, ["--server", "--port=0", "--quit-after-sec=0.5"])
	for path: String in REPLACED:
		_check("the mod's %s runs" % path, "[replaced] res://%s true" % path in out[1], true)
	_check("the mod's class is the one of that name", "[replaced] Combat true" in out[1], true)
	_check("no script errors", "SCRIPT ERROR" in out[1], false)


func _check_broken_server(mods: String) -> void:
	var out := _game(mods, ["--server", "--port=0", "--quit-after-sec=0.5"])
	_check("a server with a broken script stops", out[0], 1)
	_check("... and says whose it is", "[mods] scripts replaced by scripts do not work with this game" in out[1], true)


func _check_broken_client(mods: String) -> void:
	# The second process writes into the same output, which ends with it.
	var out := _game(mods, ["--quit-after-sec=0.5"])
	_check("a client starts again without the mod", "[mods] side=client loaded: core@" in out[1]
		and "scripts@" not in out[1], true)
	_check("... which it says is refused", "scripts: not started: a script of the game it replaces" in out[1], true)
	_check("... and runs", "[report]" in out[1], true)


# --- Helpers -------------------------------------------------------------------

## Runs the game with the mods of this folder: [exit code, everything it printed].
func _game(mods: String, args: Array) -> Array:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--"] + args + ["--mods-dir=" + mods, "--mods-cfg=" + mods.path_join("mods.cfg"),
		"--profile=" + mods.path_join("profile.json")], output, true)
	return [code, "\n".join(output)]


## Packs the mod "scripts" with these files of the game replaced (path -> text). Returns its mods folder.
func _pack(folder: String, files: Dictionary) -> String:
	var src := _work.path_join(folder).path_join("src")
	_write(src.path_join("mod.json"), JSON.stringify({"id": "scripts", "api": ModApi.VERSION}))
	_write(src.path_join("main.gd"), """extends ModBase


func _mod_init() -> void:
	for path in %s:
		var constants := (load("res://" + path) as GDScript).get_script_constant_map()
		print("[replaced] res://%%s %%s" %% [path, constants.has("REPLACED_BY_MOD")])
	print("[replaced] Combat ", (Combat as GDScript).get_script_constant_map().has("REPLACED_BY_MOD"))
""" % [REPLACED])
	for path: String in files:
		_write(src.path_join("overrides").path_join(path), files[path])
	var mods := _work.path_join(folder).path_join("mods")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/pack_mod.gd", "--", src, mods], output, true)
	_check("the mod %s is packed" % folder, code, 0)
	return mods


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _remove(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(d))
	DirAccess.remove_absolute(dir)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
