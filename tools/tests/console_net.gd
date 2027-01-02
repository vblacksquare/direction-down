extends Node
## The console over the network, against a real local server process: its host commands the match and the client predicts
## with what changed, anybody else is refused. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/console_net.gd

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
	_console.submit("god on")
	_check("without a match there is nothing to command", _said, [["Команда работает только в матче", true]])
	_port = Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(_port), true)

	_check("a stranger connects", await _connect(), true)
	_lobby.send_join("", "a guess")
	await _until(func() -> bool: return _world != null and _world.local_player != null)
	_check("... and is refused", await _say("gold 500"), ["Командовать может только хост", true])
	_leave()
	await get_tree().create_timer(0.5).timeout

	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null)
	await _say("resume")  # the stranger's leaving has paused the match
	_check("players can die in a local game", "undying false" in str((await _say("status"))[0]), true)
	await _say("undying on")  # what follows is not about dying
	await _say("director off")
	await _say("gold 500")
	# About that much: the bot plays on meanwhile, and a crate it breaks or a chest it opens counts too.
	await _until(func() -> bool: return _world.local_player.gold > 300.0)
	_check("gold comes to the client", _world.local_player.gold > 300.0, true)
	await _say("give armor_plate 2")
	_check("... and items", _world.local_player.items.get("armor_plate"), 2)
	await _say("nocooldowns on")
	await _say("stat move_speed 9")
	await _say("movement gravity 10")
	await _say("speed 2")
	_check("the client knows what it predicts with", [Abilities.no_cooldowns, _world.local_player.stats["move_speed"],
		PlayerMotor.tuned({}, "gravity"), Engine.time_scale], [true, 9.0, 10.0, 2.0])
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	var p := _world.local_player
	_check("... and predicts right at double speed", _corrected(), true)
	await _say("dial player_time 0.6")
	await _say("dial player_size 1.5")
	await _say("dial player_health 2")
	await _until(func() -> bool: return Dials.of("player_health") == 2.0)
	_check("dials come to the client", [Dials.of("player_time"), Dials.of("player_size"), Engine.time_scale], [0.6, 1.5, 2.0])
	await _say("pace 1.5 me")
	_world.autoplay = true  # it runs about: standing still is predicted right whatever the time
	await _settle()
	var from := p.position
	var way := 0.0
	# Three seconds of it; the bot may stand and look about first, longer on a busy machine.
	for i in 150:
		await get_tree().create_timer(0.1, true, false, true).timeout
		way += p.position.distance_to(from)
		from = p.position
		if i >= 30 and way > 5.0:
			break
	_world.autoplay = false
	_check("the player runs", way > 5.0, true)
	_check("... and predicts right in its own time", _corrected(), true)
	_check("... as big as the server has it", p.size_scale(), 1.5)
	for id: String in ["player_time", "player_size", "player_health"]:
		await _say("dial %s reset" % id)
	await _say("pace 1 me")
	await _say("fly 10")
	_check("the flight too", p.fly_speed, 10.0)
	await _settle()
	await get_tree().create_timer(3.0, true, false, true).timeout
	_check("... predicted right", _corrected(), true)
	await _say("character archer")
	await _until(func() -> bool: return p.items.has("bow"))
	_check("another character", [p.character, p.items.has("bow")], ["archer", true])
	await _say("weather storm")
	_check("the same weather for the client", _world.level.weather.at(_world.run_time).weather, "storm")
	await _say("spawn spider 5")
	await _until(func() -> bool: return _world.enemy_view.cur.size() >= 5)
	_check("spawned enemies come to the client", _world.enemy_view.cur.size() >= 5, true)
	await _say("level - 77")
	await _until(func() -> bool: return _world._level_n > 0 and not _world.loading_level)
	_check("the level changes", _world._level_n > 0, true)
	_leave()
	_check("after the match everything is as before", [Abilities.no_cooldowns, PlayerMotor.tuned({}, "gravity"), Engine.time_scale],
		[false, PlayerMotor.GRAVITY, 1.0])

	Net.stop_local_server()
	print("[test] console_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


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
