extends Node
## Networked things of mods (Entities, EntityDef) on a real server-side World: spawning and its cap, moving, state,
## lifetime, who hurts whom (blows, shots, projectiles, enemies' attacks), whom a kill counts for, effects, solid bodies,
## the interact key and what goes on to the next level. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/entities.gd

const DT := 1.0 / 60.0
const HOME := Vector3(0.0, 0.0, 20.0)
const ME := {"kind": "player", "id": 1}
const NOBODY := {"kind": "none", "id": 0}

var _world: World
var _api: ModApi
var _p: Player
var _frames := 0
var _failed := 0
var _log: Array = []
var _ticks := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	_register()
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.killed", func(ctx: Dictionary) -> void:
		_log.append(["killed", ctx.attacker.duplicate(), ctx.def_id, ctx.tags.has("entity")]))
	Hooks.on("entity.spawned", func(ctx: Dictionary) -> void: _log.append(["spawned", ctx.entity.id]))
	Hooks.on("entity.hurt", func(ctx: Dictionary) -> void: _log.append(["hurt", ctx.entity.id, ctx.amount]))
	Hooks.on("entity.died", func(ctx: Dictionary) -> void:
		_log.append(["died", ctx.entity.id, ctx.attacker.kind]))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	# Its enemies go straight for whom they pick.
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _register() -> void:
	var known := Mods.problems.size()
	_api.enemy({"id": "t_brute", "health": 100.0, "speed": 5.0, "damage": 10.0, "attack_range": 2.0,
		"attack_cooldown": 0.5, "gold": 5.0})
	_api.enemy({"id": "t_still", "health": 100.0, "speed": 0.0, "damage": 10.0, "attack_range": 2.0, "gold": 5.0})
	_api.enemy_attack({"id": "t_ring", "shape": "circle", "radius": 3.0, "windup": 0.2, "cooldown": 1.0, "damage": 7.0})
	_api.projectile({"id": "t_bolt", "speed": 40.0, "radius": 0.2, "life": 2.0})
	_api.effect({"id": "t_burn", "duration": 2.0, "damage_per_second": 10.0, "damage_type": "magical"})
	_api.effect({"id": "t_frost", "duration": 2.0, "control": true})
	_api.entity({"id": "t_turret", "health": 50.0, "radius": 0.5, "height": 1.5,
		"tick": func(_w: World, e: Dictionary, _delta: float) -> void:
			_ticks += 1
			e.memory["seen"] = true,
		"on_hit": func(_w: World, _e: Dictionary, hit: Dictionary) -> void: _log.append(["on_hit", hit.amount]),
		"on_death": func(world: World, e: Dictionary, _attacker: Dictionary) -> void:
			_log.append(["on_death", e.id])
			if e.state.get("phoenix", false):
				world.entities.set_state(e.id, {})
				world.ref_heal(Entities.ref(e.id), 20.0)})
	_api.entity({"id": "t_post", "radius": 1.0, "height": 2.0, "solid": true, "speed": 4.0,
		"use": func(_w: World, p: Player, e: Dictionary) -> void: _log.append(["used", p.peer_id, e.id])})
	_api.entity({"id": "t_brief", "lifetime": 0.5})
	_api.entity({"id": "t_cart", "keep": true, "speed": 2.0})
	_check("definitions are taken", Mods.problems.size(), known)
	_api.entity({"id": "t_typo", "healt": 1.0})
	_check("... and an unknown field is told of", Mods.problems.size(), known + 1)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_run()


func _run() -> void:
	_flatten()
	_p = _world._create_player(1, "T1", false, HOME)
	_world.set_character(_p, "spearman")
	_p.stats["crit_chance"] = 0.0
	_check_life()
	_check_move()
	_check_damage()
	_check_kills()
	_check_targets()
	_check_shots()
	_check_effects()
	_check_interact()
	await _check_solid()
	await _check_levels()
	print("[test] entities: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- Spawning, state, lifetime, the cap --------------------------------------------

func _check_life() -> void:
	_clear()
	var all := _world.entities
	var id := all.spawn("t_turret", Vector3(3.0, 0.0, 20.0), {"owner": 1, "yaw": 1.0, "state": {"a": 1}})
	var e := all.info(id)
	_check("spawned with what was said", [e.owner, e.yaw, e.state, e.side, e.health, e.max_health, _log.back()],
		[1, 1.0, {"a": 1}, "players", 50.0, 50.0, ["spawned", id]])
	_check("an unknown one is refused", all.spawn("t_nothing", HOME), -1)
	_check("a reference to it", [_world.ref_alive(Entities.ref(id)), _world.ref_pos(Entities.ref(id)),
		_world.ref_max_health(Entities.ref(id))], [true, Vector3(3.0, 0.75, 20.0), 50.0])
	_check("... goes into a number and back", _world.decode_ref(_world.encode_ref(Entities.ref(id))), Entities.ref(id))
	_check("state is replaced", [all.set_state(id, {"b": 2}), all.info(id).state], [true, {"b": 2}])
	_check("... but not with objects", all.set_state(id, {"o": self}), false)
	var post := all.spawn("t_post", Vector3(-6.0, 0.0, 20.0))
	_check("near, the nearest first", all.near(Vector3(0.0, 0.0, 20.0), 10.0), [id, post] as Array[int])
	_check("... with a filter", all.near(Vector3(0.0, 0.0, 20.0), 10.0,
		func(other: Dictionary) -> bool: return other.def == "t_post"), [post] as Array[int])
	_check("one without health cannot be hurt", all.hurt(post, 10.0), 0.0)
	var brief := all.spawn("t_brief", Vector3(8.0, 0.0, 20.0))
	_ticks = 0
	_step(20)
	_check("its tick runs", [_ticks > 5, all.info(id).memory.get("seen", false)], [true, true])
	_check("a lifetime is not over yet", all.info(brief).is_empty(), false)
	_step(20)
	_check("... and then it is", all.info(brief).is_empty(), true)
	_check("removing", [all.remove(id), all.info(id), _world.ref_alive(Entities.ref(id)), all.remove(id)],
		[true, {}, false, false])
	all.clear(false)
	Dials.set_rule("entity_max", 2.0, "test")
	all.spawn("t_post", HOME + Vector3(20.0, 0.0, 0.0))
	all.spawn("t_post", HOME + Vector3(23.0, 0.0, 0.0))
	_check("no more than the rule says", [all.spawn("t_post", HOME), all.count()], [-1, 2])
	Dials.reset_rule("entity_max", "test")


func _check_move() -> void:
	_clear()
	var all := _world.entities
	var id := all.spawn("t_post", Vector3(0.0, 0.0, 30.0))
	_check("it starts to move", [all.move(id, Vector3(4.0, 0.0, 30.0), 1.0), all.info(id).has("moving")], [true, true])
	_step(30)
	_check("half way after half the time", absf(all.info(id).position.x - 2.0) < 0.1, true)
	_step(31)
	_check("... and there after all of it", [all.info(id).position, all.info(id).has("moving")],
		[Vector3(4.0, 0.0, 30.0), false])
	all.move(id, Vector3(8.0, 0.0, 30.0))
	_step(30)
	_check("without a time it goes at its speed", absf(all.info(id).position.x - 6.0) < 0.1, true)
	all.move(id, all.info(id).position, 0.0)
	_check("... and stops", all.info(id).has("moving"), false)
	_check("turning", [all.turn(id, 2.0), all.info(id).yaw], [true, 2.0])


# --- Who hurts whom ---------------------------------------------------------------

func _check_damage() -> void:
	_clear()
	var all := _world.entities
	var e := _world.enemies
	var mine := all.spawn("t_turret", Vector3(3.0, 0.0, 20.0), {"owner": 1})
	var theirs := all.spawn("t_turret", Vector3(-3.0, 0.0, 20.0), {"side": ""})
	var i := _spawn("t_still", Vector3(0.0, 0.0, 12.0))
	var brute := {"kind": "enemy", "id": i}
	_log.clear()
	_check("a player spares a friendly one", Combat.deal(_world, ME, Entities.ref(mine), 10.0, "pure"), {})
	Combat.deal(_world, ME, Entities.ref(theirs), 10.0, "pure", 0.0)
	_check("... and hurts a hostile one", [all.info(theirs).health, _log.has(["on_hit", 10.0]),
		_log.has(["hurt", theirs, 10.0])], [40.0, true, true])
	_world.friendly_fire = true
	Combat.deal(_world, ME, Entities.ref(mine), 5.0, "pure", 0.0)
	_world.friendly_fire = false
	_check("... with friendly fire a friendly one too", all.info(mine).health, 45.0)
	Combat.deal(_world, brute, Entities.ref(mine), 5.0, "pure", 0.0)
	_check("an enemy hurts a friendly one", all.info(mine).health, 40.0)
	_check("... and spares a hostile one", Combat.deal(_world, brute, Entities.ref(theirs), 5.0, "pure"), {})
	_check("a friendly one does not hurt players", Combat.deal(_world, Entities.ref(mine), ME, 5.0, "pure"), {})
	var before := _p.hp
	Combat.deal(_world, Entities.ref(theirs), ME, 5.0, "pure", 0.0)
	_check("... a hostile one does", _p.hp < before, true)
	_p.hp = _p.stats["max_health"]
	_check("a script's damage", all.hurt(mine, 4.0), 4.0)
	_world.ref_heal(Entities.ref(mine), 100.0)
	_check("healing stops at its most", all.info(mine).health, 50.0)
	_check("it has no barrier", Barriers.add(_world, Entities.ref(mine), 10.0), false)
	_log.clear()
	all.hurt(mine, 100.0)
	_check("at no health it dies", [all.info(mine), _log.has(["on_death", mine]), _log.has(["died", mine, "none"])],
		[{}, true, true])
	all.set_state(theirs, {"phoenix": true})
	all.hurt(theirs, 100.0)
	_check("a handler may give it health again", [all.info(theirs).get("health"), e.alive[i]], [20.0, 1])


func _check_kills() -> void:
	_clear()
	var all := _world.entities
	var e := _world.enemies
	var mine := all.spawn("t_turret", Vector3(3.0, 0.0, 20.0), {"owner": 1})
	var i := _spawn("t_still", Vector3(0.0, 0.0, 12.0))
	var kills: int = _world.counters.kills
	_log.clear()
	Combat.deal(_world, Entities.ref(mine), {"kind": "enemy", "id": i}, 1000.0, "pure", 0.0)
	_check("a kill counts for the owner", [_world.counters.kills, _log.back()], [kills + 1, ["killed", ME, "t_still", true]])
	var wild := all.spawn("t_turret", Vector3(6.0, 0.0, 20.0), {"side": "wild"})
	i = _spawn("t_still", Vector3(0.0, 0.0, 12.0))
	Combat.deal(_world, Entities.ref(wild), {"kind": "enemy", "id": i}, 1000.0, "pure", 0.0)
	_check("a faction's kill pays nobody", [e.alive[i], _world.counters.kills], [0, kills + 1])


# --- Whom enemies go for, and what flies -------------------------------------------

func _check_targets() -> void:
	_clear()
	var all := _world.entities
	var e := _world.enemies
	_p.teleport(HOME + Vector3(0.0, 0.0, 30.0))
	var mine := all.spawn("t_turret", Vector3(0.0, 0.0, 10.0))
	var i := _spawn("t_brute", Vector3(0.0, 0.0, 6.0))
	_step(90)
	_check("an enemy goes for the nearer entity", e.sides.pick[i], Entities.code_of(mine))
	_check("... and strikes it", all.info(mine).health < 50.0, true)
	all.remove(mine)
	var from := e.pos[i].z
	_step(60)
	_check("... and for the player once it is gone", e.pos[i].z > from + 1.0, true)
	_clear()
	_p.teleport(HOME + Vector3(0.0, 0.0, 30.0))
	mine = all.spawn("t_turret", Vector3(0.0, 0.0, 10.0))
	i = _spawn("t_still", Vector3(0.0, 0.0, 8.0))
	_world.enemy_attacks.cast(Content.enemy_attacks["t_ring"], i, e.pos[i])
	_step(30)
	_check("an enemy's area attack hurts it", all.info(mine).health, 43.0)
	_p.teleport(HOME)


func _check_shots() -> void:
	_clear()
	var all := _world.entities
	var mine := all.spawn("t_turret", Vector3(0.0, 0.0, 16.0), {"owner": 1})
	var theirs := all.spawn("t_turret", Vector3(0.0, 0.0, 10.0), {"side": ""})
	var from := HOME + Vector3(0.0, 1.0, 0.0)
	var ray := _world.shot_ray(ME, from, Vector3.FORWARD, 50.0)
	_check("a player's shot passes a friendly one and meets a hostile one", [ray.body, snappedf(ray.distance, 0.1)],
		[Entities.ref(theirs), 9.5])
	var i := _spawn("t_still", Vector3(0.0, 0.0, 2.0))
	ray = _world.shot_ray(Entities.ref(mine), all.center_of(mine), Vector3.FORWARD, 50.0)
	_check("a friendly one's shot meets the hostile one first", ray.body, Entities.ref(theirs))
	all.remove(theirs)
	ray = _world.shot_ray(Entities.ref(mine), all.center_of(mine), Vector3.FORWARD, 50.0)
	_check("... then the enemy", ray.body, {"kind": "enemy", "id": i})
	ray = _world.shot_ray({"kind": "enemy", "id": i}, _world.enemies.center_of(i), Vector3.BACK, 50.0)
	_check("an enemy's shot meets a friendly one", ray.body, Entities.ref(mine))
	_check("a melee blow spares a friendly one", _world.melee_bodies(_p, 5.0, 60.0), [] as Array[Dictionary])
	theirs = all.spawn("t_turret", Vector3(0.0, 0.0, 18.0), {"side": ""})
	_check("... and reaches a hostile one", _world.melee_bodies(_p, 3.0, 60.0), [Entities.ref(theirs)] as Array[Dictionary])
	_world.projectiles.spawn("t_bolt", ME, from, Vector3(0.0, 0.0, -40.0), 8.0)
	_step(30)
	_check("a player's projectile stops in a hostile one", [all.info(theirs).health, all.info(mine).health], [42.0, 50.0])
	_world.projectiles.spawn("t_bolt", {"kind": "enemy", "id": i}, _world.enemies.center_of(i),
		Vector3(0.0, 0.0, 40.0), 6.0)
	_step(30)
	_check("an enemy's one in a friendly one", all.info(mine).health, 44.0)
	_world.projectiles.spawn("t_bolt", Entities.ref(mine), all.center_of(mine), Vector3(0.0, 0.0, -40.0), 9.0)
	_step(30)
	_check("an entity's own flies out of it", [all.info(mine).health, all.info(theirs).health], [44.0, 42.0])
	_step(1)
	_world.projectiles.explode(ME, true, Vector3(0.0, 1.0, 17.0), 4.0, 2.0)
	_check("a player's explosion", [all.info(theirs).health, all.info(mine).health], [40.0, 44.0])


func _check_effects() -> void:
	_clear()
	var all := _world.entities
	var mine := all.spawn("t_turret", Vector3(3.0, 0.0, 20.0))
	var theirs := all.spawn("t_turret", Vector3(-3.0, 0.0, 20.0), {"side": ""})
	_check("control does not take on it", Effects.apply(_world, ME, Entities.ref(theirs), "t_frost"), false)
	_check("nor a player's fire on a friendly one", Effects.apply(_world, ME, Entities.ref(mine), "t_burn"), false)
	_check("fire takes on a hostile one", [Effects.apply(_world, ME, Entities.ref(theirs), "t_burn"),
		Effects.stacks(_world, Entities.ref(theirs), "t_burn")], [true, 1])
	_step(180)
	_check("... burns and goes out", [all.info(theirs).health < 40.0,
		Effects.stacks(_world, Entities.ref(theirs), "t_burn")], [true, 0])


# --- The interact key, solid bodies, levels -----------------------------------------

func _check_interact() -> void:
	_clear()
	var all := _world.entities
	var post := all.spawn("t_post", HOME + Vector3(2.5, 0.0, 0.0))
	var found := Interact.candidates(_world, _p)
	_check("one with a use is offered within reach", [found.size(), found[0].hint if found else ""],
		[1, "ENTITY_T_POST_NAME"])
	Interact.use(_world, _p, Interact.pick(_world, _p, {}, {}))
	_check("... and used", _log.back(), ["used", 1, post])
	_p.teleport(HOME + Vector3(-6.0, 0.0, 0.0))
	_check("... not from afar", Interact.candidates(_world, _p), [])
	_p.teleport(HOME)


func _check_solid() -> void:
	_clear()
	var all := _world.entities
	var i := _spawn("t_still", Vector3(0.3, 0.0, 10.0))
	_p.teleport(Vector3(0.2, 0.0, 10.4))
	all.spawn("t_post", Vector3(0.0, 0.0, 10.0))
	var flat := Vector2(_p.position.x, _p.position.z - 10.0)
	_check("a player inside goes out of a solid one", flat.length() > 1.0, true)
	_step(2)
	var at := _world.enemies.pos[i]
	_check("... and so does an enemy", Vector2(at.x, at.z - 10.0).length() >= 1.39, true)
	_world.enemies.kill(i)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ray := _world.aim_ray(Vector3(0.0, 1.0, 20.0), Vector3.FORWARD, 30.0, ME)
	_check("shots stop at it", snappedf(ray.distance, 0.1), 9.0)


func _check_levels() -> void:
	_clear()
	var all := _world.entities
	var stays := all.spawn("t_post", HOME + Vector3(5.0, 0.0, 0.0))
	var cart := all.spawn("t_cart", HOME + Vector3(-5.0, 0.0, 0.0), {"owner": 1, "state": {"load": 3}})
	all.move(cart, HOME)
	await _world.enter_level(_world.stages.info.duplicate())
	_check("a new level takes away what is not kept", all.info(stays), {})
	_check("... and brings a kept one to its owner",
		[all.info(cart).state, all.info(cart).has("moving"), all.info(cart).position.distance_to(_p.position) < 6.0],
		[{"load": 3}, false, true])
	_world._reset_run()
	_check("a new run has none", all.count(), 0)


# --- Help ---------------------------------------------------------------------------

func _clear() -> void:
	_world.entities.clear(false)
	_world.enemies.clear()
	_world.projectiles.clear()
	_world.enemy_attacks.clear()
	_log.clear()
	_p.teleport(HOME)
	_p.hp = _p.stats["max_health"]
	_p.alive = true


func _spawn(def_id: String, at: Vector3) -> int:
	return _world.enemies.spawn(def_id, at, {}, 1.0)


## Server ticks as World._server_tick runs them.
func _step(ticks: int) -> void:
	for n in ticks:
		_world.tick += 1
		if _world.tick % NetConst.ENEMY_TICK_EVERY == 0:
			_world.enemies.step(DT * NetConst.ENEMY_TICK_EVERY)
			_world.enemy_attacks.step(DT * NetConst.ENEMY_TICK_EVERY)
			_world.projectiles.step(DT * NetConst.ENEMY_TICK_EVERY)
		_world.entities.step(DT)


func _flatten() -> void:
	var level := _world.level
	for z in range(-70, 60):
		for x in range(-20, 21):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			var k := cz * level._hsize + cx
			if k >= 0 and k < level.heights.size():
				level.heights[k] = 0.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
