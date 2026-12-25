extends Node
## Heroes on enemies: every enemy type can be landed on, stood on (also a single one), jumped onto at a run and off
## again, and carries whoever stands on it; Hex walks over small ones and climbs up big ones. And a client that
## predicts this a fifth of a second (round trip) behind the server is not snapped back. Exits with code 1 if a check
## fails.
##
## Usage: tools/tests/run_all.sh stand_on_enemies

const DT := NetConst.PHYS_DT
## A floor of its own, high over the map, so that nothing of the level is in the way.
const FLOOR := 60.0
## One-way latency of the client check, ticks (100 ms).
const LATENCY := 6
## Too high for a jump from the ground, metres: landed on from above only.
const JUMPABLE := 2.5

var _world: World
var _client_world: ClientWorld
var _failed := 0
var _link := {}
var _phase := -1


## The client's side of the World: its input goes into `wire` instead of to a server.
class ClientWorld extends World:
	var wire: Array = []

	func send_play(frames: Array) -> void:
		wire.append(frames.duplicate(true))

	func bot_find_enemy(_pos: Vector3) -> Variant:
		return null


func _ready() -> void:
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 2.0, 80.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, FLOOR - 1.0, 0.0)
	_world.add_child(floor_body)


func _physics_process(_delta: float) -> void:
	_phase += 1
	if _phase < 3:
		return
	if _phase == 3:
		for hero in ["navij", "hex"]:
			_on_each_type(hero)
		_crowd()
		_walker_way()
		_begin_client()
		return
	_step_client()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])


func _hero(hero: String, at: Vector3) -> Player:
	for p: Player in _world.players.values():
		p.free()
	_world.players.clear()
	var p := _world._create_player(1, "T1", false, at, hero)
	_world.set_character(p, hero)
	p.hp = p.stats.max_health
	return p


## An enemy of `id` standing still with its feet at `at` (a flyer as high over it as it flies).
func _enemy(id: String, at: Vector3) -> int:
	var e := _world.enemies
	e.clear()
	at.y += e.defs[e.type_of[id]].fly_height
	var i := e.spawn(id, at, {}, 1.0)
	e.pos[i] = at
	e.vel[i] = Vector3.ZERO
	_moved_on(e)
	return i


## What an enemy step would have done for those who ask for backs.
func _moved_on(e: EnemyWorld) -> void:
	e._step_count += 1
	e._rebuild_grid()


## Moves it on by one tick at `v`, as if it walked.
func _drive(i: int, v: Vector3) -> void:
	var e := _world.enemies
	e.pos[i] += v * DT
	e.vel[i] = v
	_moved_on(e)


## One tick of a hero's input: `forward` (towards -z), `jump`.
func _play(p: Player, forward: bool = false, jump: bool = false) -> void:
	var buttons := NetConst.BTN_JUMP if jump else 0
	p._simulate([0, 0.0, -1.0 if forward else 0.0, 0.0, 0.0, buttons, [], 0], DT)


func _settle(p: Player, ticks: int) -> void:
	for n in ticks:
		_play(p)


func _on_top(p: Player, i: int) -> bool:
	return bool(p.motor["grounded"]) and absf(p.position.y - (_world.enemies.pos[i].y + _world.enemies.height_of(i))) < 0.08


func _on_each_type(hero: String) -> void:
	var at := Vector3(0.0, FLOOR, 0.0)
	var lands: Array[String] = []
	var jumps: Array[String] = []
	var carried: Array[String] = []
	var leaves: Array[String] = []
	for id: String in Content.enemies:
		var i := _enemy(id, at)
		var e := _world.enemies
		var top := e.pos[i].y + e.height_of(i)
		var rad := e.radius_of(i)
		# From above, well off its middle.
		var p := _hero(hero, Vector3(rad * 0.7, top + 1.2, 0.0))
		_settle(p, 45)
		if not _on_top(p, i):
			lands.append(id)
			continue
		# Off again with a jump.
		_play(p, false, true)
		for n in 9:
			_play(p)
		if p.position.y < top + 0.4:
			leaves.append(id)
		_settle(p, 60)
		# Carried: at its own speed (a rooted one at a walk) and at a run.
		for v: Vector3 in [Vector3(maxf(e.speed[i], 2.0), 0.0, 0.0), Vector3(0.0, 0.0, 9.0)]:
			i = _enemy(id, at)
			p = _hero(hero, Vector3(rad * 0.5, top + 0.3, 0.0))
			_settle(p, 30)
			var was := p.position - e.pos[i]
			for n in 90:
				_drive(i, v)
				_play(p)
			var off := p.position - e.pos[i]
			if not _on_top(p, i) or Vector2(off.x - was.x, off.z - was.z).length() > 0.4:
				carried.append("%s at %.1f m/s" % [id, v.length()])
		# At a run and from a jump, jumped at from whichever of a few distances suits.
		if e.defs[e.etype[i]].fly_height > 0.0 or e.height_of(i) > JUMPABLE:
			continue
		var made := false
		for from: float in [0.4, 1.0, 1.6, 2.2, 2.8, 3.4, 4.0, 4.6, 5.2]:
			i = _enemy(id, at)
			p = _hero(hero, Vector3(0.0, FLOOR + 0.01, rad + from + 6.0))
			_settle(p, 10)
			var jumped := false
			for n in 180:
				var near := p.position.z <= rad + from
				_play(p, true, near and not jumped)
				jumped = jumped or near
				if _on_top(p, i):
					made = true
					break
			if made:
				break
		if not made:
			jumps.append(id)
	_check("%s: lands and stands on every enemy from above (not on: %s)" % [hero, lands], lands.size(), 0)
	_check("%s: jumps off again (stuck on: %s)" % [hero, leaves], leaves.size(), 0)
	_check("%s: is carried along (not: %s)" % [hero, carried], carried.size(), 0)
	_check("%s: gets up with a running jump where the height allows (not: %s)" % [hero, jumps], jumps.size(), 0)


func _crowd() -> void:
	var e := _world.enemies
	e.clear()
	for k in 30:
		var i := e.spawn("spider" if k % 3 else "golem", Vector3.ZERO, {}, 1.0)
		e.pos[i] = Vector3((k % 5) * 1.1 - 2.2, FLOOR, -(k / 5) * 1.1)
	e._rebuild_grid()
	var p := _hero("navij", Vector3(0.0, FLOOR + 3.5, 0.0))
	_settle(p, 40)
	var lowest := INF
	for n in 70:
		_play(p, true)
		lowest = minf(lowest, p.position.y)
	_check("runs over a crowd without falling through it (lowest %.2f m over the floor)" % (lowest - FLOOR),
		lowest > FLOOR + 0.5, true)


## Hex on its legs, walking at each enemy in its way.
func _walker_way() -> void:
	var stopped: Array[String] = []
	var through: Array[String] = []
	for id: String in Content.enemies:
		var i := _enemy(id, Vector3(0.0, FLOOR, 0.0))
		var e := _world.enemies
		if e.defs[e.etype[i]].fly_height > 0.0:
			continue
		var top := e.height_of(i)
		var rad := e.radius_of(i)
		var p := _hero("hex", Vector3(0.0, FLOOR + 0.01, rad + 3.0))
		_settle(p, 20)
		var highest := 0.0
		for n in int(300 * maxf((Content.enemies[id] as EnemyDef).size_scale(), 1.0)):  # a larger one is a longer way
			_play(p, true)
			highest = maxf(highest, p.position.y - FLOOR)
			if p.position.z < -rad - 1.5:
				break
		if p.position.z > -rad - 1.0:
			stopped.append("%s (z %.1f)" % [id, p.position.z])
		if highest < top - 0.3:
			through.append("%s (%.1f of %.1f)" % [id, highest, top])
	_check("Hex goes on past every enemy in its way (stopped at: %s)" % [stopped], stopped.size(), 0)
	_check("... over its back, not through it (through: %s)" % [through], through.size(), 0)


# --- A predicting client, a fifth of a second behind (round trip) ---

const CLIENT_CASES := [
	["navij", "golem", 2.2], ["navij", "spider", 3.0], ["navij", "coast_grabber", 2.8],
	["hex", "golem", 2.2], ["hex", "spider", 3.0],
]
var _case := -1
var _enemy_slot := -1
var _ticks := 0
var _velocity := Vector3.ZERO
var _rode := 0
var _worst_after := 0.0


func _begin_client() -> void:
	_case += 1
	if _case >= CLIENT_CASES.size():
		print("[test] stand_on_enemies: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
		get_tree().quit(1 if _failed > 0 else 0)
		return
	var c: Array = CLIENT_CASES[_case]
	_enemy_slot = _enemy(c[1], Vector3(0.0, FLOOR, 0.0))
	_velocity = Vector3(0.0, 0.0, -float(c[2]))
	var e := _world.enemies
	# Only _drive moves it, and it leaves the hero alone.
	e.speed[_enemy_slot] = 0.0
	e.attack_cd[_enemy_slot] = 1.0e9
	var top := e.height_of(_enemy_slot)
	var server := _hero(c[0], Vector3(0.0, FLOOR + 0.01, e.radius_of(_enemy_slot) + 3.0))
	_world.lag_comp.sim_lag_ms = 2000.0 * LATENCY * DT
	_world.replicator.forget(1)
	if _client_world:
		_client_world.free()
	_client_world = ClientWorld.new()
	add_child(_client_world)
	_client_world.set_physics_process(false)
	_client_world.level = _world.level
	var view := EnemyView.new()
	_client_world.add_child(view)
	view.setup(false, _world.level)
	_client_world.enemy_view = view
	var client := _client_world._create_player(1, "T1", true, server.position, server.character)
	client.items = server.items.duplicate()
	client.recompute_stats()
	client.set_process(false)
	_client_world.local_player = client
	_link = {"up": [], "down": [], "top": top}
	_ticks = 0
	_rode = 0
	_worst_after = 0.0


## One tick of both sides, in real time as the game runs: the client draws enemies by the clock.
func _step_client() -> void:
	var c: Array = CLIENT_CASES[_case]
	var e := _world.enemies
	var server: Player = _world.players[1]
	var client := _client_world.local_player
	var view := _client_world.enemy_view
	_ticks += 1
	while not _link.down.is_empty() and _link.down[0][0] <= _ticks:
		(_link.down.pop_front()[1] as Callable).call()
	# Ran at from behind as it walks away, jumped onto, then no keys: whoever is on it rides.
	var gap: float = client.position.z - (view.cur[_enemy_slot][2].z if view.cur.has(_enemy_slot) else 0.0)
	var onto: bool = _ticks > 40 and client.position.y > FLOOR + _link.top - 0.1 and bool(client.motor["grounded"]) \
		and absf(gap) < 0.6
	if onto:
		_rode += 1
	var run := _ticks > 40 and _rode == 0
	# Steered at it like a player: forward or back as it lies, a jump once near.
	var steer := 0.0 if not run or absf(gap) < 0.3 else -signf(gap)
	var jump: bool = run and c[0] == "navij" and absf(gap) < 2.5 and bool(client.motor["grounded"])
	if not client.pending_state.is_empty():
		var before := client.corrections
		client._reconcile(client.pending_state)
		client.pending_state = []
		if _rode > 30 and client.corrections > before:
			_worst_after = maxf(_worst_after, client.max_correction)
		client.max_correction = 0.0
	client.seq += 1
	var frame := [client.seq, 0.0, steer, 0.0, 0.0, NetConst.BTN_JUMP if jump else 0, [],
		view.view_tick(Time.get_ticks_msec() / 1000.0)]
	client.history.append(frame)
	_link.up.append([_ticks + LATENCY, client.history.slice(maxi(client.history.size() - 3, 0))])
	client._predict(frame, DT)
	while not _link.up.is_empty() and _link.up[0][0] <= _ticks:
		server.receive_input(_link.up.pop_front()[1])
	_world._server_tick(DT)
	# The enemy walks on; the server's step does not (no speed of its own here).
	_drive(_enemy_slot, _velocity)
	e.vel[_enemy_slot] = Vector3.ZERO  # or its own step would move it on as well
	e.pos[_enemy_slot].y = FLOOR
	e._rebuild_grid()
	if _ticks % NetConst.SNAPSHOT_EVERY == 0:
		var tick := _world.tick
		_link.down.append([_ticks + LATENCY, _client_world._apply_snapshot.bind(_world.run_time, _world.difficulty,
			[server.snapshot()])])
		_world.replicator.prepare()
		for packet: PackedByteArray in _world.replicator.packets_for(1, server, tick):
			_link.down.append([_ticks + LATENCY, func() -> void: view.push(packet, tick, Time.get_ticks_msec() / 1000.0)])
	if _ticks < 480:
		return
	_check("client, %s on a walking %s: rides it (ticks on it: %d)" % [c[0], c[1], _rode], _rode > 60, true)
	_check("... the server has him there too", server.position.y > FLOOR + _link.top - 0.15, true)
	_check("... never snapped back while riding (worst correction %.2f m)" % _worst_after, _worst_after < 0.25, true)
	_begin_client()
