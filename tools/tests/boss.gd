extends Node
## The finale on a real server-side World with a boss of the tests (lib/test_boss.gd; the game's own is in treant.gd): the boss point, the boss's arrival and
## phases, telegraphed attacks that hit only who stays in them, winning, the new run after it, and what mods
## can change. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const TestBoss := preload("res://tools/tests/lib/test_boss.gd")
const DT := 1.0 / 30.0
const NOBODY := {"kind": "none"}

var _world: World
var _a: Player
var _b: Player
var _point: Vector3
var _frames := 0
var _failed := 0
var _phases: Array = []
var _ended: Array = []
var _finales: Array = []
var _cancel_finale := false
var _cancel_telegraph := false


func _ready() -> void:
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	TestBoss.install()
	# Only what the fight itself brings.
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("boss.phase", func(ctx: Dictionary) -> void: _phases.append(ctx.phase))
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	Hooks.on("finale.start", func(ctx: Dictionary) -> void:
		_finales.append(ctx.finale)
		ctx.cancel = _cancel_finale)
	Hooks.on("enemy.telegraph", func(ctx: Dictionary) -> void: ctx.cancel = _cancel_telegraph)
	# Each blow is checked where it is meant to land; with their heads bosses lead them (warband.gd).
	Heads.off()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_point = _world.boss_fight.point()
	_a = _player(1)
	_b = _player(2)
	_check_data()
	_check_activation()
	_check_attacks()
	_check_phases()
	_check_reuse()
	_check_win()
	_check_new_run()
	_check_own_finale()
	_check_defeat()
	print("[test] boss: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("the boss is one", BossFight.bosses(), ["test_boss"] as Array[String])
	var def: EnemyDef = Content.enemies["test_boss"]
	for phase: Dictionary in def.boss.phases:
		for item: String in phase.items:
			_check("phase item %s exists" % item, Content.items.has(item), true)
			for id: String in (Content.items[item] as ItemDef).enemy_attacks:
				_check("... its attack %s too" % id, Content.enemy_attacks.has(id), true)
	_world.difficulty = 50.0
	var rolled := false
	for i in 300:
		rolled = rolled or _world.director._pick().id == "test_boss"
	_world.difficulty = 1.0
	_check("the director never rolls it", rolled, false)


func _check_activation() -> void:
	var fight := _world.boss_fight
	_place(_a, _point + Vector3(15.0, 0.0, 0.0))
	_place(_b, _point + Vector3(20.0, 0.0, 0.0))
	_world.player_interact(_a)
	_check("too far from the point", fight.stage, "idle")
	_place(_a, _point + Vector3(2.0, 0.0, 0.0))
	_world.player_interact(_a)
	_check("interact by the point activates it", fight.stage, "arriving")
	_check("... only once", fight.try_activate(_a), false)
	_check("the arrival is telegraphed", _world.enemy_attacks.casts.size(), 1)
	_check("... no boss yet", _world.enemies.alive_count, 0)
	var hp := _a.hp
	_run(2.0)
	_check("no damage during the windup", _a.hp >= hp, true)
	_run(1.0)
	_check("the arrival hits who stayed", _a.hp < hp, true)
	_check("... not who was away", _b.hp, _b.stats.max_health, 0.01)
	_check("the boss is there", fight.stage, "fight")
	_check("... in its first phase", fight.phase, 1)
	_check("... with its items", _world.enemies.items[fight.slot], {"guardian_fists": 1})
	_check("health scales with two players", _world.enemies.max_hp[fight.slot], 3000.0 * 1.8, 100.0)
	_check("clients are told", fight.state().stage, "fight")
	_quiet()


func _check_attacks() -> void:
	var fight := _world.boss_fight
	var slot := fight.slot
	var at := _world.enemies.pos[slot]
	# The cone: towards the nearest player, not behind the boss.
	_place(_a, at + Vector3(6.0, 0.0, 0.0))
	_place(_b, at + Vector3(-7.0, 0.0, 0.0))
	_check_attack("guardian_slam", "the player in front", "the one behind")
	# The shockwave: jumped over.
	_place(_a, at + Vector3(5.0, 0.0, 0.0))
	_place(_b, at + Vector3(0.0, 0.0, 5.0))
	var jumper := _b.position
	_heal()
	_cast("guardian_stomp")
	_b.position = jumper + Vector3(0.0, 1.4, 0.0)
	_finish_casts()
	_check("stomp hits who stands", _hurt(_a), true)
	_check("... not who jumps", _hurt(_b), false)
	# Rocks from above: step aside.
	_place(_a, at + Vector3(20.0, 0.0, 0.0))
	_place(_b, at + Vector3(0.0, 0.0, 20.0))
	_heal()
	_cast("guardian_quake")
	_place(_b, _b.position + Vector3(6.0, 0.0, 0.0))
	_finish_casts()
	_check("quake hits who stays", _hurt(_a), true)
	_check("... not who steps aside", _hurt(_b), false)
	# The leap: the boss ends up where the nearest player stood.
	_place(_a, at + Vector3(13.0, 0.0, 0.0))
	_place(_b, at + Vector3(-16.0, 0.0, 0.0))
	_heal()
	var there := _a.position
	_cast("guardian_leap")
	_place(_a, there + Vector3(0.0, 0.0, 8.0))
	_finish_casts()
	_check("leap: the boss jumps to the circle", Vector2(_world.enemies.pos[slot].x - there.x,
		_world.enemies.pos[slot].z - there.z).length(), 0.0, 0.5)
	_check("... and misses who left it", _hurt(_a), false)
	_world.enemies.pos[slot] = at
	_cancel_telegraph = true
	_check("a hook can cancel a telegraph", _cast("guardian_stomp"), false)
	_cancel_telegraph = false


## One attack with _a inside it and _b outside.
func _check_attack(id: String, inside: String, outside: String) -> void:
	_heal()
	_cast(id)
	_check("%s: a telegraph first" % id, _hurt(_a), false)
	_finish_casts()
	_check("... then it hits %s" % inside, _hurt(_a), true)
	_check("... not %s" % outside, _hurt(_b), false)


func _check_phases() -> void:
	var fight := _world.boss_fight
	var slot := fight.slot
	var at := _world.enemies.pos[slot]
	var max_hp := _world.enemies.max_hp[slot]
	_phases.clear()
	_world.enemies.hp[slot] = max_hp * 0.6
	fight.step(DT)
	_check("under 65% health: phase 2", fight.phase, 2)
	_check("... summons", "guardian_brood" in _world.enemy_attacks.attacks_of(slot), true)
	_place(_a, at + Vector3(20.0, 0.0, 0.0))
	_place(_b, at + Vector3(-20.0, 0.0, 0.0))
	_cast("guardian_brood")
	_finish_casts()
	var ids: Array = []
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1 and i != slot:
			ids.append(_world.enemies.defs[_world.enemies.etype[i]].id)
	_check("a wave of spiders and wisps, more for two players", [ids.count("spider"), ids.count("wisp")], [8, 3])
	for i in _world.enemies.size:
		if i != slot:
			_world.enemies.kill(i)
	var speed := _world.enemies.speed[slot]
	_world.enemies.hp[slot] = max_hp * 0.29
	fight.step(DT)
	_check("under 30% health: phase 3", fight.phase, 3)
	_check("... health kept", _world.enemies.hp[slot], max_hp * 0.29, 1.0)
	_check("... faster", _world.enemies.speed[slot] > speed * 1.2, true)
	_check("... attacks faster", _world.enemies.fx_attack[slot] > 1.2, true)
	_check("boss.phase for each", _phases, [2, 3])
	_quiet()

	# Beams: they sweep the arena and are jumped over.
	_place(_a, at + Vector3(14.0, 0.0, 0.0))
	_place(_b, at + Vector3(0.0, 0.0, 14.0))
	_b.position.y += 1.3
	_heal()
	_cast("guardian_beams")
	var cast: Dictionary = _world.enemy_attacks.casts[-1]
	for i in int(1.7 / DT):
		_world.enemy_attacks.step(DT)
	_check("beams warn before burning", _hurt(_a), false)
	_check("... a joining player would see them", _world.enemy_attacks.telegraphs().size(), 1)
	_finish_casts()
	_check("beams sweep over a standing player", _hurt(_a), true)
	_check("... not over a jumping one", _hurt(_b), false)
	_check("... and end", cast.left <= 0.0, true)

	# Control is resisted, damage over time is not.
	var me := {"kind": "enemy", "id": slot}
	Effects.apply(_world, NOBODY, me, "freeze")
	Effects.apply(_world, NOBODY, me, "burn")
	var fx := _world.enemies
	var n := Effects.defs().size()
	_check("a freeze lasts a fifth", fx.fx_time[slot * n + Effects.index_of("freeze")], 1.5 * 0.2, 0.01)
	_check("a burn lasts in full", fx.fx_time[slot * n + Effects.index_of("burn")], 3.0, 0.01)
	fx._clear_effects(slot)


func _check_reuse() -> void:
	var golem := _world.enemies.spawn("golem", _point + Vector3(0.0, 0.0, -10.0), {"guardian_eye": 1}, 1.0)
	_check("any enemy with a boss item attacks like it", _world.enemy_attacks.carriers.has(golem), true)
	for i in int(2.0 / DT):
		_world.enemy_attacks.step(DT)
	var of_golem := _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.slot == golem)
	_check("... it casts its beams", of_golem.size(), 1)
	_world.enemies.kill(golem)
	_world.enemy_attacks.step(DT)
	_check("... and they die with it", _world.enemy_attacks.casts.filter(
		func(c: Dictionary) -> bool: return c.slot == golem).size(), 0)


func _check_win() -> void:
	var fight := _world.boss_fight
	# What a boss does by default; the way off the planet is in evacuation.gd.
	var data: Dictionary = (Content.enemies["test_boss"] as EnemyDef).boss
	_check("its finale", data.finale, "evacuation")
	data.erase("finale")
	_cast("guardian_stomp")
	_ended.clear()
	_finales.clear()
	_world.enemies.hp[fight.slot] = 1.0
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": fight.slot}, 1000.0, "pure", 0.0)
	_check("killing the boss wins the run", [_world.run_over, _ended], [true, [true]])
	_check("... through the finale", _finales, ["victory"])
	_check("... the boss is dead", fight.stage, "dead")
	_check("... nothing left to strike", _world.enemy_attacks.casts.size(), 0)


func _check_new_run() -> void:
	var fight := _world.boss_fight
	_world._reset_run()
	_check("a new run", _world.run_over, false)
	_check("... the point waits again", [fight.stage, fight.phase], ["idle", 0])
	_check("... no enemies, attacks or carriers", [_world.enemies.alive_count, _world.enemy_attacks.casts.size(),
		_world.enemy_attacks.carriers.size()], [0, 0, 0])


func _check_own_finale() -> void:
	var fight := _world.boss_fight
	_cancel_finale = true
	_ended.clear()
	_place(_a, _point + Vector3(2.0, 0.0, 0.0))
	_check("activated again", fight.try_activate(_a), true)
	_place(_a, _point + Vector3(30.0, 0.0, 0.0))
	_run(3.0)
	_check("... and arrived", fight.stage, "fight")
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": fight.slot}, 1.0e7, "pure", 0.0)
	_check("a mod can keep the run going after the boss", [_world.run_over, fight.stage], [false, "dead"])
	_world.finish_run(true)
	_check("... and end it when it likes", _ended, [true])
	_cancel_finale = false
	_world._reset_run()


func _check_defeat() -> void:
	var fight := _world.boss_fight
	_place(_a, _point + Vector3(2.0, 0.0, 0.0))
	fight.try_activate(_a)
	_run(3.0)
	_ended.clear()
	for p: Player in [_a, _b]:
		Combat.deal(_world, NOBODY, {"kind": "player", "id": p.peer_id}, 1.0e7, "pure", 0.0)
	_check("everyone dead by the boss: lost", _ended, [false])
	_world._reset_run()
	_check("... and the point is free again", fight.stage, "idle")


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	p.mana = p.stats.max_mana
	return p


## Puts a player on the ground at x, z.
func _place(p: Player, at: Vector3) -> void:
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))


func _run(seconds: float) -> void:
	for i in int(seconds / NetConst.PHYS_DT):
		_world._server_tick(NetConst.PHYS_DT)


## The boss starts nothing on its own: each check casts what it wants.
func _quiet() -> void:
	var slot := _world.boss_fight.slot
	_world.enemy_attacks.carriers[slot].wait = 1.0e9
	_world.enemy_attacks.casts.clear()
	_world.enemies.attack_cd[slot] = 1.0e9


func _cast(id: String) -> bool:
	var slot := _world.boss_fight.slot
	return _world.enemy_attacks.cast(Content.enemy_attacks[id], slot, _world.enemies.pos[slot])


## Only the attacks run, so players stay where they were put.
func _finish_casts() -> void:
	var left := int(12.0 / DT)
	while not _world.enemy_attacks.casts.is_empty() and left > 0:
		_world.enemy_attacks.step(DT)
		left -= 1


func _heal() -> void:
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
