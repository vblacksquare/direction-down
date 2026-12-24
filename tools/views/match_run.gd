extends SceneTree
## Loads match.gd once the autoloads exist (a script given to --script compiles before they do). See match.sh.


func _initialize() -> void:
	root.add_child.call_deferred((load("res://tools/views/match.gd") as Script).new())
