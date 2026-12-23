class_name ModStubs
## API stubs for a mod author's editor: the declarations and doc comments of ModApi, ModBase, the definitions and the
## stable classes (StableApi.LIST), with empty bodies, as <folder>/addons/dd_api/*.gd. Written from the game's own
## scripts, which an export holds as text. They are never packed into a mod.

const ALWAYS := ["ModApi", "ModBase", "ModInfo"]
const DEFS := "res://src/shared/defs/"
const PROJECT := "config_version=5\n\n[application]\n\nconfig/name=\"%s\"\nconfig/features=PackedStringArray(\"4.8\")\n"
## A default value kept as it is written; any other may name what the stubs do not have.
const LITERAL := "^(-?[0-9][0-9_.]*|\"[^\"]*\"|&\"[^\"]*\"|true|false|null|\\[\\]|\\{\\}|Vector[234]i?\\.[A-Z]+|Color\\.[A-Z_]+)$"


## Writes the stubs, and a project.godot if `folder` has none. Returns how many classes, 0 if nothing could be written.
static func write(folder: String) -> int:
	var paths: Dictionary = {}  # class -> [script path, base]
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		paths[String(entry["class"])] = [String(entry.path), String(entry.base)]
	var queue: Array = ALWAYS.duplicate()
	for name: String in paths:
		if paths[name][0].begins_with(DEFS):
			queue.append(name)
	queue.append_array(StableApi.LIST.keys())
	var whole := queue.duplicate()
	var out := folder.path_join("addons").path_join(ModPacker.STUBS)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		return 0
	var done: Dictionary = {}
	while not queue.is_empty():
		var name: String = queue.pop_front()
		if done.has(name) or not paths.has(name):
			continue
		done[name] = true
		var needs: Array = []
		var text := _stub(name, paths, name in whole, needs)
		queue.append_array(needs)
		var file := FileAccess.open(out.path_join(name.to_snake_case() + ".gd"), FileAccess.WRITE)
		if file == null:
			return 0
		file.store_string(text)
	if not FileAccess.file_exists(folder.path_join("project.godot")):
		var project := FileAccess.open(folder.path_join("project.godot"), FileAccess.WRITE)
		project.store_string(PROJECT % folder.get_file())
	return done.size()


## The stub of one class; a class only named by others is declared empty. `needs` collects the classes it names.
static func _stub(name: String, paths: Dictionary, members: bool, needs: Array) -> String:
	var source := FileAccess.get_file_as_string(paths[name][0])
	var code := ModSource.mask(source)
	var lines := source.split("\n")
	var masked := code.split("\n")
	var base: String = paths[name][1]
	if paths.has(base):
		needs.append(base)
	elif not ClassDB.class_exists(base):
		base = "RefCounted"
	var out := "# Written by the game (--make-stubs): declarations only.\n"
	out += "class_name %s\nextends %s\n" % [name, base]
	var doc := PackedStringArray()
	var at_top := true
	for i in lines.size():
		if lines[i].begins_with("##"):
			doc.append(lines[i])
			continue
		if at_top and (lines[i].begins_with("class_name") or lines[i].begins_with("extends")):
			continue
		if at_top and not doc.is_empty():
			out += "\n".join(doc) + "\n"
			doc.clear()
		at_top = false
		if not members:
			break
		var line := masked[i]
		if line.begins_with("enum "):
			var end := i
			while end < lines.size() - 1 and not "}" in masked[end]:
				end += 1
			out += _block(doc, "\n".join(lines.slice(i, end + 1)))
		elif line.begins_with("const ") and RegEx.create_from_string(
				"^const \\w+(\\s*:\\s*\\w+)?\\s*:?=\\s*(-?[0-9][0-9_.]*|\"[^\"]*\"|true|false)\\s*(#.*)?$").search(lines[i]):
			out += _block(doc, lines[i])
		elif line.begins_with("var ") or line.begins_with("static var "):
			var declared := _variable(lines[i], paths, needs)
			if declared != "":
				out += _block(doc, declared)
		elif line.begins_with("signal ") and ")" in line:
			var signal_name := lines[i].trim_prefix("signal ").get_slice("(", 0).strip_edges()
			var args := lines[i].get_slice("(", 1).get_slice(")", 0)
			out += _block(doc, "signal %s(%s)" % [signal_name, _params(args, paths, needs)])
		doc.clear()
	if members:
		var functions := ModSource.functions(source)
		for method: String in functions:
			if method.begins_with("_") and method != "_mod_init":
				continue
			out += _function(method, functions[method], source, lines, paths, needs)
	return out


static func _block(doc: PackedStringArray, declaration: String) -> String:
	return "\n" + ("\n".join(doc) + "\n" if not doc.is_empty() else "") + declaration + "\n"


static func _variable(line: String, paths: Dictionary, needs: Array) -> String:
	var found := RegEx.create_from_string(
		"^((?:static )?var ([A-Za-z]\\w*))\\s*(?::\\s*([A-Za-z_][\\w\\[\\], .]*))?\\s*(?::?=\\s*(.*?))?\\s*(?:#.*|:\\s*(?:#.*)?)?$") \
		.search(line)
	if found == null:
		return ""
	var type := found.get_string(3).strip_edges()
	if type == "":
		type = _type_of(found.get_string(4))
	type = _type(type, paths, needs)
	return found.get_string(1) + (": " + type if type != "" else "")


## The type of a literal or of X.new(), "" if it cannot be told.
static func _type_of(value: String) -> String:
	for pattern: Array in [["^-?[0-9]+$", "int"], ["^-?[0-9]*\\.[0-9]+$", "float"], ["^\"", "String"], ["^&\"", "StringName"],
			["^(true|false)$", "bool"], ["^\\[", "Array"], ["^\\{", "Dictionary"]]:
		if RegEx.create_from_string(pattern[0]).search(value):
			return pattern[1]
	var made := RegEx.create_from_string("^(\\w+)(\\.new)?\\(").search(value)
	return made.get_string(1) if made else ""


## `type` if the stubs can name it, else "".
static func _type(type: String, paths: Dictionary, needs: Array) -> String:
	if type.begins_with("Array[") or type.begins_with("Dictionary["):
		var inner := type.get_slice("[", 1).trim_suffix("]")
		for part: String in inner.split(","):
			if _type(part.strip_edges(), paths, needs) == "":
				return type.get_slice("[", 0)
		return type
	if paths.has(type):
		needs.append(type)
		return type
	if type == "Variant" or ClassDB.class_exists(type):
		return type
	for i in range(1, TYPE_MAX):
		if type_string(i) == type:
			return type
	return ""


static func _params(text: String, paths: Dictionary, needs: Array) -> String:
	var out := PackedStringArray()
	var code := ModSource.mask(text)
	var literal := RegEx.create_from_string(LITERAL)
	var shape := RegEx.create_from_string("(?s)^\\s*((?:\\.\\.\\.)?\\w+)\\s*(?::(?!=)\\s*([^=]+?))?\\s*(?:(:?=)\\s*(.*?))?\\s*$")
	var depth := 0
	var from := 0
	for i in code.length() + 1:
		var c := code[i] if i < code.length() else ","
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
		elif c == "," and depth == 0:
			# Without the comments of a list written over several lines.
			var part := ""
			for k in range(from, i):
				part += text[k] if code[k] != " " or text[k] in [" ", "\"", "'"] or _in_string(text, from, k) else " "
			from = i + 1
			var found := shape.search(part.replace("\n", " ").replace("\t", " ").strip_edges())
			if found == null:
				continue
			var declared := found.get_string(1)
			var type := _type(found.get_string(2).strip_edges(), paths, needs)
			var value := found.get_string(4)
			if found.get_string(3) != "":
				if literal.search(value) == null:
					out.append("%s = null" % declared)
					continue
				declared += (": %s = " % type if type != "" else (" := " if found.get_string(3) == ":=" else " = ")) + value
			elif type != "":
				declared += ": " + type
			out.append(declared)
	return ", ".join(out)


## Whether character `k` belongs to a string literal (not to a comment) of `text` read from `from`.
static func _in_string(text: String, from: int, k: int) -> bool:
	var quote := ""
	var i := from
	while i <= k:
		var c := text[i]
		if quote == "":
			if c == "\"" or c == "'":
				quote = c
			elif c == "#":
				var end := text.find("\n", i)
				if end < 0 or end >= k:
					return false
				i = end
		elif c == "\\":
			i += 1
		elif c == quote:
			quote = ""
		i += 1
	return quote != ""


static func _function(method: String, info: Dictionary, source: String, lines: PackedStringArray, paths: Dictionary,
		needs: Array) -> String:
	var line := source.count("\n", 0, info.from) if info.from > 0 else 0
	var doc := PackedStringArray()
	var above := line - 1
	while above >= 0 and lines[above].begins_with("##"):
		doc.insert(0, lines[above])
		above -= 1
	var open := source.find("(", info.name_at)
	var header := "%sfunc %s(%s)" % ["static " if info["static"] else "", method,
		_params(source.substr(open + 1, info.close - open - 1), paths, needs)]
	var returns: String = info.returns
	if returns != "" and returns != "void":
		returns = _type(returns, paths, needs)
	var body := "pass"
	if returns != "" and returns != "void":
		header += " -> " + returns
		if returns.begins_with("Array"):
			body = "return []"
		elif returns.begins_with("Dictionary"):
			body = "return {}"
		elif returns == "Variant" or paths.has(returns) or ClassDB.class_exists(returns):
			body = "return null"
		else:
			body = "return %s()" % returns
	elif returns == "void":
		header += " -> void"
	return _block(doc, "%s:\n\t%s" % [header, body])
