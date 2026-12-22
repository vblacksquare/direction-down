extends Node
## How long a local server waits alone: 30 s after an orderly leave, 10 minutes when the last player of a
## run was lost without a goodbye. Then, with a real server process: a game that leaves says goodbye, one
## whose connection just goes does not. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/local_idle.gd

var _world: World
var _frames := 0
var _failed := 0
var _welcomed: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_waits()
	await _check_goodbye()
	print("[test] local_idle: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_waits() -> void:
	_leave(1, false)
	_check("the last player of a run lost: still there after half a minute", _world._left_alone(31.0), false)
	_check("... and after nine more", _world._left_alone(540.0), false)
	_check("... gone after ten", _world._left_alone(30.0), true)
	_leave(2, true)
	_check("an orderly leave: waits half a minute", _world._left_alone(29.0), false)
	_check("... no longer", _world._left_alone(2.0), true)
	_leave(3, false)
	_leave(4, true)
	_check("whoever goes last decides", _world._left_alone(31.0), true)
	_leave(5, false, false)
	_check("lost in the lobby, no run to come back to: half a minute", _world._left_alone(31.0), true)
	_world.run_over = true
	_leave(6, false)
	_check("lost at the end screen: half a minute", _world._left_alone(31.0), true)
	_world.run_over = false


## Somebody connects, plays (unless `in_run` is false) and goes, saying goodbye or not.
func _leave(peer: int, orderly: bool, in_run: bool = true) -> void:
	Net.accepted_peers = {peer: "P%d" % peer}
	_world._left_alone(1.0)
	if in_run:
		_world._create_player(peer, "P%d" % peer, false, Vector3.ZERO)
	Net.accepted_peers = {}
	Net.left_on_purpose = orderly
	_world._on_peer_left(peer, "P%d" % peer)
	_world.paused = false


func _check_goodbye() -> void:
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	var port := Net.find_free_port()
	var log_file := ProjectSettings.globalize_path("user://local_idle_%d.log" % OS.get_process_id())
	var server := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--log-file", log_file, "--", "--server", "--local",
		"--port=%d" % port])
	Net.player_name = "Orderly"
	_check("joins the local server", await _connect(port), true)
	Net.disconnect_from_server()
	await _until(func() -> bool: return _log(log_file).contains("Orderly left"))
	_check("a game that leaves is not taken for lost",
		[_log(log_file).contains("Orderly left"), _log(log_file).contains("lost the connection to Orderly")],
		[true, false])
	Net.player_name = "Crashed"
	_check("joins again", await _connect(port), true)
	# The connection goes with no word from the game.
	Net.multiplayer.multiplayer_peer.close()
	Net.multiplayer.multiplayer_peer = null
	await _until(func() -> bool: return _log(log_file).contains("Crashed left"))
	_check("a connection gone without a goodbye is lost",
		_log(log_file).contains("lost the connection to Crashed"), true)
	OS.kill(server)
	DirAccess.remove_absolute(log_file)


func _log(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _connect(port: int) -> bool:
	var before := _welcomed.size()
	for attempt in 40:
		if Net.connect_to("127.0.0.1", port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 100:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
