extends SceneTree
## Packs a mod folder into <id>.pck, mounted by the game at res://mods/<id>/.
##
## Usage:
##   godot --headless --path . --script res://tools/pack_mod.gd -- <mod folder> <output folder>
## Example:
##   godot --headless --path . --script res://tools/pack_mod.gd -- mods_src/example_shock build/mods


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: --script res://tools/pack_mod.gd -- <mod folder> <output folder>")
		quit(1)
		return
	var src := _abs(args[0])
	var out_dir := _abs(args[1])
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(src.path_join("mod.json")))
	if typeof(info) != TYPE_DICTIONARY or not info.has("id"):
		printerr("no valid mod.json with an id in %s" % src)
		quit(1)
		return
	var id: String = info["id"]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var out := out_dir.path_join(id + ".pck")
	var packer := PCKPacker.new()
	if packer.pck_start(out) != OK:
		printerr("cannot write %s" % out)
		quit(1)
		return
	var files := _list(src, "")
	for rel in files:
		packer.add_file("res://mods/%s/%s" % [id, rel], src.path_join(rel))
	packer.flush()
	print("packed %d files into %s" % [files.size(), out])
	quit(0)


func _abs(path: String) -> String:
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://").path_join(path).simplify_path()


func _list(root: String, rel: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(root.path_join(rel))
	for f in d.get_files():
		if not f.begins_with("."):
			out.append(rel.path_join(f) if rel != "" else f)
	for sub in d.get_directories():
		if not sub.begins_with("."):
			out.append_array(_list(root, rel.path_join(sub) if rel != "" else sub))
	return out
