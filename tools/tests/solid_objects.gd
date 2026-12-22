extends Node
## Test: chests, barrels and crates are solid: the hero runs into them and stands on top of them, a shot stops
## at them (and breaks what is breakable, also at a corner), used ones stay solid unless they are gone.
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/solid_objects.gd

const DT := 1.0 / 60.0
const AT := Vector3(0.0, 0.0, -3.0)
const FORWARD := -1.0

var _world: World
var _player: Player
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	api.map_object({"id": "test_gone", "remove_on_use": true})
	api.map_object({"id": "test_ghost", "body_size": Vector3.ZERO})
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_player = Player.new()
	_player.setup(_world, 1, "P1", false, false)
	_world.add_child(_player)
	_world.players[1] = _player
	_world.set_character(_player, "spearman")
	_run()


func _run() -> void:
	var near := _world.objects.list.values().filter(func(o: Dictionary) -> bool:
		return Vector2(o.pos.x, o.pos.z).length() < MapObjects.START_CLEAR)
	_check("nothing stands where players appear", near.size(), 0)
	for kind: String in ["chest_small", "chest_large", "chest_rare", "barrel", "crate"]:
		var object := await _put(kind)
		var half := (Content.map_objects[kind] as MapObjectDef).body_size.z * (Content.map_objects[kind] as MapObjectDef).scale * 0.5
		_check(kind + " stops the hero", _walk() > AT.z + half, true)
		_player.teleport(AT + Vector3(0.0, 3.0, 0.0))
		_steps(90, 0.0)
		_check(kind + " carries him", _player.position.y > 0.6 and _player.motor["grounded"], true)
		_player.teleport(Vector3(0.0, 0.05, 3.0))
		_world.objects.use(_player, object)
		await _settle()
		_check(kind + " stops him once open too", _walk() > AT.z + half, true)
	var gone := await _put("test_gone")
	_check("what goes when used is solid before", _walk() > AT.z, true)
	_world.objects.use(_player, gone)
	await _settle()
	_check("... and lets him by after", _walk() < AT.z - 1.0, true)
	await _put("test_ghost")
	_check("an object without a body lets him by", _walk() < AT.z - 1.0, true)

	var barrel := await _put("barrel")
	# Past the round middle of the barrel, into the corner of its box.
	var from := Vector3(0.37, 0.05, 0.0)
	var hit := _world.aim_ray(from, Vector3.FORWARD, 20.0)
	_check("a shot stops at a barrel", hit.position.z > AT.z, true)
	_world.objects.strike_ray(_player, from, hit.position)
	_check("... and breaks it, at a corner too", barrel.used, true)

	# A client stands the same bodies in the same places.
	var packed := _world.objects.pack()
	var before: Transform3D = barrel.body.global_transform
	_world.objects.apply(packed, false)
	await _settle()
	_check("a client has the same body", (_world.objects.list[barrel.id].body as Node3D).global_transform, before)
	_check("... and is stopped by it", _walk() > AT.z, true)
	print("[test] solid_objects: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The only object of the map, in front of the hero.
func _put(kind: String) -> Dictionary:
	_world.objects._clear()
	_player.gold = 1000.0
	var id := _world.objects.add(kind, AT)
	await _settle()
	return _world.objects.list[id]


func _settle() -> void:
	for i in 3:
		await get_tree().physics_frame


## Where the hero gets, running at the object for 2 seconds.
func _walk() -> float:
	_player.teleport(Vector3(0.0, 0.05, 0.0))
	_player.motor = PlayerMotor.new_state()
	_steps(120, FORWARD)
	return _player.position.z


func _steps(n: int, ahead: float) -> void:
	for i in n:
		_player._simulate([0, 0.0, ahead, 0.0, 0.0, 0, [], 0], DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok   " + what)
	else:
		_failed += 1
		print("  FAILED %s (got %s, want %s)" % [what, got, want])
