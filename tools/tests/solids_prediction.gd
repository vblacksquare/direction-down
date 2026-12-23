extends Node
## Corrections of the owning client's prediction when it learns of a wall or an open door later than the server, with a
## fixed delay both ways, so the count does not depend on how busy the machine is (solids_net.gd is the same over a real
## link). A server World and a client World with a level and a physics space of its own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/solids_prediction.gd

## One-way latency, ticks (100 ms).
const LATENCY := 6

var _world: World
var _client_world: ClientWorld
var _server: Player
var _link := {"tick": 0, "up": [], "down": []}
var _frames := 0
var _failed := 0


func _ready() -> void:
	Settings.load_file("user://solids_prediction_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	InputSetup.apply()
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
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_server = _world._join_player(1, "T1", "")
	_server.teleport(Vector3(0.0, 0.2, 6.0))

	# The client's world: the same level built again, in a physics space of its own.
	var space := SubViewport.new()
	space.own_world_3d = true
	space.size = Vector2i(2, 2)
	add_child(space)
	_client_world = ClientWorld.new()
	space.add_child(_client_world)
	_client_world.set_physics_process(false)
	_client_world.level.build(_world.stages.info.seed, false, _world.stages.info)
	var client := _client_world._create_player(1, "T1", true, _server.position, _server.character)
	client.items = _server.items.duplicate()
	client.recompute_stats()
	client.mana = client.stats.max_mana
	client.set_process(false)
	_client_world.local_player = client
	# Walking keys count while the sheet is open, with no mouse to capture.
	client.sheet_open = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _play(60)

	# The client runs on ahead; the wall goes up where it has already been and the server has not.
	Input.action_press("move_forward")
	while client.position.z > -2.0:
		await _play(1)
	var face := client.position.z + 0.2
	_check("the server's hero is still in front of the wall's place", _server.position.z > face + 0.4, true)
	var before := client.corrections
	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, face - 0.5), "size": Vector3(12.0, 4.0, 1.0)})
	_tell(_client_world.solids._take_in.bind(_world.solids._pack(_world.solids.list[wall])))
	await _play(3 * LATENCY)
	var at_wall := client.corrections - before
	_check("the wall learned of late: one correction", at_wall >= 1 and at_wall <= 2, true)
	await _play(180)
	_check("... and none while he stands against it", client.corrections - before, at_wall)
	_check("... both in front of it", [client.position.z > face, client.position.distance_to(_server.position) < 0.05],
		[true, true])

	before = client.corrections
	_world.solids.open(wall, true)
	_tell(_client_world.solids._set_open.bind(_client_world.solids.list[wall], true))
	await _play(180)
	_check("the door opened under his hand: at most one correction", client.corrections - before <= 1, true)
	Input.action_release("move_forward")
	await _play(60)
	_check("... and both walk on", [client.position.z < face - 3.0, client.position.distance_to(_server.position) < 0.05],
		[true, true])

	# A wall that lands on him while he stands: the server moves him out, and says so as a teleport.
	before = client.corrections
	var on_him := _world.solids.add({"center": _server.position + Vector3(0.2, 2.0, 0.0), "size": Vector3(4.0, 4.0, 1.0)})
	_tell(_client_world.solids._take_in.bind(_world.solids._pack(_world.solids.list[on_him])))
	await _play(120)
	# One at most: the wall reaches the client just before the snapshot that says where he went.
	_check("pushed out of a new wall: one correction at most", client.corrections - before <= 1, true)
	_check("... both outside it", client.position.distance_to(_server.position) < 0.05
		and absf(_server.position.z - _world.solids.list[on_him].center.z) > 0.8, true)

	before = client.corrections
	_world.solids.remove(on_him)
	_tell(_client_world.solids._drop.bind(on_him))
	await _play(60)
	Input.action_press("move_forward")
	await _play(120)
	Input.action_release("move_forward")
	_check("taken away again: no corrections walking on", client.corrections - before, 0)

	DirAccess.remove_absolute(Settings.path)
	print("[test] solids_prediction: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What the server says reaches the client a LATENCY later, in order with its snapshots.
func _tell(action: Callable) -> void:
	_link.down.append([_link.tick + LATENCY, action, true])


## Runs both sides for `ticks`.
func _play(ticks: int) -> void:
	var client := _client_world.local_player
	for i in ticks:
		_link.tick += 1
		var built := false
		while not _link.down.is_empty() and _link.down[0][0] <= _link.tick:
			var message: Array = _link.down.pop_front()
			(message[1] as Callable).call()
			built = built or message.size() > 2
		# A real client steps its physics space between a message and its next tick.
		if built:
			await get_tree().physics_frame
		client.client_tick(NetConst.PHYS_DT)
		for frames: Array in _client_world.wire:
			_link.up.append([_link.tick + LATENCY, frames])
		_client_world.wire.clear()
		while not _link.up.is_empty() and _link.up[0][0] <= _link.tick:
			_server.receive_input(_link.up.pop_front()[1])
		_world._server_tick(NetConst.PHYS_DT)
		if _link.tick % NetConst.SNAPSHOT_EVERY == 0:
			_link.down.append([_link.tick + LATENCY, _client_world._apply_snapshot.bind(_world.run_time,
				_world.difficulty, [_server.snapshot()])])


## The client's side of the World: its input goes into `wire` instead of to a server, and it sees no enemies.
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
