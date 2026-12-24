extends Node
## Translations of the game's own mods: every key has a Russian and an English text, the two take the same values
## (placeholders, tags, line breaks), the English has no Russian left in it, and the code shows no text that goes
## round the dictionaries. A key without a text is named on a line of its own: together they are what is left to
## translate. New terms follow docs/glossary-en.md. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/translations.gd

const MODS := "res://mods"
const CODE := ["res://src", "res://mods"]
## Letters typed on the pad's keyboard, not text shown in place of a translation.
const RUSSIAN_ON_PURPOSE := ["res://src/client/pad_keyboard.gd"]

var _failed := 0
var _keys := {}
var _values := RegEx.create_from_string("\\{[^{}]*\\}|\\[/?[a-z_]+(?:=[^\\]]*)?\\]|\\n")
var _formats := RegEx.create_from_string("%[-+0-9.*]*[sdifxXcv%]")
var _russian := RegEx.create_from_string("[А-Яа-яЁё]")


func _ready() -> void:
	for id in DirAccess.get_directories_at(MODS):
		_check_mod(id)
	for root: String in CODE:
		_check_code(root)
	print("[test] translations: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_mod(id: String) -> void:
	var dir := MODS.path_join(id).path_join("lang")
	var ru := _read(dir.path_join("ru.json"))
	var en := _read(dir.path_join("en.json"))
	_keys.merge(ru)
	_keys.merge(en)
	for key: String in ru:
		if not en.has(key):
			_fail("%s: en.json has no %s (ru: %s)" % [id, key, JSON.stringify(ru[key])])
	for key: String in en:
		if not ru.has(key):
			_fail("%s: ru.json has no %s (en: %s)" % [id, key, JSON.stringify(en[key])])
		else:
			_compare("%s: %s" % [id, key], str(ru[key]), str(en[key]))
	print("  %s: %d keys in Russian, %d in English" % [id, ru.size(), en.size()])


func _compare(what: String, ru: String, en: String) -> void:
	if en.strip_edges() == "" and ru.strip_edges() != "":
		_fail("%s is empty in English" % what)
	if _russian.search(en):
		_fail("%s has Russian letters in English: %s" % [what, en])
	var want := _found(_values, ru)
	var got := _found(_values, en)
	want.sort()
	got.sort()
	# Values put in with % are taken in turn, so their order counts too.
	if want != got or _found(_formats, ru) != _found(_formats, en):
		_fail("%s takes other values: ru %s, en %s" % [what, JSON.stringify(ru), JSON.stringify(en)])
	# "m|f|n" forms of an elite's name (Describe.enemy_name): a language may have one for all.
	if en.count("|") != 0 and en.count("|") != ru.count("|"):
		_fail("%s has %d forms, Russian %d" % [what, en.count("|") + 1, ru.count("|") + 1])


func _found(pattern: RegEx, text: String) -> Array:
	return pattern.search_all(text).map(func(found: RegExMatch) -> String: return found.get_string())


func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		_fail("%s is not a dictionary of texts" % path)
		return {}
	var seen := {}
	for found in RegEx.create_from_string("(?m)^\\s*\"([^\"]+)\"\\s*:").search_all(text):
		if seen.has(found.get_string(1)):
			_fail("%s has %s twice: the later text silently wins" % [path, found.get_string(1)])
		seen[found.get_string(1)] = true
	return data


## Keys asked for by name must exist, and no Russian may be written into the code itself.
func _check_code(dir: String) -> void:
	var asked := RegEx.create_from_string(
		"(?:\\btr|\\bDescribe\\.t|\\btranslate)\\(\\s*\"([A-Z][A-Z0-9_]+)\"\\s*[,)]|\\btext = \"([A-Z]+_[A-Z0-9_]+)\"")
	var literal := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'")
	for path in _scripts(dir):
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			if lines[i].strip_edges().begins_with("#"):
				continue
			for found in asked.search_all(lines[i]):
				var key := found.get_string(1) + found.get_string(2)
				if not _keys.has(key):
					_fail("%s:%d asks for %s, which no dictionary has" % [path, i + 1, key])
			if path in RUSSIAN_ON_PURPOSE:
				continue
			for found in literal.search_all(lines[i]):
				if _russian.search(found.get_string()):
					_fail("%s:%d writes Russian past the dictionaries: %s" % [path, i + 1, found.get_string()])


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn"]:
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	return out


func _fail(what: String) -> void:
	_failed += 1
	print("FAILED %s" % what)
