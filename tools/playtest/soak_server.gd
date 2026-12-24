extends SceneTree
## The server of a soak run: the game's own dedicated server (src/main.tscn with --server) with SoakDirector beside
## it, which pushes runs on and measures every tick. tools/playtest/soak.py starts it and the bot clients.
##
## Usage (soak.py does it): HOME=<folder> godot --headless --path . --script res://tools/playtest/soak_server.gd -- \
##   --server --port=28400 --soak-out=<folder> [--soak-run=N] [--soak-restart]


func _initialize() -> void:
	# Loaded here, not preloaded: the autoloads they use are not there before this.
	var main: Node = load("res://src/main.tscn").instantiate()
	root.add_child.call_deferred(main)
	root.add_child.call_deferred(load("res://tools/playtest/soak_director.gd").new(main))
