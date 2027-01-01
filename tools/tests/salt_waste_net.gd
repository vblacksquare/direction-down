extends Node
## The Salt Waste's sealed work and its two plates over the network, against a real local server process with two
## clients on it at once (the second is this same script in a process of its own, `--watch=PORT`), and the host leaving and
## joining again after it has opened. Each must see the plate go down and its light run along the channel, the leaves fall, and the
## pair that rises. Three processes while it runs. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/salt_waste_net.gd

const Seal := preload("res://mods/core/salt_seal.gd")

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
var _watching := false
var _watcher := -1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://salt_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
	_watching = Net.has_arg("watch")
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
	Net.args["no-lobby"] = "true"
	if _watching:
		_port = int(Net.arg("watch"))
		await _watch()
		Net.disconnect_from_server()
	else:
		_port = int(OS.get_environment("PORT")) if OS.has_environment("PORT") else Net.find_free_port()
		await _check_match()
		Net.disconnect_from_server()
		Net.stop_local_server()
		if _watcher > 0 and OS.is_process_running(_watcher):
			OS.kill(_watcher)
		DirAccess.remove_absolute(_note("joined"))
		DirAccess.remove_absolute(_note("seen"))
		print("[test] salt_waste_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


## The first client: the host, whose hero does the standing.
func _check_match() -> void:
	_check("the local server starts", Net.launch_local_server(_port, ["--invulnerable"]), true)
	_check("the host connects", await _connect(), true)
	if _welcomed.is_empty():
		return
	await _join()
	_check("the hero is in", _world != null and _world.local_player != null, true)
	await _say("director off")
	await _say("level salt_waste")
	await _until(func() -> bool: return _shut_and_drawn())
	_check("the client is told of the shut work and its two plates", [_of(Seal.PLATE).size(), _of(Seal.SEAL).size()], [2, 1])
	if _of(Seal.PLATE).size() != 2 or not _shut_and_drawn():
		return
	_watcher = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/tests/run.gd", "--", "res://tools/tests/salt_waste_net.gd", "--watch=%d" % _port])
	await _until(func() -> bool: return FileAccess.file_exists(_note("joined")))
	_check("the second client is in and sees the work shut", FileAccess.file_exists(_note("joined")), true)

	await _stand(_of(Seal.PLATE)[0])
	await _until(func() -> bool: return bool(_of(Seal.PLATE)[0].state.held))
	_check("standing on a plate holds it", bool(_of(Seal.PLATE)[0].state.held), true)
	await _until(func() -> bool: return _channel_fill(0) >= 1.0)
	_check("... and its light runs the whole channel", _channel_fill(0), 1.0)
	_check("... the other channel dark, the work shut", [_channel_fill(1), _of(Seal.SEAL).size()], [0.0, 1])
	_check("the channel is laid with stones", _stones() >= 20, true)
	await _stand(_of(Seal.PLATE)[1])
	await _until(func() -> bool: return not _of(Seal.OPENED).is_empty())
	_check("the second plate while the first is still down opens the work", _of(Seal.OPENED).size(), 1)
	await _until(func() -> bool: return _fallen() == 6 and _pair().size() == 2)
	_check("... the six leaves fall", _fallen(), 6)
	_check("... and the pair rises", _pair(), ["salt_lantern", "salt_warden"])

	await _until(func() -> bool: return FileAccess.file_exists(_note("seen")))
	var seen: Variant = JSON.parse_string(FileAccess.get_file_as_string(_note("seen")))
	_check("the second client saw the same", seen, {"held": true, "ran": true, "leaves": 6.0,
		"pair": ["salt_lantern", "salt_warden"], "open": true})

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()
	await get_tree().create_timer(1.0).timeout
	_check("back", await _connect(), true)
	await _join()
	await _until(func() -> bool: return not _of(Seal.OPENED).is_empty() and _fallen() == 6 and _pair().size() == 2 \
		and _channel_fill(0) >= 1.0 and _channel_fill(1) >= 1.0)
	_check("one who joins again later finds it open: no shut work, the leaves down, both channels lit, the pair about",
		[_of(Seal.SEAL).size(), _fallen(), _channel_fill(0), _channel_fill(1), _pair()],
		[0, 6, 1.0, 1.0, ["salt_lantern", "salt_warden"]])


## The second client: stands where it spawned and writes down what it is shown.
func _watch() -> void:
	if not await _connect():
		return
	await _join()
	await _until(func() -> bool: return _shut_and_drawn())
	if not _shut_and_drawn():
		return
	_write("joined", "1")
	var held := false
	var ran := false
	for i in 2400:
		if _of(Seal.PLATE).size() == 2:
			held = held or bool(_of(Seal.PLATE)[0].state.held)
			ran = ran or _channel_fill(0) >= 1.0
		if not _of(Seal.OPENED).is_empty() and _fallen() == 6 and _pair().size() == 2:
			break
		await get_tree().create_timer(0.05, true, false, true).timeout
	_write("seen", JSON.stringify({"held": held, "ran": ran, "leaves": _fallen(), "pair": _pair(),
		"open": not _of(Seal.OPENED).is_empty()}))
	# Stays until the first client is done with it, so the server has two while the plates are stood on.
	await get_tree().create_timer(3.0).timeout


func _note(what: String) -> String:
	return "user://salt_net_%d_%s" % [_port, what]


## Whole or not at all: written aside and moved into place.
func _write(what: String, text: String) -> void:
	var file := FileAccess.open(_note(what) + ".part", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute(_note(what) + ".part", _note(what))


## The entities of one kind this client knows of, the oldest first.
func _of(def: String) -> Array:
	if _world == null or _world.entities == null:
		return []
	var out: Array = _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == def)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	return out


## The work's own node on this screen, shut or open.
func _work() -> Node:
	for def: String in [Seal.OPENED, Seal.SEAL]:
		for e: Dictionary in _of(def):
			# The entity's node holds what the mod's view made.
			var node: Node = e.get("node")
			if node != null and node.get_child_count() > 0:
				return node.get_child(0)
	return null


func _shut_and_drawn() -> bool:
	return _world != null and _world.local_player != null and _of(Seal.PLATE).size() == 2 and _of(Seal.SEAL).size() == 1 \
		and _work() != null and (_work().get("_plates") as Array).size() == 2


## How far the light has run along the channel of the first or second plate, 0 to 1.
func _channel_fill(which: int) -> float:
	var work := _work()
	var plates: Array = work.get("_plates") if work else []
	return float(plates[which].shown) if which < plates.size() else -1.0


## Lengths of channel stone laid under this client's work.
func _stones() -> int:
	var work := _work()
	if work == null:
		return 0
	return work.get_children().filter(func(n: Node) -> bool: return n.scene_file_path.get_file().begins_with("channel_")).size()


## Leaves lying open.
func _fallen() -> int:
	var work := _work()
	var leaves: Array = work.get("_hinges") if work else []
	return leaves.filter(func(leaf: Node3D) -> bool: return leaf.rotation.x > 1.3).size()


## Which of the sealed pair this client is shown.
func _pair() -> Array:
	var out: Array = []
	if _world == null or _world.enemy_view == null:
		return out
	var types := EnemyWorld.type_table()
	for slot: int in _world.enemy_view.cur:
		var id: String = types[int(_world.enemy_view.cur[slot][1])].id
		if id in Seal.PAIR and not id in out:
			out.append(id)
	out.sort()
	return out


## Puts the host's hero on a plate.
func _stand(plate: Dictionary) -> void:
	var at: Vector3 = plate.position
	await _say("eval world.players.values()[0].teleport(Vector3(%f, %f, %f))" % [at.x, at.y + 0.3, at.z])


func _join() -> void:
	_lobby.send_join("", "" if _watching else Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null)


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > before)
	var answer: Array = _said.back() if _said.size() > before else ["", true]
	if answer[1]:
		_check("command '%s'" % line, answer[0], "")
	return answer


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
	# Time, not tries: the level takes long to build on a busy machine.
	for i in 1200:
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
