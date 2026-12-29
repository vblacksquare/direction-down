extends Node
## The ghost hand's lightning on a real server-side World: it catches an enemy it passes close by, runs on to the
## nearest ones at half the damage, and leaves weaker ghostliness the further it went. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ghost_chain.gd

## High above the level, so nothing is in the way.
const AT := Vector3(0.0, 200.0, 0.0)

var _world: World
var _hero: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_hero = _world._create_player(1, "T1", false, AT)
	_world.set_character(_hero, "navij")
	_hero.items = (Content.characters["navij"] as CharacterDef).items.duplicate()
	_hero.recompute_stats()
	_hero.stats.crit_chance = 0.0
	_check_wide()
	_check_chain()
	_check_wall()
	_check_text()
	print("[test] ghost_chain: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_wide() -> void:
	var r: float = _world.enemies.defs[_world.enemies.type_of["spider"]].radius * 1.2
	for c: Array in [[0.0, 40.0], [r + 0.3, 40.0], [r + 0.5, 0.0]]:
		_world.enemies.clear()
		var e := _enemy(10.0, c[0])
		_check("a bolt %.2f m off the middle" % c[0], _cast([e]), [c[1]])
	_world.enemies.clear()
	var near := _enemy(6.0, r + 0.3)
	var aimed := _enemy(12.0, 0.0)
	var hurt := _cast([near, aimed])
	_check("the one aimed at goes before one it only passes", hurt, [20.0, 40.0])


func _check_chain() -> void:
	_world.enemies.clear()
	var line: Array[int] = []
	for i in 5:
		line.append(_enemy(10.0, i * 5.0))
	var far := _enemy(10.0, -9.0)
	_check("three more take half, nobody else any", _cast(line + [far]), [40.0, 20.0, 20.0, 20.0, 0.0, 0.0])
	var resist := line.map(func(i: int) -> float: return snappedf(_world.enemies.fx_resist[i], 0.01))
	_check("the effect fades to half along the chain", resist, [-10.0, -8.33, -6.67, -5.0, 0.0])
	for i in 2:
		_cast(line)
	_check("three weak stacks are half of three full ones", snappedf(_world.enemies.fx_resist[line[3]], 0.01), -15.0)
	_check("a full hit makes them full", _full(line[3]), -30.0)
	_world.enemies.clear()
	var weak := _enemy(10.0, 0.0)
	_world.enemies.hp[weak] = 1.0
	var next := _enemy(10.0, 4.0)
	_check("it runs on from one it kills", _cast([next]), [20.0])


func _check_wall() -> void:
	_world.enemies.clear()
	var a := _enemy(10.0, 0.0)
	var b := _enemy(10.0, 5.0)
	var from := _world.enemies.center_of(a)
	_check("in sight: a target", _world.chain_targets(from, 8.0, 3, [a]), [b] as Array[int])
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.5, 10.0, 10.0)
	wall.add_child(shape)
	_world.add_child(wall)
	wall.global_position = from + Vector3(2.5, 0.0, 0.0)
	PhysicsServer3D.body_set_state(wall.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, wall.global_transform)
	_check("behind a wall: none", _world.chain_targets(from, 8.0, 3, [a]), [] as Array[int])
	wall.free()


func _check_text() -> void:
	var text := Describe.item(Content.items["ghost_hand"], 1)
	# The card names the damage a jump does, not its share of the bolt's: levels raise it apart.
	var jump := (Content.abilities["hand_bolt"] as AbilityDef).upgrade("chain_damage", 1)
	for part: String in ["до 3 ближайших", "8 м", "%d урона каждому" % jump, "до 50%"]:
		_check("the card says: " + part, part in text, true)


# --- Helpers -------------------------------------------------------------------

## Casts the bolt straight ahead (-Z) from the aim's height; returns the damage each of `slots` took.
func _cast(slots: Array) -> Array:
	var before := slots.map(func(i: int) -> float: return _world.enemies.hp[i])
	var def: AbilityDef = Content.abilities["hand_bolt"]
	def.use.call(_world, {"kind": "player", "id": 1}, 1)
	_world._run_delayed(1.0)
	return range(slots.size()).map(func(k: int) -> float: return snappedf(before[k] - _world.enemies.hp[slots[k]], 0.01))


func _full(slot: int) -> float:
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 5.0, "magical", 0.0)
	return _world.enemies.fx_resist[slot]


## A tough spider `ahead` metres in front of the aim and `aside` to the right, its middle level with the aim.
func _enemy(ahead: float, aside: float) -> int:
	var i := _world.enemies.spawn("spider", AT, {}, 250.0)
	var origin := PlayerMotor.aim_origin(_hero.position, 0.0)
	_world.enemies.pos[i] = origin + Vector3(aside, 0.0, -ahead) - Vector3(0.0, _world.enemies.defs[_world.enemies.etype[i]].height * 0.5, 0.0)
	return i


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
