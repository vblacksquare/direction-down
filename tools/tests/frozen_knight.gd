extends Node
## The boss of the Frozen Reach, the Rime Knight, on a server World: registered with its clips and sockets, waiting on
## its own planet only, one phase from full health to none. It arrives, walks up and circles. Every blow of its is shown
## first, hurts whoever stays where it was shown and misses whoever leaves; its blows follow one another; its guard turns
## blows from the front and answers them; its thorns stand until a blade passes over them or it falls. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/frozen_knight.gd

const Knight := preload("res://mods/core/frozen_knight.gd")

const DT := NetConst.PHYS_DT
const ID := "frozen_knight"
const PLANET := "frozen_reach"
const CLIPS := ["idle", "walk", "idle@2", "walk@2", "idle@3", "walk@3", "arrival", "roar", "death", "attack",
	"thrust", "sweep", "step", "thorns", "volley", "hold", "hold_loop", "cleave", "guard", "guard_loop", "guard_end"]
## The attacks that have a clip and a socket of their own.
const BLOWS := ["arrival", "thrust", "sweep", "step", "thorns", "volley", "hold", "cleave", "guard"]
## What the head picks among.
const HELD := [Knight.THRUST, Knight.SWEEP, Knight.GUARD, Knight.STEP, Knight.VOLLEY, Knight.SEEDS, Knight.CROWN]
## Every attack of its but the arrival.
const ALL := [Knight.THRUST, Knight.SWEEP, Knight.BACKHAND, Knight.HOLD, Knight.CLEAVE, Knight.GUARD, Knight.RIPOSTE,
	Knight.RIPOSTE_THORNS, Knight.STEP, Knight.VOLLEY, Knight.SEEDS, Knight.CLUSTER, Knight.SHATTER, Knight.CROWN,
	Knight.ECHO]
## Cast in nobody's name: the boss's 30% is written into them.
const NOBODYS := [Knight.CLUSTER, Knight.SHATTER, Knight.ECHO]

var _world: World
var _a: Player
var _at := Vector3.ZERO
var _slot := -1
var _fight := 0
var _frames := 0
var _failed := 0
## The attacks it has begun since this was last emptied, in order, and their telegraphs.
var _began: Array = []
var _shown: Array = []
## Nothing is begun by choice: only what follows of itself.
var _quiet := false


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("enemy.telegraph", func(ctx: Dictionary) -> void:
		_began.append(ctx.attack)
		_shown.append(ctx.telegraph), 999)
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
		_check_one_phase()
		_check_stance()
		_check_blows()
		_check_combination()
		_check_guard()
		_check_thorns()
		_check_shatter()
		_check_crown()
		_check_moving()
		_check_reading()
		_check_own_choice()
		_check_death()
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
	_check("one phase, without a name", [def.boss.phases.size(), def.boss.phases[0].below,
		def.boss.phases[0].has("name_key")], [1, 1.0, false])
	var held: Array = []
	for item: String in def.boss.phases[0].items:
		held.append_array((Content.items[item] as ItemDef).enemy_attacks)
	_check("all its abilities from the start", held, HELD)
	_check("... and every other attack of its is there", ALL.filter(func(id: String) -> bool:
		return not Content.enemy_attacks.has(id)), [])
	_check("every attack but the standing thorn and its burst is warned of by a sound with a subtitle",
		ALL.filter(func(id: String) -> bool:
			var sound: SoundDef = Content.sounds.get((Content.enemy_attacks[id] as EnemyAttackDef).warn_sound)
			return id not in [Knight.CLUSTER, Knight.SHATTER] and (sound == null or not _named(sound.subtitle))), [])
	_check("... and shown long enough before it lands", ALL.filter(func(id: String) -> bool:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		return attack.damage > 0.0 and attack.windup < 0.7), [])
	_check("no blow above 32, or 25 when it is quick", ALL.filter(func(id: String) -> bool:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var written := attack.damage / (1.3 if id in NOBODYS else 1.0)
		return written > (25.0 if attack.windup <= 1.1 else 32.0)), [])


func _named(key: String) -> bool:
	return tr(key) != key


func _check_arrival() -> bool:
	var boss := _world.boss_fight
	var at := boss.point()
	_at = at
	_place(Vector3(20.0, 0.0, 0.0))
	_fight = boss.call_boss(ID, at, {"health_mult": 1.0, "count_players": false})
	_check("it is called", [_fight > 0, _world.enemy_attacks.casts.size()], [true, 1])
	for i in ceili(4.0 / DT):
		boss.step(DT)
		_world.enemy_attacks.step(DT)
	_check("... and is there", boss.fight(_fight).get("stage", ""), "fight")
	if boss.fight(_fight).get("stage", "") != "fight":
		return false
	_slot = boss.fight(_fight).slot
	_at = _world.enemies.pos[_slot]
	_world.enemy_attacks.end_casts()
	return true


func _check_walk() -> void:
	_fresh()
	_hush()
	_place(Vector3(26.0, 0.0, 0.0))
	var before := _distance()
	_run(2.0)
	_check("it walks up to its target", _distance() < before - 3.0, true)


## What it chooses from, whichever head chooses.
func _abilities() -> Array:
	var head: Dictionary = _world.enemies.memories[_slot].get("warband_boss", {})
	var out: Array = (head.attacks as Array).duplicate() if not head.is_empty() else _world.enemy_attacks.attacks_of(_slot)
	out.sort()
	return out


func _check_one_phase() -> void:
	var want := HELD.duplicate()
	want.sort()
	for health: float in [1.0, 0.5, 0.05]:
		_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot] * health
		for i in roundi(0.3 / DT):
			_world.boss_fight.step(DT)
		_check("at %d%% health it has all of it" % roundi(health * 100.0), _abilities(), want)
		_check("... in its one phase", _world.boss_fight.fight(_fight).get("phase", -1), 1)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]


func _check_stance() -> void:
	_fresh()
	_hush()
	_place(Vector3(6.0, 0.0, 0.0))
	_run(1.5)
	_check("under its blade it backs away", _distance() > 7.5, true)
	_fresh()
	_hush()
	_place(Vector3(10.5, 0.0, 0.0))
	var was := _world.enemies.pos[_slot]
	var bearing := _bearing()
	_run(2.5)
	_check("at the reach of its blade it goes round", [absf(angle_difference(bearing, _bearing())) > 0.3,
		_distance() > 7.0 and _distance() < 14.0, _flat(_world.enemies.pos[_slot] - was) > 3.0], [true, true, true])
	var sides := {}
	for i in roundi(20.0 / DT):
		_step()
		sides[_world.enemies.memories[_slot][ID].side] = true
		_world.enemies.pos[_slot] = _at
	_check("... now one way, now the other", sides.size(), 2)


## Each blow: hurt where it was shown, unhurt away from it. Offsets from the boss, x being the way it faces.
func _check_blows() -> void:
	var on := Vector3(14.0, 0.0, 0.0)
	_check("in the lane of the thrust: hurt", _blow(Knight.THRUST, on, on), true)
	_check("... stepped aside: unhurt", _blow(Knight.THRUST, on, on + Vector3(0.0, 0.0, 5.0)), false)
	var front := Vector3(9.0, 0.0, 0.0)
	for id: String in [Knight.SWEEP, Knight.BACKHAND]:
		_check("before the %s: hurt" % id, _blow(id, front, front + Vector3(0.0, 0.0, 4.0)), true)
		_check("... behind it: unhurt", _blow(id, front, -front), false)
		_check("... beyond its blade: unhurt", _blow(id, front, Vector3(15.0, 0.0, 0.0)), false)
	_check("under the held blade as it falls: hurt", _blow(Knight.CLEAVE, on, on), true)
	_check("... stepped aside: unhurt", _blow(Knight.CLEAVE, on, on + Vector3(0.0, 0.0, 5.0)), false)
	_check("in the lane of its answer: hurt", _blow(Knight.RIPOSTE, on, on), true)
	_check("... stepped aside: unhurt", _blow(Knight.RIPOSTE, on, on + Vector3(0.0, 0.0, 5.0)), false)
	var off := Vector3(22.0, 0.0, 0.0)
	_check("where it comes up: hurt", _blow(Knight.STEP, off, off), true)
	var came := _flat(_world.enemies.pos[_slot] - _at - off)
	_check("... beside its opponent, not under them", came > 2.0 and came < 4.6, true)
	_check("... gone from there: unhurt", _blow(Knight.STEP, off, off + Vector3(0.0, 0.0, 10.0)), false)
	_check("flung thorns hit one 12 m up", _volley(Knight.VOLLEY, Vector3(22.0, 12.0, 0.0), Vector3(22.0, 12.0, 0.0)), true)
	_check("... and miss who left their way", _volley(Knight.VOLLEY, Vector3(22.0, 12.0, 0.0), Vector3(0.0, 12.0, 22.0)),
		false)
	_check("its thorns in answer reach up there", _volley(Knight.RIPOSTE_THORNS, Vector3(14.0, 12.0, 0.0),
		Vector3(14.0, 12.0, 0.0)), true)


func _check_combination() -> void:
	_fresh()
	var there := Vector3(10.0, 0.0, 0.0)
	_place(there)
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	_hush()
	_cast(Knight.SWEEP)
	var moved := false
	var idle := 0.0
	for i in roundi(8.0 / DT):
		_step()
		_heal()
		if not moved and Knight.HOLD in _began:
			# While the blade hangs its opponent goes elsewhere: the blow is aimed after that.
			there = Vector3(0.0, 0.0, 10.0)
			moved = true
		_place(there)
		if Knight.CLEAVE in _began:
			idle += DT
			if idle > 2.4:
				break
	var want: Array = [Knight.SWEEP, Knight.BACKHAND, Knight.HOLD, Knight.CLEAVE] if Knight.BACKHAND in _began \
		else [Knight.SWEEP, Knight.HOLD, Knight.CLEAVE]
	_check("a sweep is followed by the rest of the combination", _began, want)
	var cleave: Dictionary = _shown[-1]
	var ahead := Vector2(-sin(cleave.yaw), -cos(cleave.yaw))
	_check("... the held blade falls where its opponent went", absf(ahead.angle_to(Vector2(0.0, 1.0))) < 0.2, true)
	var holds := {}
	for i in 12:
		_fresh()
		_cast(Knight.HOLD)
		holds[snappedf(_world.enemy_attacks.casts[0].telegraph.values.wait, 0.01)] = true
	_check("... and is held no two times alike", holds.size() > 6, true)
	_fresh()
	_hush()
	_place(Vector3(10.0, 0.0, 0.0))
	_cast(Knight.SWEEP)
	_place(Vector3(45.0, 0.0, 0.0))
	_run(5.0)
	_check("one who has got away is not swung after", [Knight.HOLD in _began, Knight.CLEAVE in _began], [false, false])


## The share of a blow of `from` that gets through to the knight.
func _lands(from: Vector3) -> float:
	_place(from)
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _slot}, 100.0, "pure", 0.0, {})
	var got: float = _world.enemies.max_hp[_slot] - _world.enemies.hp[_slot]
	_world.enemies.hp[_slot] = _world.enemies.max_hp[_slot]
	return got


func _guard_up(seconds: float) -> void:
	_fresh()
	_place(Vector3(14.0, 0.0, 0.0))
	_world.enemies.yaw[_slot] = -PI * 0.5  # it faces +x
	_cast(Knight.GUARD)
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0 or float(c.telegraph.active) - float(c.left) < seconds:
		_step()
		_place(Vector3(14.0, 0.0, 0.0))


func _check_guard() -> void:
	var front := Vector3(14.0, 0.0, 0.0)
	_fresh()
	_world.enemies.yaw[_slot] = -PI * 0.5
	var full := _lands(front)
	_guard_up(0.1)
	_check("its guard turns most of a blow from the front", _lands(front) / full, 0.15, 0.02)
	_check("... and none of one from behind", _lands(-front) / full, 1.0, 0.02)
	_check("... struck at once it does not answer yet", _world.enemy_attacks.casts[0].telegraph.values.has("struck"), false)
	_hush()
	_run(3.5)
	_check("... and a blow it turned before it could answer goes unanswered", Knight.RIPOSTE in _began, false)

	_guard_up(Knight.GUARD_GRACE + 0.1)
	_hush()
	_lands(front)
	_run(0.3)
	_check("struck from the front later, it answers", _began, [Knight.RIPOSTE])
	_check("... at whoever struck", _world.enemy_attacks.casts.size() > 0 and _inside(front), true)

	_guard_up(Knight.GUARD_GRACE + 0.1)
	_hush()
	_lands(Vector3(14.0, 12.0, 0.0))
	_run(0.3)
	_check("... with thorns at one up in the air", _began, [Knight.RIPOSTE_THORNS])

	_guard_up(0.0)
	_hush()
	_place(Vector3(0.0, 0.0, 14.0))
	var yaw := _world.enemies.yaw[_slot]
	for i in roundi(0.5 / DT):
		_step()
	var turned := absf(angle_difference(yaw, _world.enemies.yaw[_slot]))
	_check("it turns after its opponent, slowly: it can be gone round", turned > 0.2 and turned < 0.55, true)

	_guard_up(0.0)
	_hush()
	_place(Vector3(10.0, 0.0, 0.0))
	while _world.enemy_attacks.casts.any(func(c: Dictionary) -> bool: return c.def.id == Knight.GUARD):
		_step()
		_place(Vector3(10.0, 0.0, 0.0))
	_run(0.2)
	_check("a guard nothing came to leaves it open", [_world.enemies.rooted[_slot] > 1.0,
		_world.enemies.ready_for(_slot, Knight.SWEEP)], [true, false])
	var from_before := _lands(front)
	_check("... and it turns nothing any more", from_before / full, 1.0, 0.02)


func _inside(offset: Vector3) -> bool:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	var at := _level(_at + offset, offset.y)
	return _world.enemy_attacks._inside(c.def, c.telegraph, at, 0.4)


func _clusters() -> Array:
	return Knight._clusters(_world, _slot)


## Sows thorns under a hero at `offset` and waits until they stand.
func _sow(offset: Vector3) -> void:
	_fresh()
	_place(offset)
	_cast(Knight.SEEDS)
	_run_casts(1.4)


func _check_thorns() -> void:
	var at := Vector3(14.0, 0.0, 0.0)
	_check("where the thorns come down: hurt", _blow(Knight.SEEDS, at, at), true)
	_check("... out from under them: unhurt", _blow(Knight.SEEDS, at, at + Vector3(-6.0, 0.0, -6.0)), false)
	_sow(at)
	_check("thorns stand there, three of them for one hero", _clusters().size(), 3)
	_heal()
	_place(at)
	_run_casts(0.9)
	var first := float(_a.stats.max_health) - _a.hp
	_check("they prick who stands among them", first > 5.0, true)
	_run_casts(1.7)
	_check("... again and again", float(_a.stats.max_health) - _a.hp > first * 1.8, true)
	_heal()
	_place(at + Vector3(0.0, 2.5, 0.0))
	_run_casts(1.0)
	_check("... but not who jumps over them", _hurt(), false)
	_place(at + Vector3(-7.0, 0.0, 0.0))
	_run_casts(1.0)
	_check("... nor who stays out", _hurt(), false)
	_run_casts(11.0)
	_check("after a while they are gone", _clusters().size(), 0)
	_fresh()
	for i in 4:
		_place(Vector3(14.0 + i, 0.0, 0.0))
		_cast(Knight.SEEDS)
		_run_casts(1.4)
		_heal()
	_check("no more than so many stand at once", _clusters().size(), Knight.MOST_CLUSTERS)


func _cluster(offset: Vector3) -> Dictionary:
	Knight._next = {"owner": [_slot, _world.enemies.gen[_slot]]}
	_world.enemy_attacks.cast(Content.enemy_attacks[Knight.CLUSTER], -1, _level(_at + offset, 0.0))
	Knight._next = {}
	_run_casts(0.1)
	return _world.enemy_attacks.casts[-1]


func _check_shatter() -> void:
	_fresh()
	_place(Vector3(9.0, 0.0, 0.0))
	_cluster(Vector3(11.0, 0.0, 0.0))
	_cluster(Vector3(-11.0, 0.0, 0.0))
	_began.clear()
	_shown.clear()
	_cast(Knight.SWEEP)
	_check("a blade over a thorn bursts it, shown with the blow", [_began.count(Knight.SHATTER), _clusters().size()],
		[1, 1])
	var burst: Dictionary = _shown[_began.find(Knight.SHATTER)]
	_check("... and struck with it", burst.windup, (Content.enemy_attacks[Knight.SWEEP] as EnemyAttackDef).windup)
	_place(Vector3(14.0, 0.0, 0.0))  # beyond the blade, within the burst
	_heal()
	_run_casts(1.2)
	_check("... who stands by the thorn is hurt", _hurt(), true)
	_fresh()
	_place(Vector3(9.0, 0.0, 0.0))
	_cluster(Vector3(-11.0, 0.0, 0.0))
	_cluster(Vector3(0.0, 0.0, 30.0))
	_began.clear()
	_cast(Knight.CROWN)
	_check("its crown bursts every thorn there is", [_began.count(Knight.SHATTER), _clusters().size()], [2, 0])


func _check_crown() -> void:
	var ahead := Vector3(11.0, 0.0, 0.0)
	var between := ahead.rotated(Vector3.UP, TAU / 16.0)
	_check("on a spoke of its crown: hurt", _blow(Knight.CROWN, ahead, ahead), true)
	_check("between two spokes: unhurt", _blow(Knight.CROWN, ahead, between), false)
	_check("under its feet: hurt", _blow(Knight.CROWN, ahead, between.normalized() * 3.0), true)
	_check("over a spoke, 12 m up: hurt", _blow(Knight.CROWN, ahead, ahead + Vector3(0.0, 12.0, 0.0)), true)
	_check("... higher than its thorns: unhurt", _blow(Knight.CROWN, ahead, ahead + Vector3(0.0, 17.0, 0.0)), false)
	# The second time, in the gaps of the first.
	for pair: Array in [[between, true, "in the gap"], [ahead, false, "where the first spoke was"],
			[between.normalized() * 3.0, false, "under its feet"]]:
		_blow(Knight.CROWN, ahead, between)
		_heal()
		_place(pair[0])
		_run_casts(1.5)
		_check("the second time, %s: %s" % [pair[2], "hurt" if pair[1] else "unhurt"], _hurt(), pair[1])
	_check("... and not a third", _began.count(Knight.ECHO) <= 1, true)


func _check_moving() -> void:
	for pair: Array in [[Knight.VOLLEY, true], [Knight.SEEDS, true], [Knight.SWEEP, false], [Knight.CLEAVE, false]]:
		_fresh()
		_hush()
		_place(Vector3(20.0, 0.0, 0.0))
		_cast(pair[0])
		var was := _world.enemies.pos[_slot]
		_run(0.6)
		_check("%s: it %s the while" % [pair[0], "walks" if pair[1] else "stands"],
			_flat(_world.enemies.pos[_slot] - was) > 0.3, pair[1])


## What the hook "boss.choose" makes of one point for each ability, for a hero at `offset`.
func _weighed(offset: Vector3) -> Dictionary:
	_place(offset)
	var scores := {}
	var targets := {}
	for id: String in HELD:
		scores[id] = 1.0
		targets[id] = 1
	var ctx := {"world": _world, "enemy": _slot, "def_id": ID, "last": "", "scores": scores, "targets": targets}
	Hooks.emit("boss.choose", ctx)
	return ctx.scores


func _check_reading() -> void:
	_fresh()
	var near := Vector3(14.0, 0.0, 0.0)
	_world.enemies.yaw[_slot] = -PI * 0.5
	_check("it does not guard against nothing", _weighed(near).has(Knight.GUARD), false)
	_lands(-near)
	_lands(-near)
	_check("... nor against blows in its back", _weighed(near).has(Knight.GUARD), false)
	_lands(near)
	_lands(near)
	_check("... but against blows from the front", _weighed(near).get(Knight.GUARD, 0.0) > 1.0, true)
	_check("one in the air gets thorns", _weighed(Vector3(14.0, 12.0, 0.0))[Knight.VOLLEY] > 1.5, true)
	_check("... one on the ground not so much", _weighed(near)[Knight.VOLLEY] < 1.5, true)
	_check("one who hugs its legs is swept", _weighed(Vector3(4.0, 0.0, 0.0))[Knight.SWEEP] > 1.5, true)
	_check("one far off is stepped to", _weighed(Vector3(30.0, 0.0, 0.0))[Knight.STEP] > 1.5, true)
	_world.enemies.memories[_slot][ID].swirl = 0.8
	_check("one who runs round it finds thorns sown", _weighed(near)[Knight.SEEDS] > 1.5, true)
	_world.enemies.memories[_slot][ID].swirl = 0.0
	var before: float = _weighed(near)[Knight.THRUST]
	var spent := Content.abilities.values().filter(func(a: AbilityDef) -> bool: return a.cooldown >= 3.0)
	Hooks.emit("ability.used", {"world": _world, "caster": {"kind": "player", "id": 1}, "ability": spent[0].id,
		"stacks": 1})
	_check("one who has just spent an ability is rushed", _weighed(near)[Knight.THRUST] > before + 0.3, true)


## Left to itself: the head and the duellist together bring out everything, near and far and up in the air.
func _check_own_choice() -> void:
	var seen: Array = []
	for offset: Vector3 in [Vector3(10.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0), Vector3(16.0, 12.0, 0.0)]:
		_fresh()
		_world.enemy_attacks.carriers[_slot].wait = 0.0
		_began.clear()
		for i in roundi(60.0 / DT):
			_world.enemies.pos[_slot] = _at
			_place(offset)
			_step()
			_heal()
			# Struck from the front now and then, so that there is something to guard against.
			if i % 30 == 0:
				_lands(offset)
		seen.append_array(_began)
		if offset.y > 0.0:
			_check("at one in the air it uses what reaches up there", Knight.VOLLEY in _began, true)
	_check("in the end it uses everything", HELD.filter(func(id: String) -> bool: return id not in seen), [])
	_check("... and the combination through", [Knight.HOLD in seen, Knight.CLEAVE in seen], [true, true])
	_fresh()


func _check_death() -> void:
	_fresh()
	_place(Vector3(14.0, 0.0, 0.0))
	_cluster(Vector3(14.0, 0.0, 0.0))
	_cast(Knight.CROWN)  # which bursts that one, and will echo
	_cluster(Vector3(14.0, 0.0, 0.0))
	_cast(Knight.SWEEP)
	_world.enemies.kill(_slot)
	_heal()
	_run_casts(5.0)
	_check("when it falls its thorns go with it, and nothing of its lands", [_world.enemy_attacks.casts.size(),
		_hurt()], [0, false])


# --- Helpers -----------------------------------------------------------------

## The knight back where it stood, with nothing under way and nothing on its mind.
func _fresh() -> void:
	_quiet = false
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	var e := _world.enemies
	var head: Dictionary = e.memories[_slot].get("warband_boss", {})
	if not head.is_empty():
		head.pause = 0.0
	e.pos[_slot] = _at
	e.vel[_slot] = Vector3.ZERO
	e.rooted[_slot] = 0.0
	e.hp[_slot] = e.max_hp[_slot]
	e.memories[_slot].erase(ID)
	Knight._mind(_world, _slot).new = false
	e._ready_at[_slot].clear()
	var carrier: Dictionary = _world.enemy_attacks.carriers[_slot]
	carrier.busy = 0.0
	carrier.wait = 1.0e9
	for id: String in carrier.cooldowns:
		carrier.cooldowns[id] = 0.0
	_heal()


## Nothing but what follows of itself is begun from now on, and it is noted.
func _hush() -> void:
	_quiet = true
	_keep_quiet()
	_began.clear()
	_shown.clear()


## A blow that begins sets the wait anew: it is put off again.
func _keep_quiet() -> void:
	_world.enemy_attacks.carriers[_slot].wait = 1.0e9
	var head: Dictionary = _world.enemies.memories[_slot].get("warband_boss", {})
	if not head.is_empty():
		head.pause = 1.0e9


func _step() -> void:
	_world.tick += 1
	_world.run_time += DT
	Hooks.emit("run.tick", {"world": _world, "delta": DT})
	if _quiet:
		_keep_quiet()
	_world.enemies.step(DT)
	if _quiet:
		_keep_quiet()
	_world.enemy_attacks.step(DT)
	_world.projectiles.step(DT)


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_step()


## Only the attacks: the knight does nothing of its own meanwhile.
func _run_casts(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		_a.motor.invuln_time = 0.0
		_world.enemy_attacks._step_casts(DT)


func _cast(id: String) -> bool:
	return _world.enemy_attacks.cast(Content.enemy_attacks[id], _slot, _world.enemies.pos[_slot])


## The blow `id` at someone `from` metres off, who then stands at `to`: whether they are hurt. Both are offsets from the
## boss, x being the way it faces as the blow begins.
func _blow(id: String, from: Vector3, to: Vector3) -> bool:
	_fresh()
	_place(from)
	_began.clear()
	if not _cast(id):
		return false
	var c: Dictionary = _world.enemy_attacks.casts.filter(func(x: Dictionary) -> bool: return x.def.id == id)[0]
	_check(id + " is shown before it hurts", _hurt(), false)
	_place(to)
	while c.time > 0.0:
		_world.enemy_attacks._step_casts(DT)
	return _hurt()


func _volley(id: String, from: Vector3, to: Vector3) -> bool:
	_fresh()
	_place(from)
	_cast(id)
	var c: Dictionary = _world.enemy_attacks.casts[0]
	var left := false
	for i in roundi(5.0 / DT):
		# Out of the way once they are in the air.
		if not left and _world.projectiles.count > 0:
			_place(to)
			left = true
		_world.enemy_attacks._step_casts(DT)
		_world.projectiles.step(DT)
		if left and from != to:
			_world.enemy_attacks.end_casts()
	return _hurt()


func _level(at: Vector3, up: float) -> Vector3:
	return Vector3(at.x, _world.level.height_at(at.x, at.z) + up, at.z)


## `offset`: from where the boss stood, its height over the ground there.
func _place(offset: Vector3) -> void:
	_a.teleport(_level(_at + offset, offset.y))
	_a.velocity = Vector3.ZERO
	_a.motor.invuln_time = 0.0


func _heal() -> void:
	_a.effects.clear()
	_a.motor.invuln_time = 0.0
	_a.stats["evasion"] = 0.0
	_a.hp = float(_a.stats["max_health"])


func _hurt() -> bool:
	return _a.hp < float(_a.stats["max_health"]) - 0.5


func _distance() -> float:
	return _flat(_a.position - _world.enemies.pos[_slot])


func _bearing() -> float:
	var to := _a.position - _world.enemies.pos[_slot]
	return atan2(to.x, to.z)


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant, slack: float = 0.0) -> void:
	var ok: bool = absf(got - want) <= slack if got is float and want is float else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
