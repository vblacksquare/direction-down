extends SceneTree
## Rebuilds the hooks table in docs/modding.md from the Hooks.declare(...) calls in src/ and mods/.
## Warns about events that are emitted but not declared.
##
## Usage: godot --headless --path . --script res://tools/gen_hook_docs.gd

const DOC := "res://docs/modding.md"
const BEGIN := "<!-- hooks:begin -->"
const END := "<!-- hooks:end -->"


func _init() -> void:
	var declare := RegEx.create_from_string("Hooks\\.declare\\(\\s*[\"']([a-z_.]+)[\"']\\s*,\\s*(\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*')\\s*\\)")
	var emit := RegEx.create_from_string("Hooks\\.emit\\(\\s*\"([a-z_.]+)\"")
	var declared: Array = []  # [event, description], in source order
	var names: Dictionary = {}
	var emitted: Dictionary = {}
	for path in _scripts("res://src") + _scripts("res://mods"):
		var text := FileAccess.get_file_as_string(path)
		for m in declare.search_all(text):
			var quoted := m.get_string(2)
			declared.append([m.get_string(1), quoted.substr(1, quoted.length() - 2).c_unescape()])
			names[m.get_string(1)] = true
		for m in emit.search_all(text):
			emitted[m.get_string(1)] = path
	for event: String in emitted:
		if not names.has(event):
			printerr("warning: hook '%s' (%s) is not declared" % [event, emitted[event]])

	var doc := FileAccess.get_file_as_string(DOC)
	var from := doc.find(BEGIN)
	var to := doc.find(END)
	if from < 0 or to < from or declared.is_empty():
		printerr("cannot update %s: markers or declarations are missing" % DOC)
		quit(1)
		return
	var table := "\n| Event | Context |\n| --- | --- |\n"
	for d: Array in declared:
		table += "| `%s` | %s |\n" % [d[0], str(d[1]).replace("|", "\\|")]
	var f := FileAccess.open(DOC, FileAccess.WRITE)
	f.store_string(doc.substr(0, from + BEGIN.length()) + table + doc.substr(to))
	f.close()
	print("wrote %d hooks to %s" % [declared.size(), DOC])
	quit(0)


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	return out
