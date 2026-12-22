extends Node
## Messages of a mod between a real server process and this client: there and back, in order, to a player who
## joins (after loading for long), and what is refused. The mod is a pack written here and loaded by both. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_messages.gd

const MOD := """extends ModBase

var got: Array = []

func _mod_init() -> void:
	api.receive_on_server("ask", func(ctx: Dictionary) -> void:
		api.send_to_client(ctx.player.id, "answer", [ctx.data, ctx.player.id, ctx.world.players.has(ctx.player.id)]))
	api.receive_on_server("tell_all", func(ctx: Dictionary) -> void: api.send_to_all("all", ctx.data))
	for name in ["answer", "all", "welcome"]:
		api.receive_on_client(name, func(ctx: Dictionary) -> void: got.append([name, ctx.data, ctx.world != null]))
	api.on("player.joined", func(ctx: Dictionary) -> void:
		api.send_to_client(ctx.player.id, "welcome", [ctx.name, ctx.returning]))
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_messages_%d" % OS.get_process_id())
var _welcomed: Array = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["no-lobby"] = "true"
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("chat.pck"))
	packer.add_file_from_buffer("res://mods/chat/mod.json", '{"id": "chat", "version": "1.0.0", "api": "1.0"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/chat/main.gd", MOD.to_utf8_buffer())
	packer.flush()
	Mods.load_all("client")
	_run()


func _run() -> void:
	await get_tree().process_frame
	_check_limits()
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_messages: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What the server takes from one client, without a network.
func _check_limits() -> void:
	var seen: Array = []
	ModMessages.receive("server", "limits", "x", func(ctx: Dictionary) -> void: seen.append(ctx))
	var big := PackedByteArray()
	big.resize(ModMessages.MAX_BYTES + 1)
	ModMessages.from_client(5, "limits", "x", big)
	ModMessages.from_client(5, "limits", "unknown", 1)
	_check("a message too large or for nobody goes nowhere", seen.size(), 0)
	ModMessages.from_client(5, "limits", "x", 1)
	_check("the server's handler learns the sender", seen[0].player, {"kind": "player", "id": 5})
	for i in ModMessages.MAX_PER_SECOND * 3:
		ModMessages.from_client(6, "limits", "x", i)
	# The second may turn over meanwhile.
	_check("a flood is cut", seen.size() - 1 <= ModMessages.MAX_PER_SECOND * 2, true)
	ModMessages.from_client(7, "limits", "x", 1)
	_check("... for the one who sends it", seen.back().player.id, 7)


func _check_match() -> void:
	var mod: ModBase = Mods._instances.back()
	_check("nothing is sent without a connection", mod.api.send_to_server("ask", 1), false)
	# The RPCs need the same paths as in the game: /root/Main/Lobby and /root/Main/World.
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	var starts: Array = []
	lobby.start_requested.connect(func() -> void: starts.append(true))
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.player_name = "Tester"
	var port := Net.find_free_port()
	_check("the server starts", Net.launch_local_server(port), true)
	_check("the client joins", await _connect(port), true)
	if _welcomed.is_empty():
		return
	lobby.send_join("", "")
	await _until(func() -> bool: return not starts.is_empty())
	# A slow machine: longer in building the level than the server waits for a silent player in the match.
	OS.delay_msec(World.PEER_TIMEOUT_MAX_MS + 1000)
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	world.setup_client(_welcomed[0], true)
	await _until(func() -> bool: return not mod.got.is_empty())
	_check("who joins is told", mod.got, [["welcome", ["Tester", false], true]])
	mod.got.clear()
	for i in 20:
		mod.api.send_to_server("ask", {"n": i})
	mod.api.send_to_server("tell_all", "bye")
	await _until(func() -> bool: return mod.got.size() >= 21)
	var me := multiplayer.get_unique_id()
	var want: Array = range(20).map(func(i: int) -> Array: return ["answer", [{"n": i}, me, true], true])
	_check("every question is answered, in order", mod.got.slice(0, 20), want)
	_check("a message to all arrives", mod.got.slice(20), [["all", "bye", true]])
	var big := PackedByteArray()
	big.resize(ModMessages.MAX_BYTES + 1)
	_check("a message too large is not sent", mod.api.send_to_server("ask", big), false)
	_check("a client can't play the server", mod.api.send_to_client(me, "answer", 1), false)
	main.free()


func _connect(port: int) -> bool:
	for attempt in 40:
		if Net.connect_to("127.0.0.1", port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 150:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
