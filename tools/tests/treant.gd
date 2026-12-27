extends Node
## The first boss, the Rotten Tree, on a real server-side World: one phase, blows that fling players and other enemies
## (these unhurt), the wave that is jumped over, the vines that throw enemies at the players, and a boss that only acts by
## attacks shown beforehand. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/treant.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}
const TreantFx := preload("res://mods/core/treant_fx.gd")

var _world: World
var _a: Player
var _b: Player
var _boss := -1
## How many times its ordinary size it is: the metres of its blows below are those of the ordinary one.
var _big := 1.0
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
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
	_a = _player(1)
	_b = _player(2)
	_big = (Content.enemies.rotten_treant as EnemyDef).size_scale()
	_check_data()
	_check_fight()
	_check_swipe()
	_check_slam()
	_check_wave_limits()
	_check_vines()
	_check_caught()
	_check_nobody_near()
	_check_toss()
	_check_walk()
	_check_late_roar()
	print("[test] treant: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("the only boss", BossFight.bosses(), ["rotten_treant"] as Array[String])
	var def: EnemyDef = Content.enemies.rotten_treant
	_check("its name", tr(def.name_key), "Гнилое древо")
	_check("over four golems tall", def.height > 4.0 * (Content.enemies.golem as EnemyDef).height, true)
	_check("one phase", (def.boss.phases as Array).size(), 1)
	for item: String in def.boss.phases[0].items:
		for id: String in (Content.items[item] as ItemDef).enemy_attacks:
			var attack: EnemyAttackDef = Content.enemy_attacks[id]
			var flings: EnemyAttackDef = Content.enemy_attacks[attack.throws] if attack.shape == "vines" else attack
			_check("%s flings players" % id, flings.knock >= 10.0 and flings.knock_up > 0.0, true)
			if attack.shape != "volley":  # its shots fly past everybody but players
				_check("... and enemies", flings.shove, true)
	_check("the mods are in order", ModCheck.run([]).filter(func(s: String) -> bool: return "treant" in s), [])


func _check_fight() -> void:
	var fight := _world.boss_fight
	_place(_a, fight.point() + Vector3(2.0, 0.0, 0.0))
	_place(_b, fight.point() + Vector3(30.0, 0.0, 0.0))
	_check("activated", fight.try_activate(_a), true)
	for k in int((float((Content.enemy_attacks.treant_arrival as EnemyAttackDef).windup) + 0.2) / DT):
		_world._server_tick(DT)
	_check("it is there", [fight.stage, fight.phase], ["fight", 1])
	_check("its arrival threw the player back", _flat(_a.position - fight.point()) > 4.0 or _a.velocity.length() > 5.0, true)
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.05
	fight.step(DT)
	_check("nearly dead, still the one phase", fight.phase, 1)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]
	_quiet()


func _check_swipe() -> void:
	for id: String in ["treant_swipe_right", "treant_swipe_left"]:
		_fresh(Vector3(5.0, 0.0, 0.0), Vector3(-6.0, 0.0, 0.0))
		var hit := _enemy("spider", Vector3(4.0, 0.0, 3.0))
		var behind := _enemy("spider", Vector3(-4.0, 0.0, 0.0))
		var wisp := _enemy("wisp", Vector3(5.0, 0.0, -2.0))
		_cast(id)
		_check("%s: shown first" % id, [_hurt(_a), _a.velocity], [false, Vector3.ZERO])
		_strike()
		_check("... it hurts who is in front", [_hurt(_a), _hurt(_b)], [true, false])
		_check("... and flings him away and up", _a.velocity.x > 10.0 and _a.velocity.y > 5.0, true)
		_check("... off his feet", [_a.motor.grounded, _a.motor.carry], [false, true])
		_check("... who is behind stays", _b.velocity, Vector3.ZERO)
		_check("enemies in it are flung", [_world.enemies.tossed[hit], _world.enemies.tossed[wisp]],
			[EnemyWorld.TOSSED, EnemyWorld.TOSSED])
		_check("... but not hurt", [_full(hit), _full(wisp)], [true, true])
		_check("... those behind it stay", _world.enemies.tossed[behind], 0)
		_check("... nor is it itself", _world.enemies.tossed[_boss], 0)
		var from := _world.enemies.pos[hit]
		_world.enemies_frozen = true
		_fly(2.0)
		_world.enemies_frozen = false
		_check("a flung spider lands metres away", _flat(_world.enemies.pos[hit] - from) > 4.0, true)
		_check("... on the ground", _above_ground(hit), 0.0, EnemyWorld.STEP_UP)
		_check("... a wisp at its own height", _above_ground(wisp), (Content.enemies.wisp as EnemyDef).fly_height, 0.7)
		var start := _a.position
		for k in int(1.0 / DT):
			_a._simulate(_frame(), DT)
		_check("a flung player lands metres away", _flat(_a.position - start) > 6.0, true)
	# Dodged, it flings nobody.
	_fresh(Vector3(5.0, 0.0, 0.0), Vector3(-6.0, 0.0, 0.0))
	_cast("treant_swipe_left")
	_a.motor.invuln_time = 5.0
	_strike()
	_check("an invulnerable player is not flung", [_hurt(_a), _a.velocity], [false, Vector3.ZERO])
	_a.motor.invuln_time = 0.0


func _check_slam() -> void:
	_fresh(Vector3(5.0, 0.0, 0.0) * _big, Vector3(-12.0, 0.0, 0.0) * _big)
	var spider := _enemy("spider", Vector3(12.0, 0.0, 1.0) * _big)
	_cast("treant_slam")
	var cast: Dictionary = _world.enemy_attacks.casts[0]
	var middle: Vector3 = cast.telegraph.points[0]
	_check("the fists come down in front of it", _flat(middle - _at), 4.2 * _big, 0.1 * _big)
	_strike()
	var hp := _a.hp
	_check("the blow hurts who is under it", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... the wave has not got to the rest", _world.enemies.tossed[spider], 0)
	_steps(0.5)
	_check("the wave gets to an enemy", [_world.enemies.tossed[spider], _full(spider)], [EnemyWorld.TOSSED, true])
	var joiner: Dictionary = _world.enemy_attacks.telegraphs()[0]
	_check("a joiner sees it where it is", [joiner.windup, joiner.from > 4.5 * _big, joiner.active < 1.5], [0.0, true, true])
	_steps(1.5)
	_check("... and to a player further off", _hurt(_b), true)
	_check("... with less than the blow", _b.stats.max_health - _b.hp < _a.stats.max_health - _a.hp, true)
	_check("... away from the blow", _b.velocity.x < -10.0, true)
	_check("nobody is hit twice", _a.hp, hp)
	_check("it is over", _world.enemy_attacks.casts.size(), 0)
	# Jumped over.
	_fresh(Vector3(9.5, 0.0, 0.0) * _big, Vector3(-9.0, 0.0, 0.0) * _big)
	_cast("treant_slam")
	_a.position.y += 1.2
	_strike()
	_steps(2.0)
	_check("a jump clears the wave", [_hurt(_a), _hurt(_b)], [false, true])
	_fresh(Vector3(5.0, 0.0, 0.0) * _big, Vector3(-29.0, 0.0, 0.0) * _big)
	_cast("treant_slam")
	_a.position.y += 1.2
	_strike()
	_steps(2.0)
	_check("... not the fists; and it ends somewhere", [_hurt(_a), _hurt(_b)], [true, false])


func _check_wave_limits() -> void:
	var t := {"points": [Vector3(0.0, 2.0, 0.0)], "from": 4.0, "length": 20.0, "active": 2.0}
	_check("the wave starts at the rim of the blow", EnemyAttacks.wave_radius(t, 0.0), 4.0, 0.001)
	_check("... and runs its length", EnemyAttacks.wave_radius(t, 5.0), 20.0, 0.001)
	_check("no wave up a cliff", [EnemyAttacks.wave_reaches(t, 3.0), EnemyAttacks.wave_reaches(t, 9.0)], [true, false])


func _check_vines() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	var e := _world.enemies
	var near: Array[int] = [_enemy("golem", Vector3(-6.0, 0.0, 0.0)), _enemy("spider", Vector3(-7.0, 0.0, 3.0)),
		_enemy("wisp", Vector3(-7.0, 0.0, -3.0)), _enemy("spider", Vector3(-9.0, 0.0, 0.0)),
		_enemy("spider", Vector3(-9.0, 0.0, 4.0)), _enemy("spider", Vector3(-9.0, 0.0, -4.0))]
	var many := roundi(3 * 1.5)
	_cast("treant_vines")
	var held: Array = _world.enemy_attacks.casts[0].telegraph.held
	_check("it seizes the nearest, more for two players", held.map(func(h: Array) -> int: return h[0]).slice(0, 3), near.slice(0, 3))
	_check("... so many", held.size(), many)
	_check("... and no new ones", e.alive_count, near.size() + 1)
	_fly(1.4)
	_check("they hang above the ground", held.all(func(h: Array) -> bool: return _above_ground(h[0]) > 3.0), true)
	_check("... unhurt", held.all(func(h: Array) -> bool: return _full(h[0])), true)
	_check("nobody is hit yet", [_hurt(_a), _hurt(_b)], [false, false])
	# The first throw.
	while _world.enemy_attacks.casts.size() == 1:
		_tick()
	var thrown: Dictionary = _world.enemy_attacks.casts[1]
	_check("the first flies at a player", [thrown.slot, thrown.telegraph.points[0].distance_to(_a.position) < 0.5
		or thrown.telegraph.points[0].distance_to(_b.position) < 0.5], [near[0], true])
	_check("... however heavy", e.tossed[near[0]], EnemyWorld.THROWN)
	_check("a joiner sees who is still held", _world.enemy_attacks.telegraphs()[0].held.size(), many - 1)
	_fly(5.0)
	_check("both players are hit in turn", [_hurt(_a), _hurt(_b)], [true, true])
	_check("... and flung", _a.velocity.length() > 5.0 and _b.velocity.length() > 5.0, true)
	_check("the thrown come down there, unhurt", [_flat(e.pos[near[0]] - _at) > 9.0, held.all(func(h: Array) -> bool:
		return _full(h[0]) and e.hold_time[h[0]] <= 0.0 and e.tossed[h[0]] == 0)], [true, true])
	_check("nothing is left of it", _world.enemy_attacks.casts.size(), 0)


## What a player can do about a throw: step aside, kill the thrown, or its caster.
func _check_caught() -> void:
	var e := _world.enemies
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 40.0))
	var spider := _enemy("spider", Vector3(-6.0, 0.0, 0.0))
	_world.enemy_attacks._throw_one(Content.enemy_attacks.treant_throw, spider, _a.position)
	_fly(0.3)
	_place(_a, _a.position + Vector3(0.0, 0.0, 6.0))
	_fly(1.2)
	_check("stepped aside", _hurt(_a), false)
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 40.0))
	spider = _enemy("spider", Vector3(-6.0, 0.0, 0.0))
	_world.enemy_attacks._throw_one(Content.enemy_attacks.treant_throw, spider, _a.position)
	_fly(0.3)
	e.kill(spider)
	_fly(1.2)
	_check("killed in the air it hits nobody", [_hurt(_a), _world.enemy_attacks.casts.size()], [false, 0])
	spider = _enemy("spider", Vector3(-6.0, 0.0, 0.0))
	_world.enemy_attacks._throw_one(Content.enemy_attacks.treant_throw, spider, _a.position)
	_fly(0.3)
	e.hold(spider, e.pos[spider], 3.0)
	_fly(1.2)
	_check("... nor caught by the ghost hand", [_hurt(_a), _world.enemy_attacks.casts.size()], [false, 0])
	# Vines whose caster is gone.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 40.0))
	var golem := _enemy("golem", Vector3(-12.0, 0.0, 0.0))
	spider = _enemy("spider", Vector3(-14.0, 0.0, 0.0))
	_world.enemy_attacks.cast(Content.enemy_attacks.treant_vines, golem, e.pos[golem])
	_check("a golem with the vines never holds the boss", _world.enemy_attacks.casts[0].telegraph.held.any(
		func(h: Array) -> bool: return h[0] == _boss), false)
	_fly(1.0)
	_check("it holds the spider", e.hold_time[spider] > 0.0, true)
	e.kill(golem)
	_fly(2.0)
	_check("its caster dead, it falls", [e.hold_time[spider] <= 0.0, _above_ground(spider) < 0.1], [true, true])


func _check_nobody_near() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	_cast("treant_vines")
	_check("with nobody near it pulls spiders out of the ground", _world.enemies.alive_count, 1 + roundi(2 * 1.5))
	_fly(6.0)
	_check("... and throws them", [_hurt(_a), _hurt(_b)], [true, true])


func _check_toss() -> void:
	_fresh(Vector3(40.0, 0.0, 0.0), Vector3(0.0, 0.0, 40.0))
	var e := _world.enemies
	_check("a boss stands", e.toss(_boss, Vector3(20.0, 8.0, 0.0)), false)
	var golem := _enemy("golem", Vector3(6.0, 0.0, 0.0))
	var spider := _enemy("spider", Vector3(6.0, 0.0, 3.0))
	e.toss(golem, Vector3(10.0, 8.0, 0.0))
	e.toss(spider, Vector3(10.0, 8.0, 0.0))
	_check("a golem flies less far than a spider", [e.vel[golem].x > 3.0, e.vel[golem].x < e.vel[spider].x], [true, true])
	Dials.set_value("knockback", 0.0, "test")
	_a.velocity = Vector3.ZERO
	_a.knock(Vector3(10.0, 5.0, 0.0))
	_check("the dial takes all knockback away", [_a.velocity, e.toss(_enemy("spider", Vector3(7.0, 0.0, 0.0)), Vector3(9.0, 9.0, 0.0))],
		[Vector3.ZERO, false])
	Dials.set_value("knockback", 1.0, "test")


func _check_walk() -> void:
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	_world.invulnerable = true
	for k in int(1.5 / DT):
		_world.enemies.step(DT)
	_check("it walks to the player", _flat(_world.enemies.pos[_boss] - _at) > 2.0, true)
	for k in int(8.0 / DT):
		_world.enemies.step(DT)
	_check("... up to him", _flat(_world.enemies.pos[_boss] - _a.position) < 5.0 * _big, true)
	_check("... and starts no blow without a warning", [_world.enemies.strike_wait[_boss] < 0.0, _hurt(_a)], [true, false])
	# On its own it comes to use everything it has.
	var used: Dictionary = {}
	var note := func(ctx: Dictionary) -> void: used[ctx.attack] = true
	Hooks.on("enemy.telegraph", note)
	_world.enemy_attacks.carriers[_boss].wait = 0.0
	for k in int(60.0 / DT):
		# Now next to it, now further off.
		_place(_a, _world.enemies.pos[_boss] + Vector3(4.0 if k % 600 < 300 else 11.0, 0.0, 0.0))
		_tick()
	Hooks.off("enemy.telegraph", note)
	var ids := used.keys()
	ids.sort()
	_check("alone it uses all it has", ids, ["treant_slam", "treant_spit", "treant_swipe_left", "treant_swipe_right", "treant_throw",
		"treant_vines"])
	_world.invulnerable = false


# --- Helpers -------------------------------------------------------------------

## It bellows a moment after it is worn down. By then it may be dead and its aura gone: what was put off must not ask it.
func _check_late_roar() -> void:
	var aura := TreantFx.Aura.new()
	aura.world = _world
	aura._worse(_at, 1.0)
	var later: Node = null
	for node in _world.fx_root().get_children():
		if node is TreantFx.Later:
			later = node
	_check("its roar is put off", later != null and later._left.size() == 1, true)
	if later == null:
		aura.free()
		return
	_check("... and does not hang on its aura", (later._left[0][1] as Callable).get_object() == aura, false)
	aura.free()
	later._process(1.0)
	_check("... so it comes when that is gone", later._left.size(), 0)


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.stats.evasion = 0.0
	return p


## The boss back in its place, nobody else about, and the players where they are put (from the boss).
func _fresh(a: Vector3, b: Vector3) -> void:
	_world.enemy_attacks.end_casts()
	for i in _world.enemies.size:
		if i != _boss:
			_world.enemies.kill(i)
	_world.enemies.pos[_boss] = _at
	_world.enemies.vel[_boss] = Vector3.ZERO
	_world.enemies.rooted[_boss] = 0.0
	_place(_a, _at + a)
	_place(_b, _at + b)
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health
	_quiet()


func _place(p: Player, at: Vector3) -> void:
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))
	p.velocity = Vector3.ZERO


func _enemy(id: String, from: Vector3) -> int:
	return _world.enemies.spawn(id, _at + from, {}, 1.0)


func _quiet() -> void:
	_world.enemy_attacks.carriers[_boss].wait = 1.0e9


func _cast(id: String) -> bool:
	var began := _world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])
	_quiet()  # nothing of its own after it
	return began


## The attacks run up to the moment the first of them lands; nothing else does.
func _strike() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0:
		_world.enemy_attacks.step(DT)


func _steps(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_world.enemy_attacks.step(DT)


## Enemies and attacks, as in a tick of the server; the players stay put.
func _tick() -> void:
	_world.enemies.step(DT)
	_world.enemy_attacks.step(DT)


func _fly(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_tick()


func _frame() -> Array:
	return [0, 0.0, 0.0, 0.0, 0.0, 0, [], 0]


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _full(i: int) -> bool:
	return _world.enemies.hp[i] >= _world.enemies.max_hp[i]


func _above_ground(i: int) -> float:
	var p := _world.enemies.pos[i]
	return p.y - _world.level.height_at(p.x, p.z)


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
