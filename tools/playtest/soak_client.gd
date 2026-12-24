extends SceneTree
## A bot client of a soak run: the game's own test bot (--bot), which tools/playtest/soak.py can also ask to leave
## the way a player does, with a goodbye: it does so once the file --soak-leave=<path> is there.

const Watch := preload("res://tools/playtest/soak_leave.gd")


func _initialize() -> void:
	var main: Node = load("res://src/main.tscn").instantiate()
	root.add_child.call_deferred(main)
	root.add_child.call_deferred(Watch.new())
