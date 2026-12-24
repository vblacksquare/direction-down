extends Node
## A journey over the network: a server process, two bots and this process as a client with a picture that plays by
## itself (--autoplay) go through three planets. On each arrival the client must have nothing of the last one left, and
## its objects must not pile up. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/journey_net.gd

const STAGES := 3
const BOTS := 2
## For run.gd: longer than the servers and bots are given.
const TIME_LIMIT := 300.0

var _failed := 0
var _welcomed: Array = []
var _main: Node
var _lobby: Lobby
var _world: World
var _port := 0
var _pids: Array[int] = []
## What was left on the client as each new level was built, and its handlers then.
var _arrivals: Array = []
var _server_stage := 0
## Times this client was aboard the ship between two planets.
var _flights := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://journey_net_test_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("client.level_changed", _on_arrival)
	Hooks.on("flight.look", func(_ctx: Dictionary) -> void: _flights += 1)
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
	Net.args["autoplay"] = "true"
	_port = Net.find_free_port()
	# One planet with its boss, the way off and the flight takes about 31 seconds on a quiet machine: the limits here
	# leave twice that, for one that runs other tests besides.
	# Long enough for every bot to get aboard, through the Keeper's flood too: this client's own press in the zone is a
	# vote to fly home, and left alone aboard it would end the run.
	_spawn(["--server", "--local", "--no-lobby", "--port=%d" % _port, "--test-boss=0.02", "--test-evacuation=7",
		"--invulnerable", "--max-enemies=15", "--tick-budget=0", "--seed=1", "--quit-after-sec=260"])
	_check("connected", await _connect(), true)
	for i in BOTS:
		_spawn(["--connect=127.0.0.1:%d" % _port, "--bot", "--name=Bot%d" % (i + 1), "--quit-after-sec=255"])
	_lobby.send_join("", "")
	await _until(func() -> bool: return _world != null and _world.local_player != null, 30.0)
	_check("in the first planet", _world.level_info().get("stage"), 0)
	await _until(func() -> bool: return _arrivals.size() >= STAGES, 230.0)
	_check("three planets on", _arrivals.size(), STAGES)
	_check("... each by way of the ship", _flights >= STAGES, true)
	for i in _arrivals.size():
		var at: Dictionary = _arrivals[i]
		_check("planet %d: nothing flies, casts or stands over from the last" % (i + 2), at.left,
			{"enemies": 0, "shots": 0, "thrown": 0, "beams": 0, "old boss": false, "way off": "none", "aboard": false})
		_check("... the stage and the planets cleared come with it", [at.stage, at.cleared], [i + 1, i + 1])
	if _arrivals.size() == STAGES:
		_check("handlers do not pile up", _arrivals[STAGES - 1].hooks, _arrivals[0].hooks)
		var nodes: Array = _arrivals.map(func(a: Dictionary) -> int: return a.nodes)
		_check("nodes do not pile up (%s)" % [nodes], nodes[STAGES - 1] < nodes[0] * 1.3 + 100, true)
		await _until(_crew_here, 10.0)
		_check("the whole crew is here", _crew_here(), true)
	for pid in _pids:
		OS.kill(pid)
	print("[test] journey_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


func _crew_here() -> bool:
	return _world.players.size() == BOTS + 1 and _world.players.values().all(func(p: Player) -> bool: return p.alive)


func _on_arrival(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var handlers := {}
	for event: String in Hooks._handlers:
		handlers[event] = (Hooks._handlers[event] as Array).size()
	_arrivals.append({"stage": ctx.stage, "cleared": world.level_info().cleared, "hooks": handlers,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"left": {"enemies": world.enemy_view.cur.size(), "shots": world.projectile_view._flying.size(),
			"thrown": world.thrown_view._weapons.size(), "beams": world.beam_view._beams.size(),
			# The test boss of the new planet may be on its way already; the last one is neither dead nor fighting here.
			"old boss": world.boss_view.state.stage in ["dead", "fight"],
			"way off": world.evacuation_view.state.stage, "aboard": world.in_flight()}})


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
