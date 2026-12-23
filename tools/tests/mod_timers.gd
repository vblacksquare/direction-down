extends Node
## Timers of mods (api.after): by the run's clock, standing still in a pause, repeating, cancelled, gone at a run's end,
## with a freed object and with a mod that runs again; on a server's World and on a client's clock. Exits with code 1 if
## a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_timers.gd

var _failed := 0
var _world: World
var _api: ModApi
var _got: Array = []


class Holder extends Object:
	var got: Array

	func _init(into: Array) -> void:
		got = into

	func call_back() -> void:
		got.append("holder")


func _ready() -> void:
	Mods.load_all("server")
	_api = ModApi.new(ModInfo.from_json(JSON.stringify({"id": "clock", "version": "1.0", "api": ModApi.VERSION}),
		"res://mods/clock/mod.json"))
	_run()


func _run() -> void:
	# Made before any match: it counts from the next one.
	var early := _api.after(0.5, func() -> void: _got.append("early"))
	await _frames(40)
	_check("no time passes outside a match", [_got, early.is_active()], [[], true])
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	GameModeDef.select("story")
	_world = World.new()
	add_child(_world)
	_world.setup_server(11)
	_world.set_physics_process(false)
	_world.keeper.path = "user://mod_timers_%d.json" % OS.get_process_id()
	_world._join_player(1, "Anna", "cyborg")
	await _play(0.6)
	_check("... and then it comes, once", [_got, early.is_active()], [["early"], false])

	_got.clear()
	var once := _api.after(1.0, func() -> void: _got.append("once"))
	var tick := _api.after(0.5, func() -> void: _got.append("tick"), true)
	var stopped := _api.after(0.2, func() -> void: _got.append("stopped"))
	stopped.cancel()
	var holder := Holder.new(_got)
	var held := _api.after(0.3, holder.call_back)
	holder.free()
	await _play(0.45)
	_check("not before its time, and not cancelled or ownerless ones", [_got, stopped.is_active(), held.is_active()],
		[[], false, false])
	await _play(0.1)
	_check("a repeating one", _got, ["tick"])
	await _play(1.0)
	_check("... goes on, the other comes once", _got, ["tick", "once", "tick", "tick"])
	_check("... and says it is done", [once.is_active(), tick.is_active()], [false, true])

	_got.clear()
	_world.paused = true
	await _play(1.0)
	_check("a pause stops the clock", _got, [])
	_world.paused = false
	await _play(0.5)
	_check("... which goes on after it", _got, ["tick"])
	tick.cancel()

	_got.clear()
	var chain := _api.after(0.2, func() -> void: _api.after(0.2, func() -> void: _got.append("second")))
	await _play(0.7)
	_check("a timer may make another", [_got, chain.is_active()], [["second"], false])

	_got.clear()
	var last := _api.after(5.0, func() -> void: _got.append("never"))
	_world.finish_run(false)
	await _play(0.2)
	_check("a run's end takes them", [last.is_active(), _got], [false, []])
	var after_end := _api.after(0.2, func() -> void: _got.append("over"))
	_world._reset_run()
	await _play(0.3)
	var fresh := _api.after(0.3, func() -> void: _got.append("new run"))
	await _play(0.5)
	_check("... a new run has its own", [fresh.is_active(), _got.has("new run")], [false, true])
	after_end.cancel()

	var reloaded := _api.after(9.0, func() -> void: _got.append("old script"))
	ModTimers.forget("clock")
	_check("a mod that runs again loses its own", reloaded.is_active(), false)

	var left := _api.after(9.0, func() -> void: _got.append("left"))
	await _play(0.1)
	remove_child(_world)
	_world.free()
	_world = null
	await _frames(3)
	_check("leaving the match takes them", left.is_active(), false)
	_check("a bad call is refused", _api.after(1.0, Callable()).is_active(), false)

	# A client that joins gets the clock in one step.
	_got.clear()
	ModTimers.clear()
	var client := World.new()
	client.set_physics_process(false)
	ModMessages.world = client
	var joined := _api.after(2.0, func() -> void: _got.append("client"))
	await _frames(2)
	client.run_time = 600.0
	await _frames(2)
	_check("the jump of a join is no time", [_got, joined.is_active()], [[], true])
	for i in 130:
		client.run_time += NetConst.PHYS_DT
		await get_tree().physics_frame
	await _frames(2)
	_check("... then it counts the server's clock", _got, ["client"])
	ModMessages.world = null
	client.free()
	DirAccess.remove_absolute("user://mod_timers_%d.json" % OS.get_process_id())
	print("[test] mod_timers: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## `seconds` of the server's ticks, each followed by a physics frame.
func _play(seconds: float) -> void:
	for i in roundi(seconds / NetConst.PHYS_DT):
		_world._server_tick(NetConst.PHYS_DT)
		await get_tree().physics_frame
	await get_tree().physics_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
