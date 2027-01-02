extends Node
## What a client is shown of the Holder (mods/core/threshold_holder_fx.gd, threshold_holder_chain.gd), with a server
## process of its own, a bot and this process as a client with a picture: who comes in the middle of the fight has its
## chain; its death plays for who saw it alive, also when word of the killing blow is lost; who comes after it finds
## the stone as it was left; the level after a death has nothing of it, and the Holder of a later station has its
## chain whole again. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threshold_holder_net.gd

## For run.gd: a server, a bot, three joins and three level builds, on a machine that runs other tests besides.
const TIME_LIMIT := 280.0
const HOLDER := "threshold_holder"
const HolderFx := preload("res://mods/core/threshold_holder_fx.gd")

var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0
var _bot := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://holder_net_test_%d.cfg" % OS.get_process_id())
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
	Net.args["no-lobby"] = "true"
	Net.args["start-planet"] = "threshold"
	if await _begin():
		await _fight()
	_stop()
	DirAccess.remove_absolute(Settings.path)
	get_tree().quit(1 if _failed > 0 else 0)


func _begin() -> bool:
	_port = int(OS.get_environment("PORT"))
	if _port <= 0:
		_port = 28660
	Net.player_name = "Host"
	_check("server", Net.launch_local_server(_port,
		["--test-boss=0.02", "--seed=1", "--max-enemies=15", "--invulnerable", "--quit-after-sec=270"]), true)
	_check("connects", await _connect(), true)
	await _join()
	await _say("director off")
	await _say("eval me.set(\"god\", true)")
	return _world != null and _world.local_player != null


func _fight() -> void:
	await _until(_fighting, 40.0)
	await _until(func() -> bool: return _chain_shown(), 10.0)
	_check("in the fight its chain hangs over the edge", _chain_shown(), true)
	# A bot keeps the server going while this player leaves it and comes back.
	_bot = OS.create_process(OS.get_executable_path(), PackedStringArray(["--path",
		ProjectSettings.globalize_path("res://"), "--headless", "--audio-driver", "Dummy", "--",
		"--connect=127.0.0.1:%d" % _port, "--bot", "--name=Keep", "--quit-after-sec=250"]))
	await _until(func() -> bool: return _world.players.size() == 2, 40.0)
	await _say("eval world.spectators.set(\"late_join_grace\", 100000.0)")
	# It is not to die before it is time.
	await _say("dial player_damage 0")

	print("-- who comes in the middle of the fight")
	await _rejoin("Second")
	await _until(_fighting, 30.0)
	await _wait(1.5)
	_check("... has its chain too", _chain_shown(), true)

	print("-- it dies, and word of the killing blow never comes")
	var def: EnemyDef = Content.enemies[HOLDER]
	var death_view := def.death_view
	def.death_view = Callable()
	await _say("boss kill")
	await _until(func() -> bool: return not _remnants().is_empty(), 5.0)
	await _wait(0.8)
	_check("its death plays all the same: one body, going down", [_remnants().size(), _playing()], [1, true])
	_check("... with its chain still on its hand", [_chain_shown(), _run_out() < 1.0], [true, true])
	await _wait(2.4)
	_check("... the knees come down and then the chain runs out", [_beat() >= 2, _run_out() > 8.0], [true, true])
	await _wait(5.0)
	_check("... and it ends as stone, the chain gone", [_beat(), _chain_shown()], [100, false])
	def.death_view = death_view

	print("-- who comes after it has died")
	await _rejoin("Third")
	await _wait(2.0)
	_check("... finds the stone as it was left: nothing plays", [_remnants().size(), _beat(), _playing()], [1, 100, false])
	_check("... and no chain", _chain_shown(), false)

	# A second run of it: another station in the same match.
	print("-- the station again")
	await _station(3)
	if _world.boss_view.state.stage == "idle":
		await _say("boss start")
	await _until(_fighting, 40.0)
	await _wait(1.5)
	_check("... and its chain is whole while it fights", [_chain_shown(), _run_out()], [true, 0.0])
	await _say("boss kill")
	await _wait(1.5)
	_check("told of the blow and the mark both, it dies once", [_remnants().size(), _playing()], [1, true])
	await _wait(2.4)
	_check("... and its chain runs out", _run_out() > 8.0, true)

	# The same client goes on: what was left of it stays behind.
	print("-- the next level")
	await _go({"planet": "", "stage": 1, "seed": 5})
	_check("has nothing of it", [_remnants().size(), _chain_shown()], [0, false])
	# Else the next Holder would have none while it sleeps and wakes: the chain would still hang from the dead one.
	_check("... and its chain has forgotten the dead one", [_run_out(), _chain_of_dead()], [0.0, false])
	print("-- and the station once more")
	await _station(4)


## To the station, where it sleeps with its chain whole.
func _station(seed_of_it: int) -> void:
	await _go({"planet": "threshold", "stage": 5, "seed": seed_of_it})
	await _until(func() -> bool: return _chain_shown(), 10.0)
	_check("its chain hangs whole while it sleeps", [_chain_shown(), _run_out()], [true, 0.0])


func _fighting() -> bool:
	return _world != null and _world.boss_view != null and _world.boss_view.state.stage == "fight"


func _chain() -> Node3D:
	return _world.fx_root().get_node_or_null("HolderChain") as Node3D


func _chain_shown() -> bool:
	return _chain() != null and _chain().visible


## Metres of the chain that have run out from its hand.
func _run_out() -> float:
	return float(_chain().get("_gone")) if _chain() != null else 0.0


## Whether the chain still hangs from a Holder that has died.
func _chain_of_dead() -> bool:
	return _chain() != null and not (_chain().get("_fallen") as Array).is_empty()


func _remnants() -> Array:
	return _world.fx_root().get_children().filter(
		func(node: Node) -> bool: return node is HolderFx.Remnant and not node.is_queued_for_deletion())


func _beat() -> int:
	return -1 if _remnants().is_empty() else int(_remnants()[0].get("_done"))


func _playing() -> bool:
	if _remnants().is_empty():
		return false
	var time := float(_remnants()[0].get("_time"))
	return time > 0.0 and time < HolderFx.Remnant.LONG


## Off to another level, and till its picture is there.
func _go(wanted: Dictionary) -> void:
	var was := int(_world.level_info().get("n", 0))
	await _say("eval world.stages.request(%s)" % JSON.stringify(wanted))
	await _until(func() -> bool: return int(_world.level_info().get("n", 0)) > was and not _world.loading_level, 60.0)
	await _wait(2.0)


func _rejoin(as_name: String) -> void:
	await _leave()
	Net.player_name = as_name
	_check("%s connects" % as_name, await _connect(), true)
	await _join()
	if _world.paused:
		_console.submit("resume")
		await _until(func() -> bool: return not _world.paused, 10.0)


func _join() -> void:
	_lobby.send_join("", Net.host_secret_for("127.0.0.1:%d" % _port))
	await _until(_here, 40.0)


## The client's world is built and its hero is in it.
func _here() -> bool:
	return _world != null and _world.local_player != null and _world.hud != null and _world.evacuation_view != null


func _enter() -> void:
	_world = World.new()
	_world.name = "World"
	_main.add_child(_world)
	var info: Dictionary = _welcomed.back()
	info["level"] = _lobby.level_info
	_world.setup_client(info, false)


## Off the server, which goes on.
func _leave() -> void:
	Net.disconnect_from_server()
	if _world:
		_main.remove_child(_world)
		_world.queue_free()
		_world = null
	_console.left_match()
	await _wait(1.5)


func _stop() -> void:
	if _bot > 0:
		OS.kill(_bot)
	Net.disconnect_from_server()
	Net.stop_local_server()


## Sends a command and returns the answer.
func _say(line: String) -> Array:
	var before := _said.size()
	_console.submit(line)
	await _until(func() -> bool: return _said.size() > before, 15.0)
	var answer: Array = _said.back() if _said.size() > before else ["no answer", true]
	if answer[1]:
		_check("command '%s'" % line, answer[0], "")
	return answer


func _connect() -> bool:
	var before := _welcomed.size()
	for attempt in 40:
		if Net.connect_to("127.0.0.1", _port) != OK:
			continue
		for i in 20:
			await _wait(0.1)
			if _welcomed.size() > before:
				return true
		Net.disconnect_from_server()
	return false


## Real seconds: a paused game alone stops the engine's clock, and its timers with it.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and not done.call():
		await _wait(0.05)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
