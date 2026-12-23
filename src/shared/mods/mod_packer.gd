class_name ModPacker
## Packs a mod's source folder into a .pck as tools/pack_mod.gd does (that one has to stand alone in a mod's own
## repository), for --mod-dev and --pack-mod: the mod then lies at res://mods/<id>/ as a released one would. Boot uses
## it, so it may name no other class of the game.

## Files an exported game may hold compiled: a replaced one needs a .remap that points at the mod's own.
const REMAPPED := ["gd", "tscn", "tres", "scn", "res"]
## The folder of the API stubs an author's project holds (ModStubs): never part of a mod.
const STUBS := "dd_api"

static var _built := 0


## The pack's path under user://, or "" if the folder has no mod.json with an id or the pack cannot be written.
static func pack(folder: String) -> String:
	var id := id_of(folder)
	if id == "":
		return ""
	_built += 1
	var work := OS.get_user_data_dir().path_join("mod_dev")
	DirAccess.make_dir_recursive_absolute(work)
	var out := work.path_join("%s_%d_%d.pck" % [id, OS.get_process_id(), _built])
	return out if pack_to(folder, out) else ""


## The id of the folder's mod.json, "" (and said) if there is none.
static func id_of(folder: String) -> String:
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("mod.json"))) \
		if FileAccess.file_exists(folder.path_join("mod.json")) else null
	if typeof(info) != TYPE_DICTIONARY or str(info.get("id", "")) == "":
		push_error("[mods] no valid mod.json with an id in %s" % folder)
		return ""
	return str(info.id)


static func pack_to(folder: String, out: String) -> bool:
	var id := id_of(folder)
	var packer := PCKPacker.new()
	if id == "" or packer.pck_start(out) != OK:
		push_error("[mods] cannot write %s" % out)
		return false
	var temp := out + ".tmp"
	var made := PackedStringArray()
	for rel in files(folder):
		var target := "res://mods/%s/%s" % [id, rel]
		if rel.begins_with("overrides/"):
			target = "res://" + rel.trim_prefix("overrides/")
			if rel.get_extension() in REMAPPED:
				packer.add_file(target + ".remap", _temp(temp, made, "remap", "[remap]\n\npath=\"%s\"\n" % target))
		var from := folder.path_join(rel)
		var text := _with_game_paths(from, folder, id)
		if text != "":
			from = _temp(temp, made, rel.get_extension(), text)
		packer.add_file(target, from)
	var done := packer.flush() == OK
	for file in made:
		DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(temp)
	return done


static func _temp(folder: String, made: PackedStringArray, extension: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var file := folder.path_join("%d.%s" % [made.size(), extension])
	FileAccess.open(file, FileAccess.WRITE).store_string(text)
	made.append(file)
	return file


## The text of a .tscn or .tres with its paths to the mod's own files as they are in the game, "" if nothing changes.
static func _with_game_paths(file: String, src: String, id: String) -> String:
	if file.get_extension() not in ["tscn", "tres"]:
		return ""
	var text := FileAccess.get_file_as_string(file)
	var lines := text.split("\n")
	var path := RegEx.create_from_string(" path=\"res://([^\"]+)\"")
	var uid := RegEx.create_from_string(" uid=\"[^\"]*\"")
	for i in lines.size():
		if not lines[i].begins_with("[ext_resource"):
			continue
		var found := path.search(lines[i])
		if found and not found.get_string(1).begins_with("mods/") and FileAccess.file_exists(src.path_join(found.get_string(1))):
			var line := lines[i].replace(found.get_string(), " path=\"res://mods/%s/%s\"" % [id, found.get_string(1)])
			lines[i] = uid.sub(line, "")
	var out := "\n".join(lines)
	return out if out != text else ""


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
		if not sub.begins_with(".") and sub != STUBS and not (rel == "" and sub in ["tools", "build"]):
			out.append_array(files(root, rel.path_join(sub) if rel != "" else sub))
	return out
