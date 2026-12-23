extends Node
## mods_src/example_dungeon on a server World: the vault is shut until its lever is pulled, enemies find the way in
## through the door, the winch raises the bridge, the merchant walks and sells. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_dungeon.gd

const DT := 1.0 / 30.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/example_dungeon/mod.json"))
	Content.register_enemy(EnemyDef.new({"id": "test_walker", "speed": 4.0, "radius": 0.4, "height": 0.8}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	_check("the mod loaded without problems", Mods.problems.filter(func(t: String) -> bool: return t.begins_with("example_dungeon")), [])
	var solids := _world.solids
	_check("the vault is built", solids.list.size() >= 12, true)
	var lever := _object("dungeon_lever")
	var door: int = lever.state.door
	var door_at: Vector3 = solids.list[door].center
	var inside := door_at + Vector3(0.0, 0.0, -6.0)
	inside.y = _world.level.height_at(inside.x, inside.z)
	_check("... with the treasure in it",
		_world.pickups.list.values().any(func(p: Dictionary) -> bool: return p.pos.distance_to(inside) < 5.0), true)
	_check("... and a roof over it", _world.level.in_roof(Vector3(inside.x, door_at.y + _roof_over_door(), inside.z)), true)

	var player := _world._create_player(1, "T1", false, door_at)
	_world.set_character(player, "spearman")
	player.hp = player.stats.max_health
	var outside := door_at + Vector3(0.0, 0.0, 6.0)
	outside.y = _world.level.height_at(outside.x, outside.z) + 0.05
	await _settle()
	_check("the door is shut", _walk(player, outside) > door_at.z + 0.5, true)
	player.position = (lever.pos as Vector3) + Vector3(0.0, 0.0, 1.0)
	_check("the lever offers to open it", InteractHint.text(_world, player).ends_with("Открыть дверь"), true)
	_world.player_interact(player)
	_check("... and does", [solids.is_open(door), lever.state.open], [true, true])
	await _settle()
	_check("... the hero walks in", _walk(player, outside) < door_at.z - 2.0, true)

	# An enemy from behind the back wall comes round and in through the door.
	player.position = inside
	var reached := _chase(inside + Vector3(0.0, 0.0, -8.0), player)
	_check("an enemy finds the way in", reached.reached and reached.front > door_at.z, true)
	_world.player_interact(player)
	player.position = (lever.pos as Vector3) + Vector3(0.0, 0.0, 1.0)
	_world.player_interact(player)
	_check("the door shuts again", solids.is_open(door), false)

	var bridge: Dictionary = solids.list.values().filter(func(s: Dictionary) -> bool: return s.data.has("winch"))[0]
	var mid: Vector3 = bridge.center
	_check("the bridge is down", [bridge.open, _world.level.height_at(mid.x, mid.z) < mid.y], [true, true])
	player.position = (bridge.data.winch as Vector3) + Vector3(-1.0, 0.0, 0.0)
	_check("the winch offers to raise it", InteractHint.text(_world, player).ends_with("Поднять мост"), true)
	_world.player_interact(player)
	_check("... and does", [bridge.open, _world.level.height_at(mid.x, mid.z) > mid.y + 0.8], [false, true])

	var merchant := _object("dungeon_merchant")
	var from: Vector3 = merchant.pos
	for k in 240:
		_world.objects.tick(1.0 / 30.0)
	_check("the merchant walks", merchant.pos.distance_to(from) > 10.0, true)
	var far: Vector3 = merchant.pos
	for k in 500:
		_world._run_delayed(1.0 / 30.0)
		_world.objects.tick(1.0 / 30.0)
	_check("... and back", merchant.pos.distance_to(far) > 5.0, true)
	player.gold = 1000.0
	var had := int(player.items.get("armor_plate", 0))
	player.position = merchant.pos
	_check("... and sells", _world.objects.choose(player, merchant.id, 0), "")
	_check("... for gold", [int(player.items.get("armor_plate", 0)), player.gold < 1000.0], [had + 1, true])

	var objects := _count("dungeon_")
	Hooks.emit("level.changed", {"world": _world, "stage": 1, "seed": 1, "planet": "", "data": {}})
	_check("building again leaves one of each", _count("dungeon_"), objects)
	_world.enemies.clear()
	print("[test] example_dungeon: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The roof's middle over the door's middle.
func _roof_over_door() -> float:
	return 3.5 * 0.5 + 0.2


func _object(kind: String) -> Dictionary:
	for o: Dictionary in _world.objects.list.values():
		if o.kind == kind:
			return o
	return {}


func _count(prefix: String) -> int:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind.begins_with(prefix)).size()


## The hero walks towards -z for two seconds; where he ends.
func _walk(player: Player, from: Vector3) -> float:
	player.teleport(from)
	player.motor = PlayerMotor.new_state()
	for k in 120:
		PlayerMotor.step(player, [k, 0.0, -1.0, 0.0, 0.0, 0, [], 0], player.stats, player.motor, 1.0 / 60.0, Callable(),
			_world.level.map_half, _world.level.fog_depth())
	return player.position.z


## One walker after the player; `front` is the furthest towards +z it went.
func _chase(from: Vector3, player: Player) -> Dictionary:
	var enemies := _world.enemies
	enemies.clear()
	from.y = _world.level.height_at(from.x, from.z)
	var i := enemies.spawn("test_walker", from, {}, 1.0)
	var out := {"reached": false, "front": -INF}
	for tick in 900:
		enemies.step(DT)
		out.front = maxf(out.front, enemies.pos[i].z)
		if enemies.pos[i].distance_to(player.position) < 1.6:
			out.reached = true
			break
	enemies.kill(i)
	return out


func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
