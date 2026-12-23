class_name ModPacker
## Packs a mod's source folder into a .pck as tools/pack_mod.gd does, for --mod-dev: the mod then lies at
## res://mods/<id>/ as a released one would. Boot uses it, so it may name no other class of the game.

static var _built := 0


## The pack's path, or "" if the folder has no mod.json with an id or the pack cannot be written.
static func pack(folder: String) -> String:
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("mod.json"))) \
		if FileAccess.file_exists(folder.path_join("mod.json")) else null
	if typeof(info) != TYPE_DICTIONARY or str(info.get("id", "")) == "":
		push_error("[mods] no valid mod.json with an id in %s" % folder)
		return ""
	var id := str(info.id)
	_built += 1
	var work := OS.get_user_data_dir().path_join("mod_dev")
	DirAccess.make_dir_recursive_absolute(work)
	var out := work.path_join("%s_%d_%d.pck" % [id, OS.get_process_id(), _built])
	var packer := PCKPacker.new()
	if packer.pck_start(out) != OK:
		push_error("[mods] cannot write %s" % out)
		return ""
	for rel in files(folder):
		var target := "res://mods/%s/%s" % [id, rel]
		if rel.begins_with("overrides/"):
			target = "res://" + rel.trim_prefix("overrides/")
		packer.add_file(target, folder.path_join(rel))
	packer.flush()
	return out


## The files of a source folder that go into its pack, relative to it.
static func files(root: String, rel: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(root.path_join(rel))
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.begins_with(".") and not (rel == "" and (file in ["project.godot", "LICENSE"] or file.get_extension() == "md")):
			out.append(rel.path_join(file) if rel != "" else file)
	for sub in dir.get_directories():
		if not sub.begins_with(".") and not (rel == "" and sub in ["tools", "build"]):
			out.append_array(files(root, rel.path_join(sub) if rel != "" else sub))
	return out
