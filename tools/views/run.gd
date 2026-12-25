extends SceneTree
## Loads views.gd, or ship.gd with --ship, once the autoloads exist (a script given to --script compiles before they do). See shoot.sh.


func _initialize() -> void:
	var what := "ship" if "--ship" in OS.get_cmdline_user_args() else "views"
	root.add_child.call_deferred((load("res://tools/views/%s.gd" % what) as Script).new())
