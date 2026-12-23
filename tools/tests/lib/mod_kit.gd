extends RefCounted
## For tests of mods: writes source folders, packs them with tools/pack_mod.gd and runs the game with them.

var failed := 0
var root := OS.get_temp_dir().path_join("dd_kit_%d" % OS.get_process_id())


func path(sub: String) -> String:
	return root.path_join(sub)


## A source folder of a mod: mod.json with `extra` on top of the usual, an empty main.gd unless `files` has one, and
## those files (path -> text or bytes). Returns the folder.
func source(id: String, extra: Dictionary, files: Dictionary) -> String:
	var folder := path("src").path_join(id)
	var info := {"id": id, "version": "1.0.0", "api": ModApi.VERSION}
	info.merge(extra, true)
	write(folder.path_join("mod.json"), JSON.stringify(info))
	if not files.has("main.gd"):
		write(folder.path_join("main.gd"), "extends ModBase\n")
	for file: String in files:
		write(folder.path_join(file), files[file])
	return folder


## Packs these source folders into the mods folder `name`, which it returns.
func pack(name: String, sources: Array) -> String:
	var mods := path(name)
	DirAccess.make_dir_recursive_absolute(mods)
	for folder: String in sources:
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tools/pack_mod.gd", "--", folder, mods], output, true)
		if code != 0:
			failed += 1
			print("FAILED packing %s: %s" % [folder.get_file(), "\n".join(output)])
	return mods


## Runs the game with the mods of this folder: [exit code, everything it and a restart of it printed].
func game(mods: String, args: Array) -> Array:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--"] + args + ["--mods-dir=" + mods, "--mods-cfg=" + mods.path_join("mods.cfg"),
		"--profile=" + mods.path_join("profile.json")], output, true)
	return [code, "\n".join(output)]


func write(file: String, content: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var f := FileAccess.open(file, FileAccess.WRITE)
	if content is PackedByteArray:
		f.store_buffer(content)
	else:
		f.store_string(str(content))


func clean() -> void:
	_remove(root)


func _remove(dir: String) -> void:
	var here := DirAccess.open(dir)
	if here:
		here.include_hidden = true
		for file in here.get_files():
			DirAccess.remove_absolute(dir.path_join(file))
		for sub in here.get_directories():
			_remove(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
