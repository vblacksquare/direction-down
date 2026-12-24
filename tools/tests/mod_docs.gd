extends Node
## The docs for a newcomer: the list of contents of docs/modding.md matches its headings, and the mod that
## docs/modding-tutorial.md builds, made as it says (--new-mod and the files of the tutorial), checks clean, packs,
## and does what the tutorial promises. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_docs.gd

const Kit := preload("res://tools/tests/lib/mod_kit.gd")
const Toc := preload("res://tools/gen_modding_toc.gd")
const TUTORIAL := "res://docs/modding-tutorial.md"

var _failed := 0
var _kit := Kit.new()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	_run.call_deferred()


func _run() -> void:
	_check_contents()
	_check_tag_list()
	_check_tutorial()
	_failed += _kit.failed
	_kit.clean()
	print("[test] mod_docs: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_contents() -> void:
	var doc := FileAccess.get_file_as_string(Toc.DOC)
	var listed := doc.get_slice(Toc.BEGIN, 1).get_slice(Toc.END, 0)
	_check("the contents of modding.md are up to date (tools/gen_modding_toc.gd)", listed == Toc.toc(doc), true)
	var bad: Array = []
	for path: String in [Toc.DOC, TUTORIAL, "res://docs/stable-api.md", "res://docs/building.md"]:
		for link in RegEx.create_from_string("\\]\\(([a-z-]*\\.md)?#([^)]+)\\)").search_all(FileAccess.get_file_as_string(path)):
			var file := path if link.get_string(1) == "" else "res://docs/" + link.get_string(1)
			var anchors: Array = Array(FileAccess.get_file_as_string(file).split("\n")).filter(
				func(l: String) -> bool: return l.begins_with("#")).map(
				func(l: String) -> String: return Toc.anchor_of(l.lstrip("#").strip_edges()))
			if link.get_string(2) not in anchors:
				bad.append("%s: %s" % [path.get_file(), link.get_string()])
	_check("every link to a heading leads to one", bad, [])


## The tags modding.md lists are the vocabulary, group by group (ModTags).
func _check_tag_list() -> void:
	var doc := FileAccess.get_file_as_string(Toc.DOC)
	var missing: Array = ModTags.groups().filter(func(group: Dictionary) -> bool:
		return ": %s\n" % ", ".join((group.tags as Array).map(func(t: Dictionary) -> String: return "`%s`" % t.id)) not in doc)
	_check("modding.md lists the tags of each group", missing.map(func(g: Dictionary) -> String: return g.id), [])


func _check_tutorial() -> void:
	var folder := _kit.path("my_mod")
	_check("step 1: --new-mod", _tool(["--new-mod=my_mod", "--out=" + folder])[0], 0)
	var out := _tool(["--check-mod=" + folder])
	_check("... which checks clean", "[check] my_mod: no problems" in out[1], true)

	var files := RegEx.create_from_string("<!-- file: (\\S+) -->\\n```\\w*\\n((?:.*\\n)*?)```")
	var written: Array = []
	for found in files.search_all(FileAccess.get_file_as_string(TUTORIAL)):
		_kit.write(folder.path_join(found.get_string(1)), found.get_string(2))
		written.append(found.get_string(1))
	_check("the tutorial's files", written, ["mod.json", "main.gd", "lang/ru.json", "lang/en.json",
		"patches/combat.gd"])
	out = _tool(["--check-mod=" + folder])
	_check("step 7: the finished mod checks clean", [out[0], "[check] my_mod: no problems" in out[1]], [0, true])
	out = _tool(["--pack-mod=" + folder])
	_check("... and packs", [out[0], FileAccess.file_exists(folder.path_join("build/my_mod.pck"))], [0, true])

	Net.args["mods-dir"] = folder.path_join("build")
	Net.args["mods-cfg"] = _kit.path("mods.cfg")
	Net.args["no-lobby"] = "true"
	Mods.load_all("server")
	_check("the pack runs without problems", [Mods.is_loaded("my_mod"), Mods.problems], [true, []])
	var world := World.new()
	add_child(world)
	world.setup_server(7)
	world.set_physics_process(false)
	var player: Player = world._join_player(1, "Anna", "")
	var friend: Player = world._join_player(2, "Boris", "")
	var full: float = friend.hp
	Combat.deal(world, {"kind": "player", "id": 1}, {"kind": "player", "id": 2}, 20.0, "pure", 0.0)
	_check("step 6: friendly fire is halved", full - friend.hp, 10.0)
	world.give_item(player, "my_mod_leech", 1)
	player.hp = 5.0
	var at := player.position + Vector3(3, 0, 0)
	var wisp := world.enemies.spawn("my_mod_wisp", at, {}, 1.0)
	var hit: Dictionary = Combat.deal(world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": wisp}, 100000.0, "pure")
	_check("the wisp dies", hit.get("killed", false), true)
	_check("steps 4-5: the hook heals by the setting", player.hp, 30.0)
	# Items' kill triggers run on the next tick of the run.
	Hooks.emit("run.tick", {"world": world, "delta": 1.0 / 60.0, "time": 1.0 / 60.0})
	_check("step 3: the leech heals on top", player.hp, 33.0)
	world.free()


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
