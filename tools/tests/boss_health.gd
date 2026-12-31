extends Node
## Every boss and mini-boss has 0.85 of the health its definition, the difficulty and the players make of it (rule
## "boss_health"), on every difficulty and however it comes; other enemies have all of theirs. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_health.gd

const PAWNBROKER := "res://mods_src/pawnbroker/mod.json"
const BOSSES := ["rotten_treant", "drowned_keeper", "guardian", "fields_sower", "frozen_knight", "hollow_pillar",
	"mire_hermit", "salt_colossus", "storm_windborne", "threshold_holder", "storm_mother", "pawnbroker"]
const SHARE := 0.85
const DIFFICULTY := 6.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file(PAWNBROKER))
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
	var ids: Array = Content.enemies.values().filter(func(d: EnemyDef) -> bool: return not d.boss.is_empty())\
		.map(func(d: EnemyDef) -> String: return d.id)
	_check("every boss of the game is looked at", BOSSES.all(func(id: String) -> bool: return id in ids), true)
	_check("the rule", Dials.of("boss_health"), SHARE)
	for tier: DifficultyDef in RunOptions.difficulties():
		RunOptions.select({"difficulty": tier.id})
		for id: String in ids:
			_check_one(tier.id, id)
		_check_fight(tier.id)
		_check("%s: another enemy has all of its health" % tier.id, _health("spider"),
			(Content.enemies.spider as EnemyDef).health * Dials.of("enemy_health"), 0.01)
	RunOptions.select({})
	_check_live()
	Dials.restore()
	print("[test] boss_health: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Put on the map as it is: the health of the definition, the difficulty's dial and the cut, once.
func _check_one(tier: String, id: String) -> void:
	var def: EnemyDef = Content.enemies[id]
	_check("%s: %s" % [tier, id], _health(id), def.health * Dials.of("enemy_health") * SHARE, 0.01)


## Called as a fight: with the growth of the difficulty and two players on top, and still cut only once.
func _check_fight(tier: String) -> void:
	_world.difficulty = DIFFICULTY
	for id: String in ["rotten_treant", "threshold_holder"]:
		var def: EnemyDef = Content.enemies[id]
		var fight := BossEncounter.new(_world, 1)
		fight.def_id = id
		fight.count_players = 2
		fight._spawn()
		var grown: float = 1.0 + float(def.boss.health_per_difficulty) \
			* pow(DIFFICULTY - 1.0, float(def.boss.health_difficulty_power))
		_check("%s: %s called for two" % [tier, id], _world.enemies.max_hp[fight.slot], def.health * grown
			* (1.0 + float(def.boss.health_per_player)) * Dials.of("enemy_health") * SHARE, 1.0)
		_world.enemies.kill(fight.slot)
	_world.difficulty = 1.0


## The rule turned in the middle of a fight: the boss keeps its share of health.
func _check_live() -> void:
	var e := _world.enemies
	var def: EnemyDef = Content.enemies.guardian
	var slot := e.spawn("guardian", _world.boss_fight.point(), {}, 1.0)
	e.hp[slot] = e.max_hp[slot] * 0.5
	Dials.set_rule("boss_health", 1.0, "console")
	e.dials_changed()
	_check("turned off, it has all of its health", e.max_hp[slot], def.health * Dials.of("enemy_health"), 0.01)
	_check("... and as large a share left", e.hp[slot] / e.max_hp[slot], 0.5, 0.001)
	Dials.reset_rule("boss_health", "console")
	e.kill(slot)


func _health(id: String) -> float:
	var e := _world.enemies
	var slot := e.spawn(id, _world.boss_fight.point(), {}, 1.0)
	var out := e.max_hp[slot]
	e.kill(slot)
	return out


func _check(what: String, got: Variant, expected: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(expected)) <= tolerance if tolerance > 0.0 else got == expected
	if not ok:
		_failed += 1
		print("FAILED: %s: %s, expected %s" % [what, got, expected])
