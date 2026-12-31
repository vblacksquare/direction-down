class_name ModStubs
## API stubs for a mod author's editor: the declarations and doc comments of ModApi, ModBase, the definitions and the
## stable classes (StableApi.LIST), with empty bodies, as <folder>/addons/dd_api/*.gd. Written from the game's own
## scripts, which an export holds as text. They are never packed into a mod.

const ALWAYS := ["ModApi", "ModBase", "ModInfo"]
## Classes mods lean on besides the promised ones: declared so that an author's editor knows them. Being here promises
## nothing (StableApi does).
const ALSO := ["EnemyCasts", "EnemyTurn", "ItemTriggers", "LevelAtmosphere", "LevelGenerator", "ModFiles", "ModelView",
	"NetConst", "Palette", "ProjectileMotion", "ShipBay", "ShipBayView", "UiStyle"]
## The game's singletons a mod's code names: declared, and listed in the project, so that an editor knows them.
const SINGLETONS := {"Content": "res://src/autoload/content.gd", "Hooks": "res://src/autoload/hooks.gd",
	"Mods": "res://src/autoload/mods.gd", "Music": "res://src/autoload/music.gd", "Net": "res://src/autoload/net.gd",
	"Sfx": "res://src/autoload/sfx.gd"}
## A constant written out longer than this is left out.
const LONGEST := 6000
const DEFS := "res://src/shared/defs/"
const PROJECT := "config_version=5\n\n[application]\n\nconfig/name=\"%s\"\nconfig/features=PackedStringArray(\"4.8\")\n"
## A default value kept as it is written; any other may name what the stubs do not have.
const LITERAL := "^(-?[0-9][0-9_.]*|\"[^\"]*\"|&\"[^\"]*\"|true|false|null|\\[\\]|\\{\\}|Vector[234]i?\\.[A-Z]+|Color\\.[A-Z_]+)$"


## The inner classes of the class being written: its members may name them.
static var _inner: PackedStringArray = []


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
	queue.append_array(ALSO)
	var whole := queue.duplicate()
	var out := folder.path_join("addons").path_join(ModPacker.STUBS)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		return 0
	var singletons := out.path_join("singletons")
	if DirAccess.make_dir_recursive_absolute(singletons) != OK:
		return 0
	for name: String in SINGLETONS:
		paths[name] = [SINGLETONS[name], "Node"]
		var needs: Array = []
		var declared := FileAccess.open(singletons.path_join(name.to_snake_case() + ".gd"), FileAccess.WRITE)
		if declared == null:
			return 0
		declared.store_string(_stub(name, paths, true, needs).replace("class_name %s\n" % name, ""))
		paths.erase(name)
		queue.append_array(needs)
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
	_list_singletons(folder)
	return done.size() + SINGLETONS.size()


## Writes project.godot if there is none, and lists the singletons in one that has no list of its own.
static func _list_singletons(folder: String) -> void:
	var path := folder.path_join("project.godot")
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else PROJECT % folder.get_file()
	if not "[autoload]" in text:
		text += "\n[autoload]\n\n"
		for name: String in SINGLETONS:
			text += "%s=\"*res://addons/%s/singletons/%s.gd\"\n" % [name, ModPacker.STUBS, name.to_snake_case()]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(text)


## The stub of one class; a class only named by others is declared empty. `needs` collects the classes it names.
static func _stub(name: String, paths: Dictionary, members: bool, needs: Array) -> String:
	var source := FileAccess.get_file_as_string(paths[name][0])
	var lines := source.split("\n")
	var base: String = paths[name][1]
	if paths.has(base):
		needs.append(base)
	elif not ClassDB.class_exists(base):
		base = "RefCounted"
	var out := "# Written by the game (--make-stubs): declarations only.\n"
	out += "class_name %s\nextends %s\n" % [name, base]
	# The class's own doc comment.
	var head := 0
	var doc := PackedStringArray()
	while head < lines.size():
		if lines[head].begins_with("##"):
			doc.append(lines[head])
		elif not (lines[head].begins_with("class_name") or lines[head].begins_with("extends")):
			break
		head += 1
	if not doc.is_empty():
		out += "\n".join(doc) + "\n"
	if not members:
		return out
	var constants: Dictionary = (load(paths[name][0]) as Script).get_script_constant_map()
	var inner := _inner_classes(lines)
	_inner = PackedStringArray(inner.keys())
	for inner_name: String in inner:
		var values: Variant = constants.get(inner_name)
		var body := _members("\n".join(inner[inner_name].lines), {} if not values is Script else
			(values as Script).get_script_constant_map(), paths, needs)
		out += "\n%sclass %s:\n" % [inner[inner_name].doc, inner_name]
		out += "\tpass\n" if body.strip_edges() == "" else body.indent("\t")
	out += _members(source, constants, paths, needs)
	_inner = []
	return out


## The declarations of a class's source: enums, constants, variables, signals and public functions.
static func _members(source: String, constants: Dictionary, paths: Dictionary, needs: Array) -> String:
	var lines := source.split("\n")
	var masked := ModSource.mask(source).split("\n")
	var out := ""
	var doc := PackedStringArray()
	var constant := RegEx.create_from_string("^const (\\w+)")
	for i in lines.size():
		if lines[i].begins_with("##"):
			doc.append(lines[i])
			continue
		var line := masked[i]
		if line.begins_with("enum "):
			var end := i
			while end < lines.size() - 1 and not "}" in masked[end]:
				end += 1
			out += _block(doc, "\n".join(lines.slice(i, end + 1)))
		elif line.begins_with("const "):
			var found := constant.search(lines[i])
			var held: Variant = constants.get(found.get_string(1)) if found else null
			var value := _literal(held)
			# A packed array is written as a list and typed: its constructor is no constant expression.
			var packed := " : %s" % type_string(typeof(held)) if typeof(held) >= TYPE_PACKED_BYTE_ARRAY else ""
			if value != "" and value.length() <= LONGEST:
				out += _block(doc, "const %s%s = %s" % [found.get_string(1), packed.strip_edges(true, false), value])
		elif line.begins_with("var ") or line.begins_with("static var "):
			var declared := _variable(lines[i], paths, needs)
			if declared != "":
				out += _block(doc, declared)
		elif line.begins_with("signal ") and ")" in line:
			var signal_name := lines[i].trim_prefix("signal ").get_slice("(", 0).strip_edges()
			var args := lines[i].get_slice("(", 1).get_slice(")", 0)
			out += _block(doc, "signal %s(%s)" % [signal_name, _params(args, paths, needs)])
		doc.clear()
	var functions := ModSource.functions(source)
	for method: String in functions:
		if method.begins_with("_") and method != "_mod_init":
			continue
		out += _function(method, functions[method], source, lines, paths, needs)
	return out


## The top level `class Name:` blocks of a script: name -> {"doc", "lines" (with one tab less)}.
static func _inner_classes(lines: PackedStringArray) -> Dictionary:
	var out := {}
	var header := RegEx.create_from_string("^class (\\w+)[^:]*:")
	var doc := ""
	var current := ""
	for line in lines:
		if current != "" and (line.begins_with("\t") or line.strip_edges() == ""):
			out[current].lines.append(line.substr(1))
			continue
		current = ""
		var found := header.search(line)
		if found:
			current = found.get_string(1)
			out[current] = {"doc": doc, "lines": PackedStringArray()}
		doc = doc + line + "\n" if line.begins_with("##") else ""
	return out


## A constant's value as GDScript writes it, "" for one the stubs cannot hold (an object, a function).
static func _literal(value: Variant) -> String:
	match typeof(value):
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_COLOR:
			var text := var_to_str(value)
			return "" if "inf" in text or "nan" in text else text
		TYPE_STRING_NAME:
			return "&" + var_to_str(String(value))
		TYPE_ARRAY:
			var items := PackedStringArray()
			for item: Variant in value:
				var one := _literal(item)
				if one == "":
					return ""
				items.append(one)
			return "[%s]" % ", ".join(items)
		TYPE_DICTIONARY:
			var pairs := PackedStringArray()
			for key: Variant in value:
				var k := _literal(key)
				var v := _literal(value[key])
				if k == "" or v == "":
					return ""
				pairs.append("%s: %s" % [k, v])
			return "{%s}" % ", ".join(pairs)
		TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			return _literal(Array(value))
	return ""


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
	if paths.has(type.get_slice(".", 0)):
		needs.append(type.get_slice(".", 0))
		return type
	if type in _inner:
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
		elif returns == "Variant" or paths.has(returns.get_slice(".", 0)) or returns in _inner or ClassDB.class_exists(returns):
			body = "return null"
		else:
			body = "return %s()" % returns
	elif returns == "void":
		header += " -> void"
	return _block(doc, "%s:\n\t%s" % [header, body])
