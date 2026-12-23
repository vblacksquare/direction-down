class_name ModToolRun
extends Node
## The game as a tool for mod authors, without its sources (docs/modding.md, "Tools"). One of:
##   --check-mod=<folder>[,<folder of a mod it requires>...]   what is wrong with the mod
##   --pack-mod=<folder> [--out=<folder>]                      <id>.pck, into <folder>/build by default
##   --new-mod=<id> [--out=<folder>]                           a new mod from the template, with the API stubs
##   --make-stubs=<folder>                                     the API stubs for an editor project
## Each prints what it did and quits; the exit code is 1 if it failed.


static func wanted(args: Dictionary) -> bool:
	return Boot.TOOLS.any(func(tool_name: String) -> bool: return args.has(tool_name))


func _ready() -> void:
	if Net.has_arg("check-mod"):
		Net.args = Boot.check_args(Net.args)
		add_child(ModChecker.new())
		return
	var failed := ""
	if Net.has_arg("pack-mod"):
		failed = _pack(ModSet.absolute(Net.arg("pack-mod")))
	elif Net.has_arg("new-mod"):
		failed = _new(Net.arg("new-mod"))
	elif Net.has_arg("make-stubs"):
		var folder := ModSet.absolute(Net.arg("make-stubs"))
		var count := ModStubs.write(folder)
		if count > 0:
			print("[stubs] wrote %d classes into %s" % [count, folder.path_join("addons").path_join(ModPacker.STUBS)])
		else:
			failed = "cannot write into %s" % folder
	if failed != "":
		printerr("[mods] %s" % failed)
	get_tree().quit(0 if failed == "" else 1)


func _pack(folder: String) -> String:
	var id := ModPacker.id_of(folder)
	if id == "":
		return "no valid mod.json with an id in %s" % folder
	var into := ModSet.absolute(Net.arg("out")) if Net.has_arg("out") else folder.path_join("build")
	DirAccess.make_dir_recursive_absolute(into)
	var out := into.path_join(id + ".pck")
	if not ModPacker.pack_to(folder, out):
		return "cannot write %s" % out
	print("[pack] packed %d files into %s" % [ModPacker.files(folder).size(), out])
	return ""


func _new(id: String) -> String:
	var beside := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") \
		else OS.get_executable_path().get_base_dir()
	var folder := ModSet.absolute(Net.arg("out")) if Net.has_arg("out") else beside.path_join("mods_src").path_join(id)
	var failed := ModScaffold.make(id, folder)
	if failed != "":
		return failed
	print("[new] made %s" % folder)
	var game := OS.get_executable_path()
	print("[new] check it: \"%s\" --headless -- --check-mod=\"%s\"" % [game, folder])
	print("[new] pack it:  \"%s\" --headless -- --pack-mod=\"%s\"" % [game, folder])
	return ""
