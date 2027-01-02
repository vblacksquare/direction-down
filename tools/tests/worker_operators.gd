extends Node
## An untyped operator in code that several threads run can crash the game (godotengine/godot#124010, Godot 4.8). The
## first run of such an instruction writes what it found into the function's own code, the mark that it is there before
## the pointer to it, and a thread that comes between the two jumps to half a pointer. It happened in the Warm Mire's
## rises. Here a fresh copy of that land, with nothing cached yet, is raised on the worker threads again and again.
## A failure is the crash itself, and it is a matter of chance: a run that passes proves less than one that fails.
## It cannot show `%` or `/` between ints: only release builds cache those, and tests run in the editor's.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/worker_operators.gd

const TIME_LIMIT := 600.0
const LAND := "res://mods/core/warm_mire_land.gd"
## Before the fix, on an 18-core Mac, ten runs of ten crashed, after 2 to 15 seconds; all the copies take about half a
## minute.
const ROUNDS := 1500
## Blocks on a side of the square: small, so that the threads spend their time on the first run and not on the ground.
const BLOCKS := 24


func _ready() -> void:
	var source := FileAccess.get_file_as_string(LAND)
	var layout := LevelGenerator.Layout.new()
	layout.total = BLOCKS
	var trails: Array[Dictionary] = []
	var cn := int(layout.outer_half() * 2.0) / 2 + 1
	for r in ROUNDS:
		var land := GDScript.new()
		land.source_code = source
		if land.reload() != OK:
			print("[test] worker_operators: FAILED, %s does not compile" % LAND)
			get_tree().quit(1)
			return
		land.call("_relief", layout, {}, {}, trails, cn, r)
	print("[test] worker_operators: ok")
	get_tree().quit(0)
