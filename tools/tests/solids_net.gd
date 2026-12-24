extends Node
## Runtime solids over the network, against a real local server process with simulated lag: a wall, a door and a roof put
## up on the server reach the client, stop its predicted hero too, and one who joins afterwards has them. The corrections
## are only reported here, as they depend on how busy the machine is; solids_prediction.gd counts them. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/solids_net.gd

## Round trip, ms.
const LAG := 200

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://solids_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_console = Console.new()
	_main.add_child(_console)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_console.answered.connect(func(text: String, failed: bool) -> void: _said.append([text, failed]))
	_lobby.start_requested.connect(_enter)
	_port = Net.find_free_port()
	Net.args["no-lobby"] = "true"
	Net.args["sim-lag"] = str(LAG)
	_check("the local server starts", Net.launch_local_server(_port), true)
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null)
	_check("the hero is in", _world.local_player != null, true)
	await _say("director off")
	await _say("eval world.players.values()[0].teleport(Vector3(0.0, 0.2, 6.0))")
	await _until(func() -> bool: return _world.local_player.position.distance_to(Vector3(0.0, 0.0, 6.0)) < 0.6)
	await _wait(0.5)
	var me := _world.local_player
	# Walking keys count while the sheet is open, with no mouse to capture. The HUD would close it again.
	_world.hud.set_process(false)
	me.sheet_open = true

	# The wall goes up in front of him after the client has already run past where it will stand.
	var before := me.corrections
	Input.action_press("move_forward")
	await _until(func() -> bool: return _world.local_player.position.z < -0.3)
	await _say("eval world.solids.add({\"center\": Vector3(0.0, 2.0, -2.0), \"size\": Vector3(12.0, 4.0, 1.0)})")
	await _until(func() -> bool: return _world.solids.list.size() == 1)
	_check("the client is told of the wall", _world.solids.list.size(), 1)
	_check("... and has it on its ground", _world.level.height_at(0.0, -2.0) > 3.9, true)
	await _wait(3.0)
	_check("he stands against it", me.position.z > -1.5 and me.position.z < -0.5, true)
	print("       corrections %d, at most %.2f m" % [me.corrections - before, me.max_correction])

	before = me.corrections
	await _say("eval world.solids.open(0, true)")
	await _wait(2.0)
	_check("the door open, he walks on", me.position.z < -4.0, true)
	print("       corrections %d" % (me.corrections - before))
	Input.action_release("move_forward")
	await _wait(0.5)

	before = me.corrections
	await _say("eval world.solids.open(0, false)")
	await _say("eval world.solids.add({\"center\": Vector3(0.0, 3.0, 6.0), \"size\": Vector3(8.0, 0.4, 8.0), \"walkable\": false})")
	await _say("eval world.pickups.place(\"armor_plate\", Vector3(3.0, 0.0, 3.0))")
	await _say("object chest_small")
	await _until(func() -> bool: return _world.solids.list.size() == 2)
	await _wait(1.0)
	_check("a roof reaches the client", _world.level.in_roof(Vector3(0.0, 3.0, 6.0)), true)
	_check("... and a placed item", _world.pickups.list.values().any(func(p: Dictionary) -> bool: return p.item == "armor_plate"), true)
	var chest: Dictionary = _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == "chest_small").back()
	var to: Vector3 = chest.pos + Vector3(4.0, 0.0, 0.0)
	await _say("eval world.objects.move(%d, Vector3(%f, %f, %f), 1.0)" % [chest.id, to.x, to.y, to.z])
	await _wait(2.0)
	_check("a map object that moves is drawn there", _world.objects.list[chest.id].pos.distance_to(to) < 0.1, true)
	_check("... its node too", (_world.objects.list[chest.id].node as Node3D).position.distance_to(to) < 0.5, true)
	print("       corrections %d" % (me.corrections - before))
	var heights := _world.level.heights.duplicate()
	var roofs := _world.level.roofs.size()

	# Leaves and comes back: what stands there is sent to him.
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()
	await _wait(1.0)
	_check("back", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.solids.list.size() == 2)
	_check("one who joins late has them", _world.solids.list.size() if _world else 0, 2)
	_check("... on the same ground", _world.level.heights == heights and _world.level.roofs.size() == roofs, true)

	await _say("eval world.solids.remove(0)")
	await _until(func() -> bool: return _world.solids.list.size() == 1)
	_check("a solid taken away goes on the client", [_world.solids.list.size(), _world.level.height_at(0.0, -2.0) < 1.0], [1, true])

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_console.left_match()
	Net.stop_local_server()
	print("[test] solids_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > before)
	var answer: Array = _said.back() if _said.size() > before else ["", true]
	if answer[1]:
		_check("command '%s'" % line, answer[0], "")
	return answer


func _connect() -> bool:
	var before := _welcomed.size()
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable) -> void:
	# Time, not tries: the level takes long to build on a busy machine.
	for i in 1200:
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
