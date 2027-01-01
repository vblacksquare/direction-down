extends Node
## What the bosses have for those who fly: the attack shape "volley" (EnemyAttackDef), on a real server-side World. Every
## boss has an attack in every phase that reaches whoever is up in the air; each of theirs is shown first, hits one who hangs
## there or flies straight on, misses one who turns in time, and flings as it says. While the nearest target flies, those
## attacks are chosen before the blows on the ground under it. And what the client shows of it, also to one who joins in the
## middle. The Pawnbroker of mods_src/ is a boss like the others here. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_volleys.gd

const Walker := preload("res://tools/tests/lib/walking_boss.gd")
const DT := NetConst.PHYS_DT
const MODS := ["res://mods_src/pawnbroker"]
## Boss -> its volleys. The first is one of the tests (lib/walking_boss.gd).
const VOLLEYS := {"walker": ["walker_spit"], "drowned_keeper": ["keeper_flares"],
	"guardian": ["guardian_hurl"], "pawnbroker": ["pawn_coins"],
	"hollow_pillar": ["pillar_throw", "pillar_hurl"], "salt_colossus": ["salt_volley"],
	"storm_windborne": ["storm_scraps"],
	"fields_sower": ["fields_seed"], "mire_hermit": ["mire_hermit_timber"],
	"frozen_knight": ["frozen_knight_volley"], "threshold_holder": ["holder_stones"]}
## How high and how far off the flying hero is, metres.
const UP := 22.0
const OFF := 24.0

var _world: World
var _a: Player
var _b: Player
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	for dir: String in MODS:
		Mods._activate(ModInfo.from_file(dir.path_join("mod.json")))
	Walker.install()
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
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
	_at = _open_place()
	_check_every_phase()
	for id: String in VOLLEYS:
		_check_reach(id)
	_check_salvos()
	_check_turn()
	_check_knock()
	_check_out_of_reach()
	_check_choice()
	_check_view()
	_check_faulty()
	print("[test] boss_volleys: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## No phase of any boss leaves a flying hero alone (the lesser ones of a planet's own secret may).
func _check_every_phase() -> void:
	var bosses := 0
	for def: EnemyDef in Content.enemies.values():
		if def.boss.is_empty() or def.boss.get("mini", false):
			continue
		bosses += 1
		var held: Array = []
		for phase: Dictionary in def.boss.phases:
			for item: String in phase.get("items", {}):
				held.append_array((Content.items[item] as ItemDef).enemy_attacks)
			var ids: Array = phase.get("attacks", held)
			_check("%s below %.2f reaches those who fly" % [def.id, phase.below],
				ids.any(func(id: String) -> bool: return (Content.enemy_attacks[id] as EnemyAttackDef).air), true)
	# The Rotten Tree has no volley: it falls on whoever flies (treant.gd).
	_check("all the bosses looked at", bosses, VOLLEYS.size() + 1)


func _check_reach(boss: String) -> void:
	var slot := _boss(boss)
	for id: String in VOLLEYS[boss]:
		var def: EnemyAttackDef = Content.enemy_attacks[id]
		_fresh(slot)
		# Hanging in one place.
		_place(_a, Vector3(OFF, UP, 0.0))
		_place(_b, Vector3(-3.0, 0.0, OFF + 6.0))
		_check("%s begins" % id, _cast(id, slot), true)
		_until_struck()
		_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b), _world.projectiles.count > 0],
			[false, false, false])
		_run(def.duration + 3.0)
		_check("... it hits who hangs %d m up" % UP, _hurt(_a), true)
		_check("... and who stands far off", _hurt(_b), true)
		# Right over the boss.
		_fresh(slot)
		_place(_a, Vector3(0.5, UP + 6.0, 0.0))
		_place(_b, _far())
		_cast(id, slot)
		_until_struck()
		_run(def.duration + 3.0)
		_check("... who hangs over its head", _hurt(_a), true)
		# Flying straight on.
		_fresh(slot)
		_place(_a, Vector3(OFF, UP, -14.0))
		_a.velocity = Vector3(0.0, 0.0, 9.0)
		_cast(id, slot)
		_until_struck()
		_run(def.duration + 3.0)
		_check("... and who flies straight on", _hurt(_a), true)
	_world.enemies.kill(slot)


## The shots of a volley, salvo by salvo, for every player of their own.
func _check_salvos() -> void:
	var slot := _boss("pawnbroker")
	var def: EnemyAttackDef = Content.enemy_attacks.pawn_coins
	_fresh(slot)
	_place(_a, Vector3(OFF, UP, 0.0))
	_place(_b, Vector3(-OFF, UP, 0.0))
	var launched: Array = []
	var note := func(ctx: Dictionary) -> void:
		if ctx.projectile == def.projectile:
			launched.append(_world.enemy_attacks.casts[0].left)
	Hooks.on("projectile.launch", note)
	_cast(def.id, slot)
	_until_struck()
	_run(def.duration + 0.2)
	Hooks.off("projectile.launch", note)
	var each := def.duration / (def.salvos.size() - 1)
	var by_salvo: Array = []
	for k in def.salvos.size():
		by_salvo.append(launched.filter(func(left: float) -> bool:
			return absf(def.duration - left - each * k) < 0.05).size())
	_check("one, two and four coins for each of the two", by_salvo, [2, 4, 8])
	_check("then it is over", _world.enemy_attacks.casts.size(), 0)
	_world.enemies.kill(slot)


## It aims ahead of who moves, so who turns as it leaves is missed.
func _check_turn() -> void:
	for pair: Array in [["walker", "walker_spit"], ["guardian", "guardian_hurl"]]:
		var slot := _boss(pair[0])
		_fresh(slot)
		_place(_a, Vector3(OFF + 6.0, UP, -14.0))
		_place(_b, _far())
		_a.velocity = Vector3(0.0, 0.0, 11.0)
		_cast(pair[1], slot)
		_until_struck()
		_run(0.1)
		_a.velocity = Vector3(3.0, 0.0, -11.0)
		_run(4.0)
		_check("%s: a turn in time dodges it" % pair[1], _hurt(_a), false)
		_world.enemies.kill(slot)


func _check_knock() -> void:
	var slot := _boss("walker")
	_fresh(slot)
	_place(_a, Vector3(OFF, 0.0, 0.0))
	_place(_b, _far())
	_cast("walker_spit", slot)
	_until_struck()
	var push := Vector3.ZERO
	for k in int(3.0 / DT):
		_tick()
		if _a.velocity != Vector3.ZERO:
			push = _a.velocity
			break
	var def: EnemyAttackDef = Content.enemy_attacks.walker_spit
	_check("a clod flings away from the boss", [push.x > def.knock * 0.8, absf(push.y - def.knock_up) < 0.1], [true, true])
	# Dodged, it does not.
	_fresh(slot)
	_place(_a, Vector3(OFF, 0.0, 0.0))
	_a.motor.invuln_time = 60.0
	_cast("walker_spit", slot)
	_until_struck()
	_run(3.0)
	_check("... and nobody who is invulnerable", [_hurt(_a), _a.velocity], [false, Vector3.ZERO])
	_a.motor.invuln_time = 0.0
	_world.enemies.kill(slot)


func _check_out_of_reach() -> void:
	var slot := _boss("walker")
	_fresh(slot)
	_place(_a, Vector3(OFF, UP, 0.0))
	_place(_b, _far())
	_cast("walker_spit", slot)
	_until_struck()
	_tick()
	_check("no shots at who is out of reach", _world.projectiles.count, 3)
	_run(3.0)
	_a.alive = false
	_b.alive = false
	_check("nobody left: it does not begin", _cast("walker_spit", slot), false)
	_a.alive = true
	_b.alive = true
	_world.enemies.kill(slot)


## On its own it goes for a flying hero with what reaches them, and on the ground with everything it has.
func _check_choice() -> void:
	var slot := _boss("walker")
	var used: Dictionary = {}
	var note := func(ctx: Dictionary) -> void: used[ctx.attack] = int(used.get(ctx.attack, 0)) + 1
	_world.invulnerable = true
	for flies: bool in [true, false]:
		_fresh(slot)
		_place(_a, Vector3(12.0, UP if flies else 0.0, 0.0))
		_place(_b, _far())
		used.clear()
		Hooks.on("enemy.telegraph", note)
		var c: Dictionary = _world.enemy_attacks.carriers[slot]
		for k in 40:
			for id: String in c.cooldowns:
				c.cooldowns[id] = 0.0
			c.wait = 0.0
			c.busy = 0.0
			_world.enemy_attacks.step(DT)
			_world.enemy_attacks.end_casts()
			_world.projectiles.clear()
		Hooks.off("enemy.telegraph", note)
		if flies:
			_check("a flying hero is only shot at", used, {"walker_spit": 40})
		else:
			_check("one on the ground sees the rest too", used.size() >= 3, true)
	_check("three metres up is still the ground", [_world.enemy_attacks.is_up(_at + Vector3(0.0, 2.9, 0.0)),
		_world.enemy_attacks.is_up(_at + Vector3(0.0, 3.6, 0.0))], [false, true])
	_world.invulnerable = false
	_world.enemies.kill(slot)


## What is about to fly is seen before each salvo, by one who joins in the middle too.
func _check_view() -> void:
	var slot := _boss("drowned_keeper")
	var def: EnemyAttackDef = Content.enemy_attacks.keeper_flares
	_fresh(slot)
	_place(_a, Vector3(OFF, UP, 0.0))
	_place(_b, _far())
	_cast(def.id, slot)
	var data: Dictionary = _world.enemy_attacks.telegraphs()[0]
	var lamp: Vector3 = data.muzzle
	_check("the flares leave its lamp", [lamp.y - _at.y > 7.0, _flat(lamp - _at) < 2.0], [true, true])
	var view := VolleyView.new()
	add_child(view)
	view.setup(_world, data)
	view.draw(0.1)
	var small := view._shot.scale.x
	view.draw(def.windup - 0.02)
	_check("the first one grows there", [view._shot.visible, view._shot.scale.x > small * 4.0], [true, true])
	view.draw(def.windup + 0.45)
	_check("... and the next", view._leave.size(), def.salvos.size() - 1)
	view.draw(def.windup + def.duration + 0.02)
	_check("after the last there is nothing", view._shot.visible, false)
	view.queue_free()
	_until_struck()
	_run(0.7)
	data = _world.enemy_attacks.telegraphs()[0]
	_check("a joiner hears what is left", [data.windup, data.fired, absf(float(data.active) - (def.duration - 0.7)) < 0.05],
		[0.0, 2, true])
	var late := VolleyView.new()
	add_child(late)
	late.setup(_world, data)
	_check("... and sees the three to come", [late._leave.size(), absf(late._leave[0] - 0.3) < 0.05], [3, true])
	late.queue_free()
	_world.enemies.kill(slot)
	# A block is brought from its back, a coin is a node of the mod's own.
	for pair: Array in [["guardian", "guardian_hurl", true], ["pawnbroker", "pawn_coins", false]]:
		slot = _boss(pair[0])
		_fresh(slot)
		_cast(pair[1], slot)
		data = _world.enemy_attacks.telegraphs()[0]
		var own := VolleyView.new()
		add_child(own)
		own.setup(_world, data)
		own.draw(0.01)
		_check("%s is taken up elsewhere" % pair[1], own._shot.position.length() > 2.0, true)
		_check("... a rock or a node of the mod", own._shot is MeshInstance3D, pair[2])
		own.draw(float(data.windup) - 0.005)
		_check("... and is at the muzzle as it leaves", own._shot.position.length() < 0.3, true)
		own.queue_free()
		_world.enemies.kill(slot)


func _check_faulty() -> void:
	var def := EnemyAttackDef.new({"id": "test_nothing", "shape": "volley", "projectile": "no_such_shot"}, "core")
	Content.enemy_attacks[def.id] = def
	_check("a volley of nothing is reported", ModCheck.run([]).any(func(s: String) -> bool:
		return "test_nothing" in s and "no_such_shot" in s), true)
	var slot := _boss("walker")
	_check("... and does not begin", _cast(def.id, slot), false)
	Content.enemy_attacks.erase(def.id)
	_world.enemies.kill(slot)


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.stats.evasion = 0.0
	return p


## Somewhere with nothing in the way of a shot: open ground, the middle of the map's flattest part tried.
func _open_place() -> Vector3:
	return _world.boss_fight.point()


func _boss(id: String) -> int:
	var def: EnemyDef = Content.enemies[id]
	var items: Dictionary = {}
	for phase: Dictionary in def.boss.phases:
		items.merge(phase.items)
	var slot := _world.enemies.spawn(id, _at, items, 1.0)
	_world.enemy_attacks.watch(slot)
	return slot


func _fresh(slot: int) -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.rng.seed = 4  # where a shot goes is partly chance: the same one whatever was checked before
	_world.enemies.pos[slot] = _at
	_world.enemy_attacks.carriers[slot].wait = 1.0e9
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health


## `off`: metres from the boss, y over the ground there.
func _place(p: Player, off: Vector3) -> void:
	var at := _world.level.clamp_inside(_at + Vector3(off.x, 0.0, off.z))
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + off.y, at.z))
	p.velocity = Vector3.ZERO


func _cast(id: String, slot: int) -> bool:
	return _world.enemy_attacks.cast(Content.enemy_attacks[id], slot, _world.enemies.pos[slot])


## Out of reach of everything, on the other side of the map.
func _far() -> Vector3:
	return -Vector3(_at.x, 0.0, _at.z).normalized() * 115.0


func _until_struck() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > DT * 1.5:
		_tick()


## Attacks and shots as in a tick of the server; players go on the way they were going.
func _tick() -> void:
	for p: Player in [_a, _b]:
		if p.velocity != Vector3.ZERO and p.position.y - _world.level.height_at(p.position.x, p.position.z) > 3.0:
			p.position += p.velocity * DT
	_world.enemy_attacks.step(DT)
	_world.projectiles.step(DT)


func _run(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_tick()


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
