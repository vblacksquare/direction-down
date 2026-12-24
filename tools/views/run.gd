extends SceneTree
## Loads views.gd once the autoloads exist (a script given to --script compiles before they do). See shoot.sh.


func _initialize() -> void:
	root.add_child.call_deferred((load("res://tools/views/views.gd") as Script).new())
