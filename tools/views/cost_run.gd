extends SceneTree
## Loads cost.gd once the autoloads exist (a script given to --script compiles before they do). See cost.sh.


func _initialize() -> void:
	root.add_child.call_deferred((load("res://tools/views/cost.gd") as Script).new())
