extends Node
## A game that crashed comes back as the host of its own local server: a child process starts a server and
## is killed, then this one finds it by the record left on disk and proves itself with the secret. Nobody
## else gets the secret or the host's rights. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/host_return.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _failed := 0
var _welcomed: Array = []
var _lobby: Lobby
var _port := 0


func _ready() -> void:
	Mods.load_all("client")
	if Net.has_arg("crash-host"):
		_run_crashing_game()
		return
	# The RPCs need the same path as in the game: /root/Main/Lobby.
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child.call_deferred(main)
	_lobby = Lobby.new()
	main.add_child(_lobby)
	_run()


## The child: the game that will be killed. Its server is its own.
func _run_crashing_game() -> void:
	LocalServerRecord.dir = Net.arg("records")
	Net.launch_local_server(int(Net.arg("crash-host")))
	await get_tree().create_timer(90.0).timeout
	Net.stop_local_server()
	get_tree().quit()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	LocalServerRecord.dir = "user://local_server_test_%d" % OS.get_process_id()
	_port = Net.find_free_port()
	var address := "127.0.0.1:%d" % _port
	var record := "%s/%d.cfg" % [LocalServerRecord.dir, _port]
	var game := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tools/tests/run.gd", "--",
		"res://tools/tests/host_return.gd", "--crash-host=%d" % _port, "--records=%s" % LocalServerRecord.dir])
	await _until(func() -> bool: return FileAccess.file_exists(record))
	_check("the game records its server", FileAccess.file_exists(record), true)
	if OS.get_name() != "Windows":
		_check("... for its owner's eyes only", FileAccess.get_unix_permissions(record),
			FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)

	_check("a stranger connects", await _connect(), true)
	var info: Dictionary = _welcomed.back() if not _welcomed.is_empty() else {}
	var cfg := ConfigFile.new()
	cfg.load(record)
	var secret := String(cfg.get_value("server", "secret", ""))
	var server_pid := int(cfg.get_value("server", "server_pid", -1))
	_check("the server does not give the secret out", [secret != "", str(info).contains(secret)], [true, false])
	_check("while the game runs its server is not an orphan", LocalServerRecord.find_orphan(), -1)
	_check("... and no other one is its host", Net.host_secret_for(address, info), "")
	_lobby.send_join("", "a guess")
	await _until(func() -> bool: return not _lobby.own_row().is_empty())
	_check("... nor is a guess", _lobby.own_row().slice(4), [false])
	Net.disconnect_from_server()

	OS.kill(game)
	await _until(func() -> bool: return LocalServerRecord.find_orphan() == _port)
	_check("after a crash the server is found", LocalServerRecord.find_orphan(), _port)
	_lobby.state = {}
	_check("the restarted game connects", await _connect(), true)
	info = _welcomed.back() if not _welcomed.is_empty() else {}
	_check("... not as host of another server", Net.host_secret_for(address, {"host_id": "other"}), "")
	_check("... nor of one elsewhere", Net.host_secret_for("192.168.0.2:%d" % _port, info), "")
	var mine := Net.host_secret_for(address, info)
	_check("... but of its own", [mine == secret, Net.local_server_pid], [true, server_pid])
	_check("which is not an orphan any more", LocalServerRecord.find_orphan(), -1)
	_lobby.send_join("", mine)
	await _until(func() -> bool: return not _lobby.own_row().is_empty())
	_check("the server takes it for the host", _lobby.own_row().slice(4), [true])

	Net.disconnect_from_server()
	Net.stop_local_server()
	_check("stopping the server forgets it", FileAccess.file_exists(record), false)

	# A record of a server that is gone.
	LocalServerRecord.save({"port": Net.find_free_port(), "server_pid": 1, "secret": "x", "lock_port": 0})
	_check("a server that is gone is not looked for", LocalServerRecord.find_orphan(), -1)
	_check("... and its record is deleted", DirAccess.get_files_at(LocalServerRecord.dir).size(), 0)
	DirAccess.remove_absolute(LocalServerRecord.dir)
	print("[test] host_return: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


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
