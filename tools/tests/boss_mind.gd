extends Node
## How a boss chooses its attacks (BossMind), on a real server-side World: only those of its phase, by what would catch
## whom, ahead of one who runs but never through a wall, in chains and with shorter rests as it is worn down; the hook
## "boss.choose"; and that every boss's chains name attacks there are. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_mind.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const TestBoss := preload("res://tools/tests/lib/test_boss.gd")
const Walker := preload("res://tools/tests/lib/walking_boss.gd")
const DT := NetConst.PHYS_DT

var _world: World
var _a: Player
var _b: Player
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/pawnbroker/mod.json"))
	# A boss with phases, as a mod may make one: the game's own have one phase each.
	TestBoss.install(false)
	Walker.install()
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	# This is the mind of a boss without a head (warband.gd has the others).
	Heads.off()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_a = _player(1)
	_b = _player(2)
	_at = _world.boss_fight.point()
	_check_chains_named()
	_check_phase()
	_check_ahead()
	_check_whom()
	_check_rest()
	_check_moves()
	_check_hook()
	_check_every_boss()
	_check_health()
	print("[test] boss_mind: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_chains_named() -> void:
	for def: EnemyDef in Content.enemies.values():
		# A lesser one has too few attacks for chains, and the one of the tests none.
		if def.boss.is_empty() or def.boss.get("mini", false) or def.id == "test_boss":
			continue
		var chains: Dictionary = def.boss.get("chains", {})
		var unknown: Array = []
		for id: String in chains:
			for one: String in [id] + (chains[id] as Array):
				if not Content.enemy_attacks.has(one):
					unknown.append(one)
		_check("%s has chains, of attacks there are" % def.id, [chains.is_empty(), unknown], [false, []])


## An attack with "moves": the boss walks on at that share of its speed, starts nothing else, and is free after it.
func _check_moves() -> void:
	var e := _world.enemies
	var slot := _boss("walker")
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_send_off(_b)
	var spit := EnemyAttackDef.new({"id": "walker_spit", "shape": "volley", "projectile": "walker_clod", "windup": 0.5,
		"duration": 0.5, "recover": 0.5, "max_range": 70.0, "moves": 0.4, "muzzle": Vector3(0.0, 5.0, 0.0)})
	var go := func() -> float:
		e._behave(slot, e.defs[e.etype[slot]], DT, 1, _a.position, 30.0, _world.alive_player_targets())
		return snappedf(e._turn.direction.length(), 0.01)
	_check("a boss walks at its own pace", go.call(), 1.0)
	_world.enemy_attacks.cast(spit, slot, e.pos[slot])
	_check("... slower while it spits, but it does walk", [go.call(), e.rooted[slot] <= 0.0], [0.4, true])
	_check("... and starts nothing else", e.ready_for(slot, "walker_slam"), false)
	var from := e.pos[slot]
	e.pos[slot] += Vector3(4.0, 0.0, 0.0)
	for k in roundi(1.6 / DT):
		_world.enemy_attacks.step(DT)
	_check("after it, at its own pace again", [_world.enemy_attacks.is_striding(slot), go.call()], [false, 1.0])
	_world.enemy_attacks.end_casts()
	e.pos[slot] = from
	e.kill(slot)


## A phase that replaces the attacks takes the old ones away.
func _check_phase() -> void:
	var def: EnemyDef = Content.enemies.test_boss
	var phases: Array = def.boss.phases.duplicate(true)
	def.boss.phases[2].attacks = ["test_quake", "test_leap", "test_beams"]
	var fight := _world.boss_fight.call_boss("test_boss", _at)
	for k in 1200:
		_world.boss_fight.step(DT)
		if _world.boss_fight.fight(fight).get("stage", "") == "fight":
			break
	var slot: int = _world.boss_fight.fight(fight).slot
	_world.enemy_attacks.end_casts()
	for share: float in [0.5, 0.1]:
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * share
		_world.boss_fight.step(DT)
	_check("the boss of the tests is in its last phase", _world.boss_fight.fight(fight).phase, 3)
	_place(_a, Vector3(13.0, 0.0, 0.0))
	_place(_b, Vector3(0.0, 0.0, 13.0))
	var used := _uses(slot, 60)
	var given: Array = def.boss.phases[2].attacks
	_check("... and uses nothing its list leaves out", used.keys().filter(func(id: String) -> bool: return id not in given), [])
	_check("... but several of its own", used.size() >= 3, true)
	_check("... though it still holds what gave the others", _world.enemies.items[slot].has("test_brood"), true)
	_world.boss_fight.end_fight(fight)
	def.boss.phases = phases


func _check_ahead() -> void:
	var slot := _boss("walker")
	var mind := _world.enemy_attacks.boss_mind
	_place(_a, Vector3(10.0, 0.0, 0.0))
	_send_off(_b)
	var still := mind.foresee([[1, _a.position]], 1.0, _at)
	_check("one who stands is struck where they stand", still[0][1], _a.position)
	_a.velocity = Vector3(0.0, 0.0, 3.0)
	var there: Vector3 = mind.foresee([[1, _a.position]], 1.0, _at)[0][1]
	_check("one who runs, where they will be", there.distance_to(_a.position + Vector3(0.0, 0.0, 3.0)) < 0.7, true)
	_check("... going round the boss", absf(_flat(there - _at) - 10.0) < 0.01, true)
	_a.velocity = Vector3(0.0, 0.0, 60.0)
	there = mind.foresee([[1, _a.position]], 1.0, _at)[0][1]
	_check("... but no farther than it may lead", there.distance_to(_a.position) <= BossMind.MOST_AHEAD + 1.0, true)
	_a.velocity = Vector3(0.0, 0.0, 6.0)
	_world.level.put_box("wall", _a.position + Vector3(0.0, 3.0, 4.0), Vector3(12.0, 8.0, 1.0))
	there = mind.foresee([[1, _a.position]], 1.2, _at)[0][1]
	_check("... nor through a wall", there.z < _a.position.z + 4.0 and there.y < _a.position.y + 2.0, true)
	_world.level.take_box("wall")
	# The Guardian's leap, as it is cast.
	var leap: EnemyAttackDef = Content.enemy_attacks.guardian_leap
	_world.enemy_attacks.cast(leap, slot, _at, 1.0, 1)
	var to: Vector3 = _world.enemy_attacks.casts[-1].telegraph.points[0]
	_check("a leap meant for a runner comes down ahead of them", to.z > _a.position.z + 2.0, true)
	_world.enemy_attacks.end_casts()
	_world.enemy_attacks.cast(leap, slot, _at)
	to = _world.enemy_attacks.casts[-1].telegraph.points[0]
	_check("... cast plainly, on where they stand", absf(to.z - _a.position.z) < 0.1, true)
	_world.enemy_attacks.end_casts()
	# A mod's shape is told the same, and only while it is aimed.
	var spout: EnemyAttackDef = Content.enemy_attacks.keeper_spout
	_world.enemy_attacks.cast(spout, slot, _at, 1.0, 1)
	to = _world.enemy_attacks.casts[-1].telegraph.points[0]
	_check("the spouts too", to.z > _a.position.z + 2.0, true)
	_check("... and nothing of it stays", _world.enemy_attacks.aims_at(), _world.alive_player_targets())
	_world.enemy_attacks.end_casts()
	_a.velocity = Vector3.ZERO
	_world.enemies.kill(slot)


## Its arms only for who is in their reach, and rather where they catch two.
func _check_whom() -> void:
	var slot := _boss("walker")
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_send_off(_b)
	var used := _uses(slot, 40)
	_check("no arms swept at who is far off", used.has("walker_swipe_right") or used.has("walker_swipe_left"), false)
	_check("... what reaches them is used", used.has("walker_spit"), true)
	var def: EnemyAttackDef = Content.enemy_attacks.walker_swipe_right
	var mind := _world.enemy_attacks.boss_mind
	var one := [[1, _at + Vector3(6.0, 0.0, 0.0)], [2, _at + Vector3(200.0, 0.0, 0.0)]]
	var two := [[1, _at + Vector3(6.0, 0.0, 0.0)], [2, _at + Vector3(6.0, 0.0, 2.0)]]
	_check("a blow that catches two is worth more", mind._worth(def, slot, two, two, 0) > mind._worth(def, slot, one, one, 0), true)
	_world.enemies.kill(slot)


func _check_rest() -> void:
	var slot := _boss("walker")
	var mind := _world.enemy_attacks.boss_mind
	var pause := Dials.of("enemy_attack_pause")
	var rest := func(c: Dictionary, id: String) -> float:
		c.busy = 0.0
		mind.begun(slot, c, id)
		return snappedf(c.wait / pause, 0.01)
	var fresh := {"busy": 0.0, "wait": 0.0}
	_check("unhurt it rests in full where no chain begins", rest.call(fresh, "walker_slam"), 1.0)
	_check("... hardly at all where one does", rest.call(fresh, "walker_vines"), BossMind.LINK_REST)
	_check("... and in full after its link", rest.call(fresh, "walker_slam"), 1.0)
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.2
	var worn := {"busy": 0.0, "wait": 0.0}
	_check("worn down it rests less", rest.call(worn, "walker_slam"), 0.6)
	_check("... and its chain", rest.call(worn, "walker_swipe_right"), BossMind.LINK_REST)
	_check("... has one link more", rest.call(worn, "walker_swipe_left"), BossMind.LINK_REST)
	_check("... before the full rest", rest.call(worn, "walker_swipe_right"), 1.0)
	_world.enemies.kill(slot)


func _check_hook() -> void:
	var slot := _boss("walker")
	_place(_a, Vector3(6.0, 0.0, 0.0))
	_place(_b, Vector3(8.0, 0.0, 0.0))
	var only := func(ctx: Dictionary) -> void:
		ctx.scores.clear()
		ctx.scores["walker_slam"] = 1.0
	Hooks.on("boss.choose", only)
	_check("a mod may choose for it", _uses(slot, 10).keys(), ["walker_slam"])
	Hooks.off("boss.choose", only)
	var none := func(ctx: Dictionary) -> void: ctx.scores.clear()
	Hooks.on("boss.choose", none)
	_check("... or let it wait", _uses(slot, 10), {})
	Hooks.off("boss.choose", none)
	_world.enemies.kill(slot)


## Every boss finds something to do near, far off and at one in the air, whatever the target does.
func _check_every_boss() -> void:
	for def: EnemyDef in Content.enemies.values():
		if def.boss.is_empty() or def.id == "test_boss":
			continue
		var slot := _boss(def.id)
		var places := [Vector3(5.0, 0.0, 0.0), Vector3(25.0, 0.0, 0.0), Vector3(20.0, 20.0, 0.0)]
		if def.boss.get("mini", false):  # a lesser one may have nothing for one so high up
			places.pop_back()
		for off: Vector3 in places:
			_place(_a, off)
			_send_off(_b)
			_a.velocity = Vector3(0.0, 0.0, 7.0)
			_check("%s attacks at %s" % [def.id, off], _uses(slot, 20).is_empty(), false)
		_a.velocity = Vector3.ZERO
		_world.enemies.kill(slot)


## Its health grows ever faster with the difficulty.
func _check_health() -> void:
	var health := {}
	for hard: float in [1.0, 5.0]:
		_world.difficulty = hard
		var fight := _world.boss_fight.call_boss("rotten_treant", _at, {"count_players": false})
		for k in 1200:
			_world.boss_fight.step(DT)
			if _world.boss_fight.fight(fight).get("stage", "") == "fight":
				break
		health[hard] = float(_world.boss_fight.fight(fight).max_hp)
		_world.boss_fight.end_fight(fight)
	_check("its health at difficulty 5", absf(health[5.0] / health[1.0] - (1.0 + 2.15 * pow(4.0, 1.3))) < 0.01, true)


## What a boss attacks with in so many choices, nothing on its cooldown: id -> times.
func _uses(slot: int, times: int) -> Dictionary:
	var used := {}
	var note := func(ctx: Dictionary) -> void:
		if ctx.enemy == slot:
			used[ctx.attack] = int(used.get(ctx.attack, 0)) + 1
	Hooks.on("enemy.telegraph", note)
	var c: Dictionary = _world.enemy_attacks.carriers[slot]
	for k in times:
		for id: String in c.cooldowns:
			c.cooldowns[id] = 0.0
		c.wait = 0.0
		c.busy = 0.0
		_world.enemy_attacks.step(DT)
		_world.enemy_attacks.end_casts()
		_world.projectiles.clear()
	Hooks.off("enemy.telegraph", note)
	return used


func _boss(id: String) -> int:
	var slot := _world.enemies.spawn(id, _at)
	_world.enemies.appearing[slot] = 0.0
	var phases: Array = (Content.enemies[id] as EnemyDef).boss.phases
	_world.enemies.add_items(slot, phases[0].get("items", {}))
	_world.enemy_attacks.watch(slot)
	return slot


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	return p


## `off`: metres from the boss, y over the ground there.
func _place(p: Player, off: Vector3) -> void:
	var at := _world.level.clamp_inside(_at + Vector3(off.x, 0.0, off.z))
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + off.y, at.z))
	p.velocity = Vector3.ZERO


## Out of reach of everything, on the other side of the map.
func _send_off(p: Player) -> void:
	_place(p, -Vector3(_at.x, 0.0, _at.z).normalized() * 115.0 - _at)


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
