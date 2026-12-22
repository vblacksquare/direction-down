extends Node
## The hooks along a projectile's flight (ProjectileHooks), for shots and for the thrown spear: they change the launch,
## bend the flight, pierce, bounce, explode at the end and send a shot back to its owner; the client draws it from events alone.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/projectile_hooks.gd

const TICK := 1.0 / 30.0
const SKY := Vector3(0.0, 300.0, 0.0)
const ME := {"kind": "player", "id": 1}
const EVENTS := ["projectile.launch", "projectile.fly", "projectile.hit", "projectile.end", "projectile.back"]

var _world: World
var _me: Player
var _frames := 0
var _failed := 0
## What the hooks reported: [event without "projectile.", reason or target kind].
var _log: Array = []
var _on: Array = []


func _ready() -> void:
	Mods.load_all("server")
	Content.register_projectile(ProjectileDef.new({"id": "t_shot", "speed": 20.0, "life": 1.0, "damage_type": "pure"}))
	Content.register_projectile(ProjectileDef.new({"id": "t_disc", "speed": 20.0, "life": 0.5, "damage_type": "pure",
		"comes_back": true, "return_speed": 30.0}))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_me = _world._create_player(1, "P1", false, SKY)
	for check: Callable in [_check_order, _check_launch, _check_steer, _check_pierce, _check_bounce, _check_return,
			_check_owner_gone, _check_explode, _check_many, _check_clear, _check_spear, _check_client]:
		check.call()
		_reset()
	print("[test] projectile_hooks: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_order() -> void:
	_record()
	_shoot("t_shot")
	_run(1.2)
	_check("a miss", _log, [["launch", ""], ["end", "expired"]])
	_check("the client is told once more", _kinds(), ["proj", "pend"])
	_log.clear()
	var e := _enemy(5.0)
	_shoot("t_shot")
	_run(1.2)
	_check("a hit", _log, [["launch", ""], ["hit", "enemy"], ["end", "hit"]])
	_check("it hurts", _world.enemies.hp[e], 990.0)


func _check_launch() -> void:
	_hook("projectile.launch", func(ctx: Dictionary) -> void:
		ctx.damage *= 3.0
		ctx.life = 2.0
		# Two more to the sides, once.
		if not ctx.data.has("split"):
			for side: float in [-0.5, 0.5]:
				ctx.world.projectiles.spawn(ctx.projectile, ctx.owner, ctx.position, ctx.velocity.rotated(Vector3.UP, side),
					ctx.damage, {"split": true}))
	_shoot("t_shot")
	_check("split in three", _world.projectiles.count, 3)
	_run(1.5)
	_check("they live longer", _world.projectiles.count, 3)
	_check("and the clients know from the launch", _world.events.filter(func(e: Array) -> bool:
		return e[0] == "proj").map(func(e: Array) -> float: return e[6]), [2.0, 2.0, 2.0])
	_reset()
	_hook("projectile.launch", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_check("cancelled", _world.projectiles.spawn("t_shot", ME, SKY, Vector3.FORWARD, 1.0), -1)
	_check("nothing flies", [_world.projectiles.count, _kinds()], [0, []])


func _check_steer() -> void:
	var e := _enemy(12.0, 6.0)
	_hook("projectile.fly", func(ctx: Dictionary) -> void:
		var to: Vector3 = ctx.position.direction_to(ctx.world.ref_pos({"kind": "enemy", "id": e}))
		ctx.velocity = ctx.velocity.slerp(to * ctx.velocity.length(), 8.0 * ctx.dt))
	_shoot("t_shot")
	_run(1.0)
	_check("a homing shot finds its target", _world.enemies.hp[e], 990.0)
	_check("the path is not sent", _kinds(), ["proj", "pend"])
	_reset()
	_hook("projectile.fly", func(ctx: Dictionary) -> void: ctx.stop = ctx.age > 0.3)
	_record()
	_shoot("t_shot")
	_run(0.5)
	_check("a handler ends the flight", _log[-1], ["end", "stopped"])


func _check_pierce() -> void:
	var line := [_enemy(4.0), _enemy(8.0), _enemy(12.0)]
	_hook("projectile.hit", func(ctx: Dictionary) -> void:
		ctx.data.pierced = int(ctx.data.get("pierced", 0)) + 1
		ctx.fly_on = ctx.data.pierced < 3 and ctx.target.kind == "enemy")
	_shoot("t_shot")
	_run(1.2)
	_check("it pierces, each body once", line.map(func(e: int) -> float: return _world.enemies.hp[e]), [990.0, 990.0, 990.0])
	_check("two went on, the third stopped it", [_kinds().count("phit"), _kinds().count("pend")], [2, 1])


func _check_bounce() -> void:
	var ground := _world.level.player_spawn_point(_world.rng)
	var bounces: Array = []
	_hook("projectile.hit", func(ctx: Dictionary) -> void:
		ctx.fly_on = bounces.size() < 1
		ctx.velocity = ctx.velocity.bounce(ctx.normal)
		bounces.append([ctx.target.kind, ctx.normal, ctx.velocity]))
	_world.projectiles.spawn("t_shot", ME, ground + Vector3(0.0, 4.0, 0.0), Vector3(3.0, -20.0, 0.0), 10.0)
	_run(0.5)
	_check("it bounces off the ground", bounces.size() == 1 and bounces[0][0] == "none" and bounces[0][2].y > 5.0, true)
	_check("and flies on up", _world.projectiles.count == 1 and _world.projectiles.pos[0].y > ground.y + 2.0, true)
	# Off the edge of the world: the wall faces inward.
	var edge := _world.level.outer_half
	_check("a wall faces back", ProjectileMotion.surface_normal(_world.level, Vector3(edge - 0.1, 300.0, 0.0),
		Vector3(edge + 0.2, 300.0, 0.0)), Vector3.LEFT)


func _check_return() -> void:
	var e := _enemy(6.0)
	_record()
	_shoot("t_disc")
	_run(0.34)
	_check("it turned back", _world.projectiles.returning[0] if _world.projectiles.count else -1, 1)
	_run(1.5)
	_check("out and back", _log, [["launch", ""], ["hit", "enemy"], ["end", "hit"], ["back", ""]])
	_check("the one it turned at is hit once", _world.enemies.hp[e], 990.0)
	_check("the client sees it", _kinds(), ["proj", "phit", "pback", "pgone"])
	_reset()
	# Any projectile, by a hook, after a miss; it hurts what has come in its way.
	_hook("projectile.end", func(ctx: Dictionary) -> void: ctx.comes_back = true)
	_shoot("t_shot")
	_run(1.1)
	e = _enemy(8.0)
	_run(1.5)
	_check("a hook sends it back, through a body", [_world.enemies.hp[e], _world.projectiles.count], [990.0, 0])


func _check_owner_gone() -> void:
	_record()
	_shoot("t_disc")
	_run(0.6)
	_me.alive = false
	_run(0.2)
	_me.alive = true
	_check("nobody to return to", [_log[-1], _world.projectiles.count], [["end", "lost"], 0])


func _check_explode() -> void:
	var near := _enemy(20.0, 2.0)
	var far := _enemy(20.0, 30.0)
	_hook("projectile.end", func(ctx: Dictionary) -> void:
		ctx.world.projectiles.explode(ctx.owner, ctx.by_player, ctx.position, 5.0, 40.0, "pure"))
	_shoot("t_shot")
	_run(1.2)
	_check("it explodes where it ends", [_world.enemies.hp[near], _world.enemies.hp[far]], [960.0, 1000.0])
	_check("everyone sees it", _kinds().count("burst"), 1)


## Removal swaps the last projectile in: each keeps its own state.
func _check_many() -> void:
	_hook("projectile.launch", func(ctx: Dictionary) -> void:
		ctx.data.n = ctx.damage
		ctx.life = 0.1 * ctx.damage)
	for n in range(1, 9):
		_shoot("t_shot", n)
	_run(0.45)
	var p := _world.projectiles
	var kept := range(p.count).map(func(i: int) -> Array: return [p.data[i].n, p.damage[i], roundi(p.life[i] * 10.0)])
	kept.sort()
	_check("the long-lived are left, unmixed", kept, [[5.0, 5.0, 5], [6.0, 6.0, 6], [7.0, 7.0, 7], [8.0, 8.0, 8]])


func _check_clear() -> void:
	for event: String in ["projectile.fly", "projectile.hit", "projectile.end"]:
		_enemy(3.0)
		_hook(event, func(ctx: Dictionary) -> void: ctx.world.projectiles.clear())
		for n in 3:
			_shoot("t_shot")
		_run(1.2)
		_check("%s may clear them all" % event, _world.projectiles.count, 0)
		_reset()


func _check_spear() -> void:
	_record()
	var hurt: Array = []
	var on_hit := func(body: Dictionary, _dir: Vector3) -> Dictionary:
		hurt.append(body.id)
		return {"evaded": false, "killed": false}
	_me.ability_state["spear_throw"] = [2, 0.0, 3, 0.0, 0.0]
	var line := [_enemy(5.0), _enemy(9.0)]
	# Straight down the line rather than from over the shoulder.
	_hook("projectile.launch", func(ctx: Dictionary) -> void:
		ctx.position = _world.ref_pos(ME)
		ctx.velocity = Vector3(0.0, 0.0, -38.0)
		ctx.gravity = 0.0)
	_hook("projectile.hit", func(ctx: Dictionary) -> void: ctx.fly_on = ctx.thrown and ctx.target.id == line[0])
	_world.thrown.launch(_me, "spear_throw", "spear", on_hit)
	_run(1.0)
	_check("the spear pierces by a hook", hurt, line)
	_me.ability_state["spear_throw"][WeaponDef.RELOAD] = 0.1  # the reload calls it back
	_run(0.5)
	_check("and has the same stages", _log,
		[["launch", ""], ["hit", "enemy"], ["hit", "enemy"], ["end", "hit"], ["back", ""]])
	_reset()
	_hook("projectile.fly", func(ctx: Dictionary) -> void: ctx.velocity = ctx.velocity.rotated(Vector3.UP, ctx.dt))
	_me.ability_state["spear_throw"] = [2, 0.0, 3, 0.0, 0.0]
	_world.thrown.launch(_me, "spear_throw", "spear", on_hit)
	_run(0.9)
	_check("it can be bent", absf(_world.thrown.flights[1][0].pos.x - SKY.x) > 5.0, true)
	_check("the path is not sent", _kinds(), ["throw"])
	_reset()
	_hook("projectile.launch", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_me.ability_state["spear_throw"] = [2, 0.0, 3, 0.0, 0.0]
	_world.thrown.launch(_me, "spear_throw", "spear", on_hit)
	_check("a cancelled throw is back in the magazine", _me.ability_state["spear_throw"][0], 3)
	_check("and the thrower's picture of it is taken away", _kinds(), ["unthrow"])
	_check("nothing flies", _world.thrown.flights.is_empty(), true)


## The server's events played into a view: it ends up drawing what the server flies.
func _check_client() -> void:
	var view := ProjectileView.new()
	add_child(view)
	view.setup(_world.level)
	view.world = _world
	_world.projectile_view = view
	# One handler for the server's flight and the picture of it.
	var bend := func(ctx: Dictionary) -> void:
		if not ctx.returning:
			ctx.velocity = ctx.velocity.rotated(Vector3.UP, 2.0 * ctx.dt)
	_hook("projectile.fly", bend)
	_hook("projectile.draw", bend)
	_shoot("t_disc")
	var worst := 0.0
	var ticks := 0
	while _world.projectiles.count > 0 and ticks < 90:
		_world.projectiles.step(TICK)
		_play_events()
		view._process(TICK)
		ticks += 1
		if _world.projectiles.count > 0 and not view._flying.is_empty():
			var f: ProjectileView.Shot = view._flying.values()[0]
			worst = maxf(worst, f.pos.distance_to(_world.projectiles.pos[0]))
	_check("the client draws the bent flight and back (%.2f m off at most)" % worst, worst < 1.7, true)
	_check("and it is gone when caught", [view._flying.size(), ticks < 90], [0, true])
	# A lost "pend": it waits where it ended, then vanishes.
	view.launch(7, _world.projectiles.type_of["t_disc"], SKY, Vector3.FORWARD, 0.0, 0.5, 1)
	for n in 18:
		view._process(TICK)
	_check("it waits for the server's word", view._flying.has(7), true)
	for n in 15:
		view._process(TICK)
	_check("but not for ever", view._flying.has(7), false)
	_world.projectile_view = null
	view.queue_free()


func _play_events() -> void:
	for e: Array in _world.events:
		_world._client_event(e)
	_world.events.clear()


# --- Helpers ---

func _shoot(type: String, damage: float = 10.0) -> void:
	_world.projectiles.spawn(type, ME, _world.ref_pos(ME), Vector3(0.0, 0.0, -20.0), damage)


func _run(seconds: float) -> void:
	for n in roundi(seconds / TICK):
		_world.projectiles.step(TICK)
		_world.thrown.step(TICK)


## An enemy this far ahead and to the right, level with the shots.
func _enemy(ahead: float, right: float = 0.0) -> int:
	var enemies := _world.enemies
	var e: int = enemies.spawn("spider", _world.ref_pos(ME) + Vector3(right, 0.0, -ahead), {}, 1.0)
	enemies.pos[e].y -= enemies.center_of(e).y - _world.ref_pos(ME).y
	enemies.hp[e] = 1000.0
	enemies.stats[e]["max_health"] = 1000.0
	return e


func _hook(event: String, handler: Callable) -> void:
	Hooks.on(event, handler)
	_on.append([event, handler])


func _record() -> void:
	for event: String in EVENTS:
		if event != "projectile.fly":
			_hook(event, func(ctx: Dictionary) -> void:
				var what: String = ctx.reason if ctx.has("reason") else ctx.target.kind if ctx.has("target") else ""
				_log.append([event.trim_prefix("projectile."), what]))


## The projectile events sent since the last reset, without the damage numbers and the like.
func _kinds() -> Array:
	return _world.events.map(func(e: Array) -> String: return e[0]).filter(func(kind: String) -> bool:
		return kind in ["proj", "phit", "pback", "pgone", "pend", "burst", "throw", "stick", "unthrow"])


func _reset() -> void:
	for entry: Array in _on:
		Hooks.off(entry[0], entry[1])
	_on.clear()
	_log.clear()
	_world.projectiles.clear()
	_world.thrown.clear()
	_world.enemies.clear()
	_world.events.clear()
	_me.position = SKY


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
