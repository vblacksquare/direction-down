class_name ModStore
## What a mod keeps on the server between runs (ModApi.server_data): one JSON file a mod, for leaderboards, progress and
## the like. Written beside the old file and renamed over it: a crash while writing leaves the old one. A file that cannot
## be read is put aside, never written over.

## --server-data=DIR keeps them elsewhere, one folder for each server of a computer.
const DEFAULT_DIR := "user://server_data"
## The most bytes a mod's file may take.
const MAX_BYTES := 1024 * 1024


static func path_of(mod_id: String) -> String:
	return Net.arg("server-data", DEFAULT_DIR).path_join(mod_id + ".json")


## A copy of what is kept, {} if nothing is or the file could not be read.
static func read(mod_id: String) -> Dictionary:
	var path := path_of(mod_id)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		Mods.report("%s: server_data: cannot open %s: %s" % [mod_id, path,
			error_string(FileAccess.get_open_error())])
		return {}
	if file.get_length() > MAX_BYTES:
		file.close()
		_set_aside(mod_id, path, "it is too big")
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary or not RunSave.plain_copy(json.data).ok:
		_set_aside(mod_id, path, "it is no JSON of ours")
		return {}
	return json.data


## False, and the file stays as it was, if `data` holds something that is not plain or takes too much.
static func write(mod_id: String, data: Dictionary) -> bool:
	var copy := RunSave.plain_copy(data)
	if not copy.ok:
		Mods.report("%s: set_server_data: takes plain values with text keys only, and not too many" % mod_id)
		return false
	var text := JSON.stringify(copy.value, "\t", false, true)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		Mods.report("%s: set_server_data: more than %d bytes, not written" % [mod_id, MAX_BYTES])
		return false
	var path := path_of(mod_id)
	# A broken file is put aside before anything takes its place.
	read(mod_id)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		Mods.report("%s: set_server_data: cannot write %s: %s" % [mod_id, tmp,
			error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if ok:
		ok = DirAccess.rename_absolute(tmp, path) == OK
	if not ok:
		Mods.report("%s: set_server_data: cannot write %s" % [mod_id, path])
	return ok


static func _set_aside(mod_id: String, path: String, why: String) -> void:
	var aside := "%s.broken-%d" % [path, int(Time.get_unix_time_from_system())]
	while FileAccess.file_exists(aside):
		aside += "-"
	if DirAccess.rename_absolute(path, aside) == OK:
		Mods.report("%s: server_data: %s cannot be read (%s), kept as %s" % [mod_id, path, why, aside.get_file()])
