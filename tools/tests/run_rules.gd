extends Node
## Rules of a run on a real World with the base game: what a death, a leaving player and an empty server do
## to the difficulty, the pause and the clock. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_rules.gd

const NOBODY := {"kind": "none"}

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_difficulty()
	_check_disconnect()
	_check_empty_server()
	_check_teleports()
	_check_run_hooks()
	print("[test] run_rules: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_difficulty() -> void:
	_fresh_run()
	var a := _join(1, "A")
	var b := _join(2, "B")
	_world.run_time = 240.0
	var two := _world._compute_difficulty()
	var chest: Dictionary = _world.objects.list.values().filter(
		func(o: Dictionary) -> bool: return _world.objects.cost_of(o) > 0)[0]
	_world.difficulty = two
	var price: int = _world.objects.cost_of(chest)
	_kill(b)
	_world.difficulty = _world._compute_difficulty()
	_check("a death keeps the difficulty", _world.difficulty, two)
	_check("... and the price of a chest", _world.objects.cost_of(chest), price)
	_world.run_time = 300.0
	_check("... which grows as for the whole team", absf(_world._compute_difficulty() - 1.8625) < 0.001, true)

	_leave(2)
	var alone := _world._compute_difficulty()
	_check("a player who left does not lower it", alone >= 1.8625 - 0.001, true)

	var lower := func(ctx: Dictionary) -> void: ctx.value = 1.0
	Hooks.on("difficulty.compute", lower)
	_check("a mod may", _world._compute_difficulty(), 1.0)
	Hooks.off("difficulty.compute", lower)
	_check("... for as long as it says", _world._compute_difficulty(), alone)

	_world.run_time = 301.0
	var late := _join(3, "Late")
	_check("a late joiner who watches is not counted", [late.waiting, _world.run_player_count()], [true, 1])
	_world._reset_run()
	_check("the next run starts from the bottom", _world._compute_difficulty(), 1.0)
	a.hp = a.stats["max_health"]


func _check_disconnect() -> void:
	_fresh_run()
	_join(1, "A")
	var b := _join(2, "B")
	_world.run_time = 100.0
	_join(3, "Late")
	_leave(3)
	_check("a late spectator leaving does not pause", _world.paused, false)
	_kill(b)
	_leave(2)
	_check("a dead player of the run does", [_world.paused, _world.pause_by], [true, "B"])
	_world.paused = false
	_join(2, "B")
	_leave(1)
	_check("... and so does a living one", [_world.paused, _world.pause_by], [true, "A"])
	_world.paused = false
	_join(1, "A")
	_check_return()


## The pause a disconnect set ends by itself once everybody who was cut off is back; one somebody asked for stays.
func _check_return() -> void:
	_world.pause_holds.awaited.clear()
	_world.paused = false
	_leave(1)
	_leave(2)
	_join(2, "B")
	_check("one of two cut off is back: still paused", [_world.paused, _world.resume_in], [true, 0.0])
	_join(1, "A")
	_check("... both: counted down", [_world.paused, _world.resume_in], [true, World.RESUME_COUNTDOWN])
	_world._tick_paused(World.RESUME_COUNTDOWN + 0.1)
	_check("... and on it goes", _world.paused, false)

	_leave(1)
	_leave(2)
	_join(1, "A")
	_join(2, "B")
	_world._tick_paused(World.RESUME_COUNTDOWN + 0.1)
	_check("a lone player who went and came back finds it going", _world.paused, false)

	_world._pause("B", false)
	_leave(1)
	_join(1, "A")
	_check("a pause asked for before the disconnect stays", [_world.paused, _world.resume_in], [true, 0.0])

	_world._count_down("B")
	_leave(1)
	_world._pause("B", false)  # asked during the wait
	_join(1, "A")
	_check("... and one asked for during the wait", [_world.paused, _world.resume_in], [true, 0.0])
	_world.paused = false
	_world.pause_holds.player_paused = false


func _check_empty_server() -> void:
	_fresh_run()
	_tick(300)
	_check("an empty server's clock stands", [_world.run_time, _world.difficulty], [0.0, 1.0])
	_join(1, "A")
	_tick(60)
	_check("it runs with a player", [_world.run_time > 0.9, _world.difficulty > 1.0], [true, true])
	_leave(1)
	_world.paused = false
	var at := _world.run_time
	var hard := _world.difficulty
	_tick(300)
	_check("... and stands again when they are gone", [_world.run_time, _world.difficulty], [at, hard])


## The owning client does not count the server's own teleports as mistakes of its prediction.
func _check_teleports() -> void:
	_fresh_run()
	var server := _join(1, "A")
	var client := Player.new()
	client.setup(_world, 1, "A", true, false)
	_world.add_child(client)
	_reconcile(client, server)
	server.position += Vector3(3.0, 0.0, 0.0)
	_reconcile(client, server)
	_check("a move the client did not foresee is a correction", [client.corrections, client.max_correction > 2.9],
		[1, true])
	_world._reset_run()
	server.position += Vector3(20.0, 0.0, 0.0)
	_reconcile(client, server)
	_check("... a new run is not", [client.corrections, client.position], [1, server.position])
	_kill(server)
	_reconcile(client, server)
	_world.revive_player({"kind": "player", "id": 1})
	server.position += Vector3(20.0, 0.0, 0.0)
	_reconcile(client, server)
	_check("... nor is a revival", client.corrections, 1)
	client.queue_free()


## run.started once per run, with its players there; run.tick only while the run goes on.
func _check_run_hooks() -> void:
	var log: Array = []
	var ticks: Array = []
	var fired: Array = []
	var started := func(ctx: Dictionary) -> void:
		log.append([ctx.world.players.size(), ctx.world.run_time])
		ctx.world.after(0.5, func() -> void: fired.append(true))
	var ticked := func(ctx: Dictionary) -> void: ticks.append(ctx.time)
	Hooks.on("run.started", started)
	Hooks.on("run.tick", ticked)
	_fresh_run()
	_tick(10)
	_check("an empty server starts no run", [log.size(), ticks.size()], [0, 0])
	_join(1, "A")
	_tick(60)
	_check("the first player's tick starts it, once", log, [[1, 0.0]])
	_check("... and it ticks", ticks.size(), 60)
	_check("... a timer started there runs", fired.size(), 1)
	_world.paused = true
	_tick(10)
	_world.paused = false
	_check("a pause holds the ticks", ticks.size(), 60)
	_join(2, "B")
	_tick(1)
	_check("a second player starts nothing", log.size(), 1)
	_world._reset_run()
	_tick(1)
	_check("the next run starts again", log, [[1, 0.0], [2, 0.0]])
	Hooks.off("run.started", started)
	Hooks.off("run.tick", ticked)


func _reconcile(client: Player, server: Player) -> void:
	var s := server.snapshot()
	s[7] = 1  # acknowledged input: the first snapshot's placement is not counted anyway
	client.alive = s[11]
	client._reconcile(s)


# --- Helpers -------------------------------------------------------------------

## A new run with nobody in it.
func _fresh_run() -> void:
	for id: int in _world.players.keys():
		_leave(id)
	_world.paused = false
	_world._reset_run()


func _join(peer: int, pname: String) -> Player:
	return _world._join_player(peer, pname, "")


func _leave(peer: int) -> void:
	_world._on_peer_left(peer, _world.players[peer].player_name)


func _tick(count: int) -> void:
	for i in count:
		_world._server_tick(1.0 / 60.0)


func _kill(p: Player) -> void:
	Combat.deal(_world, NOBODY, {"kind": "player", "id": p.peer_id}, 100000.0, "pure", 0.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
