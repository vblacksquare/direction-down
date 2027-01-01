extends Node
## The wandering lights of the Warm Mire in a live match: a real server process, this client and a bot, and a second bot
## who joins after a false light has moved. Each is asked where it sees every light: all have the same lights with the
## same states, so by the run's clock at the same places. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warm_mire_net.gd

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 300.0
const Kit := preload("res://tools/tests/lib/mod_kit.gd")
const Lights := preload("res://mods/core/warm_mire_lights.gd")

## Brings the mire, and asks every side where it sees the lights.
const HELPER := """extends ModBase

var seen: Dictionary = {}
var back: Variant = null

func _mod_init() -> void:
	api.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = "warm_mire"
		ctx.seed = 25)
	api.receive_on_server("look", func(ctx: Dictionary) -> void:
		seen = {0: _lights(ctx.world)}
		api.send_to_all("look"))
	api.receive_on_client("look", func(ctx: Dictionary) -> void:
		if ctx.world:
			api.send_to_server("saw", _lights(ctx.world)))
	api.receive_on_server("saw", func(ctx: Dictionary) -> void: seen[ctx.player.id] = ctx.data)
	api.receive_on_server("tell", func(ctx: Dictionary) -> void: api.send_to_client(ctx.player.id, "told", seen))
	api.receive_on_client("told", func(ctx: Dictionary) -> void: back = ctx.data)

func _lights(world: World) -> Array:
	var out: Array = []
	var ids: Array = world.entities.list.keys()
	ids.sort()
	for id: int in ids:
		var e: Dictionary = world.entities.list[id]
		if e.def == "mire_wisp":
			out.append([id, e.state])
	return [world.run_time, out]
"""

var _kit := Kit.new()
var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _pids: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://warm_mire_net_%d.cfg" % OS.get_process_id())
	InputSetup.apply()
	# The server and the bots are given the same mods.
	var mods: String = _kit.pack("mods", [_kit.source("mire_look", {}, {"main.gd": HELPER})])
	Net.args["mods-dir"] = mods
	Net.args["mods-cfg"] = mods.path_join("mods.cfg")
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
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	Net.args["no-lobby"] = "true"
	_check("the local server starts", Net.launch_local_server(_port, ["--invulnerable"]), true)
	_check("the host connects", await _connect(), true)
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(func() -> bool: return _world != null and _world.local_player != null and _world.hud != null)
	_check("the hero is in the mire", _world != null and _world.level_info().get("planet") == "warm_mire", true)
	await _say("director off")
	_bot("Early")
	await _until(func() -> bool: return _world.players.size() == 2)
	await _wait(2.0)

	var seen: Dictionary = await _ask(3)
	_compare("at the start", seen)
	var lights: Array = seen.get(0, [0.0, []])[1]
	_check("six lights, three of them honest", [lights.size(), lights.filter(func(l: Array) -> bool:
		return l[1].honest).size()], [6, 3])
	var views := 0
	for e: Dictionary in _world.entities.list.values():
		if e.def == "mire_wisp" and e.has("node"):
			views += 1
	_check("this client draws all of them", views, 6)

	# To a false light: it moves for whoever comes, and every side is told.
	var false_light: Array = lights.filter(func(l: Array) -> bool: return not l[1].honest)[0]
	var start: Vector3 = false_light[1].path[0]
	await _say("eval world.players[%d].teleport(Vector3(%f, %f, %f))" % [multiplayer.get_unique_id(), start.x + 3.0,
		start.y + 1.0, start.z])
	await _wait(3.0)
	seen = await _ask(3)
	_compare("after a false light was woken", seen)
	_check("... it has set out", _state_of(seen.get(0), false_light[0]).get("going"), true)

	_bot("Late")
	await _until(func() -> bool: return _world.players.size() == 3)
	await _wait(3.0)
	seen = await _ask(4)
	_compare("with one who joined late", seen)

	for pid: int in _pids:
		OS.kill(pid)
	Net.disconnect_from_server()
	if _world:
		_main.remove_child(_world)
		_world.queue_free()
	_console.left_match()
	Net.stop_local_server()
	_failed += _kit.failed
	_kit.clean()
	print("[test] warm_mire_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


## Every side's lights, once `sides` of them have answered: {peer (0: the server): [run time, [[id, state]]]}.
func _ask(sides: int) -> Dictionary:
	var helper: ModBase = Mods._instances.filter(func(m: ModBase) -> bool: return m.info.id == "mire_look")[0]
	var until := Time.get_ticks_msec() + 30000
	helper.api.send_to_server("look")
	while Time.get_ticks_msec() < until:
		helper.back = null
		await _wait(0.5)
		helper.api.send_to_server("tell")
		await _wait(0.5)
		if helper.back != null and (helper.back as Dictionary).size() >= sides:
			return helper.back
	return helper.back if helper.back != null else {}


## The same lights in the same states, so at the same place at any moment; and clocks close enough that what is seen now
## is the same too.
func _compare(when: String, seen: Dictionary) -> void:
	var there: Array = seen.get(0, [0.0, []])
	var states := str(there[1])
	var clock: float = there[0]
	for peer: int in seen:
		if peer == 0:
			continue
		var here: Array = seen[peer]
		var who := "this client" if peer == multiplayer.get_unique_id() else "bot %d" % peer
		_check("%s: %s has the server's lights" % [when, who], str(here[1]), states)
		var apart := 0.0
		for i in mini(here[1].size(), there[1].size()):
			apart = maxf(apart, (Lights.where(here[1][i][1], here[0]).at as Vector3).distance_to(
				Lights.where(there[1][i][1], here[0]).at))
		var late: float = absf(float(here[0]) - clock)
		print("       %s, %s: clock %.2f s apart, lights %.2f m apart at its own moment" % [when, who, late, apart])
		_check("%s: %s sees them where the server does" % [when, who], apart < 0.05 and late < 1.5, true)


func _state_of(side: Variant, id: int) -> Dictionary:
	if side == null:
		return {}
	for light: Array in side[1]:
		if light[0] == id:
			return light[1]
	return {}


func _bot(bot_name: String) -> void:
	var a := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--headless", "--",
		"--connect=127.0.0.1:%d" % _port, "--bot", "--name=" + bot_name, "--quit-after-sec=250",
		"--mods-dir=" + str(Net.args["mods-dir"]), "--mods-cfg=" + str(Net.args["mods-cfg"])])
	_pids.append(OS.create_process(OS.get_executable_path(), a))


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


func _connect() -> bool:
	var before := _welcomed.size()
	for attempt in 60:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


func _say(line: String) -> Array:
	var had := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > had, 30.0)
	var answer: Array = _said.back() if _said.size() > had else ["", true]
	if answer[1]:
		print("       console: %s -> %s" % [line.left(60), answer[0]])
	return answer


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(done: Callable, seconds := 90.0) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _check(name: String, got: Variant, expected: Variant) -> void:
	if got == expected:
		print("  ok   ", name)
	else:
		_failed += 1
		print("  FAIL %s: expected %s, got %s" % [name, expected, got])
