extends Node
## The first boss, the Rotten Tree, on a real server-side World: it stands and grows; it falls at full length, lies there
## to be beaten from end to end, and runs itself through on its own roots; its roots come up where the hero has just been
## and stand in the way; and it comes under the ground for whoever is out of its reach. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/treant.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const Boss := preload("res://mods/core/boss.gd")
const TreantFx := preload("res://mods/core/treant_fx.gd")
const DT := NetConst.PHYS_DT

var _world: World
var _a: Player
var _b: Player
var _boss := -1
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
	_check_data()
	_check_fight()
	_check_fall()
	_check_sweep()
	_check_lying()
	_check_roots()
	_check_pinned()
	_check_under()
	_check_growth()
	_check_growth_seen()
	_check_choice()
	_check_alone()
	_check_late_roar()
	_check_death()
	print("[test] treant: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("the only boss", BossFight.bosses(), ["rotten_treant"] as Array[String])
	var def: EnemyDef = Content.enemies.rotten_treant
	_check("its name", tr(def.name_key), "Гнилое древо")
	_check("one phase", (def.boss.phases as Array).size(), 1)
	_check("two attacks, and a way to come", _abilities(), ["treant_fall", "treant_roots", "treant_sink"])
	for id: String in ["treant_fall", "treant_root", "treant_root_high", "treant_burst", "treant_arrival"]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		_check("%s flings up" % id, attack.knock_up > 0.0, true)
		_check("... and is shown a while", attack.windup >= 0.7, true)
	_check("the fall is over half of a hero", (Content.enemy_attacks.treant_fall as EnemyAttackDef).damage * 1.3, 60.0, 1.0)
	_check("the mods are in order", ModCheck.run([]).filter(func(s: String) -> bool: return "treant" in s), [])


func _check_fight() -> void:
	var fight := _world.boss_fight
	_place(_a, fight.point() + Vector3(2.0, 0.0, 0.0))
	_check("activated", fight.try_activate(_a), true)
	var there := fight.arrival_point("rotten_treant")
	_check("it comes up beside the beam of its point, not in it", _flat(there - fight.point()), Boss.BESIDE, 0.1)
	_check("... the same place whenever it is asked", fight.arrival_point("rotten_treant"), there)
	_check("... and a boss that walks at the point itself", fight.arrival_point("guardian"), fight.point())
	_place(_a, there + Vector3(2.0, 0.0, 0.0))
	_place(_b, there + Vector3(30.0, 0.0, 0.0))
	for k in int((float((Content.enemy_attacks.treant_arrival as EnemyAttackDef).windup) + 0.2) / DT):
		_world._server_tick(DT)
	_check("it is there", [fight.stage, fight.phase], ["fight", 1])
	_check("its arrival threw the player back", _flat(_a.position - there) > 4.0 or _a.velocity.length() > 5.0, true)
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]
	_quiet()


func _check_fall() -> void:
	# In its way, and beside it.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(14.0, 0.0, 12.0))
	_cast("treant_fall")
	_check("it is shown first", [_hurt(_a), _world.enemies.laid.is_empty()], [false, true])
	_until_struck()
	_check("it falls on who is in its way", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... and lies there", _world.enemies.laid.has(_boss), true)
	_go(1.8)
	_check("... for two seconds", _world.enemies.laid.has(_boss), true)
	_go(0.4)
	_check("... and no longer", _world.enemies.laid.has(_boss), false)
	# A step aside is enough; running straight away from it is not.
	_fresh(Vector3(10.0, 0.0, 0.0), Vector3(12.0, 0.0, 0.0))
	_cast("treant_fall")
	_place(_a, _at + Vector3(10.0, 0.0, 8.0))
	_place(_b, _at + Vector3(19.0, 0.0, 0.0))
	_until_struck()
	_check("sideways one gets away, straight back not", [_hurt(_a), _hurt(_b)], [false, true])
	# Aimed where one who runs is going: on round it at the same pace is under it, having stopped is not.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_a.velocity = Vector3(0.0, 0.0, 6.5)
	_cast("treant_fall")
	var turned := Boss.FALL * 6.5 / 14.0
	_place(_a, _at + Vector3(14.0 * cos(turned), 0.0, 14.0 * sin(turned)))
	_place(_b, _at + Vector3(14.0, 0.0, 0.0))
	_until_struck()
	_check("it leads a runner round it, and misses where they were", [_hurt(_a), _hurt(_b)], [true, false])


## Who is up in the air is met by the trunk as it comes down, and only once; above the crown nobody is.
func _check_sweep() -> void:
	_fresh(Vector3(10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0))
	_a.teleport(_a.position + Vector3(0.0, 12.0, 0.0))
	_b.teleport(_b.position + Vector3(0.0, 40.0, 0.0))
	_cast("treant_fall")
	var when := -1.0
	var time := 0.0
	var after := 0.0
	while not (_world.enemy_attacks.casts[0].struck as bool):
		_tick()
		time += DT
		if when < 0.0 and _hurt(_a):
			when = time
			after = _a.hp
	_check("it strikes a flyer on its way down", when > Boss.TOPPLE and when < Boss.FALL - 0.05, true)
	_check("... once", _a.hp, after)
	_check("... and nobody above its crown", _hurt(_b), false)


## Lying it is met where it lies: by a ray, by a shot, by a blow near its crown, and not where it stood.
func _check_lying() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	_cast("treant_fall")
	_until_struck()
	var e := _world.enemies
	var laid: LaidBody = e.laid[_boss]
	var crown := laid.to
	_check("it lies the way it fell", [crown.x - _at.x > 15.0, absf(crown.z - _at.z) < 1.0], [true, true])
	var side := Vector3(crown.x - 3.0, crown.y, crown.z + 20.0)
	_check("a ray at its crown meets it", e.ray_at(_boss, side, Vector3.FORWARD, 40.0) > 15.0, true)
	var high := _at + Vector3(0.0, 12.0, 20.0)
	_check("... and none where it stood", e.ray_at(_boss, high, Vector3.FORWARD, 40.0), -1.0)
	_check("a blow at its crown finds it", e.nearest(crown, 3.0, 4).has(_boss), true)
	_check("the way to its middle is half its length", _flat(e.center_of(_boss) - _at) > 8.0, true)
	var hp := e.hp[_boss]
	_world.projectiles.spawn("fireball", {"kind": "player", "id": 1}, side, Vector3.FORWARD * 30.0, 50.0)
	for k in int(1.5 / DT):
		_world.projectiles.step(DT)
	_check("a shot at its crown hurts it", e.hp[_boss] < hp, true)
	_go(4.0)
	_check("up again it is met where it stands", e.ray_at(_boss, high, Vector3.FORWARD, 40.0) > 0.0, true)


## Six roots after every hero, each where they were a moment ago; they stand, and go after a while.
func _check_roots() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	_cast("treant_roots")
	_until_struck()
	_check("after every hero", _casts_of("treant_hunt").size(), 2)
	_go(0.5)
	_check("a root is on its way to each", _casts_of("treant_root").size(), 2)
	_check("... to where they are", _flat((_casts_of("treant_root")[0].telegraph.points[0] as Vector3) - _a.position) < 0.5, true)
	_go(0.5)
	_check("who stays is hurt", [_hurt(_a), _hurt(_b)], [true, true])
	# Who keeps going is not.
	_fresh(Vector3(14.0, 0.0, -14.0), Vector3(60.0, 0.0, 0.0))
	_cast("treant_roots")
	for k in int(7.0 / DT):
		if k % 15 == 0:
			_place(_a, _at + Vector3(14.0, 0.0, -14.0 + k * DT * 6.0))
		_tick()
	_check("who runs is not caught up", _hurt(_a), false)
	var there := Boss.roots(_world)
	_check("the roots stand where they ran", there.size() >= 6, true)
	_check("... and nothing of it goes on", [_casts_of("treant_hunt").size(), _casts_of("treant_root").size()], [0, 0])
	_world.run_time += Boss.ROOT_STANDS
	_go(0.1)
	_check("... and rot away", Boss.roots(_world).size(), 0)
	# Under one who flies over the reach of these they come up taller; higher still nobody is met.
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	_a.teleport(_a.position + Vector3(0.0, 12.0, 0.0))
	_b.teleport(_b.position + Vector3(0.0, 20.0, 0.0))
	_cast("treant_roots")
	_until_struck()
	_go(0.9)
	_check("a root twice as tall meets who flies", [_hurt(_a), _hurt(_b)], [true, false])
	_place(_a, _at + Vector3(40.0, 0.0, 0.0))
	_go(1.0)
	_check("... and stands as tall", Boss.roots(_world).any(func(s: Dictionary) -> bool: return (s.size as Vector3).y == Boss.ROOT_HIGH), true)


## It falls on its own roots: on two it only breaks them, on three it is run through.
func _check_pinned() -> void:
	var e := _world.enemies
	for count: int in [2, 3]:
		_fresh(Vector3(14.0, 0.0, 9.0), Vector3(0.0, 0.0, 60.0))
		for k in count:
			_root(_at + Vector3(9.0 + 4.0 * k, 0.0, 0.0))
		_root(_at + Vector3(-12.0, 0.0, 0.0))
		_place(_a, _at + Vector3(14.0, 0.0, 0.0))
		_cast("treant_fall")
		_place(_a, _at + Vector3(14.0, 0.0, 12.0))
		var hp := e.hp[_boss]
		_until_struck()
		_check("%d roots: what it costs it" % count, (hp - e.hp[_boss]) / e.max_hp[_boss], 0.0 if count < 3 else 0.05, 0.004)
		_check("... those under it", Boss.roots(_world).size(), 1 if count < 3 else 4)
		_go(3.2)
		_check("... lies on after three seconds", e.laid.has(_boss), count >= 3)
		_go(3.0)
		_check("... is up after six", [e.laid.has(_boss), Boss.roots(_world).size()], [false, 1])


## Whoever is out of its reach has it come up beneath them.
func _check_under() -> void:
	_fresh(Vector3(45.0, 0.0, 0.0), Vector3(-60.0, 0.0, 0.0))
	var e := _world.enemies
	_cast("treant_sink")
	_until_struck()
	_check("it is gone under the ground", [Boss.is_under(_world, _boss), _above_ground(_boss) < -20.0], [true, true])
	var hp := e.hp[_boss]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 500.0, "physical", 0.0)
	_check("... where nothing reaches it", e.hp[_boss], hp)
	var time := 0.0
	while _casts_of("treant_burst").is_empty() and time < 5.0:
		_tick()
		time += DT
	_check("it gets there", time < 3.0, true)
	_check("... beneath the nearest", _flat((_casts_of("treant_burst")[0].telegraph.points[0] as Vector3) - _a.position) < 2.5, true)
	_check("... who has time to leave", _hurt(_a), false)
	_go(1.65)
	_check("who stays is flung up", [_hurt(_a), _a.velocity.y > 5.0], [true, true])
	_check("it stands there now", [_flat(e.pos[_boss] - _a.position) < 3.0, _above_ground(_boss), Boss.is_under(_world, _boss)],
		[true, _above_ground(_boss), false])
	_check("... on the ground", _above_ground(_boss), 0.0, 0.2)
	_check("... and can be hurt", e.ray_at(_boss, e.pos[_boss] + Vector3(0.0, 6.0, 20.0), Vector3.FORWARD, 40.0) > 0.0, true)


## 24 m to its claws at first, 40 two minutes on, and no more.
func _check_growth() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	var e := _world.enemies
	e.memories[_boss].treant_age = 0.0
	e.memories[_boss].treant_grown = 1.0
	e.set_body(_boss, 1.0, 1.0)
	var start := e.scale_of(_boss)
	_check("24 m to its claws", start * 14.8, 24.0, 0.3)
	var hp := e.max_hp[_boss]
	var half := 0.0
	for k in int(125.0 / DT):
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		if k == int(60.0 / DT):
			half = e.scale_of(_boss)
	_check("40 m after two minutes", e.scale_of(_boss) * 14.8, 40.0, 0.5)
	_check("... by degrees", half > start * 1.28 and half < start * 1.38, true)
	_check("... with the health it had", e.max_hp[_boss], hp)
	_place(_a, _at + Vector3(30.0, 0.0, 0.0))
	_check("... and it reaches as much farther", _cast("treant_fall"), true)
	_check("...", float(_world.enemy_attacks.casts[0].telegraph.length), Boss.LENGTH * e.scale_of(_boss), 0.1)
	_world.enemy_attacks.end_casts()
	e.memories[_boss].treant_age = 0.0
	e.memories[_boss].treant_grown = 1.0
	e.set_body(_boss, 1.0, 1.0)


## A client sees it grow little by little, not by the steps the server takes.
func _check_growth_seen() -> void:
	var e := _world.enemies
	var view := EnemyView.new()
	_world.add_child(view)
	view.set_process(false)  # stepped by hand
	view.setup(true, _world.level)
	_hear(view, 10)
	_check("a client has it as large as it is", float(view.cur[_boss][13]), e.scale_of(_boss), 0.03)
	var before := float(view.cur[_boss][13])
	e.set_body(_boss, 1.3, 1.0)
	_hear(view, 13)
	view._process(DT)
	_check("... told that it has grown, it is not at once as large", float(view.cur[_boss][13]) < lerpf(before, e.scale_of(_boss), 0.5), true)
	for k in int(4.0 / DT):
		view._process(DT)
	_check("... but soon", float(view.cur[_boss][13]), e.scale_of(_boss), 0.03)
	e.set_body(_boss, 1.0, 1.0)
	view.queue_free()


## What a snapshot of this tick says of it.
func _hear(view: EnemyView, tick: int) -> void:
	var said := PackedByteArray([0, 0, 0])
	said.encode_u16(1, 1)
	said.append_array(EnemyCodec.encode_slots(_world.enemies, _world.level, 0, _world.enemies.size)[0][_boss])
	view.push(said, tick, tick * DT)
	view._process(DT)


func _check_choice() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	var still := _choice("")
	_check("after the roots it falls", _choice("treant_roots").treant_fall > still.treant_fall, true)
	_check("... and does not send more", _choice("treant_roots").treant_roots < still.treant_roots, true)
	_check("another boss is let be", _choice("", "guardian"), {"treant_fall": 1.0, "treant_roots": 1.0, "treant_sink": 1.0})


## Left to itself it stands where it is, turns to the hero and comes to use all it has.
func _check_alone() -> void:
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(0.0, 0.0, 70.0))
	_world.invulnerable = true
	for k in int(2.0 / DT):
		_world.enemies.step(DT)
	_check("it does not walk", _flat(_world.enemies.pos[_boss] - _at), 0.0, 0.01)
	_check("... but turns", absf(angle_difference(_world.enemies.yaw[_boss], -PI / 2.0)) < 0.2, true)
	var used: Dictionary = {}
	var note := func(ctx: Dictionary) -> void: used[ctx.attack] = int(used.get(ctx.attack, 0)) + 1
	Hooks.on("enemy.telegraph", note)
	_world.enemy_attacks.carriers[_boss].wait = 0.0
	for k in int(120.0 / DT):
		# Now near it, now far off.
		if k % 60 == 0:
			_place(_a, _world.enemies.pos[_boss] + Vector3(12.0 if k % 1800 < 900 else 40.0, 0.0, 3.0))
		_world.run_time += DT
		_tick()
	Hooks.off("enemy.telegraph", note)
	_check("alone it uses all it has", ["treant_fall", "treant_roots", "treant_root", "treant_sink", "treant_burst"].filter(
		func(id: String) -> bool: return not used.has(id)), [])
	print("       used: ", used)
	_world.invulnerable = false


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


## With it gone, so is all it had going.
func _check_death() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 60.0))
	var e := _world.enemies
	_root(_at + Vector3(-12.0, 0.0, 0.0))
	_cast("treant_roots")
	_until_struck()
	_go(1.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 1.0e8, "pure", 0.0)
	_check("it falls", e.alive[_boss], 0)
	_check("its roots with it", Boss.roots(_world).size(), 0)
	_go(2.0)
	_check("... and no more come", [Boss.roots(_world).size(), _casts_of("treant_hunt").size(), _casts_of("treant_root").size()], [0, 0, 0])


# --- Helpers -------------------------------------------------------------------

## Its abilities, as its cards give them.
func _abilities() -> Array:
	var out: Array = []
	for item: String in ((Content.enemies.rotten_treant as EnemyDef).boss.phases[0].items as Dictionary):
		out.append_array((Content.items[item] as ItemDef).enemy_attacks)
	out.sort()
	return out


## What its attacks are worth now.
func _choice(last: String, def_id: String = "rotten_treant") -> Dictionary:
	var scores := {}
	for id: String in _abilities():
		scores[id] = 1.0
	var ctx := {"world": _world, "enemy": _boss, "def_id": def_id, "last": last, "scores": scores, "targets": {}}
	Hooks.emit("boss.choose", ctx)
	return ctx.scores


## A root that stands at `at`, as one of its own.
func _root(at: Vector3) -> void:
	at.y = _world.level.height_at(at.x, at.z)
	Boss._root_stands(_world, {"points": [at], "values": {"boss": _boss, "gen": _world.enemies.gen[_boss]}}, -1)


func _casts_of(id: String) -> Array:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.def.id == id)


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.stats.evasion = 0.0
	return p


## The boss back in its place, nobody else about, and the players where they are put (from the boss).
func _fresh(a: Vector3, b: Vector3) -> void:
	_world.enemy_attacks.end_casts()
	for solid: Dictionary in Boss.roots(_world):
		_world.solids.remove(solid.id)
	_world.enemies.hold_time[_boss] = 0.0
	_world.enemies.stand_up(_boss)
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


func _quiet() -> void:
	_world.enemy_attacks.carriers[_boss].wait = 1.0e9


func _cast(id: String, foe: int = 0) -> bool:
	var began := _world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss], 1.0, foe)
	_quiet()  # nothing of its own after it
	return began


## On to the moment the first of the attacks lands.
func _until_struck() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while not c.struck:
		_tick()


## Enemies, attacks and what the boss does every tick, as in a tick of the server; the players stay put.
func _tick() -> void:
	_world.enemies.step(DT)
	_world.enemy_attacks.step(DT)
	_world.run_time += DT
	_world._run_delayed(DT)
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


func _go(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_tick()


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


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
