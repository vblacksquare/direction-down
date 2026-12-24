extends Node
## The game as a tool for mod authors (--new-mod, --check-mod, --pack-mod, --make-stubs), each in a process of its own:
## a new mod from the template checks clean, packs and runs; the stubs load in a project that has nothing else; the
## checker reports patches. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_tooling.gd

const Kit := preload("res://tools/tests/lib/mod_kit.gd")
## Run in the stubs' project: every stub compiles, the API is declared, and a mod's script that names the singletons,
## the constants and an inner class compiles. A first frame, not _init: the singletons stand by then.
const LOAD_STUBS := '''extends SceneTree

const AUTHORS := """extends ModBase

func _mod_init() -> void:
	var layout: LevelGenerator.Layout = LevelGenerator.blank(4, 1)
	layout.add_box(Vector3.ZERO, Vector3.ONE)
	var frame: Array = [0, 0.0, 0.0, 0.0, 0.0, NetConst.BTN_JUMP, [], 0]
	Sfx.play("ui_click")
	print(Content.items.size(), PlayerMotor.down(frame, "jump"), ModApi.VERSION, LevelAtmosphere.DEFAULTS.size())
"""


func _process(_delta: float) -> bool:
	var bad: Array = []
	for folder: String in ["res://addons/dd_api/", "res://addons/dd_api/singletons/"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() == "gd":
				var script := load(folder + file) as GDScript
				if script == null or not script.can_instantiate():
					bad.append(file)
	var mine := GDScript.new()
	mine.source_code = AUTHORS
	if mine.reload() != OK:
		bad.append("an author's script")
	var methods := (load("res://addons/dd_api/mod_api.gd") as GDScript).get_script_method_list().map(
		func(m: Dictionary) -> String: return m.name)
	print("[stubs] bad=%s item=%s on=%s" % [bad, "item" in methods, "on" in methods])
	return true
'''

var _failed := 0
var _kit := Kit.new()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := _kit.path("fresh_mod")
	var out := _tool(["--new-mod=fresh_mod", "--out=" + folder])
	_check("--new-mod makes a mod", out[0], 0)
	var missing := Array(ModScaffold.files_of(ModScaffold.TEMPLATE)).filter(func(f: String) -> bool:
		return not FileAccess.file_exists(folder.path_join(f)))
	_check("... with every file of the template, hidden ones too", [missing,
		ModScaffold.files_of(ModScaffold.TEMPLATE).has(".gitignore")], [[], true])
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("mod.json")))
	_check("... under its name and this API version", [info.id, info.name, info.api],
		["fresh_mod", "Fresh Mod", ModApi.VERSION])
	_check("... a Godot project with the stubs", [FileAccess.file_exists(folder.path_join("project.godot")),
		FileAccess.file_exists(folder.path_join("addons/dd_api/mod_api.gd"))], [true, true])
	_check("... not over one that is there", _tool(["--new-mod=fresh_mod", "--out=" + folder])[0], 1)
	_check("... not under a bad id", _tool(["--new-mod=Bad", "--out=" + _kit.path("bad")])[0], 1)
	var api := FileAccess.get_file_as_string(folder.path_join("addons/dd_api/mod_api.gd"))
	_check("the stubs keep the doc comments", "## Files are relative to the mod's folder" in api, true)

	_kit.write(folder.path_join("load_stubs.gd"), LOAD_STUBS)
	var loaded: Array = []
	for args: Array in [["--import"], ["--script", "res://load_stubs.gd"]]:
		loaded.clear()
		OS.execute(OS.get_executable_path(), ["--headless", "--path", folder] + args, loaded, true)
	_check("every stub compiles in that project", "[stubs] bad=[] item=true on=true" in "\n".join(loaded), true)
	_check("... with no errors", "ERROR" in "\n".join(loaded), false)
	DirAccess.remove_absolute(folder.path_join("load_stubs.gd"))

	out = _tool(["--check-mod=" + folder])
	_check("--check-mod finds nothing in it", [out[0], "[check] fresh_mod: no problems" in out[1], "tags" in out[1]],
		[0, true, false])
	out = _tool(["--pack-mod=" + folder])
	var pack := folder.path_join("build/fresh_mod.pck")
	_check("--pack-mod packs it into build/", [out[0], FileAccess.file_exists(pack)], [0, true])
	var reader := PckReader.open(pack)
	_check("... without the stubs", reader.files.keys().filter(func(p: String) -> bool: return "dd_api" in p), [])
	var ran := _kit.game(folder.path_join("build"), ["--server", "--port=0", "--quit-after-sec=0.5"])
	_check("... and the game runs it", "[mod fresh_mod] registered fresh_mod_plating" in ran[1], true)

	var wrong := _kit.source("wrong", {"patches": {"res://src/server/combat.gd": "p.gd",
		"res://src/autoload/sfx.gd": "s.gd"}}, {
		"p.gd": "extends RefCounted\n\n\nfunc before_dael(_s, _a) -> void:\n\tpass\n",
		"s.gd": "extends RefCounted\n\n\nfunc before__ready(_s, _a) -> void:\n\tpass\n"})
	out = _tool(["--check-mod=" + wrong])
	_check("--check-mod reports a patch of no method", [out[0],
		"patch of res://src/server/combat.gd refused: it has no method \"dael\"" in out[1],
		"[check] wrong: 1 problem(s)" in out[1]], [1, true, true])
	_kit.write(wrong.path_join("p.gd"), "extends RefCounted\n\n\nfunc before_deal(_s, _a) -> void:\n\toops(\n")
	out = _tool(["--check-mod=" + wrong])
	_check("... and one that does not compile", [out[0], "p.gd does not compile" in out[1]], [1, true])

	var tagged := _kit.source("tagged", {"languages": ["ru"], "tags": ["items", "frogs", "item", "item", "Bad"]}, {
		"main.gd": "extends ModBase\n\n\nfunc _mod_init() -> void:\n\tapi.item({\"id\": \"tagged_plate\", \"pack\": \"base\",\n"
			+ "\t\t\"rarity\": \"white\", \"stats\": {\"crit_chance\": 5.0}})\n",
		"lang/ru.json": "{\"ITEM_TAGGED_PLATE_NAME\": \"a\", \"ITEM_TAGGED_PLATE_DESC\": \"b\"}"})
	out = _tool(["--check-mod=" + tagged])
	_check("--check-mod refuses a tag twice and one of the wrong shape", [out[0], "tag \"item\" is there twice" in out[1],
		"tag \"Bad\" must be lowercase" in out[1], "[check] tagged: 2 problem(s)" in out[1]], [1, true, true, true])
	_check("... only tells of an unknown one, with the nearest known", [
		"tag \"items\" is not one of the game's: found by, but without a button (did you mean \"item\"?)" in out[1],
		"tag \"frogs\" is not one of the game's" in out[1]], [true, true])
	_check("... and of one the scripts show", "its scripts also show \"crit\"" in out[1], true)

	var stubs := _kit.path("only_stubs")
	out = _tool(["--make-stubs=" + stubs])
	_check("--make-stubs writes them alone", [out[0], FileAccess.file_exists(stubs.path_join("addons/dd_api/world.gd")),
		FileAccess.file_exists(stubs.path_join("project.godot"))], [0, true, true])
	_failed += _kit.failed
	_kit.clean()
	print("[test] mod_tooling: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Runs the game as a tool: [exit code, what it printed].
func _tool(args: Array) -> Array:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--"] + args, output, true)
	return [code, "\n".join(output)]


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
