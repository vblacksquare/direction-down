extends Node
## Every shader, in .gdshader files and written inline in scripts, passes Godot's shader compiler. The
## headless renderer runs its front end only: syntax, names and types, not what a GPU driver or a renderer's
## limits say, nor how anything looks. A uniform added to the end of each is listed only if the whole
## shader compiled (the error itself is printed above the failed check). Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/shaders.gd

const SENTINEL := "compile_check_sentinel"

var _checked := 0
var _failed := 0


func _ready() -> void:
	for path in _find("res://src", "gdshader") + _find("res://mods", "gdshader"):
		var shader: Shader = load(path)
		_compile(path, shader)
	var inline := RegEx.create_from_string("(?s)\"\"\"\\s*(shader_type .*?)\"\"\"")
	var found := 0
	for path in _find("res://src", "gd") + _find("res://mods", "gd"):
		for m in inline.search_all(FileAccess.get_file_as_string(path)):
			var shader := Shader.new()
			shader.code = m.get_string(1)
			_compile("%s (inline)" % path, shader)
			found += 1
	_check("the enemy view's inline shader is among them", found > 0)
	print("  ok   compiled %d of %d shaders" % [_checked - _failed, _checked])
	print("[test] shaders: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _compile(what: String, shader: Shader) -> void:
	_checked += 1
	if shader:
		shader.code += "\nuniform float %s;\n" % SENTINEL
	_check("%s compiles" % what, shader != null and shader.get_shader_uniform_list().any(
		func(u: Dictionary) -> bool: return u.name == SENTINEL))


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
