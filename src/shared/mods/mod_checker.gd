class_name ModChecker
extends Node
## The checker behind --check-mod (and tools/check_mod.sh): loads the mod of the first folder as the game would and
## prints what is wrong with it. Exits with 1 if there are problems; notes alone leave it 0.

var _problems: Array[String] = []
var _notes: Array[String] = []


func _ready() -> void:
	var folder := str(Net.args.get("mod-dev", "")).get_slice(",", 0).simplify_path().trim_suffix("/")
	var info := _check_json(folder)
	if info:
		_check_texts(folder, info)
		if _check_scripts(folder):
			_load(folder, info)
			_check_named_files(folder, info)
			_check_found_tags(folder, info)
	for note in _notes:
		print("[check] note: " + note)
	for problem in _problems:
		print("[check] " + problem)
	print("[check] %s: %s" % [folder.get_file(), "no problems" if _problems.is_empty()
		else "%d problem(s)" % _problems.size()])
	get_tree().quit(0 if _problems.is_empty() else 1)


func _parse(path: String, what: String) -> Variant:
	var json := JSON.new()
	if not FileAccess.file_exists(path):
		_problems.append("%s: no such file" % what)
		return null
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_problems.append("%s:%d: %s" % [what, json.get_error_line() + 1, json.get_error_message()])
		return null
	return json.data


func _check_json(folder: String) -> ModInfo:
	var data: Variant = _parse(folder.path_join("mod.json"), "mod.json")
	if not data is Dictionary:
		return null
	var id := str(data.get("id", ""))
	if not RegEx.create_from_string("^[a-z][a-z0-9_]*$").search(id):
		_problems.append("mod.json: \"id\" must be lowercase letters, digits and _, starting with a letter")
		return null
	for key: Variant in data:
		if str(key) not in ModInfo.KEYS:
			_problems.append("mod.json: unknown field \"%s\"%s" % [key, ModCheck.hint(str(key), ModInfo.KEYS)])
	if str(data.get("side", "both")) not in ModInfo.SIDES:
		_problems.append("mod.json: \"side\" is one of %s%s" % [", ".join(ModInfo.SIDES),
			ModCheck.hint(str(data.side), ModInfo.SIDES)])
	if not data.get("patches", {}) is Dictionary:
		_problems.append("mod.json: \"patches\" must be {\"res://script.gd\": \"patch.gd\"}")
	if str(data.get("api", "")) == "":
		_problems.append("mod.json: no \"api\" version (this game has %s)" % ModApi.VERSION)
	if data.has("tags"):
		_check_tags(data.tags)
	var info := ModInfo.from_json(JSON.stringify(data), "res://mods".path_join(id).path_join("mod.json"))
	if info and not FileAccess.file_exists(folder.path_join(info.entry)):
		_problems.append("mod.json: \"entry\" names no file %s" % info.entry)
		return null
	return info


## "tags": 1 to ModTags.MAX different words as a GitHub topic may be; one outside the vocabulary is only told.
func _check_tags(raw: Variant) -> void:
	if not raw is Array or (raw as Array).is_empty() or (raw as Array).size() > ModTags.MAX:
		_problems.append("mod.json: \"tags\" is a list of 1 to %d words, such as [\"item\", \"burn\"]" % ModTags.MAX)
		return
	var seen: Array = []
	for tag: Variant in raw:
		if not tag is String or not ModTags.well_formed(tag):
			_problems.append("mod.json: tag \"%s\" must be lowercase letters, digits and -, at most 35" % [tag])
			continue
		if tag in seen:
			_problems.append("mod.json: tag \"%s\" is there twice" % tag)
		elif not ModTags.known(tag):
			var near := ModTags.nearest(tag)
			_notes.append("mod.json: tag \"%s\" is not one of the game's: found by, but without a button%s"
				% [tag, "" if near == "" else " (did you mean \"%s\"?)" % near])
		seen.append(tag)


## What the scripts show (ModContents) and "tags" leaves out: a hint, the author knows better what the mod is about.
func _check_found_tags(folder: String, info: ModInfo) -> void:
	var sources: Dictionary[String, String] = {}
	for path in ModLint.scripts(folder):
		sources[path.trim_prefix(folder + "/")] = FileAccess.get_file_as_string(path)
	var missed: Array = (ModContents.scan(sources).tags as Array).filter(
		func(tag: String) -> bool: return tag not in info.tags)
	if missed.is_empty():
		return
	var named := ", ".join(missed.map(func(tag: String) -> String: return "\"%s\"" % tag))
	_notes.append("mod.json: no \"tags\", players find a mod by them: its scripts show %s" % named if info.tags.is_empty()
		else "mod.json: its scripts also show %s: add to \"tags\" what players should find it by" % named)


## Every listed language has its file, and the others lack none of the first one's keys.
func _check_texts(folder: String, info: ModInfo) -> void:
	var first: Dictionary = {}
	for i in info.languages.size():
		var name := "lang/%s.json" % info.languages[i]
		var data: Variant = _parse(folder.path_join(name), name)
		if not data is Dictionary:
			continue
		if i == 0:
			first = data
			continue
		var missing := first.keys().filter(func(key: Variant) -> bool: return key != Mods.LANGUAGE_NAME and not data.has(key))
		if not missing.is_empty():
			_notes.append("%s lacks %d texts of the first language: %s" % [name, missing.size(), ", ".join(missing.slice(0, 5))])
	var lang := DirAccess.open(folder.path_join("lang"))
	for file: String in lang.get_files() if lang else PackedStringArray():
		if file.get_extension() == "json" and file.get_basename() not in info.languages:
			_problems.append("lang/%s is there, but mod.json lists no language \"%s\"" % [file, file.get_basename()])


## A script that does not compile: Godot has said why, with the line.
func _check_scripts(folder: String) -> bool:
	var fine := true
	for path in ModLint.scripts(folder):
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			_problems.append("%s does not compile (see SCRIPT ERROR above)" % path.trim_prefix(folder + "/"))
			fine = false
	return fine


func _load(folder: String, info: ModInfo) -> void:
	Mods.load_all("server" if info.side == "server" else "client")
	var found := Mods.find(info.id)
	if found == null:
		_problems.append("the game found no mod %s" % info.id)
		return
	if not found.refused.is_empty():
		_problems.append("not started: %s" % ModRequirements.describe(found.refused))
		return
	for problem: String in Mods.problems:
		if problem.begins_with(info.id + ":") and problem not in _problems:
			_problems.append(problem.trim_prefix(info.id + ": "))
	for replaced: Array in Content.replaced:
		if replaced[3] == info.id:
			_notes.append("%s \"%s\" replaces the one of %s: rename it if that is not meant" % [replaced[0], replaced[1],
				replaced[2]])
	for change: Dictionary in ModLibrary.changed_definitions(info.id):
		_notes.append("%s \"%s\" of %s: %s" % [change.kind, change.id, change.from,
			"removed" if change.fields == "" else "changed (%s)" % change.fields])
	var errors: Dictionary = ModErrors.instance.by_mod.get(info.id, {"places": {}})
	for place: String in errors.places:
		_problems.append("error while starting at %s: %s" % [place.trim_prefix(folder + "/")
			.trim_prefix("res://mods/%s/" % info.id), errors.places[place]])


## Paths of files written out in the scripts.
func _check_named_files(folder: String, info: ModInfo) -> void:
	var literal := RegEx.create_from_string("\"([^\"%{}]+\\.(" + "|".join(ModLint.FILE_TYPES + ["json"]) + "))\"")
	for path in ModLint.scripts(folder):
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for found in literal.search_all(lines[i].get_slice("#", 0)):
				var named := found.get_string(1)
				var there := ModFiles.exists(named) if named.begins_with("res://") \
					else FileAccess.file_exists(folder.path_join(named))
				if not there and not named.begins_with("user://") and "/" in named:
					_problems.append("%s:%d: no file %s" % [path.trim_prefix(folder + "/"), i + 1, named])
