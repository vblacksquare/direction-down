extends Node
## Unlocks over the network: a server process and this process as a client with a profile of its own that has earned
## a starting kit, a skin and a run modifier. The claim goes with the join: the hero starts with the kit and wears the
## skin, the host is told the modifier is open, and the server tells the journal where the player has landed. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/unlocks_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var _dir := "user://test_unlocks_net_%d" % OS.get_process_id()
var _failed := 0
var _welcomed: Array = []
var _main: Node
var _lobby: Lobby
var _world: World
var _port := 0
var _pids: Array[int] = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://unlocks_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
	DirAccess.make_dir_recursive_absolute(_dir)
	Profile.load_file(_dir + "/profile.json")
	Profile.data.unlocks = {"win_navij": 1, "revive": 1}
	Profile.data.loadout = {"navij": {"kit": "navij_hollow", "skin": "deep"}}
	Profile.save()
	Profile.load_file(_dir + "/profile.json")
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	var console := Console.new()
	_main.add_child(console)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_lobby.start_requested.connect(_enter)
	Net.args["character"] = "navij"
	_port = Net.find_free_port()
	_spawn(["--server", "--local", "--no-lobby", "--port=%d" % _port, "--seed=1", "--start-planet=", "--quit-after-sec=60"])
	var connected: bool = await _connect()
	_check("connected", connected, true)
	if connected:
		Achievements.send_claim()
		Journal.listen()
		_lobby.send_join("navij", "")
		await _until(func() -> bool: return _world != null and _world.local_player != null, 30.0)
		var p: Player = _world.local_player if _world else null
		_check("in the match", p != null, true)
		if p:
			_check("with the kit that was earned", [p.items.has("spear"), p.items.has("vow_glass"),
				p.items.has("ghost_grasp")], [true, true, false])
			await _until(func() -> bool: return Unlocks.skins.has(p.peer_id), 10.0)
			_check("wearing the skin", Unlocks.skins.get(p.peer_id), "deep")
			await _until(func() -> bool: return Unlocks.team_modifiers.has("thin_air"), 10.0)
			_check("the open modifier is known, no other", Unlocks.team_modifiers.keys(), ["thin_air"])
			await _until(func() -> bool: return Journal.has_record("briefing"), 10.0)
			_check("the landing is in the journal", [Journal.did("planet:first"), Journal.has_record("briefing")],
				[true, true])
	for pid in _pids:
		OS.kill(pid)
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir + "/" + file)
	DirAccess.remove_absolute(_dir)
	print("[test] unlocks_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


func _spawn(args: Array) -> void:
	var a := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--headless", "--"])
	a.append_array(args)
	_pids.append(OS.create_process(OS.get_executable_path(), a))


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


func _connect() -> bool:
	for attempt in 60:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and not done.call():
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
