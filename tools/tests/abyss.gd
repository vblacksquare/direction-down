extends Node
## A level over a void (LevelGenerator.Layout.abyss), played on the Threshold: who drops is swallowed (a hero pays a
## fifth of their health, never dies of it and stands again on the deck they left, as predicted by a client too; an
## enemy dies; a boss is put back), nothing is put down or appears over the void, and nobody walks in by themselves. A
## level without a void is as it was. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/abyss.gd

const ID := "threshold"
const SEED := 11
const Site := preload("res://mods/core/threshold_site.gd")
## One-way latency, ticks (100 ms).
const LATENCY := 6
## A minute, ticks.
const MINUTE := 3600

var _world: World
var _client_world: ClientWorld
var _server: Player
var _link := {"tick": 0, "up": [], "down": []}
var _frames := 0
var _failed := 0
var _swallowed: Array = []
var _lost := {"void": 0}


func _ready() -> void:
	Settings.load_file("user://abyss_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	InputSetup.apply()
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEED)
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("player.swallowed", func(ctx: Dictionary) -> void: _swallowed.append(ctx.duplicate()))
	Hooks.on("enemy.killed", func(ctx: Dictionary) -> void:
		if ctx.tags.has("void"):
			_lost.void += 1)
	var layout := _world.level.layout
	_check("the Threshold hangs over a void", [layout.has_abyss(), _world.level.is_void(150.0, 0.0),
		_world.level.is_void(layout.spawn_rect.get_center().x, layout.spawn_rect.get_center().y)], [true, true, false])
	_clear_enemies()
	_server = _world._join_player(1, "T1", "")
	_server.stats["health_regen"] = 0.0
	_check_players()
	await _check_prediction()
	_check_enemies()
	_check_things()
	_check_nobody_walks_in()
	_check_other_levels()
	_check_past_the_edge()
	DirAccess.remove_absolute(Settings.path)
	print("[test] abyss: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_players() -> void:
	var dock := _deck_point(0.0, 152.0)
	_server.teleport(dock + Vector3(0.0, 0.3, 0.0))
	_ticks(30)
	var void_at := Vector3(60.0, 1.0, 152.0)
	_check("the spot beside the dock is void", _world.level.is_void(void_at.x, void_at.z), true)
	var full := float(_server.stats["max_health"])
	_server.hp = full
	_swallowed.clear()
	_server.teleport(void_at)
	_ticks(200)
	_check("a hero who drops is swallowed once", _swallowed.size(), 1)
	_check("... and pays a fifth of their full health", snappedf(full - _server.hp, 0.5), snappedf(full * 0.2, 0.5))
	_check("... and stands again on the deck they left", [Vector2(_server.position.x - dock.x,
		_server.position.z - dock.z).length() < 1.0, absf(_server.position.y - dock.y) < 0.5], [true, true])

	_server.hp = full * 0.01
	_server.teleport(void_at)
	_ticks(200)
	_check("at a hundredth of their health they do not die of it", [_server.alive, _server.hp > 0.0,
		_server.hp <= full * 0.02], [true, true, true])

	# One that dies in the air over the void comes back to the deck, or nobody could reach them.
	_server.hp = 0.0
	_server.alive = false
	_server.motor["grounded"] = false
	_server.teleport(void_at)
	_ticks(200)
	_check("a body does not fall for ever", [_server.position.y > -2.0, _world.level.is_void(_server.position.x,
		_server.position.z)], [true, false])
	_world.revive_player({"kind": "player", "id": 1})
	_server.hp = full


## A client walks off the north of the anchor: the server swallows it, and its prediction follows.
func _check_prediction() -> void:
	# The north side of the anchor is open to the hole: nothing stands along it.
	var edge := _deck_point(0.0, Site.ANCHOR.y - Site.ANCHOR_RADIUS + 7.0)
	_server.teleport(edge + Vector3(0.0, 0.2, 0.0))
	_server.hp = float(_server.stats["max_health"])
	var space := SubViewport.new()
	space.own_world_3d = true
	space.size = Vector2i(2, 2)
	add_child(space)
	_client_world = ClientWorld.new()
	space.add_child(_client_world)
	_client_world.set_physics_process(false)
	_client_world.level.build(_world.stages.info.seed, false, _world.stages.info)
	var client := _client_world._create_player(1, "T1", true, _server.position, _server.character)
	client.items = _server.items.duplicate()
	client.recompute_stats()
	client.mana = client.stats.max_mana
	client.set_process(false)
	_client_world.local_player = client
	client.sheet_open = true
	# North of it is nothing.
	client.yaw = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _play(60)
	_swallowed.clear()
	Input.action_press("move_forward")
	var lowest := 0.0
	for i in 600:
		await _play(1)
		lowest = minf(lowest, client.position.y)
		if not _swallowed.is_empty():
			break
	Input.action_release("move_forward")
	await _play(90)
	_check("walking off the deck is swallowed", _swallowed.size(), 1)
	_check("... the client had fallen with it", lowest < -20.0, true)
	_check("... and stands where the server has it", [client.position.distance_to(_server.position) < 0.1,
		client.position.y > -0.5, _world.level.is_void(client.position.x, client.position.z)], [true, true, false])
	var before := client.corrections
	await _play(60)
	_check("... at rest, with no corrections after", client.corrections - before, 0)
	space.queue_free()


func _check_enemies() -> void:
	_clear_enemies()
	var enemies := _world.enemies
	_server.teleport(_deck_point(0.0, 150.0) + Vector3(0.0, 0.3, 0.0))
	var void_at := Vector3(70.0, 0.0, 150.0)
	var i := enemies.spawn("golem", void_at)
	_check("an enemy called up over the void appears on a deck", _world.level.is_void(enemies.pos[i].x,
		enemies.pos[i].z), false)
	_lost.void = 0
	var kills := int(_world.counters.kills)
	enemies.pos[i] = void_at
	_ticks(240)
	_check("an enemy that drops dies and counts", [_lost.void, int(_world.counters.kills) - kills], [1, 1])

	var boss := ""
	for def: EnemyDef in Content.enemies.values():
		if def.id == "threshold_holder":
			boss = def.id
	var b := enemies.spawn(boss, _deck_point(0.0, 150.0) + Vector3(8.0, 0.0, 0.0))
	enemies.pos[b] = Vector3(70.0, -60.0, 150.0)
	_ticks(4)
	_check("a boss that drops is put back", [enemies.alive[b] == 1, enemies.pos[b].y > -5.0,
		_world.level.is_void(enemies.pos[b].x, enemies.pos[b].z)], [true, true, false])
	_clear_enemies()


func _check_things() -> void:
	var item: String = Content.items.keys()[0]
	for id: String in Content.items:
		if not Content.items[id].hidden:
			item = id
			break
	var id := _world.pickups.place(item, Vector3(70.0, 0.0, 150.0))
	var at: Vector3 = _world.pickups.list[id].pos
	_check("a thing put down over the void lands on a deck", _world.level.is_void(at.x, at.z), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var over := 0
	for i in 500:
		var p := _world.level.ground_point(rng)
		if not _world.level.layout.is_firm(p.x, p.z, 1.0):
			over += 1
	_check("no place for a chest or a camp is over the void or on its edge", over, 0)
	_server.teleport(_deck_point(0.0, 150.0) + Vector3(0.0, 0.3, 0.0))
	over = 0
	var found := 0
	for i in 300:
		var p: Variant = _world.pick_enemy_spawn_point()
		if p != null:
			found += 1
			if not _world.level.layout.is_firm(p.x, p.z, 1.0):
				over += 1
	_check("enemies appear on the decks only", [found > 200, over], [true, 0])


## Over a gap and along narrow ways: enemies make for a hero who stands where a straight line leads over the edge.
func _check_nobody_walks_in() -> void:
	_clear_enemies()
	var enemies := _world.enemies
	_world.invulnerable = true
	# The low side deck is a leap away from the dock: the straight way to it goes through nothing.
	var low: Dictionary = _deck("low")
	_server.teleport(Vector3(low.at.x, float(low.y) + 0.3, low.at.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var kinds := ["spider", "golem", "spider", "hollow_listener"]
	var near := _deck_point(0.0, 150.0)
	for i in 60:
		enemies.spawn(kinds[i % kinds.size()], near + Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(-16.0, 16.0)))
	var bridge := _deck("bridge_east")
	var mid: Vector3 = bridge.points[1]
	for i in 20:
		enemies.spawn("spider", mid + Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0)))
	_lost.void = 0
	_ticks(MINUTE)
	_check("in a minute of hunting none walks into the void", _lost.void, 0)
	var under := 0
	var there := 0
	for i in enemies.size:
		if enemies.alive[i] == 1:
			there += 1
			if enemies.pos[i].y < -10.0:
				under += 1
	_check("... and all of them are still on their way", [there >= 70, under], [true, 0])
	_world.invulnerable = false
	_clear_enemies()


func _check_other_levels() -> void:
	var level := Level.new()
	add_child(level)
	level.build(SEED, false, {"planet": ""})
	_check("another planet has no void", [level.layout.has_abyss(), level.is_void(0.0, 0.0),
		level.layout.is_firm(0.0, 0.0, 5.0)], [false, false, true])
	var n := level.layout.samples()
	var faces := 0
	for chunk: Array in Level.terrain_chunks(level.layout, false):
		faces += (chunk[2] as PackedVector3Array).size()
	_check("... its ground is whole", faces, (n - 1) * (n - 1) * 6)
	_check("... and nothing is walked out for it", level.open_spots().is_empty(), true)
	var p := Vector3(3.0, 40.0, 4.0)
	_check("... and no point of it is moved", level.firm_near(p), p)
	level.queue_free()


## A generator of a mod's with its spawn past the edge of its own map: the walk out starts inside it all the same.
func _check_past_the_edge() -> void:
	var odd := LevelGenerator.blank(6, 1)
	odd.abyss = -30.0
	odd.spawn_rect = Rect2(500.0, 500.0, 8.0, 8.0)
	_check("a spawn past the edge of the map breaks nothing", Level.walked(odd).size(), 2)


func _deck(p_name: String) -> Dictionary:
	for d: Dictionary in _world.level.layout.notes.decks:
		if d.name == p_name:
			return d
	return {}


## A point of a deck at the plan's (x, z), mirrored as the level is.
func _deck_point(x: float, z: float) -> Vector3:
	var at := Vector2(x * float(_world.level.layout.notes.mirror), z)
	return Vector3(at.x, _world.level.layout.terrain_at(at.x, at.y), at.y)


func _clear_enemies() -> void:
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			_world.enemies.kill(i)


## The server alone, `count` ticks.
func _ticks(count: int) -> void:
	for i in count:
		_world._server_tick(NetConst.PHYS_DT)


## What the server says reaches the client a LATENCY later (see solids_prediction.gd).
func _play(ticks: int) -> void:
	var client := _client_world.local_player
	for i in ticks:
		_link.tick += 1
		while not _link.down.is_empty() and _link.down[0][0] <= _link.tick:
			(_link.down.pop_front()[1] as Callable).call()
		client.client_tick(NetConst.PHYS_DT)
		for frames: Array in _client_world.wire:
			_link.up.append([_link.tick + LATENCY, frames])
		_client_world.wire.clear()
		while not _link.up.is_empty() and _link.up[0][0] <= _link.tick:
			_server.receive_input(_link.up.pop_front()[1])
		_world._server_tick(NetConst.PHYS_DT)
		if _link.tick % NetConst.SNAPSHOT_EVERY == 0:
			_link.down.append([_link.tick + LATENCY, _client_world._apply_snapshot.bind(_world.run_time,
				_world.difficulty, [_server.snapshot()])])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1


class ClientWorld extends World:
	var wire: Array = []

	func send_input(frames: Array) -> void:
		wire.append(frames.duplicate(true))

	func bot_find_enemy(_pos: Vector3) -> Variant:
		return null
