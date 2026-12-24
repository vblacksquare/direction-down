extends Node
## Rules (Dials.RULES) over the network, against a real local server process: what changes during a run comes to the
## client, which shows and predicts by it, and one that joins later gets it too. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/rules_net.gd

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
	Mods.load_all("client")
	# The RPCs need the same paths as in the game.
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
	_check("the local server starts", Net.launch_local_server(_port), true)
	await _join()
	await _say("director off")
	await _say("rule revive_time 2")
	await _say("rule revive_range 7")
	# As a mod would during a run.
	await _say("eval world.set_rule(\"evacuation_height\", 20.0, \"some_mod\")")
	await _until(func() -> bool: return Dials.of("evacuation_height") == 20.0)
	_check("changes come to the client", _seen(), [2.0, 7.0, 20.0, 0.5])
	_leave()
	_check("after the match the rules are the usual ones", _seen(), [4.0, 2.5, 12.0, 0.5])
	await get_tree().create_timer(0.5).timeout

	await _join()
	_check("one who joins later gets them too", _seen(), [2.0, 7.0, 20.0, 0.5])
	await _say("resume")
	await _say("rule revive_time reset")
	await _until(func() -> bool: return Dials.of("revive_time") == 4.0)
	_check("a reset comes through", _seen(), [4.0, 7.0, 20.0, 0.5])
	await _say("restart")
	await _until(func() -> bool: return Dials.of("evacuation_height") == 12.0)
	_check("a new run drops what code set, the console's stays", _seen(), [4.0, 7.0, 12.0, 0.5])
	_leave()

	Net.stop_local_server()
	print("[test] rules_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _join() -> void:
	_world = null
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null)


func _seen() -> Array:
	return [Dials.of("revive_time"), Dials.of("revive_range"), Dials.of("evacuation_height"), Dials.of("revive_health")]


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, true)


## As main.gd does it.
func _leave() -> void:
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()


## The change itself surprises the prediction: count from after it.
func _settle() -> void:
	await get_tree().create_timer(0.7, true, false, true).timeout
	_world.local_player.corrections = 0
	_world.local_player.max_correction = 0.0


## Some corrections come with a busy machine: input that arrives late.
func _corrected() -> bool:
	var p := _world.local_player
	print("       corrections %d, at most %.2f m" % [p.corrections, p.max_correction])
	return p.corrections < 20


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	if line == "resume":
		await get_tree().create_timer(0.5, true, false, true).timeout
		return []
	await _until(func() -> bool: return _said.size() > before)
	return _said.back() if _said.size() > before else []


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


func _until(done: Callable) -> void:
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
