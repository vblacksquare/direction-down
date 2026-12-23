extends "res://tools/tests/perf/sim.gd"
## Where camps land on many levels: how many of them find room, and how long planning takes.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/camp_places.gd
##            [--levels=20]


func _run() -> void:
	var levels := arg("levels", 20)
	var found := {}
	var us := 0
	for n in levels:
		_world.stages.info = _world.stages.choose("run", {"seed": 1000 + n})
		_world.enter_level(_world.stages.info)
		var t := Time.get_ticks_usec()
		_world.objects.spawn()
		var spawn := Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		_world.camps.plan()
		us += Time.get_ticks_usec() - t
		var line := "%s,%s" % [_world.camps.list.filter(func(c: Dictionary) -> bool: return c.kind == "nest").size(),
			_world.camps.list.filter(func(c: Dictionary) -> bool: return c.kind == "outpost").size()]
		found[line] = int(found.get(line, 0)) + 1
		print("seed %d: nests,outposts %s (objects %.1f ms)" % [_world.stages.info.seed, line, spawn / 1000.0])
	print("nests,outposts -> levels: %s; planning %.1f ms a level" % [found, us / 1000.0 / levels])
	get_tree().quit()
