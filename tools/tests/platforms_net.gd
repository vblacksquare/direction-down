extends Node
## Moving platforms over the network, against a real local server process with 120 ms of simulated lag (NetSim): one put
## up on the server reaches the client, carries its predicted hero with no more corrections than the level gives, the sled
## of the example mod is driven, and one who joins afterwards has what moves. The counts depend a little on how busy the machine is, so some slack is left;
## platforms_prediction.gd counts them exactly. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/platforms_net.gd

## Round trip, ms.
const LAG := 120
## Corrections a busy machine may add to a stretch of walking.
const SLACK := 4

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0
const Kit := preload("res://tools/tests/lib/mod_kit.gd")

var _kit := Kit.new()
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
	Settings.load_file("user://platforms_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	# The server process is given the same mods.
	var mods: String = _kit.pack("mods", [ProjectSettings.globalize_path("res://tools/tests/mods/example_lift")])
	Net.args["mods-dir"] = mods
	Net.args["mods-cfg"] = mods.path_join("mods.cfg")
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
	var me := _world.local_player
	# Walking keys count while the sheet is open, with no mouse to capture. The HUD would close it again.
	_world.hud.set_process(false)
	me.sheet_open = true
	await _until(func() -> bool: return _world.platforms.list.size() == 3)
	_check("the mod's lift, ferry and sled are here", _world.platforms.list.size(), 3)
	await _drive()
	for id in 3:
		await _say("eval world.platforms.remove(%d)" % id)
	await _until(func() -> bool: return _world.platforms.list.is_empty())
	await _say("eval world.players.values()[0].teleport(Vector3(0.0, 0.2, 6.0))")
	await _wait(2.0)
	var ground := await _walk_about("on the level")

	# Its top 0.4 over the ground at the start.
	var floor_y := _world.level.height_at(0.0, 0.0)
	await _say("eval world.platforms.add({\"size\": Vector3(8.0, 0.4, 8.0), \"loop\": \"pingpong\", \"time\": 2.0, \"wait\": 0.5, \"path\": [Vector3(0.0, %f, 0.0), Vector3(0.0, %f, 0.0)]})" % [floor_y + 0.2, floor_y + 5.0])
	await _until(func() -> bool: return _world.platforms.list.size() == 1)
	_check("the client is told of the lift", _world.platforms.list.size(), 1)
	await _ride(3)
	_check("the hero is on it, here and there", me.motor.ride.size() == 3 and int(me.motor.ride[0]) == 3, true)
	var count := await _walk_about("on a lift")
	_check("no more corrections on a lift than on the level", count <= ground + SLACK, true)
	await _say("eval world.platforms.remove(3)")
	await _wait(2.0)

	await _say(("eval world.platforms.add({\"size\": Vector3(8.0, 0.4, 8.0), \"loop\": \"pingpong\", \"time\": 5.0, \"ease\": \"smooth\", "
		+ "\"path\": [Vector3(0.0, %f, 0.0), {\"center\": Vector3(0.0, %f, -14.0), \"yaw\": PI}]})") % [floor_y + 0.2, floor_y + 0.2])
	await _until(func() -> bool: return _world.platforms.list.size() == 1)
	await _ride(4)
	_check("... on the ferry", me.motor.ride.size() == 3 and int(me.motor.ride[0]) == 4, true)
	var before := me.corrections
	me.max_correction = 0.0
	await _wait(5.0)
	print("       standing on a turning ferry: %d corrections, at most %.2f m" % [me.corrections - before, me.max_correction])
	_check("standing on a turning ferry: hardly a correction", me.corrections - before <= SLACK, true)
	count = await _walk_about("on a turning ferry")
	_check("no more corrections on it than on the level", count <= ground + SLACK, true)

	# Leaves and comes back: what moves there is sent to him.
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()
	await _wait(1.0)
	_check("back", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.platforms.list.size() == 1)
	_check("one who joins late has it", _world.platforms.list.keys() if _world else [], [4])
	await _wait(1.0)
	var answer: Array = await _say("eval world.platforms.pose(4, 40.0).origin")
	_check("... where the server does, at any time", str(answer[0]).contains(str(_world.platforms.pose(4, 40.0).origin)), true)
	await _say("eval world.platforms.remove(4)")
	await _until(func() -> bool: return _world.platforms.list.is_empty())
	_check("one taken away goes on the client", [_world.platforms.list.size(), _world.level.movers], [0, null])

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_console.left_match()
	Net.stop_local_server()
	_failed += _kit.failed
	_kit.clean()
	print("[test] platforms_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


## The example mod's sled: entered with the interact key, driven on a prediction, left with a jump.
func _drive() -> void:
	var me := _world.local_player
	var sled: int = _world.platforms.list.values().filter(func(s: Dictionary) -> bool: return s.drive != "")[0].id
	var from: Vector3 = _world.platforms.list[sled].state.center
	await _say("eval world.players.values()[0].teleport(world.platforms.pose(%d).origin + Vector3(1.8, 0.0, 0.0))" % sled)
	await _wait(2.0)
	Input.action_press("interact")
	await _wait(0.1)
	Input.action_release("interact")
	await _until(func() -> bool: return _world.local_player.motor.ride.size() == 4)
	_check("he takes the sled's wheel", [_world.platforms.driver_of(sled) == _world.multiplayer.get_unique_id(),
		me.motor.ride.size()], [true, 4])
	var before := me.corrections
	Input.action_press("move_forward")
	await _wait(1.5)
	Input.action_release("move_forward")
	var seen: Vector3 = _world.platforms.list[sled].state.center
	_check("... and drives it off at once (%.1f m)" % seen.distance_to(from), seen.distance_to(from) > 5.0, true)
	await _wait(2.0)
	var answer: Array = await _say("eval world.platforms.pose(%d).origin" % sled)
	var parts := str(answer[0]).trim_prefix("(").trim_suffix(")").split_floats(", ")
	var there := Vector3(parts[0], parts[1], parts[2]) if parts.size() == 3 else Vector3.ZERO
	seen = _world.platforms.list[sled].state.center
	_check("... the server has it in the same place (%.2f m)" % seen.distance_to(there), seen.distance_to(there) < 0.3, true)
	print("       driving: %d corrections" % (me.corrections - before))
	Input.action_press("jump")
	await _wait(0.1)
	Input.action_release("jump")
	await _until(func() -> bool: return _world.platforms.driver_of(sled) == 0)
	_check("a jump gets him off", [me.motor.ride.size() != 4, _world.platforms.driver_of(sled)], [true, 0])
	await _wait(1.0)


## Walks, turns and jumps for a while; returns the corrections it took.
func _walk_about(what: String) -> int:
	var me := _world.local_player
	var before := me.corrections
	me.max_correction = 0.0
	for round_i in 2:
		for action: String in ["move_forward", "move_back", "move_left", "move_right"]:
			Input.action_press(action)
			await _wait(0.2)
			Input.action_release(action)
			await _wait(0.2)
		Input.action_press("jump")
		await _wait(0.1)
		Input.action_release("jump")
		await _wait(1.5)
	var count := me.corrections - before
	print("       %s: %d corrections, at most %.2f m" % [what, count, me.max_correction])
	return count


## Puts the hero on the platform `id` and waits for both sides to agree.
func _ride(id: int) -> void:
	await _say("eval world.players.values()[0].teleport(world.platforms.pose(%d) * Vector3(0.0, 0.25, 0.0))" % id)
	await _until(func() -> bool: return _world.local_player.motor.ride.size() == 3)
	await _wait(2.0)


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
