class_name ModScaffold
## Makes a new mod from templates/mod-template, which an export carries as it is (addons/export_raw_files), and puts
## the API stubs into it (ModStubs), so that its folder opens as a Godot project with completion.

const TEMPLATE := "res://templates/mod-template"
## Files of the template that name the mod.
const NAMED := ["mod.json", "main.gd", "lang/ru.json", "lang/en.json", "README.md"]


## "" when made, else why not.
static func make(id: String, folder: String) -> String:
	if not RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(id):
		return "the id is lowercase letters, digits and _, starting with a letter: \"%s\"" % id
	if DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		return "%s is there already" % folder
	var title := " ".join(Array(id.split("_", false)).map(func(w: String) -> String:
		return w.left(1).to_upper() + w.substr(1)))
	var files := files_of(TEMPLATE)
	if files.is_empty():
		return "this build has no mod template"
	for file in files:
		var data := FileAccess.get_file_as_bytes(TEMPLATE.path_join(file))
		if file in NAMED:
			var text := data.get_string_from_utf8().replace("my_mod", id).replace("MY_MOD", id.to_upper()) \
				.replace("My Mod", title)
			text = RegEx.create_from_string("\"api\": \"[0-9.]*\"").sub(text, "\"api\": \"%s\"" % ModApi.VERSION)
			data = text.to_utf8_buffer()
		var to := folder.path_join(file)
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var out := FileAccess.open(to, FileAccess.WRITE)
		if out == null:
			return "cannot write %s" % to
		out.store_buffer(data)
		out.close()
		if file.get_extension() == "sh":
			# 755; a system without such permissions leaves the file as it is.
			FileAccess.set_unix_permissions(to, 493)
	return "" if ModStubs.write(folder) > 0 else "cannot write the API stubs into %s" % folder


## Every file under `root`, hidden ones too, relative to it.
static func files_of(root: String, rel: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(root.path_join(rel))
	if dir == null:
		return out
	dir.include_hidden = true
	for file in dir.get_files():
		if file.get_extension() != "uid":
			out.append(rel.path_join(file) if rel != "" else file)
	for sub in dir.get_directories():
		out.append_array(files_of(root, rel.path_join(sub) if rel != "" else sub))
	return out
