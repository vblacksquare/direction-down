extends SceneTree
## Rebuilds the hook tables in docs/modding.md from the Hooks.declare(...) calls in src/ and mods/:
## server hooks between the hooks:begin/end markers, client hooks between client-hooks:begin/end, those of both between move-hooks:begin/end.
## Warns about events that are emitted but not declared.
##
## Usage: godot --headless --path . --script res://tools/gen_hook_docs.gd

const DOC := "res://docs/modding.md"
## Side (the third argument of Hooks.declare, "server" if left out) -> the markers of its table.
const TABLES := {"server": "hooks", "client": "client-hooks", "both": "move-hooks"}


func _init() -> void:
	var declare := RegEx.create_from_string("Hooks\\.declare\\(\\s*[\"']([a-z_.]+)[\"']\\s*,\\s*(\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*')\\s*(?:,\\s*[\"'](server|client|both)[\"']\\s*)?\\)")
	var emit := RegEx.create_from_string("Hooks\\.emit\\(\\s*\"([a-z_.]+)\"")
	var declared := {"server": [], "client": [], "both": []}  # side -> [event, description], in source order
	var names: Dictionary = {}
	var emitted: Dictionary = {}
	for path in _scripts("res://src") + _scripts("res://mods"):
		var text := FileAccess.get_file_as_string(path)
		for m in declare.search_all(text):
			var quoted := m.get_string(2)
			var side := m.get_string(3) if m.get_string(3) != "" else "server"
			declared[side].append([m.get_string(1), quoted.substr(1, quoted.length() - 2).c_unescape()])
			names[m.get_string(1)] = true
		for m in emit.search_all(text):
			emitted[m.get_string(1)] = path
	for event: String in emitted:
		if not names.has(event):
			printerr("warning: hook '%s' (%s) is not declared" % [event, emitted[event]])

	var doc := FileAccess.get_file_as_string(DOC)
	for side: String in TABLES:
		var begin := "<!-- %s:begin -->" % TABLES[side]
		var end := "<!-- %s:end -->" % TABLES[side]
		var from := doc.find(begin)
		var to := doc.find(end)
		if from < 0 or to < from or (declared[side] as Array).is_empty():
			printerr("cannot update %s: the %s markers or declarations are missing" % [DOC, side])
			quit(1)
			return
		var table := "\n| Event | Context |\n| --- | --- |\n"
		for d: Array in declared[side]:
			table += "| `%s` | %s |\n" % [d[0], str(d[1]).replace("|", "\\|")]
		doc = doc.substr(0, from + begin.length()) + table + doc.substr(to)
	var f := FileAccess.open(DOC, FileAccess.WRITE)
	f.store_string(doc)
	f.close()
	print("wrote %d server and %d client hooks to %s" % [declared.server.size(), declared.client.size(), DOC])
	quit(0)


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	return out
