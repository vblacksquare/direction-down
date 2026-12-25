extends "res://tools/tests/perf/sim.gd"
## Server profile: where the time of a tick goes. Prints milliseconds per enemy tick (30 a second) for each part, the
## mean and the 99th percentile of the whole tick (--load=N: as an overloaded server runs it, LoadControl.LEVELS),
## then times the parts inside EnemyWorld.step on the last state, the bytes sent and a checksum of the state.
##
## Usage: tools/tests/perf.sh server [enemies] [ticks] [players] [--cores=N]

const REPEAT := 30


func _run() -> void:
	var enemies := arg("enemies", 300)
	var warmup := arg("warmup", 300)
	var ticks := arg("ticks", 600)
	_setup_match(enemies)
	if arg("load", 0) > 0:
		_world.load_control._set_level(arg("load", 0))
	var long := PackedFloat32Array()  # each counted tick, milliseconds
	var projectile := _player_projectile()
	var state_hash := 0
	var bytes := {"enemies": 0, "events": 0}
	var memory := 0
	var kinds := {}  # event -> bytes and how many, --kinds=1 prints them
	var counts := {}
	for n in warmup + ticks:
		_counted = n >= warmup
		if n == warmup:
			memory = OS.get_static_memory_usage()
		if _world.level.tide:
			_world.level.tide.advance(_world.run_time)
		var started := Time.get_ticks_usec()
		_step_world(projectile)
		var sent := _snapshot()
		if _counted:
			long.append((Time.get_ticks_usec() - started) / 1000.0)
		var e := _world.enemies
		state_hash = hash([state_hash, e.pos, e.vel, e.yaw, e.hp, e.gen, e.carrier, _world.projectiles.pos])
		for peer: int in sent[0]:
			for packet: PackedByteArray in sent[0][peer]:
				state_hash = hash([state_hash, packet])
				if _counted:
					bytes.enemies += packet.size()
		if _counted:
			for event: Array in sent[1].reduce(func(a: Array, part: Array) -> Array: return a + part, []):
				kinds[event[0]] = int(kinds.get(event[0], 0)) + var_to_bytes(event).size()
				counts[event[0]] = int(counts.get(event[0], 0)) + 1
		for part: Array in sent[1]:
			state_hash = hash([state_hash, var_to_bytes(part)])
			if _counted:
				bytes.events += var_to_bytes(part).size()
	print("[profile server] enemies=%d alive=%d ticks=%d players=%d" % [enemies, _world.enemies.alive_count, ticks, peers.size()])
	var total := 0.0
	for section: String in _times:
		var ms: float = _times[section] / 1000.0 / ticks
		total += ms
		print("  %-26s %7.3f ms/tick" % [section, ms])
	print("  %-26s %7.3f ms/tick" % ["TOTAL", total])
	long.sort()
	print("  a tick: median %.3f ms, 99th percentile %.3f ms, longest %.3f ms" % [long[long.size() / 2],
		long[long.size() * 99 / 100], long[long.size() - 1]])
	print("  bytes per client per second: enemies %.0f, events %.0f" % [
		bytes.enemies / float(ticks * peers.size()) * 30.0, bytes.events / float(ticks) * 30.0])
	if arg("kinds", 0) > 0:
		var names := kinds.keys()
		names.sort_custom(func(a: Variant, b: Variant) -> bool: return kinds[a] > kinds[b])
		for name: Variant in names:
			print("    %-14s %7.0f B/s %7.1f events/s" % [name, kinds[name] / float(ticks) * 30.0, counts[name] / float(ticks) * 30.0])
	print("  static memory: %.1f MB, grown %.2f MB over the run" % [OS.get_static_memory_usage() / 1e6,
		(OS.get_static_memory_usage() - memory) / 1e6])
	print("  checksum: %d" % state_hash)
	_parts()
	get_tree().quit(0)


## The parts of EnemyWorld.step, each run on every enemy of the last state.
func _parts() -> void:
	var e := _world.enemies
	var targets := _world.alive_player_targets()
	var live: Array[int] = []
	for i in e.size:
		if e.alive[i] == 1:
			live.append(i)
	print("  inside enemies.step (each on all %d enemies, the last state):" % live.size())
	_part("grid", func() -> void: e._rebuild_grid())
	_part("swarm_nav.step", func() -> void: e.nav.step(targets))
	_part("loop: nearest target, LOD", func() -> void:
		for i in live:
			var p := e.pos[i]
			var best := INF
			for t: Array in targets:
				best = minf(best, p.distance_squared_to(t[1])))
	_part("separation", func() -> void:
		for i in live:
			var def := e.defs[e.etype[i]]
			e._separation(i, -1, e.pos[i], def.radius * e.body_scale[i], def.height * e.body_scale[i], Vector3.ZERO))
	_part("straight way check (/9)", func() -> void:
		for i in live:
			e._in_the_way(i, e.defs[e.etype[i]], e.pos[i], targets[0][1], targets[0][0])
	, 1.0 / EnemyWorld.LOOK_EVERY)
	_part("field direction (all)", func() -> void:
		for i in live:
			e.nav.direction(e.etype[i], e.pos[i], targets[0][0]))
	_part("backs (a jump in the air)", func() -> void:
		e._backs_step = -1
		e.backs().top_at(targets[0][1].x, targets[0][1].z))
	var pos := e.pos.duplicate()
	var vel := e.vel.duplicate()
	var yaw := e.yaw.duplicate()
	var carrier := e.carrier.duplicate()
	_part("movement (walk/climb/fly)", func() -> void:
		for i in live:
			var def := e.defs[e.etype[i]]
			var p := pos[i]
			var v := vel[i]
			var hv := Vector2(v.x, v.z)
			var np := Vector3(p.x + hv.x * DT, p.y, p.z + hv.y * DT)
			e._foot = -1
			e._block = -1
			if def.fly_height > 0.0:
				e._fly(i, def, p, np, hv, DT)
			elif def.climbs:
				e._climb(i, p, np, hv, e.speed[i], DT, Vector3.ZERO, p, 0)
			else:
				e._walk(i, def, p, np, hv, v, DT, Vector3.ZERO, false))
	e.pos = pos
	e.vel = vel
	e.yaw = yaw
	e.carrier = carrier


func _part(name: String, work: Callable, share := 1.0) -> void:
	var t := Time.get_ticks_usec()
	for n in REPEAT:
		work.call()
	print("    %-26s %7.3f ms/tick" % [name, (Time.get_ticks_usec() - t) / 1000.0 / REPEAT * share])
