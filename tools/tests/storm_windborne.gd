extends Node
## The boss of Storm Roost: waits at that planet's boss point and at no other, has its model, clips and sockets; every
## blow of it is shown before it lands and can be dodged, and one reaches a hero high in the air; each stage takes a
## ribbon or more away and adds a blow. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/storm_windborne.gd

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
	_check_stages()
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
	var phases: Array = def.boss.phases
	_check("its stages have names", phases.filter(
		func(p: Dictionary) -> bool: return tr(p.name_key) == p.name_key), [])


func _check_model() -> void:
	var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://mods/core/models/storm_windborne.anim.json"))
	var clips: Dictionary = baked.clips
	_check("the model has its standing clips", ["idle", "walk", "arrival", "roar", "death", "attack", "idle@2",
		"walk@2", "idle@3", "walk@3"].filter(func(c: String) -> bool: return not clips.has(c)), [])
	var missing: Array = []
	var late: Array = []
	var sudden: Array = []
	var ids: Array = ["storm_descent"]
	for phase: Dictionary in (Content.enemies[BOSS] as EnemyDef).boss.phases:
		for id: String in phase.attacks:
			if id not in ids:
				ids.append(id)
	for id: String in ids:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		if not clips.has(attack.anim):
			missing.append(attack.anim)
		elif absf(float((baked.sockets as Dictionary).get(attack.anim, {}).get("time", -9.0)) - attack.windup) > 0.05:
			late.append(id)
		if attack.windup < 1.0:
			sudden.append(id)
	_check("every blow has its clip", missing, [])
	_check("... which strikes as the blow lands", late, [])
	_check("... and is shown a second or more ahead", sudden, [])


func _check_blows() -> void:
	# [attack, where the player stands, where it goes while the blow is on its way, hurt or not, what is said]
	var ahead := Vector3(0.0, 0.0, -1.0)
	var side := Vector3(1.0, 0.0, 0.0)
	var cases: Array = [
		["storm_sweep", ahead * 7.0, ahead * 7.0, true, "the sword catches who stands before it"],
		["storm_sweep", ahead * 7.0, ahead * -7.0, false, "... not who got behind it"],
		["storm_sweep", ahead * 7.0, ahead * 16.0, false, "... nor who got out of its reach"],
		["storm_lanes", ahead * 12.0, ahead * 12.0, true, "a lane catches who stays on it"],
		["storm_lanes", ahead * 12.0, ahead * 12.0 + side * 3.0, false, "... not who steps off it"],
		["storm_gust_torn", ahead * 9.0, ahead * 9.0, true, "the gust catches who stands before it"],
		["storm_gust_torn", ahead * 9.0, side * 11.0, false, "... not who went to the side"],
		["storm_scraps", ahead * 20.0, ahead * 20.0 + Vector3(0.0, 12.0, 0.0), true,
			"the scraps reach who is twelve metres up"],
		["storm_bolt_bare", ahead * 6.0, ahead * 6.0, true, "the lightning falls where the blade goes in"],
		["storm_bolt_bare", ahead * 16.0, ahead * 16.0, true, "... and its ring runs out to who stands"],
		["storm_bolt_bare", ahead * 16.0, ahead * 16.0 + Vector3(0.0, 3.0, 0.0), false, "... under who is over it"],
	]
	for case: Array in cases:
		_clear()
		_place(_spot + case[1])
		var slot := _spawn(_spot)
		var def: EnemyAttackDef = Content.enemy_attacks[case[0]]
		_world.enemy_attacks.cast(def, slot, _world.enemies.pos[slot])
		var full := _p.hp
		_step(def.windup * 0.6)
		var early := _p.hp < full
		_p.position = _spot + case[2]
		_step(def.windup * 0.4 + 3.0)
		_check(case[4], [early, _p.hp < full], [false, case[3]])


func _check_stages() -> void:
	var def: EnemyDef = Content.enemies[BOSS]
	var phases: Array = def.boss.phases
	var lanes: Array = []
	for phase: Dictionary in phases:
		for id: String in phase.attacks:
			if id.begins_with("storm_lanes"):
				lanes.append(Content.enemy_attacks[id].values.count)
	_check("each stage lays out fewer ribbons", lanes, [5, 4, 3])
	_clear()
	_place(_spot + Vector3(0.0, 0.0, 40.0))
	var boss := _world.boss_fight
	var fight := boss.call_boss(BOSS, _spot)
	_tick(5.0)
	_check("called, it arrives", [fight > 0, boss.fight(fight).stage], [true, "fight"])
	var slot: int = boss.fight(fight).slot
	_check("half as large again", absf(_world.enemies.scale_of(slot) - 1.5) < 0.05, true)
	for stage: Array in [[1.0, "storm_sweep", "storm_bolt_bare"], [0.5, "storm_gust_torn", "storm_sweep"],
			[0.2, "storm_bolt_bare", "storm_gust_torn"]]:
		_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * float(stage[0])
		_tick(6.0)
		var has: Array = _world.enemy_attacks.attacks_of(slot)
		_check("at %d%% it fights with what that stage has" % roundi(float(stage[0]) * 100.0),
			[stage[1] in has, stage[2] in has], [true, false])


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


func _spawn(at: Vector3) -> int:
	at.y = _world.level.height_at(at.x, at.z)
	return _world.enemies.spawn(BOSS, at, {}, 1.0)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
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
		# Wherever it was put, over that ground.
		var feet := _p.position
		var ground := _world.level.height_at(feet.x, feet.z)
		if feet.y < ground:
			_p.position.y = ground
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


## A whole tick of the fight.
func _tick(seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.tick += 1
		_world.run_time += DT
		_p.hp = float(_p.stats["max_health"])
		_world.boss_fight.step(DT)
		_world.enemies.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


func _check(what: String, got: Variant, expected: Variant) -> void:
	if typeof(got) == typeof(expected) and got == expected:
		print("[test] ok    %s" % what)
		return
	_failed += 1
	print("[test] FAIL  %s: got %s, expected %s" % [what, got, expected])
