extends SceneTree
## Rebuilds the list of contents at the top of docs/modding.md from its headings. The test mod_docs compares.
##
## Usage: godot --headless --path . --script res://tools/gen_modding_toc.gd

const DOC := "res://docs/modding.md"
const BEGIN := "<!-- toc:begin -->\n"
const END := "<!-- toc:end -->"


func _init() -> void:
	var doc := FileAccess.get_file_as_string(DOC)
	var from := doc.find(BEGIN)
	var to := doc.find(END)
	if from < 0 or to < from:
		printerr("cannot update %s: the markers are missing" % DOC)
		quit(1)
		return
	var f := FileAccess.open(DOC, FileAccess.WRITE)
	f.store_string(doc.substr(0, from + BEGIN.length()) + toc(doc) + doc.substr(to))
	f.close()
	print("wrote the contents of %s" % DOC)
	quit(0)


## "- [Heading](#anchor)" for every ## and ### heading outside code blocks, but "Contents" itself.
static func toc(doc: String) -> String:
	var out := ""
	var used: Dictionary = {}
	var fenced := false
	for line: String in doc.split("\n"):
		if line.strip_edges(true, false).begins_with("```"):
			fenced = not fenced
		if fenced or not (line.begins_with("## ") or line.begins_with("### ")):
			continue
		var title := line.get_slice(" ", 0)
		var text := line.substr(title.length() + 1).strip_edges()
		var anchor := anchor_of(text)
		# A heading that repeats gets a number, as on GitHub.
		var seen: int = used.get(anchor, 0)
		used[anchor] = seen + 1
		if text != "Contents":
			out += "%s- [%s](#%s%s)\n" % ["  " if title == "###" else "", text, anchor, "-%d" % seen if seen else ""]
	return out


## GitHub's anchor of a heading: lower case, spaces to dashes, no punctuation.
static func anchor_of(text: String) -> String:
	return RegEx.create_from_string("[^\\p{L}\\p{N}_\\- ]").sub(text.to_lower(), "", true).replace(" ", "-")
