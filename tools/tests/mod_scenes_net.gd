extends Node
## Over the network, a real server process and this client with a mod of both sides written here: a mode's options on
## the lobby's card, its friendly fire, "lobby.changed" and the host; then in the run a cutscene with a choice and a
## skip, a dialogue's capture of the input, and a pause held by the mod. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_scenes_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0
const MOD := """extends ModBase

var got: Array = []

func _mod_init() -> void:
	api.setting({"id": "rounds", "name_key": "SCENE_NEXT", "type": "number", "min": 1, "max": 9, "step": 1, "default": 3, "server": true})
	api.mode({"id": "duel", "options": ["rounds"], "friendly_fire": true})
	api.on("lobby.changed", func(ctx: Dictionary) -> void:
		for p: Dictionary in ctx.players:
			api.send_to_client(p.peer, "lobby", [ctx.mode, ctx.difficulty, ctx.options, p.host, ctx.players.size()]))
	api.on("scene.choice", func(ctx: Dictionary) -> void:
		api.send_to_client(ctx.player.id, "choice", [ctx.scene, ctx.name, ctx.step, ctx.choice]))
	api.on("scene.ended", func(ctx: Dictionary) -> void:
		for peer: int in ctx.players:
			api.send_to_client(peer, "ended", [ctx.scene, ctx.skipped]))
	api.receive_on_server("do", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var peer: int = ctx.player.id
		var answer: Variant = null
		match ctx.data[0]:
			"set": answer = api.set_setting("rounds", ctx.data[1])
			"play": answer = world.play_scene(ctx.data[1], peer, ctx.data[2])
			"hold": answer = world.set_pause("example", ctx.data[1], "SCENE_NEXT")
			"end": world.finish_run(false)
		api.send_to_client(peer, "done", [ctx.data[0], answer, {
			"ff": world.friendly_fire, "rounds": api.setting_value("rounds"), "host": world.host_peer(),
			"paused": world.paused, "safe": world.ref_invulnerable(ctx.player)}]))
	for name in ["lobby", "choice", "ended", "done"]:
		api.receive_on_client(name, func(ctx: Dictionary) -> void: got.append([name, ctx.data]))
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_scenes_%d" % OS.get_process_id())
var _welcomed: Array = []
var _starts: Array = []
var _mod: ModBase
var _world: World
var _port := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["lobby-countdown"] = "0.2"
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("duel.pck"))
	packer.add_file_from_buffer("res://mods/duel/mod.json", '{"id": "duel", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/duel/main.gd", MOD.to_utf8_buffer())
	packer.flush()
	Mods.load_all("client")
	_run()


func _run() -> void:
	await get_tree().process_frame
	_mod = Mods._instances.back()
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] mod_scenes_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_match() -> void:
	# The RPCs need the same paths as in the game: /root/Main/Lobby and /root/Main/World.
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	lobby.start_requested.connect(func() -> void: _starts.append(true))
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.player_name = "Tester"
	_port = Net.find_free_port()
	_check("the server starts", Net.launch_local_server(_port), true)
	_check("the client joins", await _connect(), true)
	if _welcomed.is_empty():
		return
	lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	var me := multiplayer.get_unique_id()
	await _until(func() -> bool: return lobby.host_peer() == me and _heard("lobby").size() > 0)
	_check("the client knows the host", lobby.host_peer(), me)
	_check("lobby.changed: the players and the host", _heard("lobby").back(), ["story", "normal", {}, true, 1])
	_mod.got.clear()
	lobby.send_settings({"mode": "duel"})
	await _until(func() -> bool: return _heard("lobby").size() > 0)
	_check("... a mode, with its options", _heard("lobby").back(), ["duel", "normal", {"duel.rounds": 3.0}, true, 1])
	ModSettings.set_value("duel.rounds", 5)
	await _until(func() -> bool: return _heard("lobby").back()[2] == {"duel.rounds": 5.0})
	_check("the host changes an option: the server takes it", _heard("lobby").back()[2], {"duel.rounds": 5.0})
	_check("... and says so to the clients", ModSettings.value("duel.rounds"), 5.0)

	lobby.send_ready(true)
	await _until(func() -> bool: return not _starts.is_empty())
	_world = World.new()
	_world.name = "World"
	main.add_child(_world)
	_world.setup_client(_welcomed[0], true)
	await _until(func() -> bool: return _world.local_player != null)
	_check("in the run", _world.local_player != null, true)
	_check("the client still knows the host", _world.host_peer(), me)

	var said: Array = await _do(["set", 7])
	_check("the mod's mode keeps its friendly fire over the lobby's switch", said[1].ff, true)
	_check("api.set_setting on the server", [said[0], said[1].rounds, ModSettings.value("duel.rounds")], [true, 7.0, 7.0])

	await _check_scene()
	await _check_pause(me)


func _check_scene() -> void:
	var steps := [{"camera": {"at": Vector3(0, 30, 10), "look": Vector3.ZERO}, "fov": 50.0, "time": 0.3},
		{"speaker": "NAME", "text": "LINE", "choices": [{"id": "yes", "text": "Y"}, {"id": "no", "text": "N"}]},
		{"text": "BYE"}]
	var said: Array = await _do(["play", steps, {"id": "opening"}])
	var id: int = said[0]
	await _until(func() -> bool: return _world.scenes.player != null)
	var player := _world.scenes.player
	_check("the scene comes to the client", [player != null, player.scene_id == id], [true, true])
	if player == null:
		return
	_check("it takes the input", [InputCapture.holds("move"), InputCapture.holds("look"), InputCapture.holds("actions"),
		InputCapture.holds("cursor")], [true, true, true, true])
	var camera := Camera3D.new()
	add_child(camera)
	var pose := player.pose(camera)
	_check("its camera glides", pose.has("transform"), true)
	await _until(func() -> bool: return player.index == 1)
	pose = player.pose(camera)
	_check("... and arrives", [(pose.transform as Transform3D).origin, pose.fov], [Vector3(0, 30, 10), 50.0])
	camera.free()
	_check("a choice waits for an answer", player.find_child("Choice_no", true, false) != null, true)
	player.advance()
	_check("... which Next does not give", player.index, 1)
	var shielded: Array = await _do(["nothing"])
	_check("the watcher is safe", shielded[1].safe, true)
	player.choose("no")
	await _until(func() -> bool: return _heard("choice").size() > 0)
	_check("the answer reaches the server", _heard("choice"), [[id, "opening", 1, "no"]])
	_check("... and the scene goes on", player.index, 2)
	player.advance()
	await _until(func() -> bool: return _heard("ended").size() > 0)
	_check("watched to the end", _heard("ended"), [[id, false]])
	_check("the screen is gone and the input back", [_world.scenes.player, InputCapture.holds("move")], [null, false])
	shielded = await _do(["nothing"])
	_check("... and the watcher mortal again", shielded[1].safe, false)

	_mod.got.clear()
	said = await _do(["play", [{"text": "A"}, {"text": "B"}], {}])
	await _until(func() -> bool: return _world.scenes.player != null)
	_world.scenes.player.skip()
	await _until(func() -> bool: return _heard("ended").size() > 0)
	_check("skipped by the only watcher", _heard("ended"), [[said[0], true]])
	await _until(func() -> bool: return _world.scenes.player == null)
	_check("... and gone from the screen", _world.scenes.player, null)

	# A scene of this client alone.
	var local: Array = []
	Hooks.on("scene.choice", func(ctx: Dictionary) -> void: local.append([ctx.scene, ctx.choice]))
	var own := _world.play_scene([{"text": "Q", "choices": [{"id": "ok"}]}], null, {"safe": false})
	_world.scenes.player.choose("ok")
	_check("a client's own scene answers on the client", [own < 0, local, _world.scenes.player], [true, [[own, "ok"]], null])


func _check_pause(me: int) -> void:
	_mod.got.clear()
	var said: Array = await _do(["hold", true])
	_check("the mod holds the match", [said[0], said[1].paused, said[1].host], [true, true, me])
	await _until(func() -> bool: return _world.paused and not _world.pause_holds.holds.is_empty())
	_check("the client is told why", [_world.paused, _world.pause_holds.holds], [true, {"example": "SCENE_NEXT"}])
	_check("... with a line for the host to lift it", _world.pause_holds.note(true).contains("example"), true)
	_world.request_pause_toggle()
	await _until(func() -> bool: return not _world.paused)
	_check("the host's pause key lifts it", [_world.paused, _world.pause_holds.holds], [false, {}])

	await _do(["hold", true])
	await _until(func() -> bool: return _world.paused)
	said = await _do(["hold", false])
	await _until(func() -> bool: return not _world.paused)
	_check("the mod lets go", [said[0], _world.paused], [true, false])

	_world.capture_input("menu", {"actions": true})
	await _do(["hold", true])
	await _until(func() -> bool: return _world.paused)
	var ended: Array = await _do(["end"])
	await _until(func() -> bool: return not _world.paused)
	# The bot asks for the next run at once, so the end screen is not looked for here.
	_check("the run's end ends the hold", [ended[1].paused, _world.paused, _world.pause_holds.holds], [false, false, {}])
	_check("... and gives the input back", InputCapture.holds("actions"), false)


## Asks the mod on the server to do `what`; returns [its answer, the server's state].
func _do(what: Array) -> Array:
	var before := _heard("done").size()
	_mod.api.send_to_server("do", what)
	await _until(func() -> bool: return _heard("done").size() > before)
	if _heard("done").size() <= before:
		_check("the server answers %s" % what[0], false, true)
		return [null, {}]
	var last: Array = _heard("done").back()
	return [last[1], last[2]]


func _heard(name: String) -> Array:
	return _mod.got.filter(func(m: Array) -> bool: return m[0] == name).map(func(m: Array) -> Variant: return m[1])


func _connect() -> bool:
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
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
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
