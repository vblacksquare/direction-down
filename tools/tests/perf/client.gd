extends "res://tools/tests/perf/sim.gd"
## Client profile: CPU time of the client's per-frame scripts with N enemies, without a window. The server part
## of the same process makes the packets; the client part (EnemyView, EnemyBars, GroundTracks, Flames, Minimap,
## the level's per-frame work) then plays them back at 60 frames and 30 snapshots a second. Rendering is not
## done headless: what is measured is the scripts, not the graphics card nor the engine's culling and drawing.
## Frames follow each other at once (no sleeping, which lets the processor slow down and blurs the numbers).
##
## Usage: tools/tests/perf.sh client [enemies] [frames]


class TimedBars extends EnemyBars:
	var spent := 0
	func _draw() -> void:
		var t := Time.get_ticks_usec()
		super._draw()
		spent += Time.get_ticks_usec() - t


class TimedMap extends Minimap:
	var spent := 0
	func _draw() -> void:
		var t := Time.get_ticks_usec()
		super._draw()
		spent += Time.get_ticks_usec() - t
	func _draw_dots() -> void:
		var t := Time.get_ticks_usec()
		super._draw_dots()
		spent += Time.get_ticks_usec() - t
	func _draw_icons() -> void:
		var t := Time.get_ticks_usec()
		super._draw_icons()
		spent += Time.get_ticks_usec() - t


func _run() -> void:
	var enemies := arg("enemies", 300)
	var warmup := arg("warmup", 300)
	var frames := arg("frames", 600)
	Settings.values = Settings.defaults()
	get_tree().root.size = Vector2i(1920, 1080)
	_setup_match(enemies)
	var projectile := _player_projectile()
	for n in warmup:
		_step_world(projectile)
		_snapshot()
	var recorded: Array = []
	for n in frames / 2:
		_step_world(projectile)
		recorded.append([_world.tick, _snapshot()])

	var t := Time.get_ticks_usec()
	var level := Level.new()
	add_child(level)
	await level.build(int(_world.stages.info.seed), true, _world.stages.info, false)
	var load_level := (Time.get_ticks_usec() - t) / 1000.0

	var hero: Player = _world.players[1]
	_world.local_player = hero
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	t = Time.get_ticks_usec()
	var view := EnemyView.new()
	_world.enemy_view = view
	_world.add_child(view)
	view.setup(true, _world.level)
	view.set_process(false)
	var load_view := (Time.get_ticks_usec() - t) / 1000.0
	var bars := TimedBars.new()
	bars.world = _world
	bars.size = Vector2(1920, 1080)
	add_child(bars)
	var minimap := TimedMap.new()
	minimap.world = _world
	add_child(minimap)
	minimap.set_process(false)
	var tracks := GroundTracks.new()
	add_child(tracks)
	tracks.setup(_world)
	tracks.set_process(false)
	var flames := Flames.new()
	flames.world = _world
	add_child(flames)
	flames.set_process(false)
	var life := AmbientLife.new(_world)
	_world.add_child(life)
	life.set_process(false)

	var delta := 1.0 / 60.0
	var memory := OS.get_static_memory_usage()
	var fed := 0
	for n in frames:
		_counted = n >= 30
		if n % 2 == 0 and fed < recorded.size():
			var tick: int = recorded[fed][0]
			var sent: Array = recorded[fed][1]
			fed += 1
			t = Time.get_ticks_usec()
			for packet: PackedByteArray in sent[0][1]:
				view.push(packet, tick, Time.get_ticks_msec() / 1000.0)
			_time("enemy_view.push", t)
			t = Time.get_ticks_usec()
			for part: Array in sent[1]:
				for e: Array in part:
					if e[0] == "efx":
						view.set_effects(e[1], e[2], e[3])
					elif e[0] == "ehp":
						view.set_full_health(e[1])
			_time("effects and health", t)
		var at := hero.position
		camera.position = at + Vector3(0.0, 4.0, 7.0)
		camera.look_at(at + Vector3(0.0, 1.0, 0.0))
		view.watch(hero.middle())
		t = Time.get_ticks_usec()
		view._process(delta)
		_time("enemy_view._process", t)
		t = Time.get_ticks_usec()
		bars.update(_world, delta)
		_time("enemy_bars.update", t)
		t = Time.get_ticks_usec()
		minimap._process(delta)
		_time("minimap._process", t)
		t = Time.get_ticks_usec()
		tracks._process(delta)
		_time("ground_tracks", t)
		t = Time.get_ticks_usec()
		flames._process(delta)
		_time("flames", t)
		t = Time.get_ticks_usec()
		level.update_local(at, delta, n * delta)
		_time("level (weather, scatter)", t)
		t = Time.get_ticks_usec()
		life.step(delta)
		_time("ambient life", t)
		# Only asked for while the local player is in the air: a frame of a jump.
		view._backs_frame = -1
		t = Time.get_ticks_usec()
		view.backs().top_at(at.x, at.z)
		_time("backs (while airborne)", t)
		bars.spent = 0 if n == 30 else bars.spent
		minimap.spent = 0 if n == 30 else minimap.spent
		await get_tree().process_frame

	var counted := frames - 30
	_times["enemy_bars._draw"] = bars.spent
	_times["minimap draw"] = minimap.spent
	print("[profile client] enemies=%d drawn=%d frames=%d bars=%d" % [enemies, view.cur.size(), counted, bars.bars.size()])
	var total := 0.0
	for section: String in _times:
		if section in ["enemies.step", "enemy_attacks.step", "barrier_pulse.step", "lag_comp.record",
				"projectiles+thrown", "director.step", "replicator.prepare", "effect_events", "health_events",
				"replicator.packets_for", "events split"]:
			continue
		var ms: float = _times[section] / 1000.0 / counted
		total += ms
		print("  %-26s %7.3f ms/frame" % [section, ms])
	print("  %-26s %7.3f ms/frame" % ["TOTAL", total])
	var instances := 0
	for layer: MultiMeshInstance3D in view._layers:
		instances += layer.multimesh.visible_instance_count
	print("  enemies in the MultiMeshes in the last frame: %d of %d, %d in the horde's" % [instances, view.cur.size(),
		view._horde.size() if view.get("_horde") != null else 0])
	var herds := {}
	for id: String in life.herds:
		herds[id] = life.count_of(id)
	print("  ambient life out: %s, plants bent by %d bodies" % [herds, PlantBend.count()])
	_bar_parts(view, bars, camera)
	print("  loading: level with visuals %.0f ms, enemy models %.0f ms" % [load_level, load_view])
	print("  static memory: %.1f MB, grown %.2f MB over the frames" % [OS.get_static_memory_usage() / 1e6,
		(OS.get_static_memory_usage() - memory) / 1e6])
	get_tree().quit(0)


## Inside EnemyBars, on the last state.
func _bar_parts(view: EnemyView, bars: EnemyBars, camera: Camera3D) -> void:
	var from := camera.global_position
	_part("living()", func() -> void: view.living(from, EnemyBars.REACH))
	_part("build()", func() -> void: bars.build(from, false))
	_part("build() with regroup", func() -> void: bars.build(from, true))
	bars.bars = bars.build(from, false)
	_part("_place()", func() -> void:
		bars._placed.clear()
		bars._place(camera, false, 1.0 / 60.0))


func _part(name: String, work: Callable) -> void:
	var t := Time.get_ticks_usec()
	for n in 30:
		work.call()
	print("    %-24s %7.3f ms" % [name, (Time.get_ticks_usec() - t) / 30000.0])
