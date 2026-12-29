extends Node
## The Pillar, the boss of the Hollow (mods/core/hollow_pillar.gd, docs/bosses/hollow_pillar.md), on a real server-side
## World: one phase with every ability from its first health to its last; each blow is shown first, hits who stays and
## can be got out of; the stones it brings down stay, stop its own rocks, are burst and choke it; the vault it lets go of
## is taken up again when it is made to, and otherwise comes down on all who are not sheltered; and the item it leaves
## behind calls a stone down. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow_pillar.gd

const Pillar := preload("res://mods/core/hollow_pillar.gd")

const DT := NetConst.PHYS_DT
const ID := "hollow_pillar"
const ABILITIES := ["pillar_slam", "pillar_throw", "pillar_shake", "pillar_breaker", "pillar_inhale", "pillar_let_go"]
const BOTH := ["pillar_smash", "pillar_hurl", "pillar_draw"]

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
	_check_one_phase()
	_check_blows()
	_check_throws()
	_check_stones()
	_check_breaker()
	_check_breath()
	_check_vault()
	_check_choice()
	_check_walking()
	_check_death()
	_check_drop()
	print("[test] hollow_pillar: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("it is a boss with a model, a name, lore and a line", [not def.boss.is_empty(),
		ResourceLoader.exists(def.model), _said("ENEMY_HOLLOW_PILLAR"), _said("ENEMY_HOLLOW_PILLAR_LORE"),
		_said(def.boss.line_key)], [true, true, true, true, true])
	_check("its items have texts", ["pillar_fists", "pillar_cracks", "pillar_letting_go", "pillar_last_support"].filter(
		func(id: String) -> bool: return not (_said("ITEM_%s_NAME" % id.to_upper())
			and _said("ITEM_%s_LORE" % id.to_upper()) and _said("ITEM_%s_DESC" % id.to_upper()))), [])
	_check("its captions and its effect have texts", ["CAPTION_PILLAR_CALL", "CAPTION_PILLAR_ROAR",
		"CAPTION_PILLAR_FALL", "CAPTION_PILLAR_CRACK", "CAPTION_PILLAR_GROAN", "EFFECT_PILLAR_UNBURDENED_NAME",
		"EFFECT_PILLAR_UNBURDENED_DESC"].filter(func(k: String) -> bool: return not _said(k)), [])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(def.model.get_basename() + ".anim.json"))
	var clips := ["idle", "idle@3", "walk", "walk@3", "arrival", "roar", "death", "attack"]
	var missing: Array = []
	for attack: String in Content.enemy_attacks:
		var a: EnemyAttackDef = Content.enemy_attacks[attack]
		if not attack.begins_with("pillar_") or a.anim == "":
			continue
		clips.append(a.anim)
		if a.shape == "volley":
			clips.append_array([a.anim + "_loop", a.anim + "_end"])
		elif not (data.sockets as Dictionary).has(a.anim):
			missing.append("socket " + a.anim)
	missing.append_array(clips.filter(func(c: String) -> bool: return not (data.clips as Dictionary).has(c)))
	_check("every clip and socket is in the model", missing, [])
	var loop: Dictionary = data.clips.throw_loop
	_check("its rock is thrown as long as the loop of the clip", is_equal_approx(float(loop.frames) / loop.fps,
		(Content.enemy_attacks["pillar_throw"] as EnemyAttackDef).duration), true)


func _said(key: String) -> bool:
	return tr(key) != key


func _check_one_phase() -> void:
	var boss: Dictionary = (Content.enemies[ID] as EnemyDef).boss
	_check("one phase, unnamed, no looks by health", [(boss.phases as Array).size(), boss.phases[0].below,
		boss.phases[0].has("name_key"), (Content.enemies[ID] as EnemyDef).bearings.size()], [1, 1.0, false, 0])
	var want := ABILITIES + BOTH
	want.sort()
	for share: float in [1.0, 0.5, 0.02]:
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * share
		var got := _world.enemy_attacks.attacks_of(_slot)
		got.sort()
		_check("every ability is there at %d%% health" % roundi(share * 100.0), got, want)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	var hurl: EnemyAttackDef = Content.enemy_attacks["pillar_hurl"]
	_check("with both hands it throws more, more often, and draws more often", [hurl.salvos, hurl.damage,
		hurl.cooldown, (Content.enemy_attacks["pillar_draw"] as EnemyAttackDef).cooldown],
		[[1, 1, 1, 1], 8.0, 5.0, 9.0])
	var over: Array = []
	for id: String in Content.enemy_attacks:
		# The vault and what it sheds are cast in nobody's name: the boss's 30% is written into them.
		var most := 32.0
		if id in ["pillar_vault", "pillar_crumb"]:
			most = 32.0 * 1.3
		if id.begins_with("pillar_") and (Content.enemy_attacks[id] as EnemyAttackDef).damage > most:
			over.append(id)
	_check("no blow of its is written over 32 before the boss's 30%", over, [])


## Each blow on the ground: shown before it hurts, hits who stays in it, misses who got out of it.
func _check_blows() -> void:
	# [attack, where one stands in it, where one stands out of it]
	for row: Array in [["pillar_arrival", Vector3(5.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0)],
			["pillar_slam", Vector3(0.0, 0.0, -7.0), Vector3(0.0, 0.0, 40.0)],
			["pillar_smash", Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, 55.0)],
			["pillar_inhale", Vector3(0.0, 0.0, -12.0), Vector3(14.0, 0.0, 0.0)],
			["pillar_draw", Vector3(0.0, 0.0, -12.0), Vector3(0.0, 0.0, 12.0)]]:
		_fresh()
		_place(_a, row[1])
		_place(_b, row[1])
		_check("%s begins" % row[0], _cast(row[0]), true)
		_tick()
		_place(_b, row[2])
		_until_struck()
		_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
		_run(2.5)
		_check("... it hits who stays, not who got out", [_hurt(_a), _hurt(_b)], [true, false])
	_check("the breath draws to its mouth", _current("pillar_inhale", Vector3(0.0, 0.0, -18.0)).z > 1.0, true)


## How the attack `id` carries whoever stands at `off`.
func _current(id: String, off: Vector3) -> Vector3:
	_fresh()
	_place(_a, off)
	_place(_b, Vector3(0.0, 0.0, 40.0))
	_cast(id)
	return _world.enemy_attacks.current_at(_a.position)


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
		# A side step after each salvo leaves the rock behind.
		_fresh()
		_place(_a, Vector3(30.0, 0.0, 0.0))
		_place(_b, Vector3(-30.0, 0.0, 0.0))
		_cast(id)
		var seen := 0
		var steps := 0
		for k in roundi(5.0 / DT):
			_tick()
			if _world.projectiles.count > seen:
				steps += 1
				_place(_a, Vector3(30.0, 0.0, 6.0 * steps))
				_place(_b, Vector3(-30.0, 0.0, 6.0 * steps))
			seen = _world.projectiles.count
		_check("... and can be stepped out of", [_hurt(_a), _hurt(_b)], [false, false])
		# Behind a fallen stone it does not get through.
		_fresh()
		_stone(Vector3(19.0, 0.0, 0.0))
		_place(_a, Vector3(22.0, 0.0, 0.0))
		_place(_b, Vector3(-22.0, 0.0, 0.0))
		_cast(id)
		_run(5.0)
		_check("... a fallen stone stops it", [_hurt(_a), _hurt(_b)], [false, true])


func _check_stones() -> void:
	# One flies over a circle, one walks out of theirs.
	_fresh()
	_place(_a, Vector3(14.0, 14.0, 0.0))
	_place(_b, Vector3(-14.0, 0.0, 0.0))
	_check("pillar_shake begins", _cast("pillar_shake"), true)
	var before := _world.enemies.hp[_slot]
	_place(_b, Vector3(-14.0, 0.0, 5.0))
	_until_struck()
	_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
	_run(0.5)
	_check("... a stone takes who flies over its circle", _hurt(_a), true)
	_check("... not who walked out of theirs", _hurt(_b), false)
	_check("... and none on the Pillar with everybody far from it", _world.enemies.hp[_slot], before)
	_check("... the stones stay", Pillar.stones(_world).size() >= 2, true)
	_run(Pillar.STONE_LIFE + 1.0)
	_check("... and crumble in time", Pillar.stones(_world).size(), 0)
	# Somebody stands by it.
	_fresh()
	_place(_a, Vector3(5.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	before = _world.enemies.hp[_slot]
	_cast("pillar_shake")
	_until_struck()
	_run(0.5)
	var lost := before - _world.enemies.hp[_slot]
	_check("a stone under one who stands by it falls on it too, once",
		absf(lost - _world.enemies.max_hp[_slot] * 0.03) < 1.0, true)
	# One who stays under a stone has it break over them.
	_fresh()
	_place(_a, Vector3(20.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_cast("pillar_shake")
	_until_struck()
	_run(0.3)
	var feet := _a.position
	_check("no stone is left where somebody stands", Pillar.stones(_world).any(func(s: Dictionary) -> bool:
		return Vector2(s.center.x - feet.x, s.center.z - feet.z).length() < Pillar.STONE_ON), false)
	_fresh()
	for i in Pillar.MOST_STONES + 4:
		_shake_at(Vector3(24.0, 0.0, -24.0 + i * 4.0))
	_check("there are never more stones than so many", Pillar.stones(_world).size() <= Pillar.MOST_STONES, true)
	# It walks through what lies in its way.
	_fresh()
	_stone(Vector3(0.0, 0.0, -5.0))
	_run(0.1)
	_check("it smashes a stone it comes to", Pillar.stones(_world).size(), 0)


func _check_breaker() -> void:
	_fresh()
	_stone(Vector3(0.0, 0.0, -16.0))
	_place(_a, Vector3(0.0, 0.0, -21.0))
	_place(_b, Vector3(0.0, 0.0, -21.0))
	_check("pillar_breaker begins", _cast("pillar_breaker"), true)
	_tick()
	_place(_b, Vector3(12.0, 0.0, -21.0))
	_until_struck()
	_check("... shown before it hurts anybody", [_hurt(_a), _hurt(_b)], [false, false])
	_run(0.5)
	_check("... it takes who hides behind the stone, not who stepped aside", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... and the stone is gone", Pillar.stones(_world).size(), 0)
	_check("it knows one hidden behind a stone", Pillar.stone_for(_world, _at, [[1, _at + Vector3(0, 0, -21.0)]]), {})
	_stone(Vector3(0.0, 0.0, -16.0))
	_check("... (with the stone there)", Pillar.stone_for(_world, _at, [[1, _at + Vector3(0.0, 0.0, -21.0)]]).hides,
		true)


func _check_breath() -> void:
	_fresh()
	_stone(Vector3(0.0, 0.0, -10.0))
	_place(_a, Vector3(4.0, 0.0, -14.0))
	_place(_b, Vector3(0.0, 0.0, 40.0))
	var before := _world.enemies.hp[_slot]
	_cast("pillar_inhale")
	_until_struck()
	_run(0.3)
	_check("a stone in the breath goes down its throat", Pillar.stones(_world).size(), 0)
	_check("... and nobody is bitten", _hurt(_a), false)
	_check("... it hurts it", absf(before - _world.enemies.hp[_slot] - _world.enemies.max_hp[_slot] * 0.03) < 1.0, true)
	_check("... and it is left choking", _casting("pillar_choke"), true)
	_check("... unable to walk or strike", _world.enemies.rooted[_slot] > 0.0, true)
	_fresh()
	var small := _world.enemies.spawn("spider", _at + Vector3(0.0, 0.0, -10.0))
	_world.enemies.appearing[small] = 0.0
	_world.enemies.pos[small] = _at + Vector3(0.0, 0.0, -10.0)
	var aside := _world.enemies.spawn("spider", _at + Vector3(14.0, 0.0, 0.0))
	_world.enemies.appearing[aside] = 0.0
	_world.enemies.pos[aside] = _at + Vector3(14.0, 0.0, 0.0)
	_place(_a, Vector3(0.0, 0.0, 30.0))
	_place(_b, Vector3(0.0, 0.0, 30.0))
	_cast("pillar_inhale")
	_world.enemies.yaw[_slot] = 0.0
	var telegraph: Dictionary = _world.enemy_attacks.casts[0].telegraph
	telegraph.yaw = 0.0
	_until_struck()
	_run(0.2)
	_check("it eats the small creature in its breath, not the one beside", [_world.enemies.alive[small],
		_world.enemies.alive[aside]], [0, 1])
	_world.enemies.kill(aside)


func _check_vault() -> void:
	# Nobody answers: it comes down on all who are not sheltered.
	_fresh()
	_let_go()
	_check("it lets go and the vault sinks", not Pillar.vault_of(_world, _slot).is_empty(), true)
	_place(_a, Vector3(6.0, 0.0, 0.0))
	_place(_b, Vector3(30.0, 0.0, 0.0))
	_run(Pillar.SINKS - Pillar.BRACES + 0.2)
	_check("... before it reaches the floor it catches nobody (but for what it shed)", _casting("pillar_brace"), true)
	# The last of what it shed lands as it braces; then only the vault is left.
	_run(1.0)
	_fresh_hp()
	_run(float(Pillar.vault_of(_world, _slot).get("time", 0.0)) + 0.2)
	_check("... it spares who is under it, not who is far", [_hurt(_a), _hurt(_b)], [false, true])
	_check("... and it takes the vault up", [Pillar.vault_of(_world, _slot).is_empty(), _casting("pillar_catch")],
		[true, true])
	_fresh()
	_let_go()
	_place(_a, Vector3(30.0, 20.0, 0.0))
	_place(_b, Vector3(30.0, 0.0, 0.0))
	_run(Pillar.SINKS - 1.0)
	_stone(Vector3(32.0, 0.0, 0.0))
	_fresh_hp()
	_run(1.5)
	_check("... it reaches who flies 20 m up, not who stands by a fallen stone", [_hurt(_a), _hurt(_b)], [true, false])
	# Hurt enough, it takes it up again.
	_fresh()
	_let_go()
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_world.enemies.hp[_slot] -= _world.enemies.max_hp[_slot] * (Pillar.FORCE_SHARE * 0.6)
	_run(0.2)
	_check("a little harm does not make it take the vault up", Pillar.vault_of(_world, _slot).is_empty(), false)
	_world.enemies.hp[_slot] -= _world.enemies.max_hp[_slot] * (Pillar.FORCE_SHARE * 0.6)
	_run(0.2)
	_check("enough of it does", [Pillar.vault_of(_world, _slot).is_empty(), _casting("pillar_caught")], [true, true])
	_check("... and leaves it open", _world.enemies.rooted[_slot] > 2.0, true)
	_fresh_hp()
	_run(Pillar.SINKS + 1.0)
	_check("... and nothing comes down", [_hurt(_a), _hurt(_b)], [false, false])
	# A stone on its back.
	_fresh()
	_let_go()
	_place(_a, Vector3(5.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_run(4.0)
	_check("a stone shed by the vault onto its back makes it take it up", Pillar.vault_of(_world, _slot).is_empty(),
		true)
	# The stones it sheds.
	_fresh()
	_let_go()
	_place(_a, Vector3(24.0, 0.0, 0.0))
	_place(_b, Vector3(-24.0, 0.0, 0.0))
	_run(Pillar.CRUMB_FIRST + 0.3)
	_check("stones fall under everybody while it sinks", _casting("pillar_crumb"), true)
	_run(1.8)
	_check("... and hit who stays", [_hurt(_a), _hurt(_b)], [true, true])


func _check_choice() -> void:
	var scores := func() -> Dictionary:
		var all := {}
		for id: String in ABILITIES + BOTH:
			all[id] = 1.0
		var targets := {}
		for id: String in all:
			targets[id] = 1
		var ctx := {"world": _world, "enemy": _slot, "def_id": ID, "last": "", "scores": all, "targets": targets}
		Hooks.emit("boss.choose", ctx)
		return ctx.scores
	_fresh()
	_place(_a, Vector3(0.0, 0.0, -20.0))
	_place(_b, Vector3(30.0, 0.0, 0.0))
	_world.enemies.memories[_slot].erase("pillar_since")
	var first: Dictionary = scores.call()
	_check("in its first seconds it does not let go, nor use both hands, nor burst what is not there",
		["pillar_let_go", "pillar_smash", "pillar_hurl", "pillar_draw", "pillar_breaker"].filter(
			func(id: String) -> bool: return first.has(id)), [])
	_world.run_time += Pillar.FIRST_LET_GO + 1.0
	_check("... later it wants to above all", float(scores.call().get("pillar_let_go", 0.0)) > 5.0, true)
	_stone(Vector3(0.0, 0.0, -16.0))
	var hidden: Dictionary = scores.call()
	_check("it goes for the stone somebody hides behind", hidden.get("pillar_breaker", 0.0) > hidden.pillar_slam, true)
	_fresh()
	_let_go()
	var sinking: Array = scores.call().keys()
	sinking.sort()
	_check("while the vault sinks it has both hands and nothing else", sinking, ["pillar_draw", "pillar_hurl",
		"pillar_smash"])
	_run(Pillar.SINKS - Pillar.BRACES)
	_check("... and nothing as it braces", scores.call().keys(), [])
	_run(Pillar.BRACES + 1.0)


func _check_walking() -> void:
	for id: String in ["pillar_throw", "pillar_hurl"]:
		_fresh()
		_place(_a, Vector3(30.0, 0.0, 0.0))
		_place(_b, Vector3(30.0, 0.0, 3.0))
		_cast(id)
		var was: Vector3 = _world.enemies.pos[_slot]
		for k in 40:
			_tick()
			_world.enemies.step(DT)
		_check("it walks as it throws (%s)" % id, _world.enemies.pos[_slot].distance_to(was) > 0.2, true)
	_fresh()
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_cast("pillar_shake")
	var stood: Vector3 = _world.enemies.pos[_slot]
	for k in 40:
		_tick()
		_world.enemies.step(DT)
	_check("... and stands to shake the vault", _world.enemies.pos[_slot].distance_to(stood) < 0.1, true)


## With the Pillar go its vault, what it sheds and its stones.
func _check_death() -> void:
	_fresh()
	_stone(Vector3(20.0, 0.0, 0.0))
	_let_go()
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_run(Pillar.CRUMB_FIRST + 0.3)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 1.0e9, "pure", 0.0)
	_check("it can be killed while the vault sinks", _world.enemies.alive[_slot], 0)
	_fresh_hp()
	_check("... nothing of it goes on", [_casting("pillar_vault"), _casting("pillar_crumb"),
		Pillar.stones(_world).size()], [false, false, 0])
	_run(Pillar.SINKS)
	_check("... and nothing more falls", [_hurt(_a), _hurt(_b)], [false, false])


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
	var slot := _world.enemies.spawn(ID, _at, (def.boss.phases[0].items as Dictionary).duplicate(), 1.0)
	_world.enemies.appearing[slot] = 0.0
	_world.enemy_attacks.watch(slot)
	return slot


func _fresh() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.solids.clear()
	_world.enemies.pos[_slot] = _at
	_world.enemies.vel[_slot] = Vector3.ZERO
	_world.enemies.yaw[_slot] = 0.0
	_world.enemies.rooted[_slot] = 0.0
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	_fresh_hp()


func _fresh_hp() -> void:
	for p: Player in [_a, _b]:
		p.hp = p.stats.max_health


## `off`: metres from the boss (it faces -z), y over the ground there.
func _place(p: Player, off: Vector3) -> void:
	var at := _world.level.clamp_inside(_at + Vector3(off.x, 0.0, off.z))
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z) + off.y, at.z))
	p.velocity = Vector3.ZERO


## A fallen stone `off` metres from the boss.
func _stone(off: Vector3) -> void:
	var at := _at + off
	at.y = _world.level.height_at(at.x, at.z)
	_world.solids.add({"center": at + Vector3(0.0, Pillar.STONE_SIZE.y * 0.5 - 0.2, 0.0), "size": Pillar.STONE_SIZE,
		"data": {Pillar.KEY: true, "until": _world.run_time + Pillar.STONE_LIFE}})


## One shake with a hero at `off`, who steps out from under their stone.
func _shake_at(off: Vector3) -> void:
	_world.enemy_attacks.end_casts()
	_place(_a, off)
	_place(_b, off)
	_cast("pillar_shake")
	_place(_a, off + Vector3(0.0, 0.0, 30.0))
	_place(_b, off + Vector3(0.0, 0.0, 30.0))
	_until_struck()
	_run(0.2)


## It lets go of the vault, and is left doing nothing else.
func _let_go() -> void:
	_place(_a, Vector3(30.0, 0.0, 0.0))
	_place(_b, Vector3(-30.0, 0.0, 0.0))
	_cast("pillar_let_go")
	_until_struck()
	_run(0.1)


## Only the casts asked for here: after each the boss would take up its own again.
func _cast(id: String) -> bool:
	var done: bool = _world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	return done


func _casting(id: String) -> bool:
	return _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.def.id == id)


func _until_struck() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[-1]
	while c.time > DT * 1.5:
		_tick()


## One tick of what the fight does, the enemies' own walking left out.
func _tick() -> void:
	_world.run_time += DT
	Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
	_world.enemy_attacks.step(DT)
	# What it casts of itself (bracing, choking) would set it free again.
	if _world.enemy_attacks.carriers.has(_slot):
		_world.enemy_attacks.carriers[_slot].wait = 1.0e9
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
			for k in 12:
				for r: float in [12.0, 22.0, 32.0]:
					var out := Vector2.from_angle(TAU * k / 12.0) * r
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
