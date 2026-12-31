extends Node
## Dials (Dials) and single bodies (World.set_body, the stats size_pct and time_pct) on a real server-side World: how the
## sources multiply, what size and time do to hits, reach, moves and attacks, what clients are sent, and the rest of the
## dials. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/dials.gd

const DT := 1.0 / 30.0

var _world: World
var _player: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# The sums checked here are the plain ones.
	Dials.set_rule("gold_pay_start", 1.0, "console")
	# Ticked by hand.
	_world.set_physics_process(false)
	_player = _world._join_player(1, "Anna", "")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_layers, _check_modes, _check_codec, _check_enemy_size, _check_enemy_time, _check_player_size,
			_check_player_time, _check_projectiles, _check_attacks, _check_numbers, _check_view]:
		_reset()
		check.call()
	_reset()
	print("[test] dials: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _reset() -> void:
	Dials.restore()
	_world.enemies.clear()
	_world.projectiles.clear()
	_world.set_body(_me(), {"size": 1.0, "time": 1.0})
	_world.enemies_frozen = false
	_world._dials_changed()


func _me() -> Dictionary:
	return {"kind": "player", "id": 1}


## An enemy `at` metres from the player, along -Z.
func _enemy(id: String, away: float) -> int:
	return _world.enemies.spawn(id, _player.position + Vector3(0.0, 0.0, -away), {}, 1.0)


func _check_layers() -> void:
	_check("untouched", Dials.of("enemy_size"), 1.0)
	_world.set_dial("enemy_size", 2.0, "a")
	_world.set_dial("enemy_size", 1.5, "b")
	_check("two sources multiply", Dials.of("enemy_size"), 3.0)
	_world.set_dial("enemy_size", 1.0, "a")
	_check("... and one goes without the other", Dials.of("enemy_size"), 1.5)
	_world.set_dial("enemy_size", 100.0, "a")
	_check("within the limits", Dials.of("enemy_size"), 5.0)
	Dials.set_value("gold", 3.0, "console")
	Dials.new_run()
	_check("a new run keeps only the console's", [Dials.of("enemy_size"), Dials.of("gold")], [1.0, 3.0])
	var state: Dictionary = bytes_to_var(var_to_bytes(Dials.state()))
	Dials.restore()
	Dials.take_state(state)
	_check("a client takes the server's", Dials.of("gold"), 3.0)
	Dials.set_all({"gold": 7.0}, "mode")
	_check("... and keeps to them", Dials.of("gold"), 3.0)
	Dials.restore()
	Dials.set_value("time", 2.0, "console")
	_check("the match's time", Engine.time_scale, 2.0)
	Dials.restore()
	_check("... and back", Engine.time_scale, 1.0)


func _check_modes() -> void:
	Content.register_mode(GameModeDef.new({"id": "t_giants", "dials": {"enemy_size": 3.0}}, "test"))
	GameModeDef.select("t_giants")
	_check("a mode's dials", Dials.of("enemy_size"), 3.0)
	GameModeDef.select(GameModeDef.STORY)
	_check("... go with it", Dials.of("enemy_size"), 1.0)
	Content.modes.erase("t_giants")


func _check_codec() -> void:
	var plain := EnemyCodec.encode_record(_world.level, 5, 1, 2, Vector3(1, 0, 1), 0.0, 1.0, 0)
	var odd := EnemyCodec.encode_record(_world.level, 5, 1, 2, Vector3(1, 0, 1), 0.0, 1.0, 0, 3, EnemyCodec.code(2.0),
		EnemyCodec.code(0.5))
	_check("an ordinary record is as short as ever", odd.size() - plain.size(), 3)
	_check("exact at 1", EnemyCodec.fit(1.0), 1.0)
	_check("close elsewhere", absf(EnemyCodec.fit(1.37) / 1.37 - 1.0) < 0.012, true)
	_check("time can stand still", EnemyCodec.fit(0.0), 0.0)


func _check_enemy_size() -> void:
	var e := _world.enemies
	var i := _enemy("spider", 6.0)
	var def := e.defs[e.etype[i]]
	_check("as its type", [e.radius_of(i), e.height_of(i)], [def.radius, def.height])
	var beside := e.center_of(i) + Vector3(def.radius * 1.8, 0.0, 5.0)
	_check("a shot beside it misses", e.raycast(beside, Vector3.FORWARD, 20.0).is_empty(), true)
	_world.set_body({"kind": "enemy", "id": i}, {"size": 2.0})
	_check("twice as big", e.radius_of(i), def.radius * 2.0, 0.001)
	beside.y = e.center_of(i).y
	_check("... the shot hits", e.raycast(beside, Vector3.FORWARD, 20.0).is_empty(), false)
	_check("... it reaches farther", e.attack_range_of(i), def.attack_range * 2.0, 0.001)
	_world.set_dial("enemy_size", 1.5)
	_world._dials_changed()
	_check("the dial on top", e.scale_of(i), 3.0, 0.001)
	e.kill(i)
	i = _enemy("spider", 6.0)
	_check("the slot's next enemy is an ordinary one", e.scale_of(i), 1.5, 0.001)


## Metres walked in a second and health regained under the same conditions.
func _walked(time: float) -> float:
	var e := _world.enemies
	e.clear()
	var i := _enemy("spider", 14.0)
	_world.set_body({"kind": "enemy", "id": i}, {"time": time})
	var from := e.pos[i]
	for k in 30:
		e.step(DT)
	return Vector2(e.pos[i].x - from.x, e.pos[i].z - from.z).length()


func _check_enemy_time() -> void:
	var usual := _walked(1.0)
	_check("it walks", usual > 1.0, true)
	_check("half the time, about half the way", _walked(0.5) / usual < 0.65, true)
	_check("no time, no way", _walked(0.0), 0.0)
	_world.set_dial("enemy_time", 0.0)
	_world._dials_changed()
	_check("the dial stops everybody", _walked(1.0), 0.0)


func _check_player_size() -> void:
	_player._simulate(_frame(), 1.0 / 60.0)
	_check("ordinary", [_player.size_scale(), is_equal_approx(_player._capsule.height, 1.8)], [1.0, true])
	_world.set_body(_me(), {"size": 2.0})
	_player._simulate(_frame(), 1.0 / 60.0)
	_check("twice as tall", _player._capsule.height, 3.6, 0.001)
	_check("... aims from twice as high", _world.ref_aim(_me()).origin.y - _player.position.y, 3.2, 0.001)
	_player.stat_overrides = {"size_pct": 50.0}
	_player.recompute_stats()
	_check("the stat multiplies", _player.size_scale(), 3.0, 0.04)
	_player.stat_overrides = {}
	_player.recompute_stats()
	var kept := _player.save_state()
	_world.set_body(_me(), {"size": 1.0})
	_player.restore_state(kept)
	_check("comes back as big as they left", _player.own_size, 2.0)


## An input frame: standing, or running ahead.
func _frame(ahead: bool = false) -> Array:
	return [0, 0.0, -1.0 if ahead else 0.0, 0.0, 0.0, 0, [], 0]


func _ran(time: float) -> float:
	_world.set_body(_me(), {"time": time})
	_player.teleport(_world.level.player_spawn_point(_world.rng))
	_player.velocity = Vector3.ZERO
	var from := _player.position
	for k in 30:
		_player._simulate(_frame(true), 1.0 / 60.0)
	return Vector2(_player.position.x - from.x, _player.position.z - from.z).length()


func _check_player_time() -> void:
	_world.rng.seed = 5
	var usual := _ran(1.0)
	_world.rng.seed = 5
	var slow := _ran(0.5)
	_check("runs", usual > 0.5, true)
	_check("slower time, a shorter way", slow < usual * 0.65 and slow > 0.0, true)
	_world.set_body(_me(), {"time": 0.0})
	_check("a player is never quite stopped", _player.time_rate() > 0.05, true)


func _check_projectiles() -> void:
	Content.register_projectile(ProjectileDef.new({"id": "t_dial", "speed": 20.0, "life": 5.0, "gravity": 10.0}, "test"))
	_world.projectiles = ProjectileWorld.new(_world)
	var ps := _world.projectiles
	_world.set_dial("projectile_time", 0.5)
	_world.set_dial("gravity", 0.5)
	_world.set_dial("projectile_size", 2.0)
	var high := _player.position + Vector3(0.0, 60.0, 0.0)
	ps.spawn("t_dial", _me(), high, Vector3(20.0, 0.0, 0.0), 1.0)
	_check("lighter and bigger", [ps.gravity[0], ps.scale[0]], [5.0, 2.0])
	ps.step(DT)
	_check("half as fast", ps.pos[0].x - high.x, 20.0 * DT * 0.5, 0.01)
	var grow := func(ctx: Dictionary) -> void: ctx.size = 4.0
	Hooks.on("projectile.launch", grow)
	ps.spawn("t_dial", _me(), high, Vector3(20.0, 0.0, 0.0), 1.0)
	Hooks.off("projectile.launch", grow)
	_check("one shot by a hook", ps.scale[1], 4.0)
	Content.projectiles.erase("t_dial")


func _check_attacks() -> void:
	var id := ""
	for def: EnemyAttackDef in Content.enemy_attacks.values():
		if def.shape == "circle" and def.at != "players" and def.grows:
			id = def.id
	if id == "":
		_api_attack()
		id = "t_ring"
	var def: EnemyAttackDef = Content.enemy_attacks[id]
	var i := _enemy("spider", 4.0)
	_world.set_body({"kind": "enemy", "id": i}, {"size": 2.0, "time": 0.5})
	_world.enemy_attacks.casts.clear()
	_world.enemy_attacks.cast(def, i, _world.enemies.pos[i])
	var c: Dictionary = _world.enemy_attacks.casts[0]
	_check("the blow is as big as the body", float(c.telegraph.radius), def.radius * 2.0, 0.001)
	_world.enemy_attacks._step_casts(0.1)
	_check("... and comes in its time", float(c.time), def.windup - 0.05, 0.001)
	_world.enemy_attacks.casts.clear()


func _api_attack() -> void:
	Content.enemy_attacks["t_ring"] = EnemyAttackDef.new({"id": "t_ring", "shape": "circle", "radius": 3.0, "windup": 1.0}, "test")


func _check_numbers() -> void:
	var i := _enemy("spider", 6.0)
	var e := _world.enemies
	var full := e.max_hp[i]
	e.hp[i] = full * 0.5
	var mine := float(_player.stats["max_health"])
	_player.hp = mine * 0.5
	_world.set_dial("enemy_health", 4.0)
	_world.set_dial("player_health", 2.0)
	_world.set_dial("player_damage", 3.0)
	_world.set_dial("enemy_damage", 0.0)
	_world.set_dial("gold", 2.0)
	_world._send_dials()
	_check("health, with the share kept", [e.max_hp[i], e.hp[i]], [full * 4.0, full * 2.0])
	_check("... the player's too", [float(_player.stats["max_health"]), _player.hp], [mine * 2.0, mine])
	var dealt := Combat.deal(_world, _me(), {"kind": "enemy", "id": i}, 1.0, "pure", 0.0)
	_check("damage of the players", float(dealt.amount), 3.0, 0.001)
	dealt = Combat.deal(_world, {"kind": "enemy", "id": i}, _me(), 10.0, "pure", 0.0)
	_check("... of the enemies", float(dealt.get("amount", 0.0)), 0.0)
	# What kills pay on the first planet is a rule of its own, and the layers above were taken off.
	Dials.set_rule("gold_pay_start", 1.0, "console")
	_player.gold = 0.0
	_world._share_gold(5.0)
	_check("gold", _player.gold, 10.0)
	_check("no such dial", Dials.of("nothing"), 1.0)


## What the server sends is hit on the client as on the server.
func _check_view() -> void:
	var e := _world.enemies
	var i := _enemy("spider", 6.0)
	_world.set_body({"kind": "enemy", "id": i}, {"size": 3.0, "time": 0.5})
	var view := EnemyView.new()
	add_child(view)
	view.setup(false, _world.level)
	_world.replicator.prepare()
	var packets := _world.replicator.packets_for(1, _player, 10)
	for packet in packets:
		view.push(packet, 10, 0.0)
	_check("the client has it", view.cur.has(i), true)
	_check("... as big", view.radius_of(i), e.radius_of(i), 0.0001)
	_check("... and as slow", EnemyView._time_rate(view.cur[i]), e.time_of(i), 0.0001)
	view.queue_free()


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance >= 0.0 \
		else typeof(got) == typeof(want) and got == want
	print("[test] %s: %s" % [what, "ok" if ok else "FAILED (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
