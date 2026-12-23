extends "res://tools/tests/perf/sim.gd"
## What the director buys over a run of one player who kills whatever comes at once: enemies per type and minute,
## and the army's share of what was spent. Not a test of the clock.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/perf/army_mix.gd
##            [--minutes=20]

var _spawned: Array = []


func _run() -> void:
	var minutes := arg("minutes", 20)
	seed(12345)
	var p := _world._join_player(1, "P1", "")
	p.set_process(false)
	p.set_physics_process(false)
	var bought := {}
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void:
		bought[ctx.def_id] = int(bought.get(ctx.def_id, 0)) + 1
		_spawned.append(ctx.enemy))
	var ids := Content.enemies.keys().filter(func(id: String) -> bool: return Content.enemies[id].boss.is_empty())
	print("minute  diff  %s   army share of credits" % "  ".join(ids.map(func(id: String) -> String: return id)))
	var steps := int(60.0 / DT)
	for minute in minutes:
		bought.clear()
		for k in steps:
			_world.run_time += DT
			_world.difficulty = _world._compute_difficulty()
			_world.director.step(DT)
			for i: int in _spawned:
				_world.enemies.kill(i)
			_spawned.clear()
			_world.events.clear()
		var army := 0.0
		var all := 0.0
		for id: String in bought:
			var cost: float = Content.enemies[id].cost * bought[id]
			all += cost
			if id.begins_with("army_"):
				army += cost
		print("%6d  %4.2f  %s   %3.0f%%" % [minute + 1, _world.difficulty, "  ".join(ids.map(func(id: String) -> String:
			return str(int(bought.get(id, 0))).lpad(id.length()))), 100.0 * army / maxf(all, 1.0)])
	get_tree().quit()
