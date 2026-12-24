extends Node
## The client (client/) is a project of its own, built from copies of some of the game's scripts (client/sync.sh).
## A copy that names a class of the game the client has neither a copy nor a stub of does not compile there, and
## nothing in the game says so. So: every class and autoload of the game that a copied script names is in the client,
## and a stub has every member that is asked of it. Exits with code 1 if not.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/client_sync.gd

const SYNC := "res://client/sync.sh"
const STUBS := "res://client/src/stubs"

var _failed := 0
var _declared := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)")
var _strings_and_comments := RegEx.create_from_string("\"(?:[^\"\\\\\\n]|\\\\.)*\"|'(?:[^'\\\\\\n]|\\\\.)*'|#[^\\n]*")
## A name with a capital that is not a member of something, and the member asked of it, if one is.
var _named := RegEx.create_from_string("(?<![\\w.])([A-Z]\\w*)(?:\\.(\\w+))?")


func _ready() -> void:
	var copied: Array = []
	for found in RegEx.create_from_string("src/[\\w/]+\\.gd").search_all(FileAccess.get_file_as_string(SYNC)):
		copied.append("res://" + found.get_string())
	_check(copied.size() > 5, "client/sync.sh names the scripts it copies")

	var game: Dictionary = _classes("res://src")
	for property: Dictionary in ProjectSettings.get_property_list():
		if str(property.name).begins_with("autoload/"):
			game[str(property.name).trim_prefix("autoload/")] = ""

	# What the client has: the copies, its own scripts and stubs, and its autoloads.
	var has: Dictionary = _classes("res://client/src")
	for path: String in copied:
		_check(FileAccess.file_exists(path), "client/sync.sh copies %s, which is not there" % path)
		var declared := _declared.search(FileAccess.get_file_as_string(path))
		if declared:
			has[declared.get_string(1)] = path
	var project := ConfigFile.new()
	_check(project.load("res://client/project.godot") == OK, "client/project.godot is read")
	for name: String in project.get_section_keys("autoload"):
		has[name] = ""

	var missing := {}
	for path: String in copied:
		var code := _strings_and_comments.sub(FileAccess.get_file_as_string(path), "", true)
		for found in _named.search_all(code):
			var name := found.get_string(1)
			var member := found.get_string(2)
			if not game.has(name):
				continue
			if not has.has(name):
				missing["%s names %s" % [path.trim_prefix("res://"), name]] = true
			elif str(has[name]).begins_with(STUBS) and member != "" and member != "new" \
					and not _declares(str(has[name]), member):
				missing["%s asks %s for %s" % [path.trim_prefix("res://"), name, member]] = true
	for what: String in missing:
		_check(false, what + ": the client does not have it (copy it in client/sync.sh or stub it in client/src/stubs)")
	print("[test] client_sync: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## class_name -> script, of every script under `root`.
func _classes(root: String) -> Dictionary:
	var out := {}
	for sub in DirAccess.get_directories_at(root):
		out.merge(_classes(root.path_join(sub)))
	for file in DirAccess.get_files_at(root):
		if file.get_extension() == "gd":
			var found := _declared.search(FileAccess.get_file_as_string(root.path_join(file)))
			if found:
				out[found.get_string(1)] = root.path_join(file)
	return out


func _declares(path: String, member: String) -> bool:
	return RegEx.create_from_string("(?m)^(static\\s+)?(func|var|const|signal|enum|class)\\s+%s\\b" % member) \
		.search(FileAccess.get_file_as_string(path)) != null


func _check(condition: bool, what: String) -> void:
	if not condition:
		_failed += 1
		print("[test] FAILED: " + what)
