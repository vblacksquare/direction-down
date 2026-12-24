class_name Saves
## The game's own folder (user:// of "Direction Down") is one for all versions: saves, profile, settings. A newer
## version may write them in a way an older one reads only in part, so before an older version than ever played is
## started, a copy is put aside.

const FILES := ["settings.cfg", "profile.json", "run_save.json", "servers.cfg"]
const KEEP := 8


static func game_dir() -> String:
	if Net.has_arg("game-user-dir"):
		return Net.arg("game-user-dir")
	var godot := "godot" if OS.get_name() == "Linux" else "Godot"
	return OS.get_data_dir().path_join(godot).path_join("app_userdata/Direction Down")


## Call before starting `version`. Returns the folder of the copy, "" if none was needed.
static func before_launch(version: String) -> String:
	var newest := str(Prefs.values.newest_played)
	if newest == "" or VersionOrder.compare(version, newest) >= 0:
		if newest == "" or VersionOrder.newer(version, newest):
			Prefs.set_value("newest_played", version)
		return ""
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var target := ClientConfig.backups_dir().path_join("%s_%s_to_%s" % [stamp, newest, version])
	var copied := false
	for file: String in FILES:
		var from := game_dir().path_join(file)
		if FileAccess.file_exists(from):
			DirAccess.make_dir_recursive_absolute(target)
			copied = DirAccess.copy_absolute(from, target.path_join(file)) == OK or copied
	_prune()
	return target if copied else ""


static func _prune() -> void:
	var dir := DirAccess.open(ClientConfig.backups_dir())
	if dir == null:
		return
	var names := Array(dir.get_directories())
	names.sort()
	while names.size() > KEEP:
		Files.remove(ClientConfig.backups_dir().path_join(names.pop_front()))
