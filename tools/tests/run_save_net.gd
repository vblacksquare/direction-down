extends Node
## Going on with a run over the network: a server process, two bots and this process as a client with a picture that
## plays by itself (--autoplay) reach the second planet, where the run is saved; the server is killed; a new one goes on
## with it (--continue), everybody comes back with their own and plays on to the third planet. Then a broken save: a
## dedicated server does not start over it, and a local one says so to its player. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_save_net.gd

const BOTS := 2
## For run.gd: longer than the servers and bots are given, twice.
const TIME_LIMIT := 420.0
## Seconds to get from one planet to the next. The boss, the way off and the flight take about 31 on a quiet machine.
const ARRIVE := 90.0

var _failed := 0
var _welcomed: Array = []
var _rejected: Array = []
var _main: Node
var _lobby: Lobby
var _world: World
var _port := 0
var _pids: Array[int] = []
var _path := "user://run_save_net_%d.json" % OS.get_process_id()
var _logs: Array[String] = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://run_save_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_run()


func _run() -> void:
	await get_tree().process_frame
	_main.add_child(Console.new())
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.rejected.connect(func(reason: String, _details: Dictionary) -> void: _rejected.append(reason))
	Net.args["autoplay"] = "true"
	Net.player_name = "Host"
	RunSave.remove(_path)

	# --- The run, up to the second planet. ---
	await _start_match(["--seed=1", "--difficulty=hard", "--test-items=skill_sprint:2"], ["vows"])
	await _until(func() -> bool: return _stage() >= 1, ARRIVE)
	var save: Dictionary = RunSave.load_file(_path).save
	if save.is_empty():
		_check("the run is saved on the second planet", false, true)
		return _finish()
	_check("the run is saved on the second planet, with all three", [save.level.stage, save.level.cleared,
		save.players.size(), save.level.options.difficulty], [1, 1, BOTS + 1, "hard"])
	# Until then the client may still hold the objects of the first planet.
	await _until(func() -> bool: return _world.level_info().stage == 1 and not _world.loading_level, 20.0)
	_check("the client is told the packs it joined with", _world.local_player.packs_off, ["vows"])
	var objects := _objects()
	var level := _world.level_info()
	await _end_match()
	# The bots' last arrival is what the file holds now.
	save = RunSave.load_file(_path).save

	# --- A new server goes on with it. ---
	await _start_match(["--continue"], ["harvest"])
	_check("the client is told the same level", _same_of(_world.level_info()), _same_of(level))
	await _until(func() -> bool: return not _world.objects.list.is_empty() and _world.players.size() == BOTS + 1, 20.0)
	_check("... with the same objects in the same places", _objects(), objects)
	_check("... and the same players", _names(), ["Bot1", "Bot2", "Host"])
	await _until(func() -> bool: return not _player("Host").packs_off.is_empty(), 10.0)
	_check("the client is told that it plays with the packs it had, not those it has chosen since",
		_world.local_player.packs_off, ["vows"])
	var second_server := _logs[_logs.size() - 1 - BOTS]
	for pname: String in save.players:
		var state: Dictionary = save.players[pname]
		_check("%s: the items are on the client" % pname, _items_of(pname).keys().filter(
			func(id: String) -> bool: return state["items"].has(id)).size(), state["items"].size())
		_check("... and the character", _player(pname).character if _player(pname) else "", state.character)
	_check("nothing was written anew meanwhile", RunSave.load_file(_path).save.saved_at, save.saved_at)
	await _until(func() -> bool: return _stage() >= 2, ARRIVE)
	var next: Dictionary = RunSave.load_file(_path).save
	_check("it plays on: saved on the third planet, as the same run", [next.level.stage, next.level.cleared,
		next.run_id == save.run_id, next.players.size()], [2, 2, true, BOTS + 1])
	_check("... the clock and the records go on", [next.time > save.time, next.stats.Host.kills >= save.stats.Host.kills,
		next.stats.Host.play_time > save.stats.Host.play_time], [true, true, true])
	await _end_match()

	# What the server printed: its log is whole only now that it has stopped.
	var log := _log(second_server)
	_check("the server says where it goes on", "going on with the run: stage 2 at %.0fs, 3 players saved" % save.time in log,
		true)
	for pname: String in save.players:
		var state: Dictionary = save.players[pname]
		var line := "restored %s: hp=%.0f mana=%.0f gold=%.0f items=%s at " % [pname, state.hp, state.mana, state.gold,
			state["items"]]
		_check("%s is as saved: health, mana, gold and items" % pname, line in log, true)

	# --- A save that cannot be read. ---
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string("{\"format\": \"direction_down_run\", \"vers")
	file.close()
	var broken := FileAccess.get_file_as_string(_path)
	_port = Net.find_free_port()
	var dedicated := _spawn(["--server", "--port=%d" % _port, "--continue", "--run-save=%s" % _path,
		"--quit-after-sec=30"], "dedicated")
	await _until(func() -> bool: return not OS.is_process_running(dedicated), 25.0)
	_check("a dedicated server does not start over a broken save", [OS.is_process_running(dedicated),
		"cannot go on with the saved run" in _log(_logs.back())], [false, true])
	_check("... and leaves it as it is", FileAccess.get_file_as_string(_path), broken)

	# The way the menu starts it.
	Net.args["run-save"] = _path
	_port = Net.find_free_port()
	_welcomed.clear()
	_check("a local server is started to go on", Net.launch_local_server(_port, ["--continue"]), true)
	var local := Net.local_server_pid
	_pids.append(local)
	await _connect(func() -> bool: return not _rejected.is_empty())
	_check("... and tells its player why it cannot", [_rejected, _welcomed], [["REJECT_SAVE_BROKEN"], []])
	_check("... the file still as it was", FileAccess.get_file_as_string(_path), broken)
	Net.stop_local_server()
	_pids.erase(local)
	_finish()


func _finish() -> void:
	for pid in _pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
	RunSave.remove(_path)
	DirAccess.remove_absolute(Settings.path)
	for log_path: String in _logs:
		if _failed == 0:
			DirAccess.remove_absolute(log_path)
		else:
			print("[test] log: %s" % ProjectSettings.globalize_path(log_path))
	print("[test] run_save_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A server, two bots and this client, all in. `packs_off`: the card packs this client's player joins with.
func _start_match(more: Array, packs_off: Array) -> void:
	_port = Net.find_free_port()
	var args: Array = ["--server", "--no-lobby", "--port=%d" % _port, "--test-boss=0.02", "--test-evacuation=3",
		"--invulnerable", "--max-enemies=15", "--tick-budget=0", "--run-save=%s" % _path, "--quit-after-sec=200"]
	_spawn(args + more, "server")
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_lobby.start_requested.connect(_enter)
	_welcomed.clear()
	await _connect(func() -> bool: return not _welcomed.is_empty())
	_check("connected", _welcomed.is_empty(), false)
	for i in BOTS:
		_spawn(["--connect=127.0.0.1:%d" % _port, "--bot", "--name=Bot%d" % (i + 1), "--quit-after-sec=195"], "bot%d" % i)
	_lobby.send_join("", "", packs_off)
	await _until(func() -> bool: return _world != null and _world.local_player != null, 30.0)


## The server is killed, not asked to stop, and everything that played on it goes.
func _end_match() -> void:
	for pid in _pids:
		OS.kill(pid)
	_pids.clear()
	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_main.remove_child(_lobby)
	_lobby.queue_free()
	await get_tree().create_timer(0.5).timeout


func _enter() -> void:
	if _world:
		return
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


func _stage() -> int:
	var found := RunSave.load_file(_path)
	return found.save.level.stage if found.error == "" else -1


func _same_of(info: Dictionary) -> Array:
	return [int(info.seed), int(info.stage), int(info.cleared), str(info.planet), str(info.mode), info.options]


func _objects() -> Array:
	var out: Array = []
	for o: Dictionary in _world.objects.list.values():
		out.append([o.id, o.kind, (o.pos as Vector3).snappedf(0.05)])
	return out


func _player(pname: String) -> Player:
	for p: Player in _world.players.values():
		if p.player_name == pname:
			return p
	return null


func _items_of(pname: String) -> Dictionary:
	var p := _player(pname)
	return p.items if p else {}


func _names() -> Array:
	var out: Array = _world.players.values().map(func(p: Player) -> String: return p.player_name)
	out.sort()
	return out


func _spawn(args: Array, what: String) -> int:
	var log_path := "user://run_save_net_%d_%d_%s.log" % [OS.get_process_id(), _logs.size(), what]
	_logs.append(log_path)
	var a := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--headless", "--log-file",
		ProjectSettings.globalize_path(log_path), "--"])
	a.append_array(args)
	var pid := OS.create_process(OS.get_executable_path(), a)
	_pids.append(pid)
	return pid


func _log(log_path: String) -> String:
	return FileAccess.get_file_as_string(log_path)


func _connect(done: Callable) -> void:
	for attempt in 60:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if done.call():
				return
		Net.disconnect_from_server()


func _until(done: Callable, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and not done.call():
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
