class_name ModErrors
extends Logger
## Errors in mods' scripts, by mod: each place is reported once with the mod's name (Mods.problems), and counted for
## the console command `mods`. Godot already keeps a failing handler from taking the others down.

static var instance: ModErrors

var _mutex := Mutex.new()
## Mod id -> {"count": errors so far, "places": {"file:line": text}}.
var by_mod: Dictionary = {}


static func install() -> void:
	if instance == null:
		instance = ModErrors.new()
		OS.add_logger(instance)


## The mod whose folder holds `path`, "" for the game's own files.
static func owner_of(path: String) -> String:
	for info: ModInfo in Mods.loaded + ([Mods.loading] if Mods.loading else []):
		if info.id != ModSet.CORE_ID and (path.begins_with(info.dir + "/")
				or (info.source != "" and path.begins_with(info.source + "/"))):
			return info.id
	return ""


func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
		error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var mod_id := ""
	var place := ""
	# The first line of a mod on the way to the error: it may be raised in the engine, or in the game.
	for trace in script_backtraces:
		for i in trace.get_frame_count():
			mod_id = owner_of(trace.get_frame_file(i))
			if mod_id != "":
				place = "%s:%d" % [trace.get_frame_file(i), trace.get_frame_line(i)]
				break
		if mod_id != "":
			break
	if mod_id == "":
		mod_id = owner_of(file)
		place = "%s:%d" % [file, line]
	if mod_id != "":
		record(mod_id, place, rationale if rationale != "" else code)


func record(mod_id: String, place: String, text: String) -> void:
	_mutex.lock()
	var entry: Dictionary = by_mod.get_or_add(mod_id, {"count": 0, "places": {}})
	entry.count += 1
	var first: bool = not entry.places.has(place) and entry.places.size() < 32
	if first:
		entry.places[place] = text
	_mutex.unlock()
	if first:
		# Deferred: a logger may not log.
		Mods.report.call_deferred("%s: error at %s: %s (reported once; `mods` in the console counts them)"
			% [mod_id, place, text])


func forget(mod_id: String) -> void:
	_mutex.lock()
	by_mod.erase(mod_id)
	_mutex.unlock()
