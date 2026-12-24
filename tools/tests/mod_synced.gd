extends Node
## A synced state of a mod (api.synced) between a real server process and this client: defaults and changes arrive, a
## player who joins gets all of it, so does everybody after a level change, tables of players, the signal, limits, and
## that a client cannot write. The mod is a pack written here and loaded by both. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_synced.gd

const MOD := """extends ModBase

var state: SyncedState
var told: Array = []

func _mod_init() -> void:
	state = api.synced("hud", {"goal": 100, "open": false})
	state.changed.connect(func(key: String, value: Variant, player: int) -> void: told.append([key, value, player]))
	api.receive_on_server("do", _do)


func _do(ctx: Dictionary) -> void:
	var peer: int = ctx.player.id
	match ctx.data:
		"set":
			state.set_value("score", 5)
			state.set_value("score", 7)
			state.set_value("own", [peer], peer)
			state.set_value("open", true)
		"same":
			state.set_value("score", 7)
		"erase":
			state.erase("open")
			state.clear(peer)
		"many":
			for i in 40:
				state.set_value("big%d" % i, "x".repeat(1000))
		"level":
			ctx.world.stages.info.n += 1
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_synced_%d" % OS.get_process_id())
var _welcomed: Array = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["no-lobby"] = "true"
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("board.pck"))
	packer.add_file_from_buffer("res://mods/board/mod.json", '{"id": "board", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/board/main.gd", MOD.to_utf8_buffer())
	packer.flush()
	Mods.load_all("client")
	_run()


func _run() -> void:
	await get_tree().process_frame
	_check_server_side()
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_synced: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Who is sent what, without a network.
func _check_server_side() -> void:
	Mods.side = "server"
	var a := ModSynced.of("t", "a", {"n": 1})
	_check("the same name is the same state", ModSynced.of("t", "a", {"n": 2, "m": 3}) == a, true)
	_check("defaults fill what is missing only", a.values(), {"n": 1, "m": 3})
	var sent: Array = []
	var send := func(peer: int, data: Dictionary) -> void: sent.append([peer, data])
	ModSynced.flush([1], 0, send)
	_check("who is new gets all of it", [sent.size(), sent[0][1].reset,
		sent[0][1].set.filter(func(e: Array) -> bool: return e[0] == "t/a").size()], [1, true, 2])
	sent.clear()
	ModSynced.flush([1], 0, send)
	_check("nothing changed, nothing sent", sent, [])
	a.set_value("n", 2)
	a.set_value("n", 3)
	a.set_value("m", 3)
	ModSynced.flush([1, 2], 0, send)
	_check("changes of a tick go once, and a newcomer gets all", [sent.filter(func(s: Array) -> bool: return s[0] == 1),
		sent.filter(func(s: Array) -> bool: return s[0] == 2).map(func(s: Array) -> bool: return s[1].reset)],
		[[[1, {"reset": false, "more": false, "set": [["t/a", 0, "n", 3]]}]], [true]])
	sent.clear()
	ModSynced.flush([1, 2], 1, send)
	_check("after a level change everybody gets all", sent.map(func(s: Array) -> Array: return [s[0], s[1].reset]),
		[[1, true], [2, true]])

	var list := [1]
	a.set_value("list", list)
	list.append(2)
	a.value("list").append(3)
	_check("values are copies", a.value("list"), [1])
	_check("objects are refused", [a.set_value("o", self), a.set_value("o", {"c": Callable()})], [false, false])
	_check("a value too big is refused", a.set_value("b", "x".repeat(ModSynced.MAX_VALUE)), false)
	var fit := 0
	for i in 100:
		if a.set_value("fill%d" % i, "x".repeat(4000)):
			fit += 1
	_check("a state has a most", fit >= 15 and fit <= 16, true)
	sent.clear()
	ModSynced.flush([1], 2, send)
	_check("much is sent in messages that fit", [sent.size() > 3, sent.all(
		func(s: Array) -> bool: return var_to_bytes(s[1]).size() <= ModMessages.MAX_BYTES),
		sent.map(func(s: Array) -> bool: return s[1].more).count(false), sent.back()[1].more], [true, true, 1, false])
	a.clear()
	_check("clear empties it", [a.values(), a.set_value("b", "x".repeat(4000))], [{}, true])
	var many := 0
	for i in ModSynced.MAX_STATES + 3:
		ModSynced.of("greedy", str(i), {"x": 1})
	for id: String in ModSynced.states:
		if id.begins_with("greedy/"):
			many += 1
	_check("a mod has a most of states", many, ModSynced.MAX_STATES)
	for id: String in ModSynced.states.keys():
		if not id.begins_with("board/"):
			ModSynced.states.erase(id)
	Mods.side = "client"


func _check_match() -> void:
	var mod: ModBase = Mods._instances.back()
	var state: SyncedState = mod.state
	_check("a client has the defaults before anything", state.values(), {"goal": 100, "open": false})
	_check("a client cannot write", [state.set_value("goal", 1), state.value("goal")], [false, 100])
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
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	mod.told.clear()
	world.setup_client(_welcomed[0], true)
	var me := multiplayer.get_unique_id()

	mod.api.send_to_server("do", "set")
	await _until(func() -> bool: return state.value("score") != null and state.value("open", false))
	_check("changes arrive", [state.values(), state.values(me), state.players()],
		[{"goal": 100, "open": true, "score": 7}, {"own": [me]}, [me]])
	_check("... each said once, with the last value", mod.told.filter(func(t: Array) -> bool: return t[0] == "score"),
		[["score", 7, 0]])
	_check("... a player's too", mod.told.has(["own", [me], me]), true)

	mod.told.clear()
	mod.api.send_to_server("do", "same")
	mod.api.send_to_server("do", "erase")
	await _until(func() -> bool: return not state.values().has("open") and state.players().is_empty())
	_check("keys and tables go", [state.values(), state.players()], [{"goal": 100, "score": 7}, []])
	_check("... and are said as null, the unchanged not at all",
		mod.told, [["open", null, 0], ["own", null, me]])

	mod.api.send_to_server("do", "many")
	await _until(func() -> bool: return state.values().size() >= 42)
	_check("much arrives whole", state.values().size(), 42)

	# A level change on the server: all of it again, and only what differs is said.
	state._put("stale", 1, 0)
	mod.told.clear()
	mod.api.send_to_server("do", "level")
	await _until(func() -> bool: return state.value("stale") == null)
	_check("after a level change the copy is made whole", [state.values().size(), mod.told], [42, [["stale", null, 0]]])

	# Left the match: nothing of the server stays.
	main.remove_child(world)
	world.free()
	await _until(func() -> bool: return state.values().is_empty())
	_check("leaving the match forgets it", state.values(), {})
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
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, str(got).left(400), str(want).left(400)])
	if not ok:
		_failed += 1
