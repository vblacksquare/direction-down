extends Node
## The owning client's prediction on moving platforms, with a fixed delay both ways (120 ms round trip), so the counts do
## not depend on how busy the machine is (platforms_net.gd is the same over a real link): on a lift, on a ferry that
## turns, jumping on them and off them, pushed by one, and driving one. None of it may be corrected more than the same on
## the level. A server World and a client World with a level and a physics space of its own. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/platforms_prediction.gd

## One-way latency, ticks (67 ms: with the snapshots' own pace, what a 120 ms round trip does).
const LATENCY := 4
const DT := NetConst.PHYS_DT

var _world: World
var _client_world: ClientWorld
var _server: Player
var _client: Player
var _link := {"tick": 0, "up": [], "down": []}
var _frames := 0
var _failed := 0
var _known: Dictionary = {}


func _ready() -> void:
	Settings.load_file("user://platforms_prediction_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	InputSetup.apply()
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	api.platform_drive("test:sled", _sled)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


static func _sled(input: Dictionary, state: Dictionary, delta: float) -> void:
	var move: Vector2 = input.move
	var wish := Basis(Vector3.UP, input.yaw) * Vector3(move.x, 0.0, move.y)
	var v: Vector3 = state.velocity
	v = v.move_toward(wish * 8.0, 10.0 * delta)
	state.velocity = v
	state.yaw = input.yaw


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_server = _world._join_player(1, "T1", "")
	_server.teleport(Vector3(0.0, 0.2, 6.0))

	var space := SubViewport.new()
	space.own_world_3d = true
	space.size = Vector2i(2, 2)
	add_child(space)
	_client_world = ClientWorld.new()
	space.add_child(_client_world)
	_client_world.set_physics_process(false)
	_client_world.level.build(_world.stages.info.seed, false, _world.stages.info)
	_client = _client_world._create_player(1, "T1", true, _server.position, _server.character)
	_client.items = _server.items.duplicate()
	_client.recompute_stats()
	_client.mana = _client.stats.max_mana
	_client.set_process(false)
	_client_world.local_player = _client
	_client.sheet_open = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _play(90)

	var level_count := await _walk_about("on the level")

	var ground := _world.level.height_at(0.0, 0.0)
	var lift := _add({"size": Vector3(8.0, 0.4, 8.0), "path": [Vector3(0.0, ground + 0.2, 0.0),
		Vector3(0.0, ground + 5.0, 0.0)], "loop": "pingpong", "time": 1.5, "wait": 0.3})
	await _play(30)
	await _put_on(lift)
	var count := await _walk_about("on a lift")
	_check("no more corrections on a lift than on the level", count <= level_count, true)
	_check("... and on it all along", _server.motor.ride.size() == 3 and int(_server.motor.ride[0]) == lift, true)
	_remove(lift)
	await _play(60)

	var ferry := _add({"size": Vector3(8.0, 0.4, 8.0), "loop": "pingpong", "time": 4.0, "ease": "smooth",
		"path": [Vector3(0.0, ground + 0.2, 0.0), {"center": Vector3(0.0, ground + 0.2, -14.0), "yaw": PI}]})
	await _play(30)
	await _put_on(ferry)
	var before := _client.corrections
	var spot: Vector3 = _server.motor.ride[2]
	await _play(240)
	_check("standing on a turning ferry: no corrections", _client.corrections - before, 0)
	_check("... on the same spot of it", spot.distance_to(_server.motor.ride[2]) < 0.05, true)
	count = await _walk_about("on a turning ferry")
	_check("no more corrections on it than on the level", count <= level_count, true)

	# A jump on it, standing: he comes down where he took off.
	await _put_on(ferry)
	spot = _server.motor.ride[2]
	before = _client.corrections
	await _jump()
	_check("in the air off the ferry, its speed goes along", _server.motor.ride.size() == 3
		and int(_server.motor.ride[0]) == PlatformRide.AIR, true)
	await _play(80)
	_check("... and down on the same spot (%.2f m)" % spot.distance_to(_server.motor.ride[2]),
		_server.motor.ride.size() == 3 and int(_server.motor.ride[0]) == ferry and spot.distance_to(_server.motor.ride[2]) < 0.6, true)
	_check("... without a correction", _client.corrections - before, 0)
	_remove(ferry)
	await _play(60)

	# One that comes at him while he stands on the level pushes him.
	await _place(Vector3(0.0, ground + 0.2, 0.0))
	var pusher := _add({"size": Vector3(4.0, 2.0, 1.0), "loop": "once", "time": 2.0,
		"start": _world.run_time + 0.5,
		"path": [Vector3(0.0, ground + 1.0, -5.0), Vector3(0.0, ground + 1.0, 4.0)]})
	before = _client.corrections
	await _play(200)
	_check("pushed along by one (%.2f)" % _server.position.z, _server.position.z > 4.3, true)
	_check("... no more corrections than on the level", _client.corrections - before <= level_count, true)
	_check("... never into the ground", _server.position.y > ground - 0.05, true)
	_remove(pusher)
	await _play(60)

	await _drive(ground)
	await _check_again(ground, level_count)

	DirAccess.remove_absolute(Settings.path)
	print("[test] platforms_prediction: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _drive(ground: float) -> void:
	await _place(Vector3(3.0, ground + 0.2, 6.0))
	var sled := _add({"size": Vector3(2.0, 0.4, 2.0), "center": Vector3(0.0, ground + 0.6, 6.0), "drive": "test:sled",
		"seats": [Vector3(0.0, 0.2, 0.0)]})
	await _play(30)
	var before := _client.corrections
	_check("the server puts him at the wheel", _world.platforms.drive(sled, _server), true)
	_client_world.platforms.list[sled].driver = 1
	await _play(60)
	var from: Vector3 = _world.platforms.list[sled].state.center
	Input.action_press("move_forward")
	await _play(120)
	Input.action_press("move_left")
	await _play(60)
	Input.action_release("move_left")
	Input.action_release("move_forward")
	await _play(90)
	var at: Vector3 = _world.platforms.list[sled].state.center
	var seen: Vector3 = _client_world.platforms.list[sled].state.center
	_check("driven away", at.distance_to(from) > 8.0, true)
	_check("... the driver's client has it where the server does (%.2f m)" % seen.distance_to(at), seen.distance_to(at) < 0.1, true)
	_check("... and the driver on it, not corrected", [_client.position.distance_to(_server.position) < 0.15,
		_client.corrections - before <= 1], [true, true])
	before = _client.corrections
	await _jump()
	await _play(60)
	_check("a jump gets him off, without a correction to speak of", [_server.motor.ride.size() != 4,
		_client.corrections - before <= 1], [true, true])
	_check("... and nobody drives", _world.platforms.driver_of(sled), 0)


## Platforms put up again after a while without any: the client's clock starts over instead of going on from the past.
func _check_again(ground: float, level_count: int) -> void:
	for id: int in _world.platforms.list.keys():
		_remove(id)
	await _place(Vector3(0.0, ground + 0.2, 6.0))
	await _play(80)  # less than the two seconds beyond which the clock would be set anyway
	var again := _add({"size": Vector3(8.0, 0.4, 8.0), "loop": "pingpong", "time": 1.5,
		"path": [Vector3(0.0, ground + 0.2, 0.0), Vector3(0.0, ground + 0.2, -10.0)]})
	await _play(LATENCY + 2)
	var behind := _world.run_time - float(_client.history[-1][NetConst.F_TIME])
	_check("a platform put up again: the clock is not the old one (%.2f s behind)" % behind, absf(behind) < 0.3, true)
	await _play(30)
	await _put_on(again)
	var count := await _walk_about("on it again")
	_check("... and no more corrections on it than on the level", count <= level_count, true)
	_remove(again)


## Walks, turns and jumps for a while, staying near the middle; returns the corrections it took.
func _walk_about(what: String) -> int:
	var before := _client.corrections
	_client.max_correction = 0.0
	for action: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_press(action)
		await _play(12)
		Input.action_release(action)
		await _play(12)
	await _jump()
	await _play(150)
	var count := _client.corrections - before
	print("       %s: %d corrections, at most %.2f m" % [what, count, _client.max_correction])
	return count


func _jump() -> void:
	# A press made outside a physics frame counts in the next one.
	Input.action_press("jump")
	await get_tree().physics_frame
	await _play(1)
	Input.action_release("jump")
	_check("the jump was pressed", int(_client.history[-1][NetConst.F_BUTTONS]) & NetConst.BTN_JUMP != 0, true)
	await get_tree().physics_frame
	await _play(12)


func _add(d: Dictionary) -> int:
	var id := _world.platforms.add(d)
	var entry: Array = _world.platforms._pack(_world.platforms.list[id])
	_tell(func() -> void: _client_world.platforms._take_in(_client_world.platforms._unpack(entry.duplicate(true))))
	return id


func _remove(id: int) -> void:
	_world.platforms.remove(id)
	_tell(_client_world.platforms._drop.bind(id))


func _put_on(id: int) -> void:
	var xf := _world.platforms.pose(id)
	await _place(xf * Vector3(0.0, 0.25, 0.0))
	_check("... he stands on it", _server.motor.ride.size() == 3 and int(_server.motor.ride[0]) == id, true)


func _place(at: Vector3) -> void:
	_server.teleport(at)
	await _play(30)


func _tell(action: Callable) -> void:
	_link.down.append([_link.tick + LATENCY, action, true])


func _play(ticks: int) -> void:
	for i in ticks:
		_link.tick += 1
		var built := false
		while not _link.down.is_empty() and _link.down[0][0] <= _link.tick:
			var message: Array = _link.down.pop_front()
			(message[1] as Callable).call()
			built = built or message.size() > 2
		if built:
			await get_tree().physics_frame
		_client.client_tick(DT)
		_client_world.platforms.client_tick()
		for frames: Array in _client_world.wire:
			_link.up.append([_link.tick + LATENCY, frames])
		_client_world.wire.clear()
		while not _link.up.is_empty() and _link.up[0][0] <= _link.tick:
			_server.receive_input(_link.up.pop_front()[1])
		_world._server_tick(DT)
		if _link.tick % NetConst.SNAPSHOT_EVERY == 0:
			var time := _world.run_time
			_link.down.append([_link.tick + LATENCY, _client_world._apply_snapshot.bind(time,
				_world.difficulty, [_server.snapshot()])])
			var driven := _world.platforms.vehicles.records()
			if not driven.is_empty():
				_link.down.append([_link.tick + LATENCY, _client_world.platforms.vehicles.received.bind(time, driven)])


class ClientWorld extends World:
	var wire: Array = []

	func send_input(frames: Array) -> void:
		wire.append(frames.duplicate(true))

	func bot_find_enemy(_pos: Vector3) -> Variant:
		return null


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
