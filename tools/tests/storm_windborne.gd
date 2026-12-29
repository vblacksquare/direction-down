extends Node
## The boss of Storm Roost: waits at that planet's boss point and at no other, has its model, clips and sockets; one
## phase from full health to none with its six abilities; every blow is shown before it lands and can be got out of; what
## stays of them ends, also when it dies; the storm's stakes can be cut; it glides and never stands. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/storm_windborne.gd

const Windborne := preload("res://mods/core/storm_windborne.gd")
const Fx := preload("res://mods/core/storm_windborne_fx.gd")

const PLANET := "storm_roost"
const BOSS := "storm_windborne"
const DT := 1.0 / 30.0
const SEED := 2

var _world: World
var _p: Player
var _spot := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_spot = _flat()
	_check_registry()
	_check_model()
	_check_blows()
	_check_walk()
	_check_lying_and_wind()
	_check_storm()
	_check_reading()
	_check_fight()
	print("[test] storm_windborne: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	var def: EnemyDef = Content.enemies.get(BOSS)
	_check("it is registered, with a name and a line", [def != null and not def.boss.is_empty(),
		tr("ENEMY_STORM_WINDBORNE") != "ENEMY_STORM_WINDBORNE",
		tr("ENEMY_STORM_WINDBORNE_LORE") != "ENEMY_STORM_WINDBORNE_LORE",
		tr("ENEMY_STORM_WINDBORNE_LINE") != "ENEMY_STORM_WINDBORNE_LINE"], [true, true, true, true])
	_check("it waits on its own planet, not on the first", [BOSS in BossFight.bosses(PLANET),
		BOSS in BossFight.bosses("ashen_coast")], [true, false])
	_check("it walks the ground, so blades reach it", def.fly_height, 0.0)
	var captions: Array = ["GUST_GATHER", "GUST", "SNAP", "RIBBONS", "BLADE", "EDGE", "CHARGE", "ROAR"]
	_check("its sounds say what they are", captions.filter(
		func(k: String) -> bool: return tr("CAPTION_STORM_" + k) == "CAPTION_STORM_" + k), [])
	_check("its slowing has a name", tr("EFFECT_STORM_SNAGGED_NAME") != "EFFECT_STORM_SNAGGED_NAME", true)
	var phases: Array = def.boss.phases
	_check("it has one phase, without a name, from full health to none", [phases.size(), phases[0].below,
		phases[0].has("name_key")], [1, 1.0, false])
	_check("... with all six abilities", (phases[0].attacks as Array).size(), 6)


func _check_model() -> void:
	var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://mods/core/models/storm_windborne.anim.json"))
	var clips: Dictionary = baked.clips
	_check("the model has its standing clips", ["idle", "walk", "arrival", "roar", "death", "attack", "idle@2",
		"walk@2", "idle@3", "walk@3"].filter(func(c: String) -> bool: return not clips.has(c)), [])
	var missing: Array = []
	var late: Array = []
	var sudden: Array = []
	var ids: Array = ["storm_descent", "storm_reel"]
	ids.append_array(Windborne.ATTACKS)
	for id: String in ids:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		var worn: Array = [""] if id == "storm_descent" else ["", "_torn", "_bare"]
		for suffix: String in worn:
			var clip := attack.anim + suffix
			if not clips.has(clip):
				missing.append(clip)
			elif absf(float((baked.sockets as Dictionary).get(clip, {}).get("time", -9.0)) - attack.windup) > 0.05:
				late.append(clip)
		if attack.windup < 1.0:
			sudden.append(id)
	_check("every blow has its clip, worn too", missing, [])
	_check("... which strikes as the blow lands", late, [])
	_check("... and is shown a second or more ahead", sudden, [])
	_check("worn down, the clips of its torn bodies play", [Fx.worn_suffix(1.0), Fx.worn_suffix(0.5),
		Fx.worn_suffix(0.2)], ["", "_torn", "_bare"])


func _check_blows() -> void:
	# [attack, where the player stands, where it is as the blow lands, hurt or not, what is said]
	var ahead := Vector3(0.0, 0.0, -1.0)
	var side := Vector3(1.0, 0.0, 0.0)
	var up := Vector3(0.0, 1.0, 0.0)
	var cases: Array = [
		["storm_sweep", ahead * 7.0, ahead * 7.0, true, "the sword catches who stands before it"],
		["storm_sweep", ahead * 7.0, ahead * -7.0, false, "... not who got behind it"],
		["storm_sweep", ahead * 7.0, ahead * 16.0, false, "... nor who got out of its reach"],
		["storm_sweep", ahead * 7.0, ahead * 7.0 + up * 1.4, false, "... nor who jumped it"],
		["storm_lanes", ahead * 12.0, ahead * 12.0, true, "a lane catches who stays on it"],
		["storm_lanes", ahead * 12.0, ahead * 12.0 + side * 3.0, false, "... not who steps off it"],
		["storm_stoop", ahead * 18.0, ahead * 18.0, true, "the stoop falls on the marked spot"],
		["storm_stoop", ahead * 18.0, ahead * 18.0 + side * 8.0, false, "... not on who left it"],
		["storm_squall", ahead * 6.0, ahead * 6.0, true, "the squall catches who is near"],
		["storm_squall", ahead * 6.0, ahead * 11.0, false, "... not who got out of its circle"],
		["storm_scraps", ahead * 20.0, ahead * 20.0 + up * 12.0, true, "the scraps reach who is twelve metres up"],
		["storm_bolt", ahead * 6.0, ahead * 6.0, true, "the lightning falls where the blade goes in"],
	]
	for case: Array in cases:
		var slot := _face(case[1])
		var def: EnemyAttackDef = Content.enemy_attacks[case[0]]
		_world.enemy_attacks.cast(def, slot, _world.enemies.pos[slot])
		var full := _p.hp
		_step(def.windup * 0.6)
		var early := _p.hp < full
		_place(_spot + case[2])
		_p.hp = full
		_step(def.windup * 0.4 + (0.3 if case[0] != "storm_scraps" else 3.0))
		_check(case[4], [early, _p.hp < full], [false, case[3]])


func _check_walk() -> void:
	var slot := _face(Vector3(0.0, 0.0, -9.0))
	var from := _world.enemies.pos[slot]
	_run(2.0)
	_check("with nothing to strike with it glides on", _world.enemies.pos[slot].distance_to(from) > 3.0, true)
	for id: String in ["storm_sweep", "storm_scraps"]:
		slot = _face(Vector3(0.0, 0.0, -9.0))
		_run(0.2)
		from = _world.enemies.pos[slot]
		_world.enemy_attacks.cast(Content.enemy_attacks[id], slot, from)
		_run(1.0)
		_check("... and on during %s" % id, _world.enemies.pos[slot].distance_to(from) > 0.4, true)
	slot = _face(Vector3(0.0, 0.0, -20.0))
	_run(0.2)
	var stoop: EnemyAttackDef = Content.enemy_attacks.storm_stoop
	_world.enemy_attacks.cast(stoop, slot, _world.enemies.pos[slot])
	_run(stoop.windup + 0.1)
	var landed := _world.enemies.pos[slot]
	_check("its stoop takes it to the marked spot", absf(_flat_distance(landed, _p.position) - 3.5) < 1.5, true)
	_run(stoop.recover - 0.4)
	_check("... where its sword sticks a while", _world.enemies.pos[slot].distance_to(landed) < 0.1, true)
	_run(1.5)
	_check("... and then it glides again", _world.enemies.pos[slot].distance_to(landed) > 0.5, true)


func _check_lying_and_wind() -> void:
	var lane := Vector3(0.0, 0.0, -12.0)
	var slot := _face(lane)
	var lanes: EnemyAttackDef = Content.enemy_attacks.storm_lanes
	_world.enemy_attacks.cast(lanes, slot, _world.enemies.pos[slot])
	_run(lanes.windup + 0.1)
	_check("the ribbons stay lying", _casts("storm_snag"), 1)
	var snagged := Effects.index_of("storm_snagged")
	_place(_spot + lane)
	_p.effects.clear()
	_run(0.1)
	_check("... and slow who walks through them", _p.effects.has(snagged), true)
	_place(_spot + lane + Vector3(0.0, 1.0, 0.0))
	_p.effects.clear()
	_run(0.1)
	_check("... not who hops over", _p.effects.has(snagged), false)
	_run(Windborne.SNAG_TIME)
	_check("... for a few seconds only", _casts("storm_snag"), 0)

	slot = _face(Vector3(0.0, 0.0, -6.0))
	var squall: EnemyAttackDef = Content.enemy_attacks.storm_squall
	_world.enemy_attacks.cast(squall, slot, _world.enemies.pos[slot])
	_run(0.5)
	var drawn := _world.enemy_attacks.current_at(_p.position)
	_check("the squall draws in as it gathers", drawn.z > 1.0, true)
	_run(squall.windup)
	var wind := _world.enemy_attacks.current_at(_p.position)
	_check("... then it blows one way", [_casts("storm_wind"), absf(wind.length() - Windborne.WIND_SPEED) < 0.1],
		[1, true])
	_check("... slower than a hero runs", wind.length() < float(_p.stats["move_speed"]), true)
	_run(Windborne.WIND_TIME)
	_check("... and dies down", _casts("storm_wind"), 0)

	slot = _face(Vector3(0.0, 0.0, -6.0))
	_world.enemy_attacks.cast(squall, slot, _world.enemies.pos[slot])
	_run(squall.windup + 0.2)
	_place(_spot + Vector3(0.0, 0.0, -12.0))
	_world.enemy_attacks.cast(lanes, slot, _world.enemies.pos[slot])
	_run(lanes.windup + 0.1)
	var before := [_casts("storm_wind"), _casts("storm_snag")]
	_kill(slot)
	_run(0.2)
	_check("killed, its wind and its ribbons go with it", [before, _casts("storm_wind"), _casts("storm_snag")],
		[[1, 1], 0, 0])


func _check_storm() -> void:
	var bolt: EnemyAttackDef = Content.enemy_attacks.storm_bolt
	var far := Vector3(0.0, 0.0, -16.0)
	var pocket := far + Vector3(0.0, 0.0, -3.5)
	var slot := _storm(far)
	_check("five stakes go in", _stakes().size(), 5)
	_check("... and the lightning's paths show", [_casts("storm_arc"), _paths()], [1, 5])
	var full := _p.hp
	_run(bolt.windup - 0.25)
	_check("nothing strikes early", _p.hp < full, false)
	_run(0.3)
	_check("a path runs through where the stakes were aimed", _p.hp < full, true)
	_check("... and the stakes are burnt up", _stakes().size(), 0)

	_storm(far)
	_place(_spot + pocket)
	full = _p.hp
	_run(bolt.windup + 0.05)
	_check("between the paths it misses", _p.hp < full, false)

	_storm(far)
	_place(_spot + far + Vector3(0.0, 12.0, 0.0))
	full = _p.hp
	_run(bolt.windup + 0.05)
	_check("a path reaches who is twelve metres up", _p.hp < full, true)

	_storm(far)
	_place(_spot + pocket)
	full = _p.hp
	_run(bolt.windup + 1.0)
	_check("its ring runs out to who stands there", _p.hp < full, true)
	_storm(far)
	_place(_spot + pocket)
	full = _p.hp
	_run(bolt.windup - 0.05)
	_place(_spot + pocket + Vector3(0.0, 3.0, 0.0))
	_run(1.2)
	_check("... under who is over it", _p.hp < full, false)

	slot = _storm(far)
	_cut(1)
	_run(0.2)
	_check("a cut stake takes the lightning on both sides of it", [_stakes().size(), _paths()], [4, 3])
	_cut(2)
	_cut(3)
	full = _p.hp
	_run(0.2)
	_check("three cut, it earths into the sword", [_casts("storm_bolt"), _casts("storm_arc"), _casts("storm_reel"),
		_stakes().size()], [0, 0, 1, 0])
	var at := _world.enemies.pos[slot]
	_run(bolt.windup + 2.0)
	_check("... it strikes nobody, and reels where it stands", [_p.hp < full,
		_world.enemies.pos[slot].distance_to(at) < 0.3], [false, true])

	slot = _storm(far)
	_kill(slot)
	_run(0.2)
	_check("killed, its stakes and paths go with it", [_stakes().size(), _casts("storm_arc")], [0, 0])


func _check_reading() -> void:
	var from := _spot
	var read := func(at: Vector3, velocity: Vector3) -> Dictionary:
		_place(_spot + at)
		_p.velocity = velocity
		return Windborne._reading(_world, from, _p)
	var near: Dictionary = read.call(Vector3(0.0, 0.0, -3.0), Vector3.ZERO)
	_check("at its legs it blows them off", float(near.get("storm_squall", 1.0)) > 1.0, true)
	var high: Dictionary = read.call(Vector3(0.0, 12.0, -20.0), Vector3.ZERO)
	_check("up in the air it throws", float(high.get("storm_scraps", 1.0)) > 1.0, true)
	var round_it: Dictionary = read.call(Vector3(0.0, 0.0, -10.0), Vector3(7.0, 0.0, 0.0))
	_check("run round, it lays ribbons", float(round_it.get("storm_lanes", 1.0)) > 1.0, true)
	var still: Dictionary = read.call(Vector3(0.0, 0.0, -10.0), Vector3.ZERO)
	_check("... not for one who stands", float(still.get("storm_lanes", 1.0)), 1.0)


func _check_fight() -> void:
	_clear()
	_place(_spot + Vector3(0.0, 0.0, -14.0))
	var boss := _world.boss_fight
	var fight := boss.call_boss(BOSS, _spot)
	_tick(5.0)
	_check("called, it arrives", [fight > 0, boss.fight(fight).stage], [true, "fight"])
	var slot: int = boss.fight(fight).slot
	_check("half as large again", absf(_world.enemies.scale_of(slot) - 1.5) < 0.05, true)
	var used := {}
	for share: float in [1.0, 0.5, 0.15]:
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * share
		# Its hero goes about: in front of it, at its legs, far off, up in the air.
		for place: Vector3 in [Vector3(0.0, 0.0, -12.0), Vector3(0.0, 0.0, -4.0), Vector3(18.0, 0.0, 0.0),
				Vector3(0.0, 12.0, -16.0)]:
			for k in 180:
				_place(_world.enemies.pos[slot] + place)
				_tick(DT)
				for c: Dictionary in _world.enemy_attacks.casts:
					if c.slot == slot:
						used[c.telegraph.attack] = true
	_check("in a fight it uses every ability", Windborne.ATTACKS.filter(
		func(id: String) -> bool: return not used.has(id)), [])


## A spot with level ground round it, wide enough for every blow.
func _flat() -> Vector3:
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var best := Vector3(0.0, level.height_at(0.0, 0.0), 0.0)
	var least := 1.0e6
	for k in 6000:
		var p := Vector3(rng.randf_range(-50.0, 50.0), 0.0, rng.randf_range(-50.0, 50.0))
		p.y = level.height_at(p.x, p.z)
		if level.is_water(p.x, p.z):
			continue
		var rough := 0.0
		for i in 24:
			var q := p + Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0)) * (6.0 + 7.0 * (i % 3))
			rough = maxf(rough, absf(level.height_at(q.x, q.z) - p.y))
		if rough < least:
			least = rough
			best = p
	return best


## A fresh boss at the flat spot, the player this far from it.
func _face(at: Vector3) -> int:
	_clear()
	_place(_spot + at)
	var from := _spot
	from.y = _world.level.height_at(from.x, from.z)
	var slot := _world.enemies.spawn(BOSS, from, {}, 1.0)
	_world.enemies.appearing[slot] = 0.0
	return slot


## A fresh boss with its storm on the way at the player, its stakes in.
func _storm(at: Vector3) -> int:
	var slot := _face(at)
	_world.enemy_attacks.cast(Content.enemy_attacks.storm_bolt, slot, _world.enemies.pos[slot])
	_run(DT)
	return slot


func _stakes() -> Array:
	return _world.entities.list.keys().filter(func(id: int) -> bool:
		return str(_world.entities.list[id].def) == "storm_stake")


func _cut(index: int) -> void:
	var t: Dictionary = {}
	for c: Dictionary in _world.enemy_attacks.casts:
		if c.telegraph.attack == "storm_bolt":
			t = _world.enemies.memories[c.slot].get("storm", {})
	_world.entities.hurt(int(t.stakes[index]), 1.0e6, {"kind": "player", "id": 1})


## How many of the lightning's paths are on the way.
func _paths() -> int:
	for c: Dictionary in _world.enemy_attacks.casts:
		if c.telegraph.attack == "storm_arc":
			return (c.telegraph.values.segments as Array).size()
	return 0


func _casts(attack: String) -> int:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return c.telegraph.attack == attack).size()


func _kill(slot: int) -> void:
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e9, "pure", 0.0)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.entities.clear()
	_world.projectiles.clear()
	_world.events.clear()


## The player at `p`, on the ground there unless it is put up in the air.
func _place(p: Vector3) -> void:
	p.y = _world.level.height_at(p.x, p.z) + maxf(p.y - _spot.y, 0.0)
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the blows under way, as a tick of the server does, without anybody choosing new ones.
func _step(seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.tick += 1
		_world.run_time += DT
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


## The same with the enemies going about, and what stands in the world.
func _run(seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)
		_world.entities.step(DT)
		_world.projectiles.step(DT)


## A whole tick of the fight.
func _tick(seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_p.hp = float(_p.stats["max_health"])
		_world.boss_fight.step(DT)
		_run(DT)


func _check(what: String, got: Variant, expected: Variant) -> void:
	if typeof(got) == typeof(expected) and got == expected:
		print("[test] ok    %s" % what)
		return
	_failed += 1
	print("[test] FAIL  %s: got %s, expected %s" % [what, got, expected])
