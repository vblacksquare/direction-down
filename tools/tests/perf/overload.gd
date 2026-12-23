extends "res://tools/tests/perf/sim.gd"
## What gives way when the server cannot keep up, and whether it comes back: a real match loop with a busy wait added to
## every tick for a while. Prints a line a second: how much of real time the game advanced, the ticks run and the load
## level (LoadControl).
##
## Usage: tools/tests/perf.sh overload [enemies] [milliseconds added a tick]

const CALM := 4.0
const LOADED := 12.0
const AFTER := 20.0

var _extra_usec := 0


func _run() -> void:
	_setup_match(arg("enemies", 300))
	var added := arg("added", 20) * 1000
	_world.load_control.set_budget(LoadControl.DEFAULT_BUDGET_MS)
	Hooks.on("run.tick", func(_ctx: Dictionary) -> void:
		var until := Time.get_ticks_usec() + _extra_usec
		while Time.get_ticks_usec() < until:
			pass)
	for peer: int in PEERS:
		(_world.players[peer] as Player).process_mode = Node.PROCESS_MODE_INHERIT
	_world.set_physics_process(true)
	var began := Time.get_ticks_msec()
	var mark := began
	var game := _world.run_time
	var ticks := _world.tick
	while true:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		var at := (now - began) / 1000.0
		_extra_usec = added if at > CALM and at <= CALM + LOADED else 0
		for peer: int in PEERS:
			(_world.players[peer] as Player).hp = 100.0
		if now - mark >= 1000:
			print("  t=%4.1f s  +%2d ms  game time x%.2f  ticks/s %3.0f  load level %d  enemies %d" % [at, _extra_usec / 1000,
				(_world.run_time - game) / ((now - mark) / 1000.0), (_world.tick - ticks) / ((now - mark) / 1000.0),
				_world.load_control.level, _world.enemies.alive_count])
			mark = now
			game = _world.run_time
			ticks = _world.tick
		if at > CALM + LOADED + AFTER:
			break
	get_tree().quit(0)
