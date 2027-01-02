extends Node
## Every boss of the game is half as large again as its model and its numbers say (EnemyDef.stats.size_pct), and is so
## from the first moment: the mark of its arrival on the ground, the figure on its way and the one asleep, the body it
## then has, and what it strikes with. What comes down on a player can still be run out of. The Pawnbroker of
## mods_src/pawnbroker among them. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_size.gd

const PAWNBROKER := "res://mods_src/pawnbroker/mod.json"
const BOSSES := ["rotten_treant", "drowned_keeper", "guardian", "pawnbroker"]
const LARGER := 1.5
## The nearest the wire can say it (EnemyCodec.fit).
const NEAR := 0.02
## What a hero without items runs at, metres a second, his radius, and how much of the windup he needs to notice.
const RUN := 5.0 * PlayerMotor.SPRINT_MULT
const HERO := 0.4
const NOTICE := 0.35

var _world: World
var _view: EnemyView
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
	_view = EnemyView.new()
	_world.enemy_view = _view
	_world.add_child(_view)
	_view.setup(true, _world.level)
	_view.set_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("these are the bosses", BossFight.bosses("").size() >= 2
		and BOSSES.all(func(id: String) -> bool: return not (Content.enemies[id] as EnemyDef).boss.is_empty()), true)
	for id: String in BOSSES:
		_check_boss(id)
	print("[test] boss_size: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_boss(id: String) -> void:
	var def: EnemyDef = Content.enemies[id]
	var e := _world.enemies
	var at := _world.boss_fight.point()
	var slot := e.spawn(id, at, {}, 1.0)
	# (The Rotten Tree is larger still, and grows: treant.gd.)
	_check("%s is half as large again" % id, e.scale_of(slot), 1.62 if id == "rotten_treant" else LARGER, NEAR)
	_check("... to hit it as well", [e.height_of(slot) / def.height, e.radius_of(slot) / def.radius],
		[e.scale_of(slot), e.scale_of(slot)])
	_check("... as its type says before it is there", def.size_scale(), e.scale_of(slot))
	_check_arrival(def, at, e.scale_of(slot))
	_check_blows(def, slot, at)
	e.clear()


## The mark on the ground, and the figures drawn before there is an enemy: none of them jumps when it arrives.
func _check_arrival(def: EnemyDef, at: Vector3, size: float) -> void:
	var fight := _world.boss_fight
	fight.reset()
	_world.enemy_attacks.clear()
	_check("... called", fight.activate({"kind": "none"}, def.id), true)
	var arrival: EnemyAttackDef = Content.enemy_attacks[def.boss.arrival]
	var told: Dictionary = _world.enemy_attacks.casts[0].telegraph
	_check("... the mark of its arrival is as large", [told.size, told.radius], [size, arrival.radius * size])
	fight.reset()
	_world.enemy_attacks.clear()
	_view.need(def.id)
	_view.arrive(def.id, arrival.anim, at, 0.0, 1.0)
	_check("... and so is the figure on its way", _view.casts.figures.map(func(f: EnemyCasts.Figure) -> float:
		return f.size), [size])
	_view.casts.clear()


func _check_blows(def: EnemyDef, slot: int, at: Vector3) -> void:
	for item: String in _items(def):
		for id: String in (Content.items[item] as ItemDef).enemy_attacks:
			var attack: EnemyAttackDef = Content.enemy_attacks[id]
			_world.enemy_attacks.clear()
			if not attack.shape in ["leap", "dive"]:
				continue
			_world.enemy_attacks.cast(attack, slot, at)
			var radius := float(_world.enemy_attacks.casts[0].telegraph.radius)
			_check("... %s covers more than its body" % id, radius > _world.enemies.radius_of(slot), true)
			_check("... and is run out of in time", (radius + HERO) / RUN + NOTICE < attack.windup, true)
	_world.enemy_attacks.clear()


func _items(def: EnemyDef) -> Array:
	var out := {}
	for phase: Dictionary in def.boss.phases:
		for item: String in phase.get("items", {}):
			out[item] = true
	return out.keys()


func _check(what: String, got: Variant, want: Variant, slack: float = 0.001) -> void:
	var ok := false
	if got is float and want is float:
		ok = absf(got - want) <= slack
	elif got is Array and want is Array and got.size() == want.size():
		ok = range(got.size()).all(func(i: int) -> bool:
			return absf(got[i] - want[i]) <= slack if got[i] is float and want[i] is float else got[i] == want[i])
	else:
		ok = got == want
	if not ok:
		_failed += 1
	print("  %s %s (got %s, want %s)" % ["ok  " if ok else "FAILED", what, got, want])
