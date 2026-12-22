extends Node
## Lag compensation on a real server-side World: the position history, slot reuse, the clamp of a client's view
## tick, hits of the base weapons' queries, and a measured hit rate on moving enemies, with and without it.
## The measurement runs the real EnemyReplicator, EnemyCodec and EnemyView over a simulated clock and link:
## the client aims at the middle of an enemy as it draws it, the server checks that shot when it arrives.
## Deterministic: the link has a fixed delay (plus OVERHEAD) and loses nothing. --sim-lag=MS measures only that round trip instead of 0, 100 and 200. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/lag_compensation.gd

const DT := NetConst.PHYS_DT
const PEER := 1
## Seconds measured per case, after WARMUP ticks.
const SECONDS := 20.0
const WARMUP := 90
## Ticks a real match adds to the round trip between an enemy packet and the shot at it (frame and physics
## steps on both ends, the input queue): the view ages measured in headless matches were 65-85 ms over it.
const OVERHEAD := 4
## One shot every SHOT_EVERY ticks.
const SHOT_EVERY := 3

var _world: World
var _p: Player
var _at: Vector3
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_at = _world.level.player_spawn_point(_world.rng)
	_p = _world._create_player(PEER, "t", false, _at)
	_p.recompute_stats()
	_world.lag_comp.sim_lag_ms = 0.0
	_check_history()
	_check_reuse()
	_check_clamp()
	_check_queries()
	_measure()
	print("[test] lag_compensation: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- History -----------------------------------------------------------------

## Enemies with x = tick / 10 at every step up to `last`, from tick 2.
func _walk(slots: Array, last: int) -> void:
	for tick in range(2, last + 1, 2):
		for i: int in slots:
			_world.enemies.pos[i] = Vector3(tick / 10.0, 0.0, i)
		_world.lag_comp.record(tick)


func _fresh() -> void:
	_world.enemies.clear()
	_world.lag_comp = LagCompensation.new(_world)
	_world.lag_comp.sim_lag_ms = 0.0
	_world.lag_comp.enabled = true
	_world.replicator.forget(PEER)


func _spawn(x: float = 0.0, z: float = 0.0) -> int:
	return _world.enemies.spawn("spider", Vector3(x, 0.0, z), {}, 1.0)


func _seen_x(slot: int, view: int, now: int, interval := 2) -> float:
	var intervals := PackedByteArray()
	intervals.resize(_world.enemies.size)
	intervals.fill(interval)
	return _world.lag_comp.rewind(view, now, intervals)[slot].x


func _check_history() -> void:
	_fresh()
	var i := _spawn()
	_walk([i], 40)
	_check("a sample", _seen_x(i, 38, 40), 3.6)
	_check("between two samples", _seen_x(i, 37, 40), 3.5)
	_check("further back for a rarely updated enemy", _seen_x(i, 38, 40, 6), 3.2)
	_check("never more than 250 ms", _seen_x(i, 0, 40), 2.5)
	_check("... however long its updates take", _seen_x(i, 38, 40, 15), 2.5)
	var size := _world.lag_comp._pos.size()
	_walk([i], 400)
	_check("the history does not grow with time", _world.lag_comp._pos.size(), size)


func _check_reuse() -> void:
	_fresh()
	var old := _spawn()
	_walk([old], 30)
	_world.enemies.kill(old)
	_check("a dead enemy cannot be hit in the past", _world.lag_comp.rewind(24, 30, PackedByteArray())[old],
		LagCompensation.UNSEEN)
	var fresh := _spawn()
	_check("the slot is taken again", fresh, old)
	_world.enemies.pos[fresh] = Vector3(50.0, 0.0, 0.0)
	_world.lag_comp.record(32)
	_check("an enemy in a dead one's slot is not there before it came",
		_world.lag_comp.rewind(30, 32, PackedByteArray())[fresh], LagCompensation.UNSEEN)
	_check("... is where it appeared once the client has heard of it", _seen_x(fresh, 32, 32), 50.0)
	var at := _world.enemies.pos[fresh] + Vector3(0.0, 0.4, 5.0)
	var past := _world.lag_comp.rewind(30, 32, PackedByteArray())
	_check("... and a shot into the past misses it", _world.enemies.raycast(at, Vector3(0, 0, -1), 20.0, past), [])
	_check("... so does a blow", _world.enemies.in_cone(at, Vector3(0, 0, -1), 20.0, 0.0, past), [] as Array[int])


func _check_clamp() -> void:
	_fresh()
	var comp := _world.lag_comp
	_check("on a LAN only the slack", comp.plausible_lag(PEER, 0), LagCompensation.SLACK_TICKS)
	_check("... plus queued input", comp.plausible_lag(PEER, 3), LagCompensation.SLACK_TICKS + 3)
	comp.sim_lag_ms = 100.0
	_check("plus the round trip", comp.plausible_lag(PEER, 0), LagCompensation.SLACK_TICKS + 6)
	comp.sim_lag_ms = 5000.0
	_check("... up to 250 ms", comp.plausible_lag(PEER, 10), LagCompensation.MAX_REWIND_TICKS)
	comp.sim_lag_ms = 0.0

	var i := _spawn()
	_walk([i], 40)
	_world.tick = 40
	_p.view_tick = 38
	_check("an honest view tick", comp.seen_by(PEER)[i].x, 3.6)
	_p.view_tick = 1
	_check("a claim from long ago is cut to what the connection explains",
		comp.seen_by(PEER)[i].x, (40 - LagCompensation.SLACK_TICKS - 2) / 10.0)
	_p.view_tick = 100000
	_check("a view from the future is the present", comp.seen_by(PEER)[i].x, 3.8)
	_p.view_tick = 0
	_check("no view, no compensation", comp.seen_by(PEER).is_empty(), true)
	_p.view_tick = 38
	comp.enabled = false
	_check("switched off", comp.seen_by(PEER).is_empty(), true)
	comp.enabled = true


# --- The queries abilities use -----------------------------------------------

func _check_queries() -> void:
	_fresh()
	_p.teleport(_at)
	_p.yaw = 0.0
	var feet := _at + Vector3(0.0, 0.0, -2.0)
	var i := _spawn()
	for tick in range(2, 21, 2):
		_world.enemies.pos[i] = feet
		_world.lag_comp.record(tick)
	_world.enemies.pos[i] = feet + Vector3(8.0, 0.0, 0.0)  # it has jumped aside since
	_world.lag_comp.record(22)
	_world.tick = 22
	_p.view_tick = 20
	var me := {"kind": "player", "id": PEER}
	var from := feet + Vector3(0.0, 0.4, 6.0)
	_check("aim_ray hits where the shooter saw it", _world.aim_ray(from, Vector3(0, 0, -1), 20.0, me).enemy, i)
	_check("... not for nobody in particular", _world.aim_ray(from, Vector3(0, 0, -1), 20.0).enemy, -1)
	_check("melee_targets too", _world.melee_targets(_p, 4.0, 45.0), [i] as Array[int])

	var hits: Array = []
	var shot := func() -> void: hits.append(_world.aim_ray(from, Vector3(0, 0, -1), 20.0).enemy)
	_world.lag_comp.shooter = PEER
	_world.after(0.1, shot)
	_world.lag_comp.shooter = 0
	_world.after(0.1, shot)
	_world._run_delayed(0.2)
	_check("a delayed blow keeps its player; nobody else's", hits, [i, -1])
	_check("... and nobody is left shooting", _world.lag_comp.shooter, 0)

	# Through input: the pistol, as a client would fire it.
	var hp := _world.enemies.hp[i]
	_world.lag_comp.shooter = 0
	_p.items = {"pistol": 1}
	_p.recompute_stats()
	var aim_from := PlayerMotor.aim_origin(_at, 0.0)
	var d := feet + Vector3(0.0, 0.4, 0.0) - aim_from
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var yaw := PlayerMotor.yaw_to(aim_from, feet)
	_check("the pistol has its shot", _p.ability_state.has("pistol_shot"), true)
	_p.receive_input([[1, 0.0, 0.0, yaw, pitch, 0, [Abilities.index_of("pistol_shot")], 20]])
	_p.server_tick(DT)
	_check("a shot by input hurts the enemy where it was seen", _world.enemies.hp[i] < hp, true)
	_check("the view tick is kept for later blows", _p.view_tick, 20)
	_p.server_tick(DT)
	_check("... and moves on while input is late", _p.view_tick, 21)


# --- Measurement -------------------------------------------------------------

func _measure() -> void:
	var lags: Array = [int(Net.arg("sim-lag"))] if Net.has_arg("sim-lag") else [0, 100, 200]
	for count: int in [40, 300]:
		for lag: int in lags:
			var r := _play(lag, count)
			var with: float = 100.0 * r.compensated / r.shots
			var without: float = 100.0 * r.present / r.shots
			var within_shots: int = r.shots - r.capped
			var within: float = 100.0 * (r.compensated - r.capped_hits) / maxi(within_shots, 1)
			print("[measure] enemies=%d sim-lag=%d ms: %d shots, hit %.1f%% without compensation, %.1f%% with it" %
				[count, lag, r.shots, without, with]
				+ " (%d needed more than 250 ms; of the other %d, %d hit)" %
				[r.capped, within_shots, r.compensated - r.capped_hits])
			if within_shots > 0:
				_check("enemies=%d sim-lag=%d: shots within 250 ms hit" % [count, lag], within >= 95.0, true)
			if lag >= 100:
				_check("... far more often than uncompensated ones", with >= without + 15.0, true)


## `count` enemies strafing to and fro at their own speed, 5 to 35 m in front of the player.
func _play(lag_ms: int, count: int) -> Dictionary:
	_fresh()
	_p.teleport(_at)
	_p.yaw = 0.0
	_world.lag_comp.sim_lag_ms = float(lag_ms)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var view := EnemyView.new()
	view.setup(false, _world.level)
	var enemies := _world.enemies
	var homes: Array[Vector3] = []
	var phases: Array[float] = []
	var types := ["spider", "spider", "wisp", "golem"]
	for k in count:
		var angle := rng.randf_range(-1.2, 1.2)
		var dist := rng.randf_range(5.0, 35.0)
		var home := _at + Vector3(sin(angle), 0.0, -cos(angle)) * dist
		enemies.spawn(types[k % types.size()], home, {}, 1.0)
		homes.append(home)
		phases.append(rng.randf_range(0.0, 100.0))
	var down := roundi(lag_ms / 2.0 / 1000.0 / DT)
	var up := down + OVERHEAD
	var packets: Array = []  # [arrival tick, server tick, bytes]
	var shots: Array = []  # [arrival tick, slot, origin, dir, view tick]
	var result := {"shots": 0, "present": 0, "compensated": 0, "capped": 0, "capped_hits": 0}
	var only := PackedVector3Array()
	for tick in range(1, WARMUP + int(SECONDS / DT)):
		# Server: shots arrive before the enemies move, as player input is run.
		_world.tick = tick
		while not shots.is_empty() and shots[0][0] <= tick:
			var s: Array = shots.pop_front()
			var slot: int = s[1]
			_p.view_tick = s[4]
			only.resize(enemies.size)
			only.fill(LagCompensation.UNSEEN)
			only[slot] = enemies.pos[slot]
			result.shots += 1
			result.present += int(not enemies.raycast(s[2], s[3], 60.0, only).is_empty())
			only[slot] = _world.lag_comp.seen_by(PEER)[slot]
			var hit := int(not enemies.raycast(s[2], s[3], 60.0, only).is_empty())
			result.compensated += hit
			# Shots whose target was drawn further back than the server rewinds.
			if tick - int(s[4]) + _world.replicator.intervals(PEER)[slot] > LagCompensation.MAX_REWIND_TICKS:
				result.capped += 1
				result.capped_hits += hit
		if tick % NetConst.ENEMY_TICK_EVERY == 0:
			for i in count:
				var speed: float = enemies.defs[enemies.etype[i]].speed
				var home := homes[i]
				# To and fro across the player's view, 1.5 s each way.
				var side := pingpong((tick * DT + phases[i]) * speed, speed * 1.5) - speed * 0.75
				var p := home + Vector3(-(home - _at).z, 0.0, (home - _at).x).normalized() * side
				p.y = _world.level.height_at(p.x, p.z) + enemies.defs[enemies.etype[i]].fly_height
				enemies.yaw[i] = 0.0
				enemies.pos[i] = p
			_world.lag_comp.record(tick)
			_world.replicator.prepare()
			for b in _world.replicator.packets_for(PEER, _p, tick):
				packets.append([tick + down, tick, b])
		# Client, on the same clock.
		var now := tick * DT
		while not packets.is_empty() and packets[0][0] <= tick:
			var packet: Array = packets.pop_front()
			view.push(packet[2], packet[1], now)
		if tick > WARMUP and tick % SHOT_EVERY == 0:
			var slot := rng.randi() % count
			var c: Array = view.cur.get(slot, [])
			if c.is_empty():
				continue
			var drawn: Vector3 = (c[5] as Vector3).lerp(c[2], view._progress(c, now))
			var origin := PlayerMotor.aim_origin(_at, 0.0)
			var dir := origin.direction_to(drawn + Vector3(0.0, enemies.defs[c[1]].height * 0.5, 0.0))
			shots.append([tick + up, slot, origin, dir, view.view_tick(now)])
	view.free()
	return result


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and (is_equal_approx(got, want) if got is float else got == want)
	if not ok:
		_failed += 1
	print("[test] %s: %s" % [what, "ok" if ok else "FAILED (got %s, want %s)" % [got, want]])
