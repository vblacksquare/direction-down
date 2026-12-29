extends Node
## Shared by the profiles in this folder: a server World with a fixed seed, two players that walk in circles and
## shoot, and N enemies kept alive by the director. It is ticked by hand, so two runs of the same code do exactly
## the same work and end in the same state (the checksum): a change that must not alter the game is checked by it.

const DT := 1.0 / 30.0

var _world: World
var _frames := 0
var _tick := 0
var _starts: Array[Vector3] = []
var _times: Dictionary = {}  # section -> microseconds
var _counted := false
## The players' peer ids: --players=N (2 by default).
var peers: Array = range(1, arg("players", 2) + 1)


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	var planet := Net.arg("planet", "")
	if planet != "":
		Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = planet)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.invulnerable = true
	# --cores=N: on so many from the start (ServerCores), where a server would come to them by itself.
	if arg("cores", 1) > 1:
		_world.cores.set_wish(arg("cores", 1))
		_world.cores.take(arg("cores", 1))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	pass


static func arg(name: String, fallback: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return int(a.get_slice("=", 1))
	return fallback


## --modifiers=a,b: the run is played with these ("mindless": enemies without their heads).
func _setup_match(enemies: int) -> void:
	seed(12345)
	RunOptions.select({"difficulty": "calm", "modifiers": Array(Net.arg("modifiers", "").split(",", false))})
	for peer: int in peers:
		var p := _world._join_player(peer, "P%d" % peer, "")
		p.set_process(false)
		p.set_physics_process(false)
		_starts.append(p.position)
		_world.ready_peers[peer] = true  # nobody listening: nothing is sent, but events are kept
	_world.difficulty = 3.0  # enemies with items: elites and telegraphed attacks too
	_world.director.bench_enemies = enemies
	_world.director.max_enemies = enemies
	# --coast=1: on the second planet, with its tide and its boss's land. --items=N: N of every item on each player, so
	# that what items set off is paid for too.
	if arg("coast", 0) > 0:
		_world.stages.info = _world.stages.choose("next", {"planet": "ashen_coast", "stage": 1})
		_world.enter_level(_world.stages.info)
		_starts.clear()
		for peer: int in peers:
			_starts.append((_world.players[peer] as Player).position)
	if arg("items", 0) > 0:
		for peer: int in peers:
			for id: String in Content.items:
				_world.give_item(_world.players[peer], id, arg("items", 0))
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})


func _time(section: String, started: int) -> void:
	if _counted:
		_times[section] = int(_times.get(section, 0)) + Time.get_ticks_usec() - started


func _move_players() -> void:
	for k in peers.size():
		var p: Player = _world.players[peers[k]]
		var a := _tick * DT * 0.45 + k * PI
		var at := _starts[k] + Vector3(cos(a), 0.0, sin(a)) * (9.0 + 3.0 * k)
		at.y = _world.level.height_at(at.x, at.z)
		p.position = at
		p.yaw = a
		p.alive = true


## Player shots and effects on the enemies, so that both cost what they do in a fight.
func _fight(projectile: String) -> void:
	var e := _world.enemies
	if e.size == 0:
		return
	for k in peers.size():
		if (_tick + k * 2) % 4 == 0:
			var p: Player = _world.players[peers[k]]
			var from := p.position + Vector3(0.0, 1.4, 0.0)
			var at := (_tick * 7 + k * 131) % e.size
			if e.alive[at] == 1:
				_world.projectiles.spawn(projectile, {"kind": "player", "id": peers[k]}, from,
					(e.center_of(at) - from).normalized() * 30.0, 25.0)
	var effects := Effects.defs()
	# About a quarter of 300 under some effect at a time.
	var i := (_tick * 13) % e.size
	if e.alive[i] == 1:
		e.add_effect(i, _tick % effects.size(), 2.5, 1, 3.0,
			_world.encode_ref({"kind": "player", "id": peers[_tick % peers.size()]}))


func _player_projectile() -> String:
	var ids := Content.projectiles.keys()
	ids.sort()
	for id: String in ids:
		var def: ProjectileDef = Content.projectiles[id]
		if def.gravity <= 0.0 and not def.comes_back:
			return id
	return ids[0]


## One enemy tick of the server, as World._server_tick does it, players aside.
func _step_world(projectile: String) -> void:
	_tick += 1
	_world.tick = _tick * NetConst.ENEMY_TICK_EVERY
	_world.run_time += DT
	_move_players()
	_fight(projectile)
	var t := Time.get_ticks_usec()
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
	_time("run.tick hooks", t)
	t = Time.get_ticks_usec()
	_world.enemies.step(DT)
	_time("enemies.step", t)
	t = Time.get_ticks_usec()
	_world.enemy_attacks.step(DT)
	_time("enemy_attacks.step", t)
	t = Time.get_ticks_usec()
	_world.enemy_roles.step(DT)
	_time("enemy_roles.step", t)
	t = Time.get_ticks_usec()
	_world.barrier_pulse.step(DT)
	_time("barrier_pulse.step", t)
	t = Time.get_ticks_usec()
	_world.lag_comp.record(_world.tick)
	_time("lag_comp.record", t)
	t = Time.get_ticks_usec()
	_world.projectiles.step(DT)
	_world.thrown.step(DT)
	_time("projectiles+thrown", t)
	t = Time.get_ticks_usec()
	_world.director.step(DT)
	_time("director.step", t)
	t = Time.get_ticks_usec()
	_world.camps.step(DT)
	_time("camps.step", t)


## What a snapshot of this tick sends, as World._broadcast_snapshot does: {peer: [enemy packets]} and the events.
func _snapshot() -> Array:
	var t := Time.get_ticks_usec()
	_world.replicator.prepare()
	_time("replicator.prepare", t)
	if _tick % 3 == 0:
		t = Time.get_ticks_usec()
		_world.events.append_array(_world.enemies.effect_changes())
		_time("effect_events", t)
		t = Time.get_ticks_usec()
		_world.events.append_array(_world.enemies.health_events())
		_time("health_events", t)
	var packets := {}
	t = Time.get_ticks_usec()
	var sent := _world.replicator.packets_for_all(peers, peers.map(func(peer: int) -> Player: return _world.players[peer]), _world.tick)
	for k in peers.size():
		packets[peers[k]] = sent[k]
	_time("replicator.packets_for", t)
	t = Time.get_ticks_usec()
	var events := PacketSplit.by_size(_world.events, World.EVENTS_PER_PACKET)
	_time("events split", t)
	_world.events = []
	return [packets, events]
