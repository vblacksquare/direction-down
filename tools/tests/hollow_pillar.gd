extends Node
## The Pillar, the boss of the Hollow (mods/core/hollow_pillar.gd), on a real server-side World: its model has every
## clip and socket it needs; each of its blows is shown first, hits who stays and misses who got out; its boulders reach
## whoever flies; the stones of its ceiling fall on it too; in the last third it fights with both hands; and the item it
## leaves behind calls a stone down. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow_pillar.gd

const DT := NetConst.PHYS_DT
const ID := "hollow_pillar"
const FREE := ["pillar_smash", "pillar_collapse", "pillar_hurl", "pillar_draw"]

var _world: World
var _a: Player
var _b: Player
var _at := Vector3.ZERO
var _slot := -1
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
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
	set_physics_process(false)
	_a = _player(1)
	_b = _player(2)
	_at = _open_place()
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_check_registry()
	_slot = _spawn()
	_check_blows()
	_check_throws()
	_check_stones()
	_check_phases()
	_check_drop()
	print("[test] hollow_pillar: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name, lore and a line", [not def.boss.is_empty(),
		ResourceLoader.exists(def.model), _said("ENEMY_HOLLOW_PILLAR"), _said("ENEMY_HOLLOW_PILLAR_LORE"),
		_said(def.boss.line_key)], [true, true, true, true, true])
	_check("its phases are named", (def.boss.phases as Array).filter(
		func(p: Dictionary) -> bool: return not _said(p.name_key)), [])
	_check("its items have texts", ["pillar_fists", "pillar_cracks", "pillar_letting_go", "pillar_last_support"].filter(
		func(id: String) -> bool: return not (_said("ITEM_%s_NAME" % id.to_upper())
			and _said("ITEM_%s_LORE" % id.to_upper()))), [])
	_check("its captions have texts", ["CAPTION_PILLAR_CALL", "CAPTION_PILLAR_ROAR", "CAPTION_PILLAR_FALL",
		"CAPTION_PILLAR_CRACK"].filter(func(k: String) -> bool: return not _said(k)), [])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(def.model.get_basename() + ".anim.json"))
	var clips := ["idle", "idle@3", "walk", "walk@3", "arrival", "roar", "death", "attack"]
	var missing: Array = []
	for attack: String in Content.enemy_attacks:
		if not attack.begins_with("pillar_"):
			continue
		var a: EnemyAttackDef = Content.enemy_attacks[attack]
		clips.append(a.anim)
		if a.shape == "volley":
			clips.append_array([a.anim + "_loop", a.anim + "_end"])
		elif not (data.sockets as Dictionary).has(a.anim):
			missing.append("socket " + a.anim)
	missing.append_array(clips.filter(func(c: String) -> bool: return not (data.clips as Dictionary).has(c)))
	_check("every clip and socket is in the model", missing, [])


func _said(key: String) -> bool:
	return tr(key) != key


## Each blow on the ground: shown before it hurts, hits who stays in it, misses who is out of it.
func _check_blows() -> void:
	# [attack, where one stands in it, where one stands out of it]
	for row: Array in [["pillar_arrival", Vector3(5.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0)],
			["pillar_slam", Vector3(0.0, 0.0, -7.0), Vector3(0.0, 0.0, 40.0)],
			["pillar_smash", Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, 55.0)],
			["pillar_inhale", Vector3(0.0, 0.0, -12.0), Vector3(14.0, 0.0, 0.0)],
			["pillar_draw", Vector3(0.0, 0.0, -12.0), Vector3(0.0, 0.0, 12.0)]]:
		_fresh()
		_place(_a, row[1])
		_place(_b, row[2])
		_check("%s begins" % row[0], _cast(row[0]), true)
		_until_struck()
		_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
		_run(2.5)
		_check("... it hits who stays, not who is out of it", [_hurt(_a), _hurt(_b)], [true, false])


func _check_throws() -> void:
	for id: String in ["pillar_throw", "pillar_hurl"]:
		_fresh()
		_place(_a, Vector3(24.0, 14.0, 0.0))
		_place(_b, Vector3(-26.0, 0.0, 6.0))
		_check("%s begins" % id, _cast(id), true)
		_until_struck()
		_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
		_run(4.0)
		_check("... it reaches who hangs 14 m up, and who is far off", [_hurt(_a), _hurt(_b)], [true, true])


func _check_stones() -> void:
	# One flies over a circle, one walks out of theirs.
	_fresh()
	_place(_a, Vector3(12.0, 14.0, 0.0))
	_place(_b, Vector3(-12.0, 0.0, 0.0))
	_check("pillar_shake begins", _cast("pillar_shake"), true)
	var before := _world.enemies.hp[_slot]
	_place(_b, Vector3(-12.0, 0.0, 5.0))
	# Right under where _a flew when it was shown, high up.
	_until_struck()
	_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
	_run(0.5)
	_check("... a stone takes who flies over its circle", _hurt(_a), true)
	_check("... not who walked out of theirs", _hurt(_b), false)
	_check("... and none on the Pillar with everybody far from it", _world.enemies.hp[_slot], before)
	# Somebody stands by it.
	_fresh()
	_place(_a, Vector3(4.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	before = _world.enemies.hp[_slot]
	_cast("pillar_shake")
	_until_struck()
	_run(0.5)
	var lost := before - _world.enemies.hp[_slot]
	_check("a stone under one who stands by it falls on it too, once",
		absf(lost - _world.enemies.max_hp[_slot] * 0.03) < 1.0, true)
	# The edges: far ones are hit, those near the Pillar are not.
	_fresh()
	_place(_a, Vector3(19.0, 0.0, 0.0))
	_place(_b, Vector3(0.0, 0.0, -6.0))
	_check("pillar_collapse begins", _cast("pillar_collapse"), true)
	_until_struck()
	_run(0.5)
	_check("... the ceiling falls on who keeps to the edge, not by the Pillar", [_hurt(_a), _hurt(_b)], [true, false])


## The last third: it lets go, and only what both hands do is left.
func _check_phases() -> void:
	var def: EnemyDef = Content.enemies[ID]
	var held: Array = []
	for phase: Dictionary in def.boss.phases:
		var ids: Array = phase.get("attacks", [])
		for item: String in phase.items:
			held.append_array((Content.items[item] as ItemDef).enemy_attacks)
		_check("below %.2f something of it reaches those who fly" % phase.below, (ids if ids else held).any(
			func(id: String) -> bool: return (Content.enemy_attacks[id] as EnemyAttackDef).air), true)
	_check("in the last third, only what both hands do", (def.boss.phases as Array)[2].attacks, FREE)
	_world.enemy_attacks.end_casts()
	_world.enemies.clear()
	_world.enemy_attacks.casts.clear()
	_place(_a, Vector3(10.0, 0.0, 0.0))
	var fight := _world.boss_fight
	_check("it is called as a boss", fight.call_boss(ID, _at) >= 0, true)


func _check_drop() -> void:
	_world.boss_fight.reset()
	_world.enemies.clear()
	var target := _world.enemies.spawn("golem", _at)
	_world.enemies.appearing[target] = 0.0
	_a.items["pillar_last_support"] = 30
	_world.projectiles.clear()
	var before := _world.enemies.hp[target]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": target}, 1.0, "physical")
	_check("a hit with the Last Support brings a stone down", _world.projectiles.count, 1)
	_run(1.5)
	_check("... which hurts the target", _world.enemies.hp[target] < before - 2.0, true)
	_check("... and brings no other", _world.projectiles.count, 0)


func _spawn() -> int:
	var def: EnemyDef = Content.enemies[ID]
	var items: Dictionary = {}
	for phase: Dictionary in def.boss.phases:
		items.merge(phase.items)
	var slot := _world.enemies.spawn(ID, _at, items, 1.0)
	_world.enemies.appearing[slot] = 0.0
	_world.enemy_attacks.watch(slot)
	return slot


func _fresh() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.enemies.pos[_slot] = _at
	_world.enemies.yaw[_slot] = 0.0
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health


## `off`: metres from the boss (it faces -z), y over the ground there.
func _place(p: Player, off: Vector3) -> void:
	var at := _world.level.clamp_inside(_at + Vector3(off.x, 0.0, off.z))
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + off.y, at.z))
	p.velocity = Vector3.ZERO


func _cast(id: String) -> bool:
	return _world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])


func _until_struck() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > DT * 1.5:
		_tick()


func _tick() -> void:
	_world.enemy_attacks.step(DT)
	_world.projectiles.step(DT)


func _run(seconds: float) -> void:
	for k in roundi(seconds / DT):
		_tick()


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


## A level spot with room round it.
func _open_place() -> Vector3:
	var best := Vector3.ZERO
	var least := INF
	for x in range(-30, 31, 10):
		for z in range(-30, 31, 10):
			var here := _world.level.height_at(x, z)
			var worst := 0.0
			for k in 8:
				var out := Vector2.from_angle(TAU * k / 8.0) * 22.0
				worst = maxf(worst, absf(_world.level.height_at(x + out.x, z + out.y) - here))
			if worst < least and not _world.level.is_water(x, z):
				least = worst
				best = Vector3(x, here, z)
	return best


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	p.set_process(false)
	p.set_physics_process(false)
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
