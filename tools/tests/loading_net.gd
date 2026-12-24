extends Node
## Loading in a real match, against a local server process, as a client with a picture: the first level, the next one,
## two named in a row, and leaving halfway. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/loading_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _hooked: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://loading_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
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
	_lobby.start_requested.connect(_enter)
	Hooks.on("client.loading", func(ctx: Dictionary) -> void: _hooked.append(ctx.stage))
	_port = Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(_port), true)
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null)
	_check("the first level loads behind the screen", _world.loading_screen != null and _world.hud == null, true)
	var screen := _world.loading_screen
	await _until(func() -> bool: return _world.local_player != null and _world.loading_screen == null)
	_check("... which goes once the player is there", _world.local_player != null and _world.loading_screen == null, true)
	await get_tree().create_timer(1.5, true, false, true).timeout
	_check("... for good", is_instance_valid(screen), false)
	_console.submit("director off")
	_check("the sound and the life of the place follow the player", await _alive(), true)

	var first := _world.level
	_console.submit("level - 77")
	await _until(func() -> bool: return _world._building)
	_check("the next level loads behind the screen", _world.loading_screen != null, true)
	_check("... the match standing still", _world.paused and Engine.time_scale == 0.0, true)
	_check("... the last level answering until then", _world.level == first and first.heights.size() > 0, true)
	# Whoever ends a pause meanwhile, nothing moves in half a level; and the others may go on without this client.
	_world._s_pause(false, "", false, 0.0)
	_world._s_level_ready()
	_check("... even if told to go on", _world.paused and _world.loading_level, true)
	await _until(_playing)
	_check("the match goes on in it", _playing(), true)
	_check("... another level", _world.level != first and _world.level.get_parent() == _world, true)
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("... the last one is gone", is_instance_valid(first), false)
	var p := _world.local_player
	_check("... with ground under the player", p.position.y > _world.level.height_at(p.position.x, p.position.z) - 0.5, true)
	_check("... and sound and life again", await _alive(), true)

	# Another level is named before this one is built; the server's word that all is ready comes in between.
	_console.submit("level - 78")
	await _until(func() -> bool: return _world._building)
	var other: Dictionary = _world._next_level.duplicate()
	other.seed = 79
	_world._s_level(other)
	await _until(_playing)
	_check("two in a row: one after the other, the last one counts", [_world.level._run_seed, _playing()], [79, true])

	_console.submit("level - 80")
	await _until(func() -> bool: return _world._building)
	await get_tree().create_timer(0.3, true, false, true).timeout
	var world := _world
	_leave()
	await get_tree().create_timer(0.5, true, false, true).timeout
	_check("left halfway", [is_instance_valid(world), Engine.time_scale], [false, 1.0])
	_check("... no plants left bent", PlantBend.count(), 0)
	_check("mods hear of every loading", _hooked.size(), 5)

	Net.stop_local_server()
	print("[test] loading_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


func _playing() -> bool:
	return not _world.loading_level and not _world._building and _world.loading_screen == null and not _world.paused


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## As main.gd does it.
func _leave() -> void:
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()


func _connect() -> bool:
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 1200:
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1


## True once both have looked round the player and have something out.
func _alive() -> bool:
	for i in 40:
		await get_tree().create_timer(0.1, true, false, true).timeout
		if not _world.soundscape.places.is_empty() and not _world.ambient_life.herds.is_empty():
			print("  life round the player: %s, sounding: %s" % [_world.ambient_life.herds.keys(),
				_world.soundscape.mix.levels.keys().filter(func(id: String) -> bool:
					return _world.soundscape.mix.levels[id] > 0.0)])
			return true
	return false
