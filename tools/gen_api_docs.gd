extends SceneTree
## Rebuilds the tables of docs/stable-api.md from StableApi.LIST and the code.
##
## Usage: godot --headless --path . --script res://tools/gen_api_docs.gd

const DOC := "res://docs/stable-api.md"
const BEGIN := "<!-- api:begin -->\n"
const END := "<!-- api:end -->"


func _init() -> void:
	var doc := FileAccess.get_file_as_string(DOC)
	var from := doc.find(BEGIN)
	var to := doc.find(END)
	if from < 0 or to < from:
		printerr("cannot update %s: the markers are missing" % DOC)
		quit(1)
		return
	var f := FileAccess.open(DOC, FileAccess.WRITE)
	f.store_string(doc.substr(0, from + BEGIN.length()) + StableApi.tables() + "\n" + doc.substr(to))
	f.close()
	print("wrote %d classes to %s" % [StableApi.LIST.size(), DOC])
	quit(0)
