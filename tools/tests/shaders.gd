extends Node
## Every shader, in .gdshader files and written inline in scripts, passes Godot's shader compiler. The
## headless renderer runs its front end only: syntax, names and types, not what a GPU driver or a renderer's
## limits say, nor how anything looks. A uniform added to the end of each is listed only if the whole
## shader compiled (the error itself is printed above the failed check). Exits with code 1 if a check fails.
##
## An additive shader must leave the fog out (fog_disabled): fog is added over every pixel of it, black ones too,
## and the whole square of a flash shows in a mist.
##
## Also read for pow() of a number that may be below zero: with Direct3D that is NaN (Metal gives a number, so a Mac
## does not show it), and the glow spreads a single NaN pixel into a white blot. Antialiasing reads UV a little
## outside a mesh, so "1.0 - UV.y" may be below zero too. A base passes if it is plainly not negative: clamp(x, 0.0,
## ...), max(x, 0.0), abs(), length(), fract() and the like, 1.0 minus something from 0 to 1, or a float declared
## as one of these above. Otherwise put "// pow-checked: why" at the end of the line.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/shaders.gd

const SENTINEL := "compile_check_sentinel"
const CHECKED := "pow-checked"
## Calls that are never below zero, and those that stay from 0 to 1.
const NOT_NEGATIVE: Array[String] = ["abs", "length", "distance", "fract", "exp", "sqrt", "smoothstep", "step"]
const WITHIN_ONE: Array[String] = ["fract", "smoothstep", "step"]

var _checked := 0
var _failed := 0


func _ready() -> void:
	for path in _find("res://src", "gdshader") + _find("res://mods", "gdshader"):
		var shader: Shader = load(path)
		_compile(path, shader)
		_check_fog(path, FileAccess.get_file_as_string(path))
	var inline := RegEx.create_from_string("(?s)\"\"\"\\s*(shader_type .*?)\"\"\"")
	var found := 0
	for path in _find("res://src", "gd") + _find("res://mods", "gd"):
		for m in inline.search_all(FileAccess.get_file_as_string(path)):
			var shader := Shader.new()
			shader.code = m.get_string(1)
			_compile("%s (inline)" % path, shader)
			_check_pow("%s (inline)" % path, shader.code)
			_check_fog("%s (inline)" % path, shader.code)
			found += 1
	_check("the enemy view's inline shader is among them", found > 0)
	for extension in ["gdshader", "gdshaderinc"]:
		for path in _find("res://src", extension) + _find("res://mods", extension):
			_check_pow(path, FileAccess.get_file_as_string(path))
	_check_the_pow_check()
	print("  ok   compiled %d of %d shaders" % [_checked - _failed, _checked])
	print("[test] shaders: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _compile(what: String, shader: Shader) -> void:
	_checked += 1
	if shader:
		shader.code += "\nuniform float %s;\n" % SENTINEL
	_check("%s compiles" % what, shader != null and shader.get_shader_uniform_list().any(
		func(u: Dictionary) -> bool: return u.name == SENTINEL))


func _check_fog(what: String, code: String) -> void:
	var mode := RegEx.create_from_string("(?m)^render_mode[^;]*\\bblend_add\\b[^;]*;").search(code)
	if mode and not mode.get_string().contains("fog_disabled"):
		_check("%s: additive without fog_disabled, so fog shows its whole square" % what, false)


func _check_pow(what: String, code: String) -> void:
	for line in unguarded_pow(code):
		_check("%s:%d: pow() of a number that may be below zero (NaN with Direct3D)" % [what, line], false)


func _check_the_pow_check() -> void:
	for bad in ["a = pow(1.0 - p.x * p.x, 3.0);", "a = pow(UV.y, 1.6);", "a = pow(max(x, -1.0), 2.0);",
			"a = pow(max(x, 0.0) - 1.0, 2.0);", "a = pow(clamp(x, -1.0, 1.0), 2.0);", "a = pow(abs(x), -2.0);",
			"float w = fract(t);\nw -= 0.5;\na = pow(w, 2.0);", "a = pow(1.0 - abs(x), 2.0);"]:
		_check("the pow check refuses %s" % bad, not unguarded_pow(bad).is_empty())
	for good in ["a = pow(clamp(h, 0.0, 1.0), 0.5);", "b = pow(abs(nrm), vec3(8.0));", "a = pow(max(1.0 - z, 0.0), 3.0);",
			"f = pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 3.0);", "float w = fract(t);\na = pow(w, 6.0);",
			"a = pow((float(i) + 1.0) / float(steps), 1.5);", "a = pow(x, 2.0);  // pow-checked: x is a share",
			"// pow(x, 2.0) in a comment"]:
		_check("the pow check passes %s" % good, unguarded_pow(good).is_empty())


## The numbers (from 1) of the lines of shader code with a pow() whose base may be below zero.
static func unguarded_pow(code: String) -> Array[int]:
	var lines := code.split("\n")
	var bare := PackedStringArray()
	for line in lines:
		bare.append(line.get_slice("//", 0))
	var text := "\n".join(bare)
	var out: Array[int] = []
	for m in RegEx.create_from_string("\\bpow\\s*\\(").search_all(text):
		var line := text.count("\n", 0, m.get_end()) + 1
		var args := _arguments(text, m.get_end())
		var safe := args.size() == 2 and not args[1].begins_with("-") \
				and _not_negative(args[0], text.substr(0, m.get_start()), 0)
		if not safe and not lines[line - 1].contains(CHECKED):
			out.append(line)
	return out


## The arguments of a call, from just after its opening bracket.
static func _arguments(text: String, from: int) -> PackedStringArray:
	var out := PackedStringArray()
	var depth := 0
	var start := from
	for i in range(from, text.length()):
		var c := text[i]
		if c == "(":
			depth += 1
		elif c == ")" and depth > 0:
			depth -= 1
		elif depth == 0 and (c == "," or c == ")"):
			out.append(text.substr(start, i - start).strip_edges())
			start = i + 1
			if c == ")":
				break
	return out


## The top-level terms of an expression and the operators between them.
static func _terms(expr: String) -> Array[PackedStringArray]:
	var terms := PackedStringArray()
	var operators := PackedStringArray()
	var depth := 0
	var start := 0
	for i in expr.length():
		var c := expr[i]
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		elif depth == 0 and c in "+-*/" and i > start and not expr.substr(start, i - start).strip_edges().is_empty():
			terms.append(expr.substr(start, i - start).strip_edges())
			operators.append(c)
			start = i + 1
	terms.append(expr.substr(start).strip_edges())
	return [terms, operators]


## The name of the call that the whole expression is, "(" for a bracketed one; "" otherwise.
static func _call_name(expr: String) -> String:
	var open := expr.find("(")
	if open < 0 or not expr.ends_with(")"):
		return ""
	var depth := 0
	for i in range(open, expr.length()):
		depth += 1 if expr[i] == "(" else (-1 if expr[i] == ")" else 0)
		if depth == 0 and i < expr.length() - 1:
			return ""
	var head := expr.substr(0, open).strip_edges()
	return "(" if head.is_empty() else (head if head.is_valid_ascii_identifier() else "")


## Whether expr is never below zero. before: the code above, where a variable is looked up.
static func _not_negative(expr: String, before: String, depth: int) -> bool:
	if depth > 8:
		return false
	var split := _terms(expr)
	var terms: PackedStringArray = split[0]
	var operators: PackedStringArray = split[1]
	if operators.size() > 0:
		if operators.size() == 1 and operators[0] == "-":
			return terms[0].is_valid_float() and float(terms[0]) >= 1.0 and _within_one(terms[1])
		if operators.has("-"):
			return false
		for term in terms:
			if not _not_negative(term, before, depth + 1):
				return false
		return true
	if expr.is_valid_float():
		return float(expr) >= 0.0
	var called := _call_name(expr)
	if called in NOT_NEGATIVE or called == "float":
		return true
	if called != "":
		var args := _arguments(expr, expr.find("(") + 1)
		if called == "(" or called.begins_with("vec"):
			return Array(args).all(func(a: String) -> bool: return _not_negative(a, before, depth + 1))
		if called == "max":
			return Array(args).any(func(a: String) -> bool: return _not_negative(a, before, depth + 1))
		if called == "clamp":
			return args.size() == 3 and _not_negative(args[1], before, depth + 1)
		return false
	if not expr.is_valid_ascii_identifier():
		return false
	# A float declared above and not changed since.
	var declared := RegEx.create_from_string("\\bfloat\\s+%s\\s*=\\s*([^;]+);" % expr).search_all(before)
	if declared.is_empty():
		return false
	var last := declared[-1]
	var changed := RegEx.create_from_string("\\b%s\\s*[-+*/]?=[^=]" % expr)
	if changed.search(before, last.get_end()):
		return false
	return _not_negative(last.get_string(1).strip_edges(), before.substr(0, last.get_start()), depth + 1)  # gdlint: ignore=max-returns


static func _within_one(expr: String) -> bool:
	var called := _call_name(expr)
	if called in WITHIN_ONE:
		return true
	if called != "clamp":
		return false
	var args := _arguments(expr, expr.find("(") + 1)
	return args.size() == 3 and args[1].is_valid_float() and float(args[1]) >= 0.0 \
			and args[2].is_valid_float() and float(args[2]) <= 1.0


func _find(dir: String, extension: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == extension:
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_find(dir.path_join(sub), extension))
	return out


func _check(what: String, ok: bool) -> void:
	if not ok:
		print("FAILED %s" % what)
		_failed += 1
