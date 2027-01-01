extends Node
## The third sowing of the Barren Fields over the network, against a real local server process: the client is told of
## the sown fields and their stores and draws the rows, running among them with the keys wakes a field there and here,
## and one who joins afterwards finds it lying. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/barren_fields_net.gd

const Sowing := preload("res://mods/core/barren_fields_sowing.gd")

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
	Settings.load_file("user://barren_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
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
	_port = Net.find_free_port()
	Net.args["no-lobby"] = "true"
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	DirAccess.remove_absolute(Settings.path)
	print("[test] barren_fields_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_match() -> void:
	_check("the local server starts", Net.launch_local_server(_port, ["--invulnerable"]), true)
	_check("the host connects", await _connect(), true)
	if _welcomed.is_empty():
		return
	await _join()
	_check("the hero is in", _world != null and _world.local_player != null, true)
	await _say("director off")
	await _say("level barren_fields")
	await _until(func() -> bool: return _fields().size() == 4 and _stores() == 4 and _world.local_player != null)
	_check("the client is told of four sown fields and their stores", [_fields().size(), _stores()], [4, 4])
	if _fields().size() != 4:
		return
	var sown: Array = _world.level.layout.notes.get("bf_sown", [])
	_check("... and has made the same level: their places are in it", sown.size(), 4)
	await _until(func() -> bool: return _planted() == 4)
	_check("every field has its rows drawn", _planted(), 4)

	var field: Dictionary = sown[0]
	var axis: int = field.axis
	var start: Vector2 = field.store
	start[1 - axis] += 3.0 * Sowing.ROW
	start[axis] -= 8.0
	var height := _world.level.height_at(start.x, start.y)
	await _say("eval world.players.values()[0].teleport(Vector3(%f, %f, %f))" % [start.x, height + 0.3, start.y])
	await _until(func() -> bool: return Vector2(_world.local_player.position.x, _world.local_player.position.z).distance_to(start) < 1.0)
	_check("standing among the rows wakes nothing", float(_fields()[0].state.woke) < 0.0, true)
	# The keys count while the sheet is open, with no mouse to capture. The HUD would close it again.
	_world.hud.set_process(false)
	_world.local_player.sheet_open = true
	var before := await _hostiles()
	# Looking along the rows, and running.
	_world.local_player.yaw = -PI * 0.5 if axis == 0 else PI
	Input.action_press("move_forward")
	await _until(func() -> bool: return float(_fields()[0].state.woke) >= 0.0)
	Input.action_release("move_forward")
	_check("running along them wakes the field, and the client hears of it", float(_fields()[0].state.woke) >= 0.0, true)
	await _until(func() -> bool: return float(_fields()[0].node.get_child(0).get("_slump")) >= 1.0)
	_check("... and lays its rows down", float(_fields()[0].node.get_child(0).get("_slump")), 1.0)
	# The pack rises a moment later; only the server can be asked how many are out.
	await get_tree().create_timer(2.0).timeout
	var risen := await _hostiles() - before
	_check("... and a pack is out, of five or more (%d)" % risen, risen >= 5, true)

	Net.disconnect_from_server()
	_main.remove_child(_world)
	_world.queue_free()
	_world = null
	_console.left_match()
	await get_tree().create_timer(1.0).timeout
	_check("back", await _connect(), true)
	await _join()
	await _until(func() -> bool: return _fields().size() == 4 and _stores() == 4 and _planted() == 4)
	_check("one who joins late has the fields, the stores and the rows", [_fields().size(), _stores(), _planted()], [4, 4, 4])
	if _fields().size() == 4:
		_check("... and finds the woken one lying", [float(_fields()[0].state.woke) >= 0.0,
			float(_fields()[0].node.get_child(0).get("_slump"))], [true, 1.0])
		_check("... the others standing", float(_fields()[1].node.get_child(0).get("_slump")), 0.0)


## The sown fields this client knows of, the first one first.
func _fields() -> Array:
	if _world == null or _world.entities == null:
		return []
	var out: Array = _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == Sowing.FIELD)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.state.i) < int(b.state.i))
	return out


func _stores() -> int:
	if _world == null or _world.objects == null:
		return 0
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == Sowing.STORE).size()


func _hostiles() -> int:
	var answer: Array = await _say("eval world.enemies.hostile_count()")
	var digits := RegEx.create_from_string("\\d+").search_all(str(answer[0]))
	return int(digits[-1].get_string()) if not digits.is_empty() else -1


## How many fields have stalks on this screen.
func _planted() -> int:
	var count := 0
	for e: Dictionary in _fields():
		var node: Node = e.get("node")
		if node != null and not node.find_children("*", "MultiMeshInstance3D", true, false).is_empty():
			count += 1
	return count


func _join() -> void:
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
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
