extends Node
## The menu's "Play" must join the server it started itself: the local server gets a free port of its own
## (the default one may belong to another game), and a client whose replicated layout differs is refused.
## Occupies the default port, starts a real local server process, joins it, and then sends a hello with
## another protocol id. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/local_server.gd

var _failed := 0
var _welcomed: Array = []
var _rejected: Array = []


func _ready() -> void:
	Mods.load_all("client")
	_run()


func _run() -> void:
	# Another game's server on the default port (if something already has it, it is occupied all the same).
	var squatter := ENetMultiplayerPeer.new()
	squatter.create_server(Net.DEFAULT_PORT, 1)
	var port := Net.find_free_port()
	_check("a free port is found", port >= Net.LOCAL_PORT_FIRST and port <= Net.LOCAL_PORT_LAST, true)
	_check("... and it is not the default one", port != Net.DEFAULT_PORT, true)
	var taken := ENetMultiplayerPeer.new()
	_check("... and it can be bound", taken.create_server(port, 1), OK)
	_check("a taken port is not offered again", Net.find_free_port() != port, true)
	taken.close()

	_check("the protocol id covers the layout", Net.protocol_id() != Net.PROTOCOL, true)

	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.rejected.connect(func(reason: String, _d: Dictionary) -> void: _rejected.append(reason))
	_check("the local server starts", Net.launch_local_server(port), true)
	var joined := false
	for attempt in 30:
		await get_tree().create_timer(0.5).timeout
		if Net.connect_to("127.0.0.1", port) != OK:
			continue
		for i in 10:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				break
		if not _welcomed.is_empty():
			joined = true
			break
		Net.disconnect_from_server()
	_check("the client joins its own server", joined, true)
	_check("... which sent its world seed", joined and _welcomed[0].has("seed"), true)

	# A build with another layout: same hello, other protocol id.
	Net.disconnect_from_server()
	await get_tree().create_timer(0.5).timeout
	Net.multiplayer.connected_to_server.disconnect(Net._on_connected_to_server)
	_check("the client connects again", Net.connect_to("127.0.0.1", port), OK)
	for i in 50:
		if Net.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			break
		await get_tree().create_timer(0.1).timeout
	Net._c_hello.rpc_id(1, Net.protocol_id() + 1, "Old", [])
	await get_tree().create_timer(1.0).timeout
	_check("another layout is refused", _rejected, ["REJECT_PROTOCOL"])
	Net.multiplayer.connected_to_server.connect(Net._on_connected_to_server)

	Net.disconnect_from_server()
	Net.stop_local_server()
	squatter.close()
	print("local_server: %s" % ("ok" if _failed == 0 else "%d FAILED" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
