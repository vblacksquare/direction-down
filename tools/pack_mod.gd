extends SceneTree
## Packs a mod folder into <id>.pck, mounted by the game at res://mods/<id>/.
## Files under <mod folder>/overrides/ go to res://<path> instead and replace game files. An exported game holds its
## scripts and scenes compiled under another name and finds them by a <file>.remap: for those, one that points at the
## mod's own file is added.
## Repository files (tools/, build/, project.godot, *.md, LICENSE, hidden files) are left out.
##
## This file is copied to templates/mod-template/tools/; keep both copies identical.
##
## Usage:
##   godot --headless --path . --script res://tools/pack_mod.gd -- <mod folder> <output folder>
## Example:
##   godot --headless --path . --script res://tools/pack_mod.gd -- mods_src/example_shock build/mods

const REMAPPED := ["gd", "tscn", "tres", "scn", "res"]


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
	var remap_dir := OS.get_temp_dir().path_join("pack_mod_%d" % OS.get_process_id())
	var remaps := PackedStringArray()
	var files := _list(src, "")
	for rel in files:
		var target := "res://mods/%s/%s" % [id, rel]
		if rel.begins_with("overrides/"):
			target = "res://" + rel.trim_prefix("overrides/")
			if rel.get_extension() in REMAPPED:
				DirAccess.make_dir_recursive_absolute(remap_dir)
				var remap := remap_dir.path_join("%d.remap" % remaps.size())
				FileAccess.open(remap, FileAccess.WRITE).store_string("[remap]\n\npath=\"%s\"\n" % target)
				packer.add_file(target + ".remap", remap)
				remaps.append(remap)
		packer.add_file(target, src.path_join(rel))
	packer.flush()
	for remap in remaps:
		DirAccess.remove_absolute(remap)
	DirAccess.remove_absolute(remap_dir)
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
		if not f.begins_with(".") and not _is_repo_file(rel, f):
			out.append(rel.path_join(f) if rel != "" else f)
	for sub in d.get_directories():
		if not sub.begins_with(".") and not (rel == "" and sub in ["tools", "build"]):
			out.append_array(_list(root, rel.path_join(sub) if rel != "" else sub))
	return out


func _is_repo_file(rel: String, file: String) -> bool:
	return rel == "" and (file in ["project.godot", "LICENSE"] or file.get_extension() == "md")
