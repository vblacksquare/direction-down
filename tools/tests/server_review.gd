extends Node
## Where the server's features meet each other and untrusted input, on a real server-side World with the
## base game. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/server_review.gd

const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_bad_input()
	_check_dead_input()
	_check_shots_at_big_enemies()
	_check_attacks_after_the_boss()
	_check_nothing_piles_up()
	print("[test] server_review: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Numbers no game sends must not reach the movement.
func _check_bad_input() -> void:
	_fresh_run()
	var p := _join(1, "A")
	_tick(30)
	var bad := [[1, NAN, 0.0], [2, 0.0, INF], [3, -INF, 0.0], [4, [], 0.0], [5, "x", 0.0]]
	for b: Array in bad:
		p.receive_input([[b[0], b[1], b[2], 0.0, 0.0, 0, [], 0]])
	p.receive_input([[6, 0.0, 0.0, NAN, 0.0, 0, [], 0], [7, 0.0, 0.0, 0.0, {}, 0, [], 0],
		[8, 0.0, 0.0, 0.0, 0.0, NAN, [], 0], [NAN, 0.0, 0.0, 0.0, 0.0, 0, [], 0],
		[9, 0.0, 0.0, 0.0, 0.0, 0, [], Vector3.ZERO], [10, 0.0, 0.0, 0.0, 0.0, 0, 5, 0], "frame", [11]])
	_check("broken frames are dropped", p.input_queue.size(), 0)
	_tick(10)
	_check("... and the player stays on the map", p.position.is_finite() and p.velocity.is_finite(), true)
	p.receive_input([[12, 0.0, -1.0, 0.0, 0.0, 0, [], 0]])
	_check("a proper frame is taken", p.input_queue.size(), 1)

	var flood: Array = []
	for i in 100000:
		flood.append([100 + i, 0.0, 0.0, 0.0, 0.0, 0, [], 0])
	var started := Time.get_ticks_msec()
	p.receive_input(flood)
	_check("a huge packet costs no time", Time.get_ticks_msec() - started < 100, true)
	_check("... and leaves a full queue of its newest frames",
		[p.input_queue.size(), p.last_received_seq], [Player.MAX_INPUT_QUEUE, 100099])


## A dead player's client goes on sending empty frames. The server takes them, so that the movement held at
## the moment of death is not what it goes on with when the player is back.
func _check_dead_input() -> void:
	_fresh_run()
	var p := _join(1, "A")
	_join(2, "B")
	var client := Player.new()
	client.setup(_world, 1, "A", true, false)
	_world.add_child(client)
	p.receive_input([[1, 0.0, -1.0, 0.0, 0.0, NetConst.BTN_SPRINT, [], 0]])
	_tick(1)
	Combat.deal(_world, {"kind": "none"}, {"kind": "player", "id": 1}, 100000.0, "pure", 0.0)
	client.alive = false
	client.seq = 1
	for i in 30:
		p.receive_input([client._sample_input(DT)])
		_tick(1)
	_check("a dead player's frames are taken", [p.input_queue.size(), p.last_processed_seq], [0, client.seq])
	_world._end_run(false)
	_world._reset_run()
	var at := p.position
	_tick(30)
	_check("in the next run it stands until its player moves",
		Vector2(p.position.x - at.x, p.position.z - at.z).length() < 0.05, true)
	client.queue_free()


## Players' projectiles (mods) against bodies far bigger than a spider: the boss and golems.
func _check_shots_at_big_enemies() -> void:
	_fresh_run()
	var p := _join(1, "A")
	p.items.erase("ghost_tide")  # no crits: the damage is compared
	p.recompute_stats()
	var at := _world.boss_fight.point() + Vector3(10.0, 0.0, 0.0)
	var treant: EnemyDef = Content.enemies.rotten_treant
	var brow := treant.height * treant.size_scale()
	_check("a shot at the boss's chest hits it", _shoot_at("rotten_treant", "fireball", 4.0, at) > 0.0, true)
	_check("... one at its brow too", _shoot_at("rotten_treant", "fireball", brow - 0.6, at) > 0.0, true)
	_check("... one over its head does not", _shoot_at("rotten_treant", "fireball", brow + 0.5, at), 0.0)
	_check("a splash shot that hits it hurts it", _shoot_at("rotten_treant", "boulder", 1.8, at), 50.0)
	_check("... a golem too", _shoot_at("golem", "boulder", 2.0, at), 50.0)
	_check("... a spider once, not twice", _shoot_at("spider", "boulder", 0.35, at), 50.0)
	# A tall body is hit at its feet and its head as in its middle, by whatever measures to it.
	var e := _world.enemies
	for id: String in ["rotten_treant", "army_beacon"]:
		e.clear()
		var i := e.spawn(id, at, {}, 1.0)
		var tall := e.height_of(i)
		var wide := e.radius_of(i)
		var from := e.pos[i] - Vector3(wide + 6.0, 0.0, 0.0)
		var met: Array = []
		for y: float in [0.6, tall * 0.5, tall - 0.6, tall + 0.4]:
			met.append(not e.raycast(from + Vector3(0.0, y, 0.0), Vector3.RIGHT, 40.0).is_empty())
		_check("%s: a ray at its feet, middle and head, not over it" % id, met, [true, true, true, false])
		_check("... one from above comes down on its head", e.raycast(e.pos[i] + Vector3(0.0, tall + 5.0, 0.0),
			Vector3.DOWN, 40.0).size(), 2)
		_check("... one past it does not meet it", e.raycast(from + Vector3(0.0, 1.0, wide * 1.2 + 0.2), Vector3.RIGHT, 40.0), [])
		_check("... a blow from the ground beside it reaches", i in e.in_cone(e.pos[i] + Vector3(-wide - 1.5, 0.9, 0.0),
			Vector3.RIGHT, 2.6, 0.5), true)
	e.clear()


## A player's projectile flies level at `height` above a `def_id` standing at `at`; returns the damage done.
func _shoot_at(def_id: String, projectile: String, height: float, at: Vector3) -> float:
	_world.enemies.clear()
	_world.projectiles.clear()
	var i := _world.enemies.spawn(def_id, at, {}, 1.0)
	var from := _world.enemies.pos[i] + Vector3(-_world.enemies.defs[_world.enemies.etype[i]].radius - 3.0, height, 0.0)
	var hp := _world.enemies.hp[i]
	_world.projectiles.spawn(projectile, {"kind": "player", "id": 1}, from, Vector3(30.0, 0.0, 0.0), 50.0)
	for k in 8:
		_world.projectiles.step(DT)
	var dealt := hp - _world.enemies.hp[i]
	_world.enemies.clear()
	_world.projectiles.clear()
	return dealt


## The boss's death ends its telegraphs, not the attacks of other enemies carrying such items, which fight on
## when a mod stages its own finale.
func _check_attacks_after_the_boss() -> void:
	_fresh_run()
	_world.invulnerable = true
	_join(1, "A")
	var keep_going := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("finale.start", keep_going)
	_world.boss_fight.activate({"kind": "none"})
	for k in 200:
		_world.boss_fight.step(2.0 * DT)
	var other := _world.enemies.spawn("golem", _world.boss_fight.point() + Vector3(8.0, 0.0, 0.0),
		{"treant_limbs": 1}, 1.0)
	_world.enemy_attacks.cast(Content.enemy_attacks["treant_slam"], other, _world.enemies.pos[other])
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _world.boss_fight.slot}, 1e9, "pure", 0.0)
	_check("the run goes on after the boss", [_world.boss_fight.stage, _world.run_over], ["dead", false])
	_check("... with no telegraph left", _world.enemy_attacks.casts.size(), 0)
	_world.enemy_attacks.step(2.0 * DT)
	_check("... and another enemy keeps its attacks", _world.enemy_attacks.carriers.keys(), [other])
	Hooks.off("finale.start", keep_going)
	_world.invulnerable = false
	_world._reset_run()
	_check("a new run forgets them all", _world.enemy_attacks.carriers.size(), 0)


## A server that runs for weeks keeps nothing of the players of past runs.
func _check_nothing_piles_up() -> void:
	_fresh_run()
	for peer in range(100, 120):
		_join(peer, "Visitor")
		_tick(1)
		_world._on_peer_left(peer, "Visitor")
		_world.paused = false
	_world._reset_run()
	_check("a new run keeps no past peers",
		[_world.stats._names.size(), _world.stats._players.size(), _world.saved_players.size()], [0, 0, 0])


# --- Helpers -------------------------------------------------------------------

## A new run with nobody in it.
func _fresh_run() -> void:
	for id: int in _world.players.keys():
		_world._on_peer_left(id, _world.players[id].player_name)
	_world.paused = false
	_world._reset_run()


func _join(peer: int, pname: String) -> Player:
	return _world._join_player(peer, pname, "")


func _tick(count: int) -> void:
	for i in count:
		_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
