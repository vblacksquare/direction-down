extends Node
## Entities (mods' networked things) over the network, against a real local server process with simulated lag and a mod
## written here: they appear, move, change state and health and go on the client, the interact key reaches them, and one
## who joins afterwards has them all, a move still under way too. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/entities_net.gd

## Round trip, ms.
const LAG := 100
const MOD := """extends ModBase

func _mod_init() -> void:
	api.entity({"id": "test_totem", "health": 100.0, "radius": 0.6, "height": 1.5, "solid": true,
		"use": func(world: World, p: Player, e: Dictionary) -> void:
			world.entities.set_state(e.id, {"used_by": p.peer_id}),
		"update": func(node: Node3D, e: Dictionary) -> void:
			node.set_meta("told", e.state.duplicate())})
	api.entity({"id": "test_cart", "speed": 1.0})
"""

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_entities_%d" % OS.get_process_id())
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://entities_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("totems.pck"))
	packer.add_file_from_buffer("res://mods/totems/mod.json", '{"id": "totems", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/totems/main.gd", MOD.to_utf8_buffer())
	packer.flush()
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
	# The game with no dial turned: normal makes the blow below harder.
	Net.args["difficulty"] = "calm"
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	DirAccess.remove_absolute(Settings.path)
	print("[test] entities_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_match() -> void:
	_check("the local server starts", Net.launch_local_server(_port), true)
	_check("the host connects", await _connect(), true)
	if _welcomed.is_empty():
		return
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null)
	_check("the hero is in", _world != null and _world.local_player != null, true)
	await _say("director off")
	await _say("eval world.players.values()[0].teleport(Vector3(0.0, 0.2, 6.0))")
	await _until(func() -> bool: return _world.local_player.position.distance_to(Vector3(0.0, 0.0, 6.0)) < 0.6)

	await _say("eval world.entities.spawn(\"test_totem\", Vector3(0.0, 0.0, 4.0), {\"owner\": 7, \"state\": {\"n\": 1}})")
	await _say("eval world.entities.spawn(\"test_cart\", Vector3(10.0, 0.0, 10.0))")
	var all := _world.entities
	await _until(func() -> bool: return all.list.size() == 2)
	_check("the client is told of them", all.list.size(), 2)
	if all.list.size() != 2:
		return
	var totem := all.info(1)
	_check("... with what they are", [totem.def, totem.owner, totem.state, totem.health, totem.side],
		["test_totem", 7, {"n": 1}, 100.0, "players"])
	_check("... drawn and solid", [totem.has("node"), totem.has("body")], [true, true])
	_check("the mod's look follows", totem.node.get_meta("told", null), {"n": 1})
	_check("the key has something to use", InteractHint.text(_world, _world.local_player).begins_with("["), true)

	# The keys count while the sheet is open, with no mouse to capture. The HUD would close it again.
	_world.hud.set_process(false)
	_world.local_player.sheet_open = true
	await get_tree().physics_frame
	Input.action_press("interact")
	await _wait(0.2)
	Input.action_release("interact")
	await _until(func() -> bool: return totem.state.has("used_by"))
	_check("... and it reaches the server", totem.state.get("used_by"), multiplayer.get_unique_id())

	await _say("eval world.entities.hurt(1, 25.0)")
	await _until(func() -> bool: return totem.health < 100.0)
	_check("its health arrives", totem.health, 75.0)
	await _say("eval world.entities.turn(1, 1.5)")
	await _until(func() -> bool: return is_equal_approx(totem.yaw, 1.5))
	_check("... and which way it faces", is_equal_approx(totem.yaw, 1.5), true)

	await _say("eval world.entities.move(2, Vector3(14.0, 0.0, 10.0), 1.0)")
	var cart := all.info(2)
	await _until(func() -> bool: return cart.position.x > 10.2)
	_check("a move is drawn on the way", cart.position.x < 13.9, true)
	await _until(func() -> bool: return not cart.has("moving"))
	_check("... and ends where it should", cart.position.distance_to(Vector3(14.0, 0.0, 10.0)) < 0.01, true)
	await _say("eval world.set_weather(\"rain\")")
	await _until(func() -> bool: return not _world.level.weather.called.is_empty())
	_check("a called weather arrives", _world.level.weather.called.get("weather"), "rain")
	# Slow enough to be still going when the next one joins.
	await _say("eval world.entities.move(2, Vector3(14.0, 0.0, -20.0), 60.0)")

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()
	await _wait(1.0)
	_check("back", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.entities.list.size() == 2)
	all = _world.entities
	_check("one who joins late has them", all.list.size(), 2)
	if all.list.size() != 2:
		return
	totem = all.info(1)
	cart = all.info(2)
	_check("... with their state and health", [totem.state.has("used_by"), totem.health, totem.max_health],
		[true, 75.0, 100.0])
	_check("... and the move under way", cart.has("moving"), true)
	await _until(func() -> bool: return not _world.level.weather.called.is_empty())
	_check("... and the weather that was called", _world.level.weather.called.get("weather"), "rain")
	# The match stood still for the one who left and goes on by itself with them back: a move waits with it.
	await _until(func() -> bool: return not _world.paused)
	var z: float = all.info(2).position.z
	await _wait(1.5)
	# Asked for anew: the level's state may have come twice.
	_check("... which goes on", all.info(2).position.z < z - 0.2, true)

	await _say("eval world.entities.remove(1)")
	await _until(func() -> bool: return all.list.size() == 1)
	_check("one taken away goes", [all.list.size(), all.info(1)], [1, {}])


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
