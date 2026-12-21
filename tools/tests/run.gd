extends SceneTree
## Runs one test: a Node script that checks something and ends with get_tree().quit(code).
## The test is loaded here rather than passed to --script so it can use the autoloads (Mods, Content...).
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/movement.gd
## tools/tests/run_all.sh runs every test.

## A script error stops a test halfway and it never quits: give up after this many seconds.
const TIMEOUT := 120.0


func _initialize() -> void:
	var path := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			path = a
	var script: Script = load(path) if path != "" else null
	if script == null:
		printerr("usage: --script res://tools/tests/run.gd -- res://tools/tests/<test>.gd")
		quit(2)
		return
	create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("[test] %s: timed out" % path.get_file().get_basename())
		quit(3))
	root.add_child.call_deferred(script.new())
