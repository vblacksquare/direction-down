class_name ModSource
extends RefCounted
## Reads and rewrites the text of a GDScript file for method patches (ModPatches). Not a parser of the language: it
## blanks strings and comments and then only needs brackets and indentation. Boot uses it, so it may name no other
## class of the game.


## What a script declares outside its inner classes: method name -> {
## "static", "coroutine": bool, "name_at": where the name stands, "from": where its "static func" or "func" starts,
## "close": the ")" of the parameters, "colon": the ":" of the header, "end": past the last line of the body,
## "params": their names, "varargs": the name of "...args" or "", "returns": the type after "->" or "",
## "rpc": [[from, to]] of its @rpc annotations }.
static func functions(source: String) -> Dictionary:
	var code := mask(source)
	var out: Dictionary = {}
	var header := RegEx.create_from_string(
		"(?m)^((?:@\\w+(?:\\([^)\\n]*\\))?[ \\t]+)*)((?:static[ \\t]+)?func)[ \\t]+([A-Za-z_]\\w*)[ \\t]*\\(")
	for found in header.search_all(code):
		var open := found.get_end() - 1
		var close := _closing(code, open)
		var colon := _colon(code, close + 1) if close >= 0 else -1
		if colon < 0:
			continue
		var info := {
			"static": found.get_string(2).begins_with("static"), "name_at": found.get_start(3),
			"from": found.get_start(2), "close": close, "colon": colon, "end": _body_end(code, colon + 1),
			"params": [], "varargs": "", "returns": "", "rpc": _rpc(code, source, found),
		}
		var returns := source.substr(close + 1, colon - close - 1)
		info.returns = returns.get_slice("->", 1).strip_edges() if "->" in returns else ""
		for part: String in _split(code, open + 1, close):
			var name := RegEx.create_from_string("(\\.\\.\\.)?[ \\t\\n]*\\b([A-Za-z_]\\w*)").search(part)
			if name == null:
				continue
			if name.get_string(1) != "":
				info.varargs = name.get_string(2)
			else:
				info.params.append(name.get_string(2))
		info.coroutine = _awaits(code.substr(colon + 1, info.end - colon - 1))
		out[found.get_string(3)] = info
	return out


## The methods declared inside inner classes: name -> true.
static func inner_functions(source: String) -> Dictionary:
	var out: Dictionary = {}
	var header := RegEx.create_from_string("(?m)^[ \\t]+(?:static[ \\t]+)?func[ \\t]+([A-Za-z_]\\w*)[ \\t]*\\(")
	for found in header.search_all(mask(source)):
		out[found.get_string(1)] = true
	return out


## `source` with each method of `edits` (name -> {"info": as functions() gives it, "as": the name it moves to,
## "call": the body that takes its place}) renamed where it stands, so that its lines keep their numbers, and a method
## of the old name, with the same header, added at the end.
static func rewrite(source: String, edits: Dictionary) -> String:
	var code := mask(source)
	var changes: Array = []  # [from, to, text]
	var added := ""
	var indent := _indent(code)
	var super_call := RegEx.create_from_string("\\bsuper(?=[ \\t]*\\()")
	for method: String in edits:
		var info: Dictionary = edits[method].info
		var moved: String = edits[method].as
		var annotations := ""
		for span: Array in info.rpc:
			annotations += source.substr(span[0], span[1] - span[0]).strip_edges() + "\n"
			changes.append([span[0], span[1], ""])
		changes.append([info.name_at, info.name_at + method.length(), moved])
		# "super()" means the parent's method of this name, which the new name no longer says.
		for found in super_call.search_all(code, info.colon + 1, info.end):
			changes.append([found.get_end(), found.get_end(), "." + method])
		added += "\n\n%s%s:\n%s%s\n" % [annotations, source.substr(info.from, info.colon - info.from), indent,
			edits[method].call]
	changes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := source
	for change: Array in changes:
		out = out.substr(0, change[0]) + change[2] + out.substr(change[1])
	return out.trim_suffix("\n") + "\n" + added


## `source` with its strings (quotes too) and comments blanked, as long as it was and with its lines.
static func mask(source: String) -> String:
	var parts := PackedStringArray()
	var from := 0
	var next := RegEx.create_from_string("#|\"\"\"|'''|\"|'")
	var found := next.search(source)
	while found:
		var at := found.get_start()
		var mark := found.get_string()
		var end := source.length()
		if mark == "#":
			var line_end := source.find("\n", at)
			end = line_end if line_end >= 0 else end
		else:
			var i := at + mark.length()
			while i < source.length():
				if source[i] == "\\":
					i += 2
					continue
				if source.substr(i, mark.length()) == mark:
					end = i + mark.length()
					break
				i += 1
		parts.append(source.substr(from, at - from))
		var lines := source.substr(at, end - at).split("\n")
		for k in lines.size():
			lines[k] = " ".repeat(lines[k].length())
		parts.append("\n".join(lines))
		from = end
		found = next.search(source, end)
	parts.append(source.substr(from))
	return "".join(parts)


## The indentation of one level as the file writes it.
static func _indent(code: String) -> String:
	var found := RegEx.create_from_string("(?m)^(\\t|[ ]+)\\S").search(code)
	return found.get_string(1) if found else "\t"


## The bracket that closes the one at `open`, or -1.
static func _closing(code: String, open: int) -> int:
	var depth := 0
	for i in range(open, code.length()):
		var c := code[i]
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
			if depth == 0:
				return i
	return -1


## The ":" that ends a header whose parameters end before `from`.
static func _colon(code: String, from: int) -> int:
	var depth := 0
	for i in range(from, code.length()):
		var c := code[i]
		if c == "[" or c == "(":
			depth += 1
		elif c == "]" or c == ")":
			depth -= 1
		elif c == ":" and depth == 0:
			return i
	return -1


## The pieces between the commas of code[from:to] that are outside brackets.
static func _split(code: String, from: int, to: int) -> PackedStringArray:
	var out := PackedStringArray()
	var depth := 0
	var start := from
	for i in range(from, to):
		var c := code[i]
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
		elif c == "," and depth == 0:
			out.append(code.substr(start, i - start))
			start = i + 1
	out.append(code.substr(start, to - start))
	return out


## Past the body that follows the header at `from`: up to the next line that is not indented, outside brackets.
static func _body_end(code: String, from: int) -> int:
	var depth := 0
	var i := from
	while i < code.length():
		var c := code[i]
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
		elif c == "\n" and depth <= 0 and i + 1 < code.length() and code[i - 1] != "\\" \
				and code[i + 1] not in [" ", "\t", "\n", "\r"]:
			return i + 1
		i += 1
	return code.length()


## Whether the body waits (await) itself; a lambda in it that does is a coroutine of its own.
static func _awaits(body: String) -> bool:
	var waits := RegEx.create_from_string("\\bawait\\b")
	var lambda := RegEx.create_from_string("\\bfunc\\b")
	var inside := -1  # the indentation of the line a lambda starts on
	for line: String in body.split("\n"):
		var text := line.strip_edges(true, false)
		var depth := line.length() - text.length()
		if inside >= 0:
			if text == "" or depth > inside:
				continue
			inside = -1
		var found := lambda.search(line)
		if found:
			inside = depth
			line = line.left(found.get_start())
		if waits.search(line):
			return true
	return false


## The @rpc annotations of the method found: on its line, or on lines above it.
static func _rpc(code: String, source: String, found: RegExMatch) -> Array:
	var out: Array = []
	var same := RegEx.create_from_string("@rpc(\\([^)\\n]*\\))?[ \\t]*").search(code, found.get_start(1),
		found.get_start(2)) if found.get_string(1) != "" else null
	if same:
		out.append([same.get_start(), same.get_end()])
	var at := found.get_start()
	while at > 0:
		var start := code.rfind("\n", at - 2) + 1 if at >= 2 else 0
		var line := code.substr(start, at - start).strip_edges()
		if line != "" and not line.begins_with("@"):
			break
		if line.begins_with("@rpc"):
			out.append([start, start + source.substr(start, at - start).trim_suffix("\n").length()])
		at = start
	return out
