extends Node
## The end of a run over the network: the statistics are written as the run ends, before its ending is shown; skipping
## the ending brings the results and the vote still works; leaving in the middle of it keeps what was written. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/endings_net.gd
## PORT=n in the environment picks the server's port.

## For run.gd: two servers and three joins, on a machine that may be busy with other tests.
const TIME_LIMIT := 400.0

var _failed := 0
var _welcomed: Array = []
var _main: Node
var _lobby: Lobby
var _world: World
var _port := 0
var _pid := -1
var _path := ""


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://endings_net_%d.cfg" % OS.get_process_id())
	Settings.apply()  # the sound's buses
	InputSetup.apply()
	Mods.load_all("client")
	_path = "user://endings_net_%d.json" % OS.get_process_id()
	Profile.load_file(_path)
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_lobby.start_requested.connect(_enter)
	_port = int(OS.get_environment("PORT")) if OS.has_environment("PORT") else Net.find_free_port()
	await _won()
	await _lost()
	print("[test] endings_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	DirAccess.remove_absolute(_path)
	get_tree().quit(1 if _failed > 0 else 0)


## A won run: its ending is skipped, the next one is voted for, and the run after it is left in the middle of the ending.
func _won() -> void:
	if not await _join("3:won"):
		return
	await _until(func() -> bool: return _world.run_over, 30.0)
	var ending := _world.ending
	_check("an ending is shown", ending != null and ending.screen.def.id == "home", true)
	if ending == null:
		return
	_check("... before the results", _world.hud.run_screen.visible, false)
	_check("... with the run written down already", [_written("runs"), _written("wins")], [1, 1])
	await _until(func() -> bool: return ending.time > EndingScreen.DEAF + 0.3, 10.0)
	_check("... aboard the ship, the planet out of sight", [ending.aboard(), _world.level.visible], [true, false])
	_press()
	await _until(func() -> bool: return _world.hud.run_screen.visible, 3.0)
	_check("a key brings the results", _world.hud.run_screen.visible, true)
	_check("... well before its end", ending.time < 8.0, true)
	_check("... over the same picture", [_world.ending == ending, ending.picture is EndingShip], [true, true])
	_check("... with the votes", _world.hud.run_screen._status.text.contains("0 ИЗ 1"), true)
	_world.hud.run_screen.again_button.pressed.emit()
	await _until(func() -> bool: return not _world.run_over, 15.0)
	await _frames(3)
	_check("the vote starts the next run", _world.run_over, false)
	_check("... and the ending is all gone", [_world.ending, _world.level.visible, Music.thin,
		_world.local_player != null and _world.local_player.camera.current], [null, true, false, true])
	await _until(func() -> bool: return _world.run_over, 30.0)
	_check("the next run ends the same way", _world.ending != null, true)
	_leave()
	await _frames(3)
	_check("left in the middle of it: both runs are kept", [_written("runs"), _written("wins")], [2, 2])
	_check("... and nothing of it stays", Music.thin, false)
	_stop()


## A lost one: the fight's sound goes under and comes back.
func _lost() -> void:
	var effects := _effects()
	if not await _join("3"):
		return
	await _until(func() -> bool: return _world.run_over, 30.0)
	var ending := _world.ending
	_check("a lost run has its own ending", ending != null and ending.screen.def.id == "lost", true)
	if ending == null:
		return
	_check("... written down as it ended", [_written("runs"), _written("wins")], [3, 2])
	await _frames(5)
	_check("... the camera on its own", ending.picture is EndingWorld
		and (ending.picture as EndingWorld).camera.current, true)
	_check("... the fight's sound under an effect", _effects(), effects + 1)
	# (About six seconds, but a frame moves an ending on by a tenth of a second at most, and a busy machine has few.)
	await _until(func() -> bool: return _world.hud.run_screen.visible, 60.0)
	_check("it ends by itself and the results come", _world.hud.run_screen.visible, true)
	_check("... with the sound as it was", _effects(), effects)
	# The same news as the server gives one who was not there as the run ended.
	var told := ending.summary.merged({"late": true})
	ending.dismiss()
	_world.hud.hide_run_summary()
	_world._s_run_over(told)
	_check("one who joins after the end gets the results, not the ending",
		[_world.hud.run_screen.visible, _world.ending], [true, null])
	_leave()
	_stop()


func _effects() -> int:
	return AudioServer.get_bus_effect_count(AudioServer.get_bus_index(RunEnding.SINK_BUS))


## What the profile's file says, not what is in memory.
func _written(total: String) -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return int(data.totals[total]) if data is Dictionary else -1


func _press() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	key.pressed = true
	Input.parse_input_event(key)
	var released := key.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)


## Starts a server whose runs end as `end` says (--test-end-run) and joins it.
func _join(end: String) -> bool:
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--headless", "--", "--server",
		"--local", "--no-lobby", "--port=%d" % _port, "--test-end-run=%s" % end, "--max-enemies=8", "--seed=1",
		"--invulnerable", "--quit-after-sec=200"])
	_pid = OS.create_process(OS.get_executable_path(), args)
	_welcomed.clear()
	_world = null
	for attempt in 60:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				break
		if not _welcomed.is_empty():
			break
		Net.disconnect_from_server()
	_lobby.send_join("", "")
	var there := func() -> bool: return _world != null and _world.hud != null and _world.local_player != null
	await _until(there, 90.0)
	_check("joined", there.call(), true)
	return there.call()


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


func _leave() -> void:
	_main.remove_child(_world)
	_world.queue_free()
	Net.disconnect_from_server()


func _stop() -> void:
	OS.kill(_pid)


func _until(done: Callable, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and not done.call():
		await get_tree().create_timer(0.05, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
