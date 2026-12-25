extends Node
## Hordes (EnemyWorld) on a real server-side World, on flat test ground: who becomes one, that the further back in the
## crowd a member is the less often it steps, that one deep in the crowd is hit, pushed, burnt, held and killed at once,
## that the coarser steps do not take the pressure off the player nor heap the crowd up in one spot, and that the same
## seed gives the same result; and that a client of ten thousand sees those around its player move. The levels of detail are made small (horde_full and so on), so that a few hundred spiders
## show what thousands do in a match.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/horde.gd

const DT := 1.0 / 30.0
## The test ground.
const AREA := Rect2(-45.0, -45.0, 90.0, 90.0)
const SPIDERS := 400
const PEER := 1

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	# Nothing that comes and goes by itself.
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_switching()
	_check_deep_is_reachable()
	_check_pressure_and_shape()
	_check_determinism()
	_check_client()
	print("[test] horde: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Fewer than the rule "enemy_horde_from" are no horde; more are, and only those further back wait their turn.
func _check_switching() -> void:
	var p := _start(true)
	var e := _world.enemies
	# What a swarm's one mind does with the same spiders is its own matter (tools/tests/swarm_mind.gd).
	_world.set_rule("enemy_flock_from", 0.0, "test")
	_crowd(30, 6.0, 30.0)
	_steps(30)
	_check("thirty spiders are no horde", e.horde_after(PEER), false)
	_check("... and every one of them steps every step", _waiting(0.0, 100.0), 0)
	_crowd(SPIDERS - 30, 6.0, 30.0)
	_steps(30)
	_check("a few hundred are a horde", e.horde_after(PEER), true)
	_check("... those at the player's side step every step", _waiting(0.0, EnemyWorld.HORDE_FRONT - 1.0), 0)
	_check("... and many of those further back wait their turn", _waiting(12.0, 100.0) > 30, true)
	var far := _furthest()
	var before := _flat_distance(far, p.position)
	_steps(30)
	_check("one deep in the crowd still comes on", _flat_distance(far, p.position) < before - 1.0, true)
	_world.set_rule("enemy_horde_from", 0.0, "test")
	_steps(30)  # who is a horde is looked at twice a second
	_check("with the rule at 0 there is no horde", e.horde_after(PEER), false)
	_check("... and everybody steps every step", _waiting(0.0, 100.0), 0)
	_world.reset_rule("enemy_horde_from", "test")
	_world.reset_rule("enemy_flock_from", "test")
	_end(p)


## Whatever is done to one deep in the crowd takes effect at the next step.
func _check_deep_is_reachable() -> void:
	var p := _start(true)
	var e := _world.enemies
	_crowd(SPIDERS, 8.0, 35.0)
	_steps(45)

	var i := _sleeper()
	_check("there is one deep in the crowd waiting its turn", i >= 0, true)
	var ray: Array = e.raycast(e.center_of(i) + Vector3(0.0, 30.0, 0.0), Vector3.DOWN, 60.0)
	_check("a shot finds it", not ray.is_empty() and ray[0] == i, true)
	var at := e.pos[i]
	var away := Vector3(at.x - p.position.x, 0.0, at.z - p.position.z).normalized()
	e.knock(i, away * 12.0)
	_steps(1)
	_check("a shove moves it at the next step", (e.pos[i] - at).dot(away) > 0.1, true)
	_check("... and it is simulated in full again", e._next_step[i] <= e._step_count, true)

	i = _sleeper()
	var burn := Effects.index_of("burn")
	var hp := e.hp[i]
	e.add_effect(i, burn, 3.0, 1, 10.0, _world.encode_ref({"kind": "player", "id": PEER}))
	_steps(30)
	_check("fire on one deep in the crowd hurts it", e.hp[i] < hp, true)

	i = _sleeper()
	at = e.pos[i]
	_check("one deep in the crowd can be held", e.hold(i, at + Vector3(0.0, 3.0, 0.0), 1.0, 0.1), true)
	_steps(6)
	_check("... and is up in the air at once", e.pos[i].y > 2.5, true)

	i = _sleeper()
	_check("... and tossed", e.toss(i, Vector3(0.0, 8.0, 0.0)), true)
	_steps(3)
	_check("... off its feet at once", e.pos[i].y > 0.3, true)

	i = _sleeper()
	var alive := e.alive_count
	var peer_ref := {"kind": "player", "id": PEER}
	Combat.deal(_world, peer_ref, {"kind": "enemy", "id": i}, 100000.0, "physical")
	_steps(1)
	_check("one deep in the crowd dies as any", [e.alive[i], e.alive_count], [0, alive - 1])

	e.clear()
	_steps(30)
	_check("with all gone nothing is counted any more", [e.horde_after(PEER), _sum(e._ranks)], [false, 0])
	_end(p)


## The coarser steps leave the player about as hard pressed, and the crowd does not end up in one spot.
func _check_pressure_and_shape() -> void:
	var full := _chase(false)
	var coarse := _chase(true)
	_check("a horde bites about as often with coarse steps deeper in (%d, %d in full)" % [coarse.bites, full.bites],
		coarse.bites >= full.bites * 0.85, true)
	_check("... as many of it are at the player (%d, %d in full)" % [coarse.near, full.near],
		coarse.near >= full.near * 0.85, true)
	_check("... no square metre holds more than a few bodies (%d, %d in full)" % [coarse.heap, full.heap],
		coarse.heap <= full.heap * 2, true)
	_check("... it is spread over the ground (%d squares, %d in full)" % [coarse.squares, full.squares],
		coarse.squares >= full.squares * 0.7, true)


## Twenty seconds of a crowd after a player who walks in a circle: {"bites", "near", "heap", "squares"}.
func _chase(coarse: bool) -> Dictionary:
	var p := _start(coarse)
	var e := _world.enemies
	_crowd(SPIDERS, 5.0, 25.0)
	var out := {"bites": 0, "near": 0, "heap": 0, "squares": 0}
	for n in 600:
		var a := n * DT * 0.3
		p.position = Vector3(cos(a), 0.0, sin(a)) * 8.0
		var attacks := e.attack_count.duplicate()
		_steps(1)
		if n < 150:
			continue
		for i in e.size:
			if e.attack_count[i] != attacks[i]:
				out.bites += 1
		if n % 30 != 0:
			continue
		var squares := {}
		for i in e.size:
			if e.alive[i] == 0:
				continue
			if _flat_distance(i, p.position) < 3.0:
				out.near += 1
			var key := Vector3i(floori(e.pos[i].x), floori(e.pos[i].y), floori(e.pos[i].z))
			squares[key] = int(squares.get(key, 0)) + 1
		for count: int in squares.values():
			out.heap = maxi(out.heap, count)
		out.squares += squares.size()
	_end(p)
	return out


func _check_determinism() -> void:
	var first := _checksum()
	_check("the same seed makes the same horde", _checksum(), first)


func _checksum() -> int:
	var p := _start(true)
	var e := _world.enemies
	_crowd(SPIDERS, 6.0, 30.0)
	var out := 0
	for n in 90:
		p.position = Vector3(cos(n * DT), 0.0, sin(n * DT)) * 6.0
		_steps(1)
		out = hash([out, e.pos, e.vel, e.hp, e.yaw])
	_end(p)
	return out


## A client of ten thousand knows them all, has those around its player where they are, loses the dead of any slot,
## and no packet to it is over the limit.
func _check_client() -> void:
	var p := _start(false)
	var e := _world.enemies
	e.horde_full = 600
	e.horde_near = 600
	e.horde_deep = 500
	_crowd(10000, 2.0, 42.0)
	_world.replicator.forget(PEER)
	var view := EnemyView.new()
	view.setup(false, _world.level)
	var tick := 0
	var most := 0
	var bytes := 0
	var moves := 0
	var dead: Array[int] = []
	var near := 0
	var near_off := 0
	var around := 0
	var around_off := 0
	var unknown := 0
	for n in 150:
		tick += NetConst.SNAPSHOT_EVERY
		_world.tick = tick
		_steps(1)
		if n == 130:
			# One near the player and one in the last part of the mask.
			dead = [e.nearest(p.position, 10.0, 1)[0], e.size - 1]
			for i in dead:
				e.kill(i)
		_world.replicator.prepare()
		for b in _world.replicator.packets_for(PEER, p, tick):
			most = maxi(most, b.size())
			if n >= 90:
				bytes += b.size()
				moves += EnemyCodec.decode(_world.level, b).moves.size()
			view.push(b, tick, tick / 60.0)
		if n < 105 or n % 5 != 4:
			continue
		# How far behind the client's newest word of each is from where it is, in nine moments: only a few are ever off, so in
		# a single one chance decides.
		unknown = 0
		for i in e.size:
			if e.alive[i] == 0:
				continue
			var c: Array = view.cur.get(i, [])
			if c.is_empty():
				unknown += 1
				continue
			var d := _flat_distance(i, p.position)
			var off: float = (c[2] as Vector3).distance_to(e.pos[i])
			if d < 8.0:
				near += 1
				near_off += int(off > 0.8)
			elif d < 15.0 and (e.pos[i] - p.position).dot(PlayerMotor.aim_dir(p.yaw, 0.0)) >= 0.0:
				around += 1
				around_off += int(off > 1.5)
	print("[measure] 10000: %d within 8 m (%d off), %d ahead within 15 m (%d off), %d unknown, %.1f KB/s, %d moves a snapshot"
		% [near, near_off, around, around_off, unknown, bytes / 60.0 * 30.0 / 1024.0, moves / 60])
	_check("a client of 10000 knows nearly all of them", unknown < 100, true)
	_check("... has those within 8 m where they are (%d of %d off)" % [near_off, near], near_off <= near * 0.02, true)
	_check("... and those ahead within 15 m nearly so (%d of %d off)" % [around_off, around], around_off <= around * 0.05, true)
	_check("... no packet is over the limit (%d)" % most, most <= EnemyReplicator.MAX_PACKET, true)
	_check("... and the dead are gone, in any part of the mask", [view.cur.has(dead[0]), view.cur.has(dead[1])],
		[false, false])
	view.free()
	_end(p)


# --- Helpers -----------------------------------------------------------------------------------------

## A world as new with a player in the middle of flat ground. coarse: with levels of detail a few hundred reach.
func _start(coarse: bool) -> Player:
	seed(1)
	_world.rng.seed = 1
	_box(AREA, 0.0)
	var old := _world.enemies
	_world.enemies = EnemyWorld.new(_world)
	old.clear()
	var e := _world.enemies
	if coarse:
		e.horde_full = 40
		e.horde_near = 40
		e.horde_deep = 40
		e.horde_live = 40
	else:
		e.horde_full = 100000
		e.horde_near = 100000
		e.horde_deep = 100000
	var p := _world._create_player(PEER, "T", false, Vector3.ZERO)
	p.position = Vector3.ZERO
	p.hp = p.stats.max_health
	return p


func _end(p: Player) -> void:
	_world.enemies.clear()
	_world.players.erase(p.peer_id)
	p.free()


## `n` spiders between `from` and `to` metres from the middle.
func _crowd(n: int, from: float, to: float) -> void:
	for k in n:
		var a := k * 2.39996
		var r := sqrt(lerpf(from * from, to * to, fposmod(k * 0.618034, 1.0)))
		_world.enemies.spawn("spider", Vector3(cos(a) * r, 0.0, sin(a) * r), {}, 1.0)


func _steps(n: int) -> void:
	for k in n:
		_world.enemies.step(DT)


func _flat_distance(i: int, at: Vector3) -> float:
	var p := _world.enemies.pos[i]
	return Vector2(p.x - at.x, p.z - at.z).length()


## How many enemies between `from` and `to` metres from the player are not due at the next step.
func _waiting(from: float, to: float) -> int:
	var e := _world.enemies
	var out := 0
	for i in e.size:
		if e.alive[i] == 1:
			var d := _flat_distance(i, (_world.players[PEER] as Player).position)
			if d >= from and d < to and e._next_step[i] > e._step_count + 1:
				out += 1
	return out


func _furthest() -> int:
	var e := _world.enemies
	var best := -1
	var far := 0.0
	for i in e.size:
		if e.alive[i] == 1:
			var d := _flat_distance(i, (_world.players[PEER] as Player).position)
			if d > far:
				far = d
				best = i
	return best


## The furthest ordinary spider that is not due at the next step, -1 for none.
func _sleeper() -> int:
	var e := _world.enemies
	var best := -1
	var far := 0.0
	for i in e.size:
		if e.alive[i] == 0 or e._next_step[i] <= e._step_count + 1 or e.fx_mask[i] != 0 or e.hold_time[i] > 0.0 \
				or e.tossed[i] != 0 or e.shoved[i] > 0.0:
			continue
		var d := _flat_distance(i, (_world.players[PEER] as Player).position)
		if d > far:
			far = d
			best = i
	return best


func _sum(values: PackedInt32Array) -> int:
	var out := 0
	for v in values:
		out += v
	return out


## Sets the ground under `area` (x, z) to `top`.
func _box(area: Rect2, top: float) -> void:
	var level := _world.level
	var z := area.position.y + Level.HCELL * 0.5
	while z < area.end.y:
		var x := area.position.x + Level.HCELL * 0.5
		while x < area.end.x:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = top
			x += Level.HCELL
		z += Level.HCELL


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
