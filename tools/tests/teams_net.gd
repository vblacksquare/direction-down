extends Node
## Teams over the network: a real server process playing tools/tests/mods/example_arena, a bot and this client, on two teams.
## The lobby shows and takes the team, the match shows who is who, a kill of a player counts for the score on the
## client, the fallen come back after a countdown at their own end, the team channel stays with the team, the team is
## kept on reconnect, and the run is won by one team alone. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/teams_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0
const RED := "example_arena_red"
const BLUE := "example_arena_blue"

## Sets the scene and tells what the server knows.
const HELPER := """extends ModBase

var got: Dictionary = {}
var _said: Array = []

func _mod_init() -> void:
	api.on("chat.message", func(ctx: Dictionary) -> void: _said.append([ctx.text, ctx.team]))
	# Nothing hurts anybody unless the test asks.
	api.receive_on_server("kill", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		for peer: int in world.players:
			if (peer == ctx.player.id) == bool(ctx.data[0]):
				var by: Dictionary = ctx.player if not ctx.data[0] else {"kind": "player", "id": _other(world, peer)}
				Combat.deal(world, by, {"kind": "player", "id": peer}, 1e9, "pure", 0.0))
	api.receive_on_server("ask", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		api.send_to_client(ctx.player.id, "answer", [world.teams.of, _said]))
	api.receive_on_client("answer", func(ctx: Dictionary) -> void: got.answer = ctx.data)

func _other(world: World, peer: int) -> int:
	for other: int in world.players:
		if other != peer:
			return other
	return 0
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_teams_%d" % OS.get_process_id())
var _welcomed: Array = []
var _pids: Array = []
var _port := 0
var _main: Node
var _lobby: Lobby
var _world: World
var _chat: Chat


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://teams_net_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["mod-dev"] = "tools/tests/mods/example_arena"
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("helper.pck"))
	packer.add_file_from_buffer("res://mods/helper/mod.json",
		'{"id": "helper", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/helper/main.gd", HELPER.to_utf8_buffer())
	packer.flush()
	Mods.load_all("client")
	_main = Node.new()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)
	_lobby = Lobby.new()
	_main.add_child(_lobby)
	_chat = Chat.new()
	_main.add_child(_chat)
	_run()


func _run() -> void:
	await get_tree().process_frame
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	_lobby.start_requested.connect(_enter)
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	var common := ["--mods-dir=" + _dir, "--mods-cfg=" + _dir.path_join("mods.cfg"), "--mod-dev=tools/tests/mods/example_arena"]
	_spawn(["--server", "--local", "--port=%d" % _port, "--mode=example_arena", "--lobby-countdown=0",
		"--mod-setting=example_arena.score_to_win=3", "--seed=1", "--quit-after-sec=230"] + common)
	_check("connected", await _connect(), true)
	_chat.setup_client()
	_lobby.send_join("", "")
	await _until(func() -> bool: return not _lobby.own_row().is_empty(), 20.0)
	_spawn(["--connect=127.0.0.1:%d" % _port, "--bot", "--name=Bot1", "--quit-after-sec=220"] + common)
	await _check_lobby()
	_lobby.send_ready(true)
	await _until(func() -> bool: return (_world != null and _world.local_player != null and _world.hud != null
		and _world.players.size() == 2 and _world.teams.of.size() == 2), 40.0)
	await _check_match()
	await _check_kills()
	await _check_return()
	await _check_win()
	for pid: int in _pids:
		OS.kill(pid)
	DirAccess.remove_absolute(Settings.path)
	print("[test] teams_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_lobby() -> void:
	await _until(func() -> bool: return _lobby.state.get("members", []).size() == 2, 30.0)
	_check("the lobby shows two on different teams", _teams_of_rows(), [RED, BLUE])
	var own: int = multiplayer.get_unique_id()
	_lobby.send_team(BLUE)
	await _until(func() -> bool: return _lobby.own_row()[5] == BLUE)
	_check("a team is picked in the lobby", [_lobby.own_row()[0], _lobby.own_row()[5]], [own, BLUE])
	_lobby.send_team(RED)
	await _until(func() -> bool: return _lobby.own_row()[5] == RED)
	var screen := LobbyScreen.new()
	_main.add_child(screen)
	screen.show_state(_lobby.state, own)
	await get_tree().process_frame
	var buttons := screen.find_children("Team_*", "Button", true, false)
	_check("the lobby screen offers both teams and marks one's own", buttons.map(
		func(b: Button) -> Array: return [str(b.name), b.button_pressed]), [["Team_" + RED, true], ["Team_" + BLUE, false]])
	screen.queue_free()


func _check_match() -> void:
	var p := _world.local_player
	var bot := _bot()
	_check("the client knows both teams", [_world.team_of(p.peer_id), _world.team_of(bot.peer_id)], [RED, BLUE])
	_check("... and who is hostile to whom", [_world.hostile(_ref(p), _ref(bot)), _world.teams.sees(p.peer_id,
		bot.peer_id)], [true, false])
	await get_tree().create_timer(0.6).timeout
	var tag := Label3D.new()
	TeammateInfo.show_tag(tag, bot)
	_check("a name plate says the team by its mark and name, and no health",
		["■" in tag.text, "СИНИЕ" in tag.text, TeammateInfo.status(bot)], [true, true, ""])
	tag.free()
	var entry := TeamLook.on_map(_world, bot, {})
	_check("the minimap marks them", [entry.team, entry.team_mark, entry.color],
		[BLUE, "square", Content.teams[BLUE].color])
	var score: Dictionary = _world.objectives.list.get("example_arena_score", {})
	_check("the score stands in the HUD", score.get("values"), [0, 0, 3])
	_check("each appears at their own end", [p.position.x < -20.0, bot.position.x > 20.0], [true, true])
	_chat.send("всем")
	# The server's flood limit drops lines that follow too close.
	await get_tree().create_timer(0.6).timeout
	_chat.send("своим", true)
	await _until(func() -> bool: return _chat.lines.filter(func(l: Dictionary) -> bool: return l.kind == "say").size() >= 2)
	var lines := _chat.lines.filter(func(l: Dictionary) -> bool: return l.kind == "say")
	_check("a line for the team says so", lines.map(func(l: Dictionary) -> String: return ChatView.written(l)),
		["%s: всем" % Net.player_name, "[Команде] %s: своим" % Net.player_name])
	Net.send_to_mod(1, "helper", "ask", [])
	var helper: ModBase = null
	for instance: ModBase in Mods._instances:
		if instance.info.id == "helper":
			helper = instance
	await _until(func() -> bool: return helper.got.has("answer"))
	_check("... and the server heard it for the team", helper.got.answer[1], [["всем", ""], ["своим", RED]])


func _check_kills() -> void:
	var p := _world.local_player
	var bot := _bot()
	Net.send_to_mod(1, "helper", "kill", [false])
	await _until(func() -> bool: return not bot.alive)
	await _until(func() -> bool: return _world.objectives.list.example_arena_score.values[0] == 1)
	_check("a kill of a player counts on the client", _world.objectives.list.example_arena_score.values, [1, 0, 3])
	await _until(func() -> bool: return bot.alive, 15.0)
	_check("the fallen come back", bot.alive, true)
	Net.send_to_mod(1, "helper", "kill", [true])
	await _until(func() -> bool: return not p.alive and _world.respawns.countdown > 0.0)
	_check("one's own return is counted down on the screen", [p.alive, _world.respawns.countdown > 3.0,
		_world.respawns.countdown <= 5.0], [false, true, true])
	await _until(func() -> bool: return p.alive, 15.0)
	await get_tree().create_timer(0.5).timeout
	_check("... and is at one's own end", [p.alive, p.position.x < -20.0, _world.run_over], [true, true, false])
	_check("both kills stand", _world.objectives.list.example_arena_score.values, [1, 1, 3])


func _check_return() -> void:
	Net.disconnect_from_server()
	_world.queue_free()
	_world = null
	await get_tree().create_timer(0.5).timeout
	var before := _welcomed.size()
	_check("reconnected", await _connect(before), true)
	_lobby.send_join("", "")
	await _until(func() -> bool: return (_world != null and _world.local_player != null and _world.hud != null
		and _world.players.size() == 2 and _world.teams.of.size() >= 2
		and _world.objectives.list.has("example_arena_score")), 40.0)
	_check("the team is kept for one who comes back, and everybody's told",
		[_world.team_of(_world.local_player.peer_id), _world.team_of(_bot().peer_id)], [RED, BLUE])


func _check_win() -> void:
	for score: int in [2, 3]:
		# The score may be here before the death is: one who only looks alive cannot be killed again, so strike on.
		await _until(func() -> bool:
			if _bot().alive:
				Net.send_to_mod(1, "helper", "kill", [false])
			return _world.objectives.list.example_arena_score.values[0] >= score)
	await _until(func() -> bool: return _world.run_over)
	var summary: Dictionary = _world.run_summary
	_check("the run ends with the winning team", [summary.get("winner_team"), summary.get("won")], [RED, true])
	var screen := RunSummaryScreen.new()
	_main.add_child(screen)
	screen.show_summary(summary)
	await get_tree().process_frame
	var texts: Array = screen.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check("the end screen names it and each player's team", ["ПОБЕДА КОМАНДЫ «КРАСНЫЕ»" in texts,
		"▲ КРАСНЫЕ" in texts, "■ СИНИЕ" in texts], [true, true, true])


# --- Helpers -------------------------------------------------------------------

func _teams_of_rows() -> Array:
	return _lobby.state.get("members", []).map(func(row: Array) -> String: return row[5])


func _bot() -> Player:
	for p: Player in _world.players.values():
		if p != _world.local_player:
			return p
	return null


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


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


func _connect(before: int = 0) -> bool:
	for attempt in 60:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable, seconds := 60.0) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and not done.call():
		await get_tree().create_timer(0.1, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		print("[test] %s: ok" % what)
	else:
		_failed += 1
		print("[test] %s: FAILED, got %s, expected %s" % [what, got, want])
