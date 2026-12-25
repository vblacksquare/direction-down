extends Node
## Looks over the network, against a real local server process with the example mod packed as --mod-dev does: the looks
## the server puts on bodies come to the client, one that joins later gets them too, and the mod's enemy is drawn as a
## node of its animated model, read from the pack. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_looks_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0
const BEAST := "example_looks_beast"
const GILDED := "example_looks_gilded"

var _failed := 0
var _welcomed: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _said: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for what a client with a picture saves on the way.
	Settings.load_file("user://mod_looks_net_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Net.args["mod-dev"] = ProjectSettings.globalize_path("res://tools/tests/mods/example_looks")
	Mods.load_all("client")
	_check("the mod loads from its pack without a problem", Mods.problems, [])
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
	var port := Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(port), true)
	await _join(port)
	await _say("director off")
	await _say("freeze on")
	await _say("spawn %s 80" % BEAST)
	var me := _world.local_player.peer_id
	await _say("eval world.set_look({\"kind\": \"player\", \"id\": %d}, \"%s\")" % [me, GILDED])
	await _until(func() -> bool: return not _world.looks.enemies.is_empty() and _world.looks.players.has(me))
	_check("the gilded enemies are known to the client", _world.looks.enemies.size() > 0, true)
	_check("... and the look on a player", Array(_world.looks_of({"kind": "player", "id": me})), [GILDED])
	# Only what is near and in view is a node: go to one of the mod's enemies and look at it.
	await _until(func() -> bool: return _nearest_beast() != Vector3.INF)
	var beast := _nearest_beast()
	await _say("tp %.1f %.1f" % [beast.x, beast.z + 6.0])
	await _until(func() -> bool:
		_face_a_beast()
		return _world.enemy_view._own != null and _world.enemy_view._own.count() > 0)
	print("       the nearest beast is %.1f m away" % _world.local_player.position.distance_to(_nearest_beast()))
	var own := _world.enemy_view._own
	_check("the mod's enemy is a node of its model", own != null and own.count() > 0, true)
	if own and own.count() > 0:
		var view := own.get_child(0).get_child(0) as ModelView
		_check("... read from the pack, with its clips", view != null and view.animations != null, true)
	await _say("eval world.set_look({\"kind\": \"player\", \"id\": %d}, \"%s\", false)" % [me, GILDED])
	await _until(func() -> bool: return not _world.looks.players.has(me))
	_check("a look taken off leaves the client", _world.looks.players.has(me), false)
	var gilded := _gilded_alive()
	_leave()
	await get_tree().create_timer(0.5).timeout

	await _join(port)
	await _until(func() -> bool: return _gilded_alive() == gilded)
	_check("one who joins later gets the looks too", _gilded_alive(), gilded)
	_leave()

	Net.stop_local_server()
	DirAccess.remove_absolute(Settings.path)
	print("[test] mod_looks_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Where the nearest of the example's enemies is, Vector3.INF for none.
func _nearest_beast() -> Vector3:
	var view := _world.enemy_view
	var p := _world.local_player
	var best := Vector3.INF
	for c: Array in view.cur.values():
		if view._defs[c[1]].id == BEAST and p.position.distance_squared_to(c[2]) < p.position.distance_squared_to(best):
			best = c[2]
	return best


func _face_a_beast() -> void:
	var best := _nearest_beast()
	var p := _world.local_player
	if best != Vector3.INF:
		p.yaw = atan2(p.position.x - best.x, p.position.z - best.z)


## The slots of the gilded enemies the client still sees.
func _gilded_alive() -> Array:
	var out := _world.looks.enemies.keys().filter(func(slot: int) -> bool: return _world.enemy_view.cur.has(slot))
	out.sort()
	return out


func _join(port: int) -> void:
	_world = null
	_check("the host connects", await _connect(port), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % port))
	await _until(func() -> bool: return _world != null and _world.local_player != null)


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)  # with a picture: that is what draws


## As main.gd does it.
func _leave() -> void:
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > before)
	return _said.back() if _said.size() > before else []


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
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
