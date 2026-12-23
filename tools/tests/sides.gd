extends Node
## Sides of combatants on a real server-side World: allies and factions (EnemyWorld.set_side, World.spawn_ally,
## EnemyDef.side), whom enemies go for, what the players' attacks pass over, whom a kill counts for, how an ally
## follows its owner, stealth and taunts (World.set_targeting) and the hook "enemy.target".
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/sides.gd

const DT := 1.0 / 30.0
const HOME := Vector3(0.0, 0.0, 20.0)
const ME := {"kind": "player", "id": 1}
const NOBODY := {"kind": "none", "id": 0}

var _world: World
var _api: ModApi
var _p: Player
var _frames := 0
var _failed := 0
var _killed: Array = []
var _fallen: Array = []


func _ready() -> void:
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	_register()
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.killed", func(ctx: Dictionary) -> void:
		_killed.append([ctx.attacker.duplicate(), ctx.def_id, ctx.tags.get("ally", -1)]))
	Hooks.on("ally.died", func(ctx: Dictionary) -> void: _fallen.append([ctx.def_id, ctx.owner.duplicate()]))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_flatten()
	_p = _world._create_player(1, "T1", false, HOME)
	_check_sides()
	_check_targets()
	_check_players_attacks()
	_check_kills()
	_check_shots()
	_check_telegraphs()
	_check_following()
	_check_targeting()
	_check_hook()
	_check_cap()
	_check_reconnect()
	print("[test] sides: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _register() -> void:
	var known := Mods.problems.size()
	_api.enemy({"id": "t_brute", "health": 100.0, "speed": 5.0, "damage": 10.0, "attack_range": 2.0,
		"attack_cooldown": 0.5, "gold": 5.0})
	_api.enemy({"id": "t_still", "health": 100.0, "speed": 0.0, "damage": 10.0, "attack_range": 2.0, "gold": 5.0})
	_api.enemy({"id": "t_friend", "side": "players", "health": 100.0, "speed": 5.0, "damage": 10.0,
		"attack_range": 2.0})
	_api.enemy_attack({"id": "t_ring", "shape": "circle", "radius": 3.0, "windup": 0.2, "cooldown": 1.0, "damage": 7.0})
	_api.projectile({"id": "t_bolt", "speed": 40.0, "radius": 0.2, "life": 2.0})
	_check("a definition may name its side", Mods.problems.size(), known)
	_api.enemy({"id": "t_typo", "side": "player"})
	var told := ModCheck.run([]).filter(func(line: String) -> bool: return "t_typo" in line)
	_check("... and a side that reads like a slip is told of", told.size(), 1)


func _check_sides() -> void:
	_clear()
	var e := _world.enemies
	var i := _spawn("t_brute", 5.0)
	_check("an enemy is hostile", [e.side_of(i), e.owner_of(i).kind, e.hostile_count()], ["", "none", 1])
	_check("it takes a side", [e.set_side(i, "players", ME), e.side_of(i), e.owner_of(i)], [true, "players", ME])
	_check("... and no longer counts against the director's limit", [e.alive_count, e.hostile_count()], [1, 0])
	_check("... and back", [e.set_side(i, ""), e.side_of(i), e.hostile_count()], [true, "", 1])
	var friend := _spawn("t_friend", 6.0)
	_check("EnemyDef.side", e.side_of(friend), "players")
	var ally := _world.spawn_ally("t_brute", HOME + Vector3(3.0, 0.0, 0.0), ME)
	_check("spawn_ally", [e.side_of(ally), e.owner_of(ally)], ["players", ME])
	var boss := e.spawn("colossus", HOME + Vector3(0.0, 0.0, 30.0), {}, 1.0) if Content.enemies.has("colossus") else -1
	if boss < 0:
		for def: EnemyDef in Content.enemies.values():
			if not def.boss.is_empty():
				boss = e.spawn(def.id, HOME + Vector3(0.0, 0.0, 30.0), {}, 1.0)
				break
	_check("a boss takes no side", [boss >= 0, e.set_side(boss, "players"), e.side_of(boss)], [true, false, ""])
	e.kill(ally)
	var next := _spawn("t_brute", 8.0)
	_check("the next in its slot starts hostile", [next, e.side_of(next), e.owner_of(next).kind], [ally, "", "none"])
	_clear()
	_check("nothing is left counted", [e.sides.sided, e.sides.allies], [0, 0])


func _check_targets() -> void:
	_clear()
	var e := _world.enemies
	var foe := _spawn("t_brute", 12.0)
	var ally := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, 9.0), ME)
	_steps(0.2)
	_check("a hostile enemy goes for a nearer ally", e.sides.body(e.sides.pick[foe]), {"kind": "enemy", "id": ally})
	_steps(2.0)
	_check("... and strikes it, not the player", [e.hp[ally] < 100.0, _p.hp], [true, 1000.0])

	_clear()
	foe = _spawn("t_still", 9.0)
	ally = _world.spawn_ally("t_brute", HOME + Vector3(0.0, 0.0, 3.0), ME)
	_steps(3.0)
	_check("an ally goes for an enemy and strikes it", [e.hp[foe] < 100.0, _p.hp], [true, 1000.0])

	_clear()
	foe = _spawn("t_still", 14.0)
	var other := _spawn("t_brute", 17.0)
	_p.position = HOME + Vector3(0.0, 0.0, -10.0)
	e.set_side(foe, "rats")
	_steps(2.0)
	_check("enemies of two factions fight each other", [e.hp[foe] < 100.0, e.side_of(foe)], [true, "rats"])
	e.set_side(other, "rats")
	var hp := e.hp[foe]
	_steps(1.0)
	_check("... and those of one do not", e.hp[foe], hp)

	_clear()
	foe = _spawn("t_brute", 3.0)
	_steps(1.0)
	_check("with nobody sided, as ever: the nearest player", [e.sides.active, _p.hp < 1000.0], [false, true])


func _check_players_attacks() -> void:
	_clear()
	var e := _world.enemies
	var ally := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, -3.0), ME)
	var foe := _spawn("t_still", -6.0)
	# High above the level, so nothing of it is in the way of the ray.
	var sky := Vector3(0.0, 300.0, 0.0)
	for slot: int in [ally, foe]:
		e.pos[slot] += sky
	_p.position = HOME + sky
	_p.yaw = 0.0
	var eye := HOME + sky + Vector3(0.0, 0.5, 0.0)
	_check("a ray passes over the ally", _world.aim_ray(eye, Vector3.FORWARD, 30.0, ME).enemy, foe)
	_check("melee too", Array(_world.melee_targets(_p, 8.0, 60.0)), [foe])
	_check("and lightning", Array(_world.chain_targets(eye, 10.0, 3)), [foe])
	_check("and whoever looks for enemies", Array(e.nearest(HOME + sky, 20.0, 8)), [foe])
	_check("... unless it asks", Array(e.nearest(HOME + sky, 20.0, 8, [], true)), [ally, foe])
	_check("a player's damage does not reach it", Combat.deal(_world, ME, _body(ally), 30.0, "physical").is_empty(), true)
	_check("nor a harmful effect", Effects.apply(_world, ME, _body(ally), "stun"), false)
	_check("nor its damage the player", Combat.deal(_world, _body(ally), ME, 30.0, "physical").is_empty(), true)
	_check("an enemy's does reach it", [Combat.deal(_world, _body(foe), _body(ally), 30.0, "physical").is_empty(),
		e.hp[ally]], [false, 70.0])
	_world.friendly_fire = true
	_check("with friendly fire it is hit", [_world.aim_ray(eye, Vector3.FORWARD, 30.0, ME).enemy,
		Combat.deal(_world, ME, _body(ally), 30.0, "physical").is_empty()], [ally, false])
	_world.friendly_fire = false


func _check_kills() -> void:
	_clear()
	var e := _world.enemies
	var ally := _world.spawn_ally("t_brute", HOME + Vector3(2.0, 0.0, 0.0), ME)
	var foe := _spawn("t_still", 4.0)
	var kills: int = _world.counters.kills
	var gold := _p.gold
	_killed.clear()
	Combat.deal(_world, _body(ally), _body(foe), 1000.0, "physical")
	_check("an ally's kill counts for its owner", [_killed, _world.counters.kills - kills, _p.gold > gold],
		[[[ME, "t_still", ally]], 1, true])
	foe = _spawn("t_still", 4.0)
	var rat := _spawn("t_still", 6.0)
	e.set_side(rat, "rats")
	kills = _world.counters.kills
	gold = _p.gold
	_killed.clear()
	Combat.deal(_world, _body(rat), _body(foe), 1000.0, "physical")
	_check("enemies killing each other pay nobody", [_killed.size(), _world.counters.kills - kills, _p.gold - gold],
		[1, 0, 0.0])
	_killed.clear()
	_fallen.clear()
	kills = _world.counters.kills
	Combat.deal(_world, NOBODY, _body(ally), 1000.0, "pure")
	_check("a fallen ally is no kill", [_killed, _world.counters.kills - kills, _fallen],
		[[], 0, [["t_brute", ME]]])


func _check_shots() -> void:
	_clear()
	var e := _world.enemies
	var ally := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, -4.0), ME)
	var foe := _spawn("t_still", -8.0)
	var from := HOME + Vector3(0.0, 0.9, 0.0)
	var fly := func(shooter: Dictionary, damage: float) -> void:
		# An enemy's shot starts past the player, whom it would hit at once.
		var start := from if shooter.kind == "player" else from + Vector3.FORWARD
		_world.projectiles.spawn("t_bolt", shooter, start, Vector3.FORWARD * 40.0, damage)
		for k in 20:
			_world.projectiles.step(DT)
	fly.call(ME, 10.0)
	_check("a player's projectile passes the ally", [e.hp[ally], e.hp[foe]], [100.0, 90.0])
	var friend := _world.spawn_ally("t_still", HOME + Vector3(0.0, 0.0, -2.0), ME)
	fly.call(_body(friend), 10.0)
	_check("an ally's passes allies and players", [e.hp[ally], e.hp[friend], e.hp[foe], _p.hp], [100.0, 100.0, 80.0, 1000.0])
	e.kill(friend)
	fly.call(_body(foe), 10.0)
	_check("an enemy's stops in an ally", [e.hp[ally], e.hp[foe]], [90.0, 80.0])
	var shot := _world.shot_ray(_body(foe), e.center_of(foe), Vector3.BACK, 30.0)
	_check("... and so does its ray", shot.body, _body(ally))


func _check_telegraphs() -> void:
	_clear()
	var e := _world.enemies
	var ally := _world.spawn_ally("t_still", HOME + Vector3(1.5, 0.0, 0.0), ME)
	var foe := _spawn("t_still", 2.0)
	var cast := func(caster: int) -> void:
		_world.enemy_attacks.cast(Content.enemy_attacks["t_ring"], caster, HOME)
		for k in 15:
			_world.enemy_attacks.step(DT)
		_world.enemy_attacks.clear()
	var attack: EnemyAttackDef = Content.enemy_attacks["t_ring"]
	attack.at = "target"
	_p.position = e.pos[foe]
	cast.call(ally)
	_check("an ally's attack hits the enemy, not the player in it", [e.hp[foe] < 100.0, _p.hp], [true, 1000.0])
	_p.position = e.pos[ally]
	var hp := e.hp[ally]
	cast.call(foe)
	_check("an enemy's hits ally and player alike", [e.hp[ally] < hp, _p.hp < 1000.0], [true, true])


func _check_following() -> void:
	_clear()
	var e := _world.enemies
	var ally := _world.spawn_ally("t_brute", HOME + Vector3(0.0, 0.0, 12.0), ME)
	_steps(3.0)
	var near := e.pos[ally].distance_to(_p.position)
	_check("it walks to its owner and stays near", [near < 5.0, near > 1.0], [true, true])
	_p.position = HOME + Vector3(0.0, 0.0, -70.0)
	_steps(0.2)
	_check("far behind, it appears beside them", e.pos[ally].distance_to(_p.position) < 5.0, true)
	var post := _spawn("t_still", -68.0)
	e.posts[post] = e.pos[post]
	var hp := e.hp[post]
	_steps(2.0)
	_check("it leaves a sleeping camp alone", e.hp[post], hp)
	_p.alive = false
	var at := e.pos[ally]
	_steps(1.0)
	_check("with its owner down and nobody else, it stands", e.pos[ally].distance_to(at) < 1.0, true)
	_p.alive = true


func _check_targeting() -> void:
	_clear()
	var e := _world.enemies
	var foe := _spawn("t_brute", 10.0)
	_world.set_targeting(ME, {"hidden": true}, "test:cloak")
	var at := e.pos[foe]
	_steps(2.0)
	_check("nobody goes for a hidden player", [e.sides.pick[foe], e.pos[foe].distance_to(at) < 0.5, _p.hp],
		[0, true, 1000.0])
	_world.set_targeting(ME, {}, "test:cloak")
	_steps(1.0)
	_check("taken back, they are seen again", e.pos[foe].distance_to(at) > 2.0, true)

	_clear()
	foe = _spawn("t_brute", 10.0)
	var decoy := _spawn("t_still", 22.0)
	e.set_side(decoy, "players")
	_world.set_targeting(_body(decoy), {"weight": 10.0}, "test:decoy")
	_steps(0.2)
	_check("a decoy draws from further", e.sides.body(e.sides.pick[foe]), _body(decoy))
	_world.set_targeting(ME, {"weight": 20.0}, "test:taunt")
	_steps(0.3)
	_check("a taunt draws more still", e.sides.body(e.sides.pick[foe]), ME)
	_world.set_targeting(ME, {}, "test:taunt")


func _check_hook() -> void:
	_clear()
	var e := _world.enemies
	var foe := _spawn("t_brute", 5.0)
	var bait := _spawn("t_still", 14.0)
	var asked := []
	var mind := func(ctx: Dictionary) -> void:
		if ctx.enemy == foe:
			asked.append(ctx.target.duplicate())
			ctx.target = _body(bait)
	Hooks.on("enemy.target", mind)
	_steps(1.0)
	_check("enemy.target sees the choice and changes it", [asked[0], e.sides.body(e.sides.pick[foe]),
		e.pos[foe].z > HOME.z + 6.0], [ME, _body(bait), true])
	_check("... about five times a second", asked.size() <= 7, true)
	Hooks.off("enemy.target", mind)


func _check_cap() -> void:
	_clear()
	var rule: Variant = Dials.of("ally_max")
	Dials.set_rule("ally_max", 2.0, "test")
	var a := _world.spawn_ally("t_brute", HOME, ME)
	var b := _world.spawn_ally("t_brute", HOME, ME)
	var c := _world.spawn_ally("t_brute", HOME, ME)
	var foe := _spawn("t_brute", 9.0)
	_check("no more allies than the rule allows", [a >= 0, b >= 0, c, _world.enemies.set_side(foe, "players")],
		[true, true, -1, false])
	Dials.set_rule("ally_max", float(rule), "test")


func _check_reconnect() -> void:
	_clear()
	_api.look({"id": "t_mark", "tint": Color.GREEN})
	var who := _world._create_player(5, "T5", false, HOME)
	var mine := _world.spawn_ally("t_brute", HOME, {"kind": "player", "id": 5})
	_world.set_look({"kind": "player", "id": 5}, "t_mark")
	_world._on_peer_left(who.peer_id, who.player_name)
	_world._join_player(6, "T5", "")
	_check("a player who reconnects keeps the look they wore", _world.looks_of({"kind": "player", "id": 6}),
		PackedStringArray(["t_mark"]))
	_check("... and the ally that was theirs", _world.enemies.owner_of(mine), {"kind": "player", "id": 6})
	_world.players[6].queue_free()
	_world.players.erase(6)


# --- Helpers -------------------------------------------------------------------

func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.enemies.sides.clear_targeting()
	_p.position = HOME
	_p.hp = 1000.0


func _spawn(id: String, away: float) -> int:
	return _world.enemies.spawn(id, HOME + Vector3(0.0, 0.0, away), {}, 1.0)


func _body(slot: int) -> Dictionary:
	return {"kind": "enemy", "id": slot}


func _steps(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)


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
