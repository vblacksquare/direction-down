extends Node
## Our mods speak both languages of the game: every mod of mods_src/ and of the tests with Russian texts has English ones
## with the same keys that take the same values, mod.json lists both and describes the mod in both. A mod that
## falls short is named. The game's own texts are not checked here. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_languages.gd

const MODS: Array[String] = ["res://mods_src", "res://tools/tests/mods"]

var _failed := 0
var _values := RegEx.create_from_string("\\{[^{}]*\\}|%[-+0-9.*]*[sdifxXcv%]|\\n")
var _russian := RegEx.create_from_string("[А-Яа-яЁё]")


func _ready() -> void:
	var checked := 0
	for mods in MODS:
		for id in DirAccess.get_directories_at(mods):
			if FileAccess.file_exists(mods.path_join(id).path_join("lang/ru.json")):
				_check_mod(mods, id)
				checked += 1
	if checked == 0:
		_fail("no mod with Russian texts found in %s" % [MODS])
	print("[test] mod_languages: %s, %d mods" % ["ok" if _failed == 0 else "%d failed" % _failed, checked])
	get_tree().quit(1 if _failed > 0 else 0)


func _check_mod(mods: String, id: String) -> void:
	var dir := mods.path_join(id)
	var ru := _read(dir.path_join("lang/ru.json"))
	var en := _read(dir.path_join("lang/en.json"))
	for key: String in ru:
		if not en.has(key):
			_fail("%s: lang/en.json has no %s" % [id, key])
	for key: String in en:
		if not ru.has(key):
			_fail("%s: lang/ru.json has no %s" % [id, key])
			continue
		var english := str(en[key])
		if _russian.search(english):
			_fail("%s: %s has Russian letters in English: %s" % [id, key, english])
		if _taken(str(ru[key])) != _taken(english):
			_fail("%s: %s takes other values in English than in Russian" % [id, key])
	var about := _read(dir.path_join("mod.json"))
	var languages: Array = about.get("languages", [])
	if not ("ru" in languages and "en" in languages):
		_fail("%s: mod.json \"languages\" lists %s, not both ru and en" % [id, languages])
	if about.has("description"):
		var text: Variant = about.description
		if not (text is Dictionary and str(text.get("ru", "")) != "" and str(text.get("en", "")) != ""):
			_fail("%s: mod.json \"description\" is not given in both languages" % id)


## The values put into a text; those of % are taken in turn, so their order counts.
func _taken(text: String) -> Array:
	return _values.search_all(text).map(func(found: RegExMatch) -> String: return found.get_string())


func _read(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		return data
	_fail("%s is missing or is not a JSON object" % path)
	return {}


func _fail(what: String) -> void:
	_failed += 1
	printerr("[test] FAILED: " + what)
