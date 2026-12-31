extends Node
## The end of the chapter over the network: a local server process, two bots and this process as a client with a
## picture. The boss falls and the countdown to the dock starts by itself; this player takes the boss point's place, one
## bot runs aboard, the other is swallowed. A pause holds the countdown, one who joins late and one who comes back in the
## middle of it see it as it is, and the run ends in the relief. A second run, alone and aboard, ends in the last order.
## The way off is the one the chapter's boss asks for, on the game's own station. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chapter_end_net.gd

## For run.gd: two servers, bots and two countdowns, on a machine that runs other tests besides.
const TIME_LIMIT := 420.0
const HOLDER := "threshold_holder"

var _failed := 0
var _welcomed: Array = []
var _said: Array = []
var _main: Node
var _lobby: Lobby
var _console: Console
var _world: World
var _port := 0
var _bots: Array[int] = []
## Where the boss point is: far up the way from where the party comes down.
var _point := Vector3.ZERO


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://chapter_net_test_%d.cfg" % OS.get_process_id())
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
	await _check_relief()
	_stop()
	await _wait(2.0)
	await _leave()
	await _check_host_gone()
	_stop()
	await _wait(2.0)
	await _check_last_order()
	_stop()
	DirAccess.remove_absolute(Settings.path)
	print("[test] chapter_end_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A server on the Threshold with this player in, as its host.
func _begin(name_here: String) -> bool:
	var given := int(OS.get_environment("PORT"))
	_port = given if given > 0 else Net.find_free_port()
	Net.player_name = name_here
	_check("the local server starts", Net.launch_local_server(_port, ["--test-boss=0.02", "--seed=1",
		"--max-enemies=15", "--quit-after-sec=200"]), true)
	_check("the host connects", await _connect(), true)
	if _welcomed.is_empty():
		return false
	await _join()
	_check("the hero is in, on the Threshold", [_world != null and _world.local_player != null,
		_world.level_info().get("planet")], [true, "threshold"])
	# A local game lets nobody die, and the end of this one is about who does.
	await _say("eval world.set(\"invulnerable\", false)")
	await _say("director off")
	var own: Dictionary = Content.enemies.get(HOLDER).boss.get("evacuation", {})
	_check("the chapter's boss asks for this way off", [own.get("at"), own.get("leaves"), own.get("end"),
		own.get("hold_radius", 0.0) > 0.0], ["landing", true, "swallowed", true])
	_point = _world.level.target_center()
	var came := _world.level.spawn_rect.get_center()
	_check("the boss point is a long way from where the party comes down",
		Vector2(_point.x, _point.z).distance_to(came) > 200.0, true)
	return _world.local_player != null


## The boss dies, and this player stands where it stood.
func _fell_boss() -> void:
	await _until(func() -> bool: return _world.boss_view.state.stage == "fight", 40.0)
	await _say("eval me.set(\"god\", true)")
	await _say("eval me.teleport(Vector3(%f, world.level.height_at(%f, %f) + 0.3, %f))"
		% [_point.x + 2.0, _point.x + 2.0, _point.z, _point.z])
	await _say("boss kill")
	await _until(func() -> bool: return _state().stage == "leaving", 30.0)
	await _say("eval me.set(\"god\", false)")


func _check_relief() -> void:
	if not await _begin("Host"):
		return
	for name_of: String in ["Bot1", "Bot2"]:
		_bots.append(_spawn(["--connect=127.0.0.1:%d" % _port, "--bot", "--name=%s" % name_of, "--quit-after-sec=180"]))
	await _until(func() -> bool: return _world.players.size() == 3, 60.0)
	_check("two bots are in", _world.players.size(), 3)
	var lost: Player = _named("Bot2")
	if lost == null:
		return
	var lost_id := lost.peer_id
	await _fell_boss()
	var view := _world.evacuation_view
	var s := _state()
	_check("the countdown starts by itself once the boss is dead", [s.stage, s.end, s.leaves_at > 0.0],
		["leaving", "swallowed", true])
	_check("... the zone is where the party came down, not where the boss stood", [
		Vector2(s.center.x, s.center.z).distance_to(_world.level.spawn_rect.get_center()) < 1.0,
		Vector2(s.hold_at.x, s.hold_at.z).distance_to(Vector2(_point.x, _point.z)) < 6.0], [true, true])
	_check("... no gun: the client shows none", view.gunless(), true)
	# The one who is to be swallowed is put far off and held there (a bot runs for the dock by itself).
	await _say("effect stun 600 1 Bot2")
	await _say("eval world.players[%d].teleport(Vector3(%f, world.level.height_at(%f, %f) + 0.3, %f))"
		% [lost_id, _point.x - 12.0, _point.x - 12.0, _point.z, _point.z])
	await _wait(0.5)
	var hud := _world.hud
	await _until(func() -> bool: return hud._evacuation_bar.visible, 5.0)
	_check("the bar says the Threshold falls, and where to run", [hud._evacuation_bar._title.text,
		hud._evacuation_bar._about.text.get_slice(" · ", 0)],
		[Describe.t("HUD_COLLAPSE_FALLING").to_upper(), Describe.t("HUD_COLLAPSE_COMING")])
	_check("the dock is marked for who is not there", view.dock(_world.local_player) != null, true)
	var targets := hud._minimap._marks().filter(func(m: Dictionary) -> bool: return m.kind == "target")
	_check("... on the minimap too", targets.size() == 1 and Vector2(targets[0].position.x,
		targets[0].position.z).distance_to(Vector2(s.center.x, s.center.z)) < 1.0, true)
	_check("at the boss point the place is offered", InteractHint.text(_world, _world.local_player).contains(
		Describe.t("HUD_HOLD_TAKE") % Binds.hint("interact")), true)

	await _press_long()
	await _until(func() -> bool: return _state().holding.size() == 1, 10.0)
	var me := _world.local_player
	_check("holding the key takes it", [_state().holding, me.motor.holding], [[me.peer_id], true])
	_check("... the bar tells the holder so, once", [hud._evacuation_bar._about.text.get_slice(" · ", 0),
		hud._evacuation_bar._course.text], [Describe.t("HUD_COLLAPSE_HOLDING"), ""])
	_check("... and only letting go is offered", InteractHint.text(_world, me),
		Describe.t("HUD_HOLD_RELEASE") % Binds.hint("interact"))
	_check("... no dock to run to any more", view.dock(me), null)

	# One who joins late, in the middle of it.
	await _say("eval world.spectators.set(\"late_join_grace\", 0.0)")
	await _leave()
	Net.player_name = "Late"
	_check("a late one connects", await _connect(), true)
	await _join()
	await _until(func() -> bool: return _state().stage == "leaving", 20.0)
	s = _state()
	_check("one who joins late sees the countdown and who holds", [s.stage, s.holding.size(), s.end],
		["leaving", 1, "swallowed"])
	_check("... and by name", _world.hud._evacuation_bar._course.text, Describe.t("HUD_HOLD_WHO") % "Host")
	await _until(func() -> bool: return not _world.local_player.alive, 5.0)  # the snapshot that says so
	_check("... with no gun, as it is", [_world.evacuation_view.gunless(), _world.local_player.alive], [true, false])
	await _wait(1.0)
	_check("... and the way off as far as it is", _world.evacuation_view._share > 0.02, true)
	_check("... no dock to run to and no place to take", [_world.evacuation_view.dock(_world.local_player),
		_world.evacuation_view.hold_prompt(_world.local_player)], [null, ""])

	await _leave()
	Net.player_name = "Host"
	_check("who held it comes back", await _connect(), true)
	await _join()
	await _until(func() -> bool: return _state().stage == "leaving" and _world.local_player.motor.holding, 20.0)
	me = _world.local_player
	_check("... holding it still", [me.motor.holding, _state().holding, me.alive], [true, [me.peer_id], true])
	_check("... and is offered to let go", _world.evacuation_view.hold_prompt(me),
		Describe.t("HUD_HOLD_RELEASE") % Binds.hint("interact"))

	# The other bot runs aboard. It knows no ways round, so it is set down on the last stretch before the dock.
	var bot: Player = _named("Bot1")
	if bot:
		var zone: Vector3 = _state().center
		var from: Vector3 = zone + (Vector3(_state().hold_at) - zone).normalized() * 25.0
		await _say("eval world.players[%d].teleport(Vector3(%f, world.level.height_at(%f, %f) + 0.3, %f))"
			% [bot.peer_id, from.x, from.x, from.z, from.z])
	await _until(func() -> bool: return bot != null and Evacuation.in_zone(_state(), bot.position), 20.0)
	_check("one bot is aboard", bot != null and Evacuation.in_zone(_state(), bot.position), true)
	await _until(func() -> bool: return _world.run_over, 90.0)
	_check("the run is over, and won", _world.run_over, true)
	await _until(func() -> bool: return _world.ending != null, 10.0)
	await _check_ending("relief", ["Host"], ["Bot2"])
	if _world.ending:
		_check("... in the hold", _world.ending.picture is EndingHold, true)


## The host holds the place and leaves for good, and then the only other one dies: one who joined late sees the run go
## on to its end, the relief, told with nobody left to stand in the hold.
func _check_host_gone() -> void:
	if not await _begin("Host"):
		return
	_bots.append(_spawn(["--connect=127.0.0.1:%d" % _port, "--bot", "--name=Bot1", "--quit-after-sec=180"]))
	await _until(func() -> bool: return _world.players.size() == 2, 60.0)
	var bot: Player = _named("Bot1")
	if bot == null:
		return
	var bot_id := bot.peer_id
	await _fell_boss()
	# Up by the boss point and held there: somebody to wait for, who will not reach the dock.
	await _say("effect stun 600 1 Bot1")
	await _say("eval world.players[%d].teleport(Vector3(%f, world.level.height_at(%f, %f) + 0.3, %f))"
		% [bot_id, _point.x - 12.0, _point.x - 12.0, _point.z, _point.z])
	await _press_long()
	await _say("eval world.spectators.set(\"late_join_grace\", 0.0)")
	await _leave()
	Net.player_name = "Late"
	_check("one connects after the host is gone", await _connect(), true)
	await _join()
	await _until(func() -> bool: return _state().stage == "leaving", 20.0)
	if _world.paused:
		_console.submit("resume")
		await _until(func() -> bool: return not _world.paused, 10.0)
	_check("... the countdown goes on, the place held by who is gone", [_state().stage, _state().holders,
		_state().hurried], ["leaving", ["Host"], false])
	await _say("kill Bot1")
	await _wait(1.0)
	_check("nobody is left alive: the run is not over", _world.run_over, false)
	_check("... the last ten seconds run", [_state().hurried, _world.evacuation_view.time_left() <= 10.0,
		_world.evacuation_view.time_left() > 3.0], [true, true, true])
	await _until(func() -> bool: return _world.run_over, 30.0)
	await _until(func() -> bool: return _world.ending != null, 10.0)
	await _check_ending("relief", ["Host"], ["Bot1"])
	if _world.ending:
		var picture := _world.ending.picture as EndingHold
		_check("... the hold with nobody in it", picture != null and picture.heroes.is_empty(), true)


## Alone, and aboard: nobody holds, the order is carried out.
func _check_last_order() -> void:
	await _leave()
	if not await _begin("Host"):
		return
	await _fell_boss()
	_check("alone too the countdown starts by itself", _state().stage, "leaving")
	# Alone, so that nobody else lifts the pause (a bot does, at once).
	var view := _world.evacuation_view
	_console.submit("pause")  # a pause says itself, and answers nothing
	await _until(func() -> bool: return _world.paused, 10.0)
	await _wait(0.5)
	var left := view.time_left()
	await _wait(2.0)
	_check("a pause holds the countdown", [_world.paused, absf(view.time_left() - left) < 0.3], [true, true])
	_console.submit("resume")
	await _until(func() -> bool: return not _world.paused, 10.0)
	await _wait(1.0)
	_check("... and lets it go on", view.time_left() < left - 0.4, true)
	var zone: Vector3 = _state().center
	await _say("eval me.teleport(Vector3(%f, %f, %f))" % [zone.x + 1.0, zone.y + 0.5, zone.z])
	await _until(func() -> bool: return _state().hurried, 15.0)
	_check("aboard and alone: nobody to wait for", _state().hurried, true)
	await _until(func() -> bool: return _world.run_over, 40.0)
	await _until(func() -> bool: return _world.ending != null, 10.0)
	await _check_ending("last_order", [], [])
	if _world.ending:
		_check("... aboard the ship", _world.ending.picture is EndingShip, true)


func _check_ending(id: String, held: Array, lost: Array) -> void:
	var ending := _world.ending
	_check("an ending is told", ending != null, true)
	if ending == null:
		return
	var facts := ending.screen.facts
	_check("... the right one, for who stayed and who was lost", [ending.screen.def.id, facts.held, facts.lost,
		facts.won, facts.planet], [id, held, lost, true, "threshold"])
	var said: Array = ending.screen.said.map(func(l: Array) -> String: return l[0])
	_check("... four lines, the last at home", [said.size(),
		said.back().begins_with(Describe.t("END_ORDER_EVENING").get_slice(".", 0))], [4, true])
	await _wait(EndingScreen.DARKENS + 0.5)
	_check("... its picture is up", ending.picture != null and ending.picture.camera != null
		and ending.picture.camera.current, true)
	ending.screen.finish()
	await _wait(0.5)
	_check("... and the results say the chapter is finished", RunSummaryScreen.finished_chapter(ending.summary),
		Describe.t("RUN_CHAPTER_WON") % Describe.t("MODE_STORY"))


## Holds "interact" as a player does, long enough to take the boss point's place.
func _press_long() -> void:
	# The keys count while the sheet is open, with no mouse to capture. The HUD would close it again.
	_world.hud.set_process(false)
	_world.local_player.sheet_open = true
	Input.action_press("interact")
	await _wait(0.7)
	_check("... the bar of the long press fills", _world.evacuation_view.hold_ratio > 0.2, true)
	await _until(func() -> bool: return _state().holding.size() == 1, 8.0)
	Input.action_release("interact")
	await _wait(0.2)
	_world.local_player.sheet_open = false
	_world.hud.set_process(true)
	await _wait(0.3)


func _state() -> Dictionary:
	return _world.evacuation_view.state if _world != null and _world.evacuation_view != null \
		else {"stage": "none", "holding": [], "hurried": false}


func _named(who: String) -> Player:
	for p: Player in _world.players.values():
		if p.player_name == who:
			return p
	_check("%s is there" % who, false, true)
	return null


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
	for pid in _bots:
		OS.kill(pid)
	_bots.clear()
	Net.disconnect_from_server()
	Net.stop_local_server()


func _spawn(args: Array) -> int:
	var a := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--headless", "--"])
	a.append_array(args)
	return OS.create_process(OS.get_executable_path(), a)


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
