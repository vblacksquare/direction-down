extends Node
## The promise to mods (StableApi): every listed member exists, with the arguments docs/stable-api.md gives, and the game's
## own mods, those of the tests and the template use nothing of the world that is not listed. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/stable_api.gd

var _failed := 0


func _ready() -> void:
	_check("a function over two lines", StableApi.declaration("var a := 1\nfunc f(a: int,\n\t\tb := {}) -> void:\n\tpass\n", "f"),
		"func f(a: int, b := {}) -> void")
	_check("a variable", StableApi.declaration("var hp := 100.0\nvar hp_max: int = 3\n", "hp_max"), "var hp_max: int")
	_check("nothing", StableApi.declaration("\tvar inner := 1\n", "inner"), "")
	var missing: Array[String] = []
	for type: String in StableApi.LIST:
		var source := FileAccess.get_file_as_string(StableApi.LIST[type][0])
		if not source.contains("class_name %s\n" % type):
			missing.append(type)
		for member: String in StableApi.LIST[type][2]:
			if StableApi.declaration(source, member) == "":
				missing.append("%s.%s" % [type, member])
	_check("everything promised is there", missing, [])
	# Changed on purpose? Run tools/gen_api_docs.gd and raise ModRequirements.API_VERSION: the first number if a mod may break.
	var doc := FileAccess.get_file_as_string("res://docs/stable-api.md")
	_check("the code is as documented", doc.contains(StableApi.tables()), true)
	var strange: Array[String] = []
	for dir in ["res://mods", "res://mods_src", "res://tools/tests/mods", "res://templates"]:
		_scan(dir, strange)
	_check("our own mods keep to it", strange, [])
	print("[test] stable_api: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Uses of `world.<member>` and `<Class>.<function>(` that are not on the list.
func _scan(dir: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub != "tools":  # the template's copy of the packer
			_scan(dir.path_join(sub), out)
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() != "gd":
			continue
		var text := FileAccess.get_file_as_string(dir.path_join(file))
		for m in RegEx.create_from_string("\\bworld\\.([a-z0-9_]+)").search_all(text):
			if not StableApi.LIST.World[2].has(m.get_string(1)) and not ClassDB.class_has_method("Node3D", m.get_string(1)):
				out.append("%s: world.%s" % [file, m.get_string(1)])
		for m in RegEx.create_from_string("\\b(Combat|Effects|Barriers|PlayerMotor)\\.([a-z_]+)").search_all(text):
			if not StableApi.LIST[m.get_string(1)][2].has(m.get_string(2)):
				out.append("%s: %s" % [file, m.get_string()])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
