extends Node
## The lobby over the network against a real local server process: the game that started it is the host and
## may change the settings, anyone else is refused by the server, and readiness leads to the run.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/lobby_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _starts: Array = []
var _lobby: Lobby
var _port := 0


func _ready() -> void:
	Mods.load_all("client")
	# The RPCs need the same path as in the game: /root/Main/Lobby.
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	_lobby = Lobby.new()
	main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_lobby.start_requested.connect(func() -> void: _starts.append(true))
	_port = Net.find_free_port()
	var address := "127.0.0.1:%d" % _port
	Net.args["lobby-countdown"] = "0.5"
	_check("the local server starts", Net.launch_local_server(_port), true)
	_check("the secret is only for that server",
		[Net.host_secret_for(address) != "", Net.host_secret_for("192.168.0.2:%d" % _port)], [true, ""])
	_check("the secret is not left in our environment", OS.get_environment(Net.HOST_SECRET_ENV), "")

	# Someone who does not know the secret.
	_check("a stranger connects", await _connect(), true)
	_check("... to a server with a lobby", _welcomed.back().get("lobby"), true)
	_check("... and its mods", _welcomed.back().get("mods", []).size() >= 1, true)
	_lobby.send_join("", "a guess", ["vows", "base", "gone", 7])
	await _until(func() -> bool: return not _lobby.own_row().is_empty())
	_check("... is not the host", _lobby.own_row().slice(4), [false])
	_check("... and has the packs it joined with, those that may go", _own_packs(), ["vows"])
	_lobby.send_packs(["harvest"])
	await _until(func() -> bool: return _own_packs() == ["harvest"])
	_check("... and may choose them though it is a guest", _own_packs(), ["harvest"])
	# What the game never sends.
	_lobby._c_set_packs.rpc_id(1, {"vows": true})
	await _until(func() -> bool: return _own_packs().is_empty())
	_check("... junk leaves every pack in, and the server goes on", _own_packs(), [])
	_lobby.send_settings({"packs_off": ["vows"]})
	_lobby.send_settings({"friendly_fire": true})
	await get_tree().create_timer(0.5).timeout
	_check("... and the server refuses their settings", [_lobby.state.settings.friendly_fire,
		_lobby.state.settings.packs_off], [false, []])
	Net.disconnect_from_server()
	await get_tree().create_timer(0.5).timeout

	_lobby.state = {}
	_check("the game connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for(address))
	await _until(func() -> bool: return not _lobby.own_row().is_empty())
	_check("... and is the host", _lobby.own_row().slice(4), [true])
	# A second hello, which the game never sends, must not rename anybody: names key what a player who
	# left gets back.
	var name_was: String = _lobby.own_row()[1]
	var welcomes := _welcomed.size()
	Net._c_hello.rpc_id(1, Net.protocol_id(), "Somebody else", Mods.network_signature())
	await get_tree().create_timer(0.5).timeout
	_lobby.send_character("cyborg")
	await _until(func() -> bool: return _lobby.own_row()[2] == "cyborg")
	_check("a second hello changes nothing", [_lobby.own_row()[1], _welcomed.size()], [name_was, welcomes])
	_lobby.send_settings({"friendly_fire": true, "max_enemies": 75})
	await _until(func() -> bool: return _lobby.state.settings.friendly_fire)
	_check("... whose settings the server takes",
		[_lobby.state.settings.friendly_fire, int(_lobby.state.settings.max_enemies)], [true, 75])
	_lobby.send_settings({"packs_off": ["vows"]})
	await get_tree().create_timer(0.5).timeout
	_check("not even the host leaves a pack out for everybody", _lobby.state.settings.packs_off, [])
	_lobby.send_ready(true)
	await _until(func() -> bool: return _lobby.state.countdown > 0.0 or not _starts.is_empty())
	_lobby.send_ready(false)
	await get_tree().create_timer(1.0).timeout
	_check("un-readying stops the countdown", [_lobby.state.countdown, _starts.size()], [0.0, 0])
	_lobby.send_ready(true)
	await _until(func() -> bool: return not _starts.is_empty())
	_check("ready starts the run", _starts.size(), 1)

	Net.disconnect_from_server()
	Net.stop_local_server()
	print("[test] lobby_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _own_packs() -> Array:
	var row := _lobby.own_row()
	return _lobby.state.get("packs", {}).get(row[0], []) if not row.is_empty() else []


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
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
