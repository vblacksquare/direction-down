extends Node
## The server's additional cores (ServerCores): work is shared out whole, the enemies step, the clients get the same bytes
## and the shots fly the same ways on one core and on several, and more are only kept where they help. Exits with code 1 if a check
## fails.
##
## Usage: tools/tests/run_all.sh server_cores

const DT := 1.0 / 30.0
const PEERS := [1, 2, 3, 4, 5]

var _world: World
var _failed := 0
var _kept: Array = []


## Many shares, one after another from the last to the first.
class Backwards:
	extends ServerCores

	func hands() -> int:
		return 40

	func split(count: int, work: Callable) -> void:
		for k in range(39, -1, -1):
			work.call(count * k / 40, count * (k + 1) / 40, k)


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	_run()


func _run() -> void:
	_check_split()
	_check_allowed()
	_check_trials()
	for k in PEERS.size():
		var p := _world._join_player(PEERS[k], "P%d" % k, "")
		p.set_physics_process(false)
		p.position = _ground(Vector3(k * 14.0 - 28.0, 0.0, k * 5.0))
		p.yaw = k * 1.3
	_check_steps()
	_check_packets("an ordinary match", 400)
	_check_shots()
	_check_packets("a big crowd", EnemyReplicator.SLICE_FROM + 300)
	_check_mods()
	_world.cores.stop()
	print("[test] server_cores: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_split() -> void:
	var cores := ServerCores.new()
	cores.most = 6
	for count: int in [1, 2, 6]:
		cores.take(count)
		for size: int in [0, 1, 5, 6, 1000]:
			var done := PackedInt32Array()
			done.resize(size)
			var threads: Array = []
			threads.resize(cores.hands())
			cores.split(size, func(from: int, to: int, hand: int) -> void:
				threads[hand] = OS.get_thread_caller_id()
				for i in range(from, to):
					done[i] += 1)
			_check("%d on %d cores: each once" % [size, count], done.count(1), size)
			var used := {}
			for id: Variant in threads:
				if id != null:
					used[id] = true
			_check("... each share on a thread of its own", used.size(), mini(size, count))
	cores.stop()
	_check("no threads are left", cores._hands.size(), 0)


func _check_allowed() -> void:
	var got := []
	for have: int in [1, 2, 4, 6, 32]:
		got.append([ServerCores.allowed(0, false, have), ServerCores.allowed(0, true, have)])
	_check("cores of a dedicated and of a player's own server", got, [[1, 1], [2, 1], [3, 1], [5, 2], [8, 8]])
	_check("the setting has the last word, up to what there is", [ServerCores.allowed(1, false, 16),
		ServerCores.allowed(4, false, 16), ServerCores.allowed(12, false, 16), ServerCores.allowed(12, true, 4)], [1, 4, 12, 4])


## The machine is made up: `spent` says how long the shared work takes on so many cores, microseconds.
func _play(cores: ServerCores, tick_ms: float, spent: Callable, seconds: int) -> void:
	for n in seconds * ServerCores.WINDOW:
		cores._spent = int(spent.call(cores._now))
		cores.record(int(tick_ms * 1000.0))


func _check_trials() -> void:
	var free := func(n: int) -> float: return 8000.0 / n
	var busy := func(_n: int) -> float: return 8000.0
	var four := func(n: int) -> float: return 8000.0 / mini(n, 4)
	# A container that shows eight cores and is stopped once it has used the time of two.
	var two := func(n: int) -> float: return 8000.0 / n if n <= 2 else 16000.0
	var patience := ServerCores.PATIENCE + 5
	var cores := ServerCores.new()
	cores.most = 8
	_play(cores, 3.0, free, 5)
	_check("a short tick stays on one core", cores.cores, 1)
	_play(cores, 6.0, free, 1)
	_check("a long one tries more", [cores.cores, cores.hopeful()], [1, true])
	_play(cores, 6.0, free, 1)
	_check("... and takes all when all help", [cores.cores, cores.hopeful()], [8, false])
	_play(cores, 6.0, free, patience)
	_check("... for as long as they do", cores.cores, 8)
	_play(cores, 6.0, four, patience)
	_check("no more are kept than help", cores.cores, 4)
	_play(cores, 1.0, free, 20)
	_check("room again gives them back", [cores.cores, cores._hands.size()], [1, 0])
	_play(cores, 6.0, free, 2)
	_check("the next load takes them at once", cores.cores, 8)
	_play(cores, 6.0, busy, patience)
	_check("when others need the processor they are given back", cores.cores, 1)
	_play(cores, 6.0, free, patience)
	_check("... and taken again when it is free", cores.cores, 8)
	cores.stop()

	cores = ServerCores.new()
	cores.most = 8
	_play(cores, 20.0, busy, 5)
	_check("where more cores do not help it stays on one", [cores.cores, cores.hopeful()], [1, false])
	_play(cores, 20.0, two, patience)
	_check("where two help and eight do not it takes two", cores.cores, 2)
	cores.stop()

	# While more are being tried the match keeps what it has; after that it eases off as before.
	var load_control := LoadControl.new(_world)
	_world.cores.most = 4
	for n in ServerCores.WINDOW * 3:
		_world.cores._spent = 8000
		_world.cores.record(20000)
		load_control.record(20000)
	_check("nothing is taken from the match during the trial", load_control.level, 0 if _world.cores.hopeful() else 1)
	for n in ServerCores.WINDOW:
		_world.cores._spent = 8000
		_world.cores.record(20000)
		load_control.record(20000)
	_check("... and it eases off once they did not help", [_world.cores.cores, load_control.level > 0], [1, true])
	load_control.set_budget(0.0)


## A crowd of every kind, with effects on many, after players who walk about: step by step the same on any number of
## cores, and by the calls that a mod may change (ServerCores.changed).
func _check_steps() -> void:
	_world.cores.most = 8
	var one := _march(1, false)
	_check("a crowd steps the same each time", _march(1, false) == one, true)
	_check("... on four cores", _march(4, false) == one, true)
	_check("... and on eight", _march(8, false) == one, true)
	# By calls a behaviour is asked as its enemy's turn comes, when those before it have moved; on any core, before all of
	# them. A herald keeps behind a bulwark, an imp behind a thicket and a cockerel crows when it has company, and so they
	# see the difference: this crowd has none of those to look at.
	var watched := ["army_bulwark", "roots_shaggy", "fields_cockerel"]
	_check("... and by calls", _march(1, true, watched) == _march(1, false, watched), true)
	_world.cores.changed = false
	# Threads that are nearly always done in the same order would hide it if one looked at what another writes.
	var cores := _world.cores
	_world.cores = Backwards.new()
	_check("... and with the last share done first", _march(1, false) == one, true)
	_world.cores = cores
	_world.cores.take(1)

	var e := _world.enemies
	var targets := _world.alive_player_targets()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var wrong := 0
	var looked := [0, 0]
	for round in 5:
		for i in e.size:
			e.look_at[i] = 0
			e._next_step[i] = 0
			e.pos[i] = _ground(Vector3(rng.randf_range(-70.0, 70.0), 0.0, rng.randf_range(-70.0, 70.0)))
		e.thoughts.fit(e.size)
		var thinker := EnemyThinker.new()
		e._thinkers[0] = thinker
		var peers := PackedInt32Array()
		var places := PackedVector3Array()
		for t: Array in targets:
			peers.append(t[0])
			places.append(t[1])
		thinker.take(e, DT, 0, 1, peers, places)
		for i in e.size:
			if e.alive[i] == 0:
				continue
			var nearest: Array = targets[0]
			for t: Array in targets:
				if e.pos[i].distance_squared_to(t[1]) < e.pos[i].distance_squared_to(nearest[1]):
					nearest = t
			var blocked := thinker._blocked(e.etype[i], e.pos[i], nearest[1])
			looked[int(blocked)] += 1
			wrong += int(blocked != e.nav.blocked(e.defs[e.etype[i]], e.pos[i], nearest[1]))
	_check("thinkers look down many ways, open and not (%d and %d)" % looked, looked.min() >= 10, true)
	_check("... and find what the path field would say", wrong, 0)
	e.clear()


## What each step of the same crowd left behind, a crowd of every enemy but those `without`.
func _march(cores: int, by_call: bool, without: Array = []) -> Array:
	_world.projectiles.clear()
	_world.enemies = EnemyWorld.new(_world)
	_world.rng.seed = 5
	_world.cores.changed = by_call
	_world.cores.take(cores)
	var e := _world.enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ids := Content.enemies.keys().filter(func(id: String) -> bool: return id not in without)
	ids.sort()
	var effects := Effects.defs().size()
	for n in 360:
		var slot := e.spawn(ids[n % ids.size()] if n % 3 == 0 else ["spider", "coast_hopper", "army_herald"][n % 3],
			_ground(Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(-15.0, 20.0))), {}, 1.0)
		if n % 6 != 0:
			e.appearing[slot] = 0.0
		if n % 2 == 0:
			e.add_effect(slot, n / 2 % effects, rng.randf_range(0.1, 3.0), 1, 1.0, 0)
		if n % 41 == 0:
			_world.set_body({"kind": "enemy", "id": slot}, {"size": 1.8})
	var out := []
	for n in 90:
		for k in PEERS.size():
			var p: Player = _world.players[PEERS[k]]
			p.position = _ground(Vector3(k * 5.0 - 10.0 + n * 0.1, 0.0, k * 3.0 - n * 0.05))
		if n % 20 == 10:
			for i in range(0, e.size, 9):
				e.knock(i, Vector3(4.0, 3.0, -2.0))
		# As a mod may that remembers where everybody was: the next write to an array makes it a new one.
		_kept = EnemyMover.written(e) + EnemyThinker.written(e)
		for k in _kept.size():
			_kept[k] = _kept[k].duplicate()
		for share in NetConst.ENEMY_TICK_EVERY:
			e.step(DT, share)
		out.append(hash([e.alive, e.pos, e.vel, e.yaw, e.hp, e.carrier, e.follow, e.fx_mask, e.fx_time, e.fx_dot_timer]))
	return out


## Snapshots of a moving crowd, each made on one core and on four from the same state.
func _check_packets(what: String, enemies: int) -> void:
	var e := _world.enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ids := Content.enemies.keys()
	ids.sort()
	for n in enemies * 21 / 20:
		var slot := e.spawn(ids[n % ids.size()], _ground(Vector3(rng.randf_range(-60.0, 60.0), 0.0,
			rng.randf_range(-60.0, 60.0))), {}, 1.0)
		if slot % 13 == 0:
			_world.set_body({"kind": "enemy", "id": slot}, {"size": 1.7, "time": 0.5})
		if slot % 5 != 0:
			e.appearing[slot] = 0.0
		if n % 21 == 0:
			e.kill(slot)
	var replicator := _world.replicator
	var viewers := PEERS.map(func(peer: int) -> Player: return _world.players[peer])
	var differ := 0
	var bytes := 0
	_world.cores.most = 4
	for n in 12:
		for i in e.size:
			if (i + n) % 3 == 0:
				e.pos[i] += Vector3(rng.randf_range(-0.4, 0.4), 0.0 if i % 4 else 0.5, rng.randf_range(-0.4, 0.4))
				e.yaw[i] += 0.2
			if (i + n) % 29 == 0:
				e.hp[i] *= 0.9
		var before := replicator._clients.duplicate(true)
		var snapshot := replicator._snapshot
		_world.cores.take(1)
		replicator.prepare()
		var one := replicator.packets_for_all(PEERS, viewers, 100 + n * 2)
		var kept := replicator._clients
		replicator._clients = before
		replicator._snapshot = snapshot
		_world.cores.take(4)
		replicator.prepare()
		var four := replicator.packets_for_all(PEERS, viewers, 100 + n * 2)
		differ += int(one != four) + int(kept != replicator._clients)
		for list: Array in one:
			for packet: PackedByteArray in list:
				bytes += packet.size()
	_check("%s: enough is sent to tell" % what, bytes > 12 * PEERS.size() * 500, true)
	_check("%s: the same packets on one core and on four" % what, differ, 0)
	# What encode_slots writes out is what encode_record says.
	if e.alive_count <= EnemyReplicator.SLICE_FROM:
		var wrong := 0
		for i in e.size:
			if e.alive[i] == 1:
				wrong += int(replicator._records[i] != EnemyCodec.encode_record(_world.level, i, e.gen[i], e.etype[i], e.pos[i],
					e.yaw[i], e.hp[i] / maxf(e.max_hp[i], 0.001), e.attack_count[i], e.elite[i], e.size_code[i], e.time_code[i],
					e.appearing[i] > 0.0))
		_check("%s: every record as encode_record makes it" % what, wrong, 0)


## Every shot looked at ahead: one said to fly on meets nothing on the way step by step either, and gets to the same place.
func _check_shots() -> void:
	var shots := _world.projectiles
	var e := _world.enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_world.cores.take(4)
	var targets := _world.alive_player_targets()
	var free := 0
	var stopped := 0
	var wrong := 0
	for round in 30:
		shots.clear()
		for n in 60:
			var by := {"kind": "player", "id": PEERS[n % PEERS.size()]} if n % 2 == 0 else {"kind": "enemy", "id": _living(n * 7)}
			var from := _ground(Vector3(rng.randf_range(-50.0, 50.0), 0.0, rng.randf_range(-50.0, 50.0))) \
				+ Vector3(0.0, rng.randf_range(0.2, 4.0), 0.0)
			if n % 3 == 0:
				from = (_world.players[PEERS[n % PEERS.size()]] as Player).position + Vector3(rng.randf_range(-1.5, 1.5), 1.0, 0.0)
			shots.spawn(shots.defs[n % shots.defs.size()].id, by, from, Vector3(rng.randf_range(-1.0, 1.0),
				rng.randf_range(-0.3, 0.3), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(5.0, 60.0), 1.0)
		shots._indexed = -1
		shots.ahead.look(DT, targets)
		for i in shots.count:
			var said := shots.ahead.flies_on(i)
			var at := shots.ahead.at
			var velocity := shots.ahead.velocity
			var p := shots.pos[i]
			var v := shots.vel[i]
			var met := false
			var steps := maxi(1, ceili(v.length() * DT / ProjectileWorld.SUBSTEP))
			for s in steps:
				var m := ProjectileMotion.advance(p, v, shots.gravity[i], DT / steps)
				p = m[0]
				v = m[1]
				if not shots._body_at(i, p, shots.defs[shots.ptype[i]].radius * shots.scale[i], targets).is_empty() \
						or ProjectileMotion.blocked(_world.level, p):
					met = true
					break
			free += int(said)
			stopped += int(met)
			wrong += int(said and (met or at != p or velocity != v))
	_check("many shots fly on and many meet something", [free > 200, stopped > 200], [true, true])
	_check("none that is said to fly on would have met anything", wrong, 0)

	shots.clear()
	for n in ProjectileAhead.FROM * 2:
		shots.spawn(shots.defs[0].id, {"kind": "player", "id": 1}, Vector3(n * 2.0, 60.0, 0.0), Vector3.UP, 1.0)
	shots._indexed = -1
	shots.ahead.look(DT, targets)
	_check("up in the air the way is free", shots.ahead.flies_on(0), true)
	shots.vel[0] = Vector3.DOWN
	_check("... not for one that was turned since", shots.ahead.flies_on(0), false)
	e.spawn(e.defs[0].id, Vector3(0.0, 60.0, 0.0), {}, 1.0)
	_check("... nor for any once somebody has appeared", shots.ahead.flies_on(1), false)
	shots.clear()


## A mod's code may not run on other threads.
func _check_mods() -> void:
	_check("no mod changes what is shared", ServerCores.changed_by_mod(), "")
	var path := "res://src/shared/enemy_codec.gd"
	ModPatches.applied[path] = {"decode": ["some_mod"]}
	_check("... nor does a patch of something else there", ServerCores.changed_by_mod(), "")
	ModPatches.applied[path] = {"encode_record": ["some_mod"]}
	_world.cores.take(4)
	_world.cores.set_wish(4)
	_check("with a patch of it the server stays on one core", [_world.cores.most, _world.cores.cores], [1, 1])
	_world.cores.set_wish(1)
	_check("... and calls it for every record", _world.cores.changed, true)
	ModPatches.applied.erase(path)
	_world.cores.set_wish(1)
	var e := _world.enemies
	_check("the records are the same by calls", EnemyCodec.encode_slots(e, _world.level, 0, e.size, true),
		EnemyCodec.encode_slots(e, _world.level, 0, e.size, _world.cores.changed))


func _living(n: int) -> int:
	var e := _world.enemies
	for k in e.size:
		if e.alive[(n + k) % e.size] == 1:
			return (n + k) % e.size
	return 0


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _world.level.height_at(p.x, p.z), p.z)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] server_cores FAILED: %s: got %s, want %s" % [what, str(got).left(300), str(want).left(300)])
