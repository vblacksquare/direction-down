extends Node
## The boss of the Frozen Reach, the Rime Knight, on a server World: registered with its clips and sockets, waiting on
## its own planet only; called, it arrives, walks up, takes on its blows phase by phase, and every blow of its is shown
## first, hurts whoever stays where it was shown and misses whoever leaves; its thorns reach those up in the air. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/frozen_knight.gd

const DT := NetConst.PHYS_DT
const ID := "frozen_knight"
const PLANET := "frozen_reach"
const CLIPS := ["idle", "walk", "idle@2", "walk@2", "idle@3", "walk@3", "arrival", "roar", "death", "attack",
	"thrust", "sweep", "step", "thorns", "volley"]
## The attacks that have a clip and a socket of their own.
const BLOWS := ["arrival", "thrust", "sweep", "step", "thorns", "volley"]

var _world: World
var _a: Player
var _at := Vector3.ZERO
var _slot := -1
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.set_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_a = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_a.set_process(false)
	_a.set_physics_process(false)
	_check_registry()
	if _check_arrival():
		_check_walk()
		_check_phases()
		_check_own_choice()
		_check_thrust()
		_check_sweep()
		_check_thorns()
		_check_step()
		_check_volley()
	print("[test] frozen_knight: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(ID)
	_check("a boss with a model, a name, a line and a lore", [def != null and not def.boss.is_empty(),
		def != null and ResourceLoader.exists(def.model), _named("ENEMY_FROZEN_KNIGHT"),
		_named("ENEMY_FROZEN_KNIGHT_LINE"), _named("ENEMY_FROZEN_KNIGHT_LORE")], [true, true, true, true, true])
	var anim: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(def.model.get_basename() + ".anim.json"))
	_check("its clips", CLIPS.filter(func(c: String) -> bool: return not anim.clips.has(c)), [])
	var sockets: Array = anim.sockets.values().map(func(s: Dictionary) -> String: return str(s.clip))
	_check("... and where its blows land", BLOWS.filter(func(c: String) -> bool: return c not in sockets), [])
	_check("it waits on its own planet", BossFight.bosses(PLANET), [ID] as Array[String])
	_check("... and on no other", Content.planets.keys().filter(
		func(p: String) -> bool: return p != PLANET and ID in BossFight.bosses(p)), [])
	_check("... the first included", ID in BossFight.bosses(""), false)
	var held: Array = []
	for phase: Dictionary in def.boss.phases:
		for item: String in phase.items:
			held.append_array((Content.items[item] as ItemDef).enemy_attacks)
	held.append(def.boss.arrival)
	_check("five blows and the arrival", held.size(), 6)
	_check("... each warned of by a sound with a subtitle, a second ahead", held.filter(func(id: String) -> bool:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var sound: SoundDef = Content.sounds.get(attack.warn_sound)
		return attack.windup < 1.0 or sound == null or not _named(sound.subtitle)), [])


func _named(key: String) -> bool:
	return tr(key) != key


func _check_arrival() -> bool:
	var boss := _world.boss_fight
	var at := boss.point()
	_place(at + Vector3(20.0, 0.0, 0.0))
	var fight := boss.call_boss(ID, at, {"health_mult": 1.0, "count_players": false})
	_check("it is called", [fight > 0, _world.enemy_attacks.casts.size()], [true, 1])
	for i in ceili(4.0 / DT):
		boss.step(DT)
		_world.enemy_attacks.step(DT)
	_check("... and is there", boss.fight(fight).get("stage", ""), "fight")
	if boss.fight(fight).get("stage", "") != "fight":
		return false
	_slot = boss.fight(fight).slot
	_at = _world.enemies.pos[_slot]
	_world.enemy_attacks.end_casts()
	return true


func _check_walk() -> void:
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	_place(_at + Vector3(20.0, 0.0, 0.0))
	var before := _flat(_a.position - _world.enemies.pos[_slot])
	for i in roundi(2.0 / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
	_check("it walks up to its target", _flat(_a.position - _world.enemies.pos[_slot]) < before - 3.0, true)


func _check_phases() -> void:
	var boss := _world.boss_fight
	var has := func() -> Array:
		var ids: Array = _world.enemy_attacks.attacks_of(_slot)
		return ["frozen_knight_thrust", "frozen_knight_volley", "frozen_knight_step",
			"frozen_knight_thorns"].map(func(id: String) -> bool: return id in ids)
	_check("first it thrusts, sweeps and flings thorns", has.call(), [true, true, false, false])
	for pair: Array in [[0.5, [true, true, true, false]], [0.2, [true, true, true, true]]]:
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * float(pair[0])
		for i in roundi(0.3 / DT):
			boss.step(DT)
		_check("at %d%% health it has more" % roundi(float(pair[0]) * 100.0), has.call(), pair[1])
	_world.enemy_attacks.end_casts()


## Left to itself with all its blows: the blade's near it, the thorns and the step at one far off.
func _check_own_choice() -> void:
	for pair: Array in [[9.0, ["frozen_knight_thrust", "frozen_knight_sweep", "frozen_knight_thorns"]],
			[30.0, ["frozen_knight_volley", "frozen_knight_step"]]]:
		_world.enemy_attacks.end_casts()
		_world.enemy_attacks.carriers[_slot].wait = 0.0
		var seen: Array = []
		for i in roundi(40.0 / DT):
			_world.enemies.pos[_slot] = _at
			_place(_at + Vector3(float(pair[0]), 0.0, 0.0))
			_world.tick += 1
			_world.run_time += DT
			_world.enemies.step(DT)
			_world.enemy_attacks.step(DT)
			for c: Dictionary in _world.enemy_attacks.casts:
				if c.def.id not in seen:
					seen.append(c.def.id)
		_world.projectiles.clear()
		_check("at %d m it uses what reaches there" % roundi(float(pair[0])),
			(pair[1] as Array).filter(func(id: String) -> bool: return id not in seen), [])
	_world.enemy_attacks.end_casts()
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9


## The blow `id` at someone `from` metres off, who then stands at `to`: whether they are hurt. Both are offsets from the
## boss, x being the way it faces as the blow begins.
func _blow(id: String, from: Vector3, to: Vector3) -> bool:
	_world.enemy_attacks.end_casts()
	_world.enemies.pos[_slot] = _at
	_place(_at + from)
	if not _world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _at):
		return false
	_check(id + " is shown before it hurts", _hurt(), false)
	_place(_at + to)
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0:
		_world.enemy_attacks.step(DT)
	return _hurt()


func _check_thrust() -> void:
	var on := Vector3(14.0, 0.0, 0.0)
	_check("in the lane of the thrust: hurt", _blow("frozen_knight_thrust", on, on), true)
	_check("stepped aside: unhurt", _blow("frozen_knight_thrust", on, on + Vector3(0.0, 0.0, 5.0)), false)


func _check_sweep() -> void:
	var front := Vector3(9.0, 0.0, 0.0)
	_check("before the sweep: hurt", _blow("frozen_knight_sweep", front, front + Vector3(0.0, 0.0, 4.0)), true)
	_check("behind it: unhurt", _blow("frozen_knight_sweep", front, -front), false)


func _check_thorns() -> void:
	var ahead := Vector3(11.0, 0.0, 0.0)
	var between := ahead.rotated(Vector3.UP, TAU / 16.0)
	_check("on a spoke of thorns: hurt", _blow("frozen_knight_thorns", ahead, ahead), true)
	_check("between two spokes: unhurt", _blow("frozen_knight_thorns", ahead, between), false)
	_check("under its feet: hurt", _blow("frozen_knight_thorns", ahead, between.normalized() * 3.0), true)


func _check_step() -> void:
	var off := Vector3(22.0, 0.0, 0.0)
	_check("where it comes up: hurt", _blow("frozen_knight_step", off, off), true)
	_check("... and it is there", _flat(_world.enemies.pos[_slot] - _at - off) < 1.0, true)
	_check("gone from there: unhurt", _blow("frozen_knight_step", off, off + Vector3(0.0, 0.0, 10.0)), false)


func _check_volley() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_world.enemies.pos[_slot] = _at
	_place(_at + Vector3(22.0, 12.0, 0.0))
	_check("thorns are flung at one 12 m up",
		_world.enemy_attacks.cast(Content.enemy_attacks["frozen_knight_volley"], _slot, _at), true)
	for i in roundi(5.0 / DT):
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
	_check("... and hit them", _hurt(), true)


## `at`: where the hero stands, its height over the ground there.
func _place(at: Vector3) -> void:
	var level := _world.level
	var up := maxf(at.y - level.height_at(at.x, at.z), 0.0) if _at == Vector3.ZERO else at.y - _at.y
	_a.teleport(Vector3(at.x, level.height_at(at.x, at.z) + up, at.z))
	_a.velocity = Vector3.ZERO
	_a.effects.clear()
	_a.motor.invuln_time = 0.0
	_a.hp = float(_a.stats["max_health"])


func _hurt() -> bool:
	return _a.hp < float(_a.stats["max_health"]) - 0.5


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
