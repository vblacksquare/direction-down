extends "res://tools/tests/perf/sim.gd"
## Profile of a change of level: the server's one blocking step, part by part; the client's build behind the
## loading screen (total and the longest frame); the first ticks on the new level.
##
## Usage: tools/tests/perf.sh level [enemies] [stages]

const FIRST_TICKS := 450  # 15 s


func _run() -> void:
	var enemies := arg("enemies", 300)
	var stages := arg("stages", 4)
	Settings.values = Settings.defaults()
	_setup_match(enemies)
	# --crowd=1: the new level is filled with them at once (the worst start there is).
	_world.director.bench_enemies = enemies if arg("crowd", 0) > 0 else 0
	print("[profile level] first enemies=%d stages=%d" % [enemies, stages])
	var projectile := _player_projectile()
	_counted = false
	for stage in stages:
		var info := _world.stages.choose("next", {"planet": Journey.route()[(stage + 1) % Journey.route().size()], "stage": stage + 1})
		print("  --- stage %d, planet '%s', seed %d" % [info.stage, info.planet, info.seed])
		var planet: PlanetDef = Content.planets.get(info.planet)
		PlanetDef.current = planet
		_server_parts(info)
		# As a server with players does it: the ground on a thread, ticks going on, then the level put together.
		var t := Time.get_ticks_usec()
		_world.stages.info = info
		var prep := LevelPrep.of_level(info)
		var begun := (Time.get_ticks_usec() - t) / 1000.0
		var longest := 0
		var last := Time.get_ticks_usec()
		while not prep.done():
			await get_tree().process_frame
			longest = maxi(longest, Time.get_ticks_usec() - last)
			last = Time.get_ticks_usec()
		print("    %-26s %8.1f ms (start %.1f ms, longest frame meanwhile %.0f ms)" % ["server: ground on thread",
			(Time.get_ticks_usec() - t) / 1000.0, begun, longest / 1000.0])
		await _put_together(info, prep)
		await _client_build(info)
		_first_ticks(projectile)
	get_tree().quit(0)


## The parts of building a level, each on its own.
func _server_parts(info: Dictionary) -> void:
	var rules := Level.rules_of(info.seed, info)
	var planet: PlanetDef = PlanetDef.current
	var pieces := PlanetDef.pieces_of(planet)
	var t := Time.get_ticks_usec()
	var layout := LevelGenerator.generate(info.seed, pieces, rules)
	_print("generate", t)
	t = Time.get_ticks_usec()
	Level.terrain_heights(layout, true)
	_print("height map", t)
	t = Time.get_ticks_usec()
	Level.terrain_chunks(layout, true)
	_print("collision faces", t)
	t = Time.get_ticks_usec()
	LevelGenerator.generate(info.seed, pieces, rules, Callable(), false)
	_print("generate, one thread", t)
	var level := Level.new()
	add_child(level)
	t = Time.get_ticks_usec()
	level.build(info.seed, false, info)
	_print("level.build at once", t)
	remove_child(level)
	level.free()


## The server's level put together over frames, as Stages does with players waiting.
func _put_together(info: Dictionary, prep: LevelPrep) -> void:
	var done := [false]
	var put := func() -> void:
		await _world.enter_level(info, prep, true)
		done[0] = true
	var started := Time.get_ticks_usec()
	var last := started
	var longest := 0
	put.call()
	longest = Time.get_ticks_usec() - started
	while not done[0]:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		longest = maxi(longest, now - last)
		last = now
	print("    %-26s %8.1f ms, longest frame %.0f ms" % ["server: enter_level", (Time.get_ticks_usec() - started) / 1000.0,
		longest / 1000.0])


func _print(name: String, started: int) -> void:
	print("    %-26s %8.1f ms" % [name, (Time.get_ticks_usec() - started) / 1000.0])


## The client's build with visuals, spread over frames: how long, and the longest a frame took.
func _client_build(info: Dictionary) -> void:
	var level := Level.new()
	var done := [false]
	var frames := 0
	var longest := 0
	var long := 0
	var started := Time.get_ticks_usec()
	var last := started
	add_child(level)
	var build := func() -> void:
		await level.build(info.seed, true, info, true)
		done[0] = true
	build.call()
	var gap := Time.get_ticks_usec() - last
	longest = maxi(longest, gap)
	while not done[0]:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		gap = now - last
		last = now
		frames += 1
		longest = maxi(longest, gap)
		if gap > 50000:
			long += 1
	print("    %-26s %8.1f ms in %d frames, longest %.0f ms, %d over 50 ms" % ["client: build", (last - started) / 1000.0,
		frames, longest / 1000.0, long])
	remove_child(level)
	level.free()


func _first_ticks(projectile: String) -> void:
	_starts.clear()
	for peer: int in peers:
		_starts.append((_world.players[peer] as Player).position)
	var times: Array[float] = []
	var worst := {}
	_times = {}
	_counted = true
	for n in FIRST_TICKS:
		var before := _times.duplicate()
		var t := Time.get_ticks_usec()
		_step_world(projectile)
		_snapshot()
		var took := (Time.get_ticks_usec() - t) / 1000.0
		times.append(took)
		if times.max() == took:
			worst = {"tick": n}
			for section: String in _times:
				worst[section] = (_times[section] - int(before.get(section, 0))) / 1000.0
	var sorted := times.duplicate()
	sorted.sort()
	print("    first %d ticks: median %.2f ms, 99th %.2f ms, worst %.2f ms, alive at the end %d" % [FIRST_TICKS,
		sorted[sorted.size() / 2], sorted[sorted.size() * 99 / 100], sorted[-1], _world.enemies.alive_count])
	var parts := PackedStringArray()
	for section: String in worst:
		if section != "tick" and worst[section] >= 0.5:
			parts.append("%s %.1f" % [section, worst[section]])
	print("    worst tick %d: %s" % [worst.tick, ", ".join(parts)])
