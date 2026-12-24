extends Node
## How long the picture stands still while a level loads, measured on a client that draws (no window: --embedded, see
## tools/tests/perf.sh loading) with a local server building the same level beside it, as in the game. A frame is the
## time from one finished draw to the next; each is split into the scripts, the draw and what came between, with the
## steps of the loading (Perf.step) and the pipelines the renderer built in it.
##
## Loadings, in this order (--only=first,planet picks): first (from the menu), planet (the next one, at once),
## ship (through the ship's compartment), rejoin, continue (the saved run, on a server started anew).
##
## PORT=... picks the server's port. --rows=12, --csv=PATH (every frame of every loading), --hold=0 (seconds
## the loading screen is left up after each loading ends, for looking), --shots=DIR (pictures of the screen).

## The longest frame allowed: on a quiet machine, and with every core busy.
const AIM_MS := 33.0
const LOADED_AIM_MS := 60.0
const STOPPED_MS := 100.0
const PIPELINES := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]

var _main: Node
var _port := 0
## One per drawn frame: [process began, draw began, draw ended, gpu ms, cpu ms of the draw, [pipelines], shown, time].
var _frames: Array[Array] = []
var _process_at := 0
## Within the script part of a frame: all nodes processed, deferred calls run, what waited for the renderer flushed.
var _nodes_at := 0
var _deferred_at := 0
var _sync_at := 0
## After that: timers fired, and what was queued to be freed freed.
var _timers_at := 0
var _freed_at := 0
## Physics ticks of this frame: how many, their time, and when the last one ended.
var _ticks := 0
## Taking in what arrived from the server.
var _net_us := 0
var _physics_us := 0
var _physics_from := 0
var _physics_at := 0
var _pre_at := 0
var _pipes := [0, 0, 0, 0, 0]
var _screen_up := false
var _csv: PackedStringArray = []
var _shot_at := 0
var _shots := 0


func _ready() -> void:
	Perf.tracing = true
	var tree := get_tree()
	# What arrived from the server is taken in here instead of by the tree, just before, so that it can be timed.
	tree.multiplayer_poll = false
	tree.process_frame.connect(func() -> void:
		var from := Time.get_ticks_usec()
		multiplayer.poll()
		_process_at = Time.get_ticks_usec()
		_net_us = _process_at - from)
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre_at = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_drawn)
	RenderingServer.viewport_set_measure_render_time(tree.root.get_viewport_rid(), true)
	var last := Last.new()
	last.ran.connect(func() -> void:
		_nodes_at = Time.get_ticks_usec()
		_flush.call_deferred())
	add_child(last)
	var first := First.new()
	first.ran.connect(func() -> void: _physics_from = Time.get_ticks_usec())
	last.physics_ran.connect(func() -> void:
		_physics_at = Time.get_ticks_usec()
		_physics_us += _physics_at - _physics_from
		_ticks += 1)
	add_child(first)
	Engine.max_fps = int(Net.arg("fps", "60"))
	Net.args["settings"] = "user://load_frames_settings.cfg"
	Net.args["profile"] = "user://load_frames_profile.json"
	Net.args["run-save"] = "user://load_frames_run.json"
	Net.args["no-announce"] = "true"
	Net.args["lobby-countdown"] = "0.2"
	_run.call_deferred()


## Processed after every other node.
class Last:
	extends Node
	signal ran
	signal physics_ran

	func _init() -> void:
		process_priority = 100000
		process_physics_priority = 100000
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		ran.emit()

	func _physics_process(_delta: float) -> void:
		physics_ran.emit()


## Processed before every other node, in the physics ticks.
class First:
	extends Node
	signal ran

	func _init() -> void:
		process_physics_priority = -100000
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _physics_process(_delta: float) -> void:
		ran.emit()


## Says when the engine frees it, at the end of a frame.
class Marker:
	extends Node
	signal freed

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			freed.emit()


## What other threads have asked of the renderer is done on the main thread, before the draw: timed on its own.
func _flush() -> void:
	_deferred_at = Time.get_ticks_usec()
	RenderingServer.force_sync()
	_sync_at = Time.get_ticks_usec()
	_timers_at = _sync_at
	_freed_at = _sync_at
	get_tree().create_timer(0.0, true, false, true).timeout.connect(func() -> void: _timers_at = Time.get_ticks_usec())
	var marker := Marker.new()
	marker.freed.connect(func() -> void: _freed_at = Time.get_ticks_usec())
	add_child(marker)
	marker.queue_free()


func _drawn() -> void:
	var now := Time.get_ticks_usec()
	var pipes: Array[int] = []
	for i in PIPELINES.size():
		var total := RenderingServer.get_rendering_info(PIPELINES[i])
		pipes.append(total - _pipes[i])
		_pipes[i] = total
	var rid := get_tree().root.get_viewport_rid()
	var world: World = _main.world if _main else null
	var screen: LoadingScreen = world.loading_screen if world else null
	_frames.append([_process_at, _pre_at, now, RenderingServer.viewport_get_measured_render_time_gpu(rid),
		RenderingServer.viewport_get_measured_render_time_cpu(rid), pipes,
		screen.plan.shown if screen else -1.0, screen.plan.time if screen else -1.0, _nodes_at, _deferred_at, _sync_at, _timers_at, _freed_at, _ticks, _physics_us, _net_us])
	_ticks = 0
	_physics_us = 0
	# Pictures of the loading, a few a second: looked at afterwards, not part of the numbers.
	if Net.has_arg("shots") and screen and now - _shot_at > 250_000:
		_shot_at = now
		_shots += 1
		get_tree().root.get_texture().get_image().save_png("%s/shot_%03d.png" % [Net.arg("shots"), _shots])


func _run() -> void:
	var tree := get_tree()
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	await RenderingServer.frame_post_draw
	# From the start of the program to the first picture of the menu.
	print("[load] menu drawn %d ms after the start" % Time.get_ticks_msec())
	var only: PackedStringArray = Net.arg("only", "first,planet,ship,rejoin,continue").split(",")
	var first: String = Net.arg("planet", Journey.planet_at(0))
	var other := Journey.planet_at(1) if first == Journey.planet_at(0) else Journey.planet_at(0)
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else 28300
	print("[load] drawing %s, %s, %s" % [tree.root.size, DisplayServer.get_name(), RenderingServer.get_video_adapter_name()])
	await _wait(2.0)

	await _start_server(["--test-planet=%s" % first, "--test-next-planet=%s" % other])
	await _in_lobby()
	var from := Time.get_ticks_usec()
	_main._lobby.send_ready(true)
	await _loaded()
	if "first" in only:
		_report("first start, %s" % _named(first), from)
	await _wait(3.0)

	if "planet" in only:
		from = Time.get_ticks_usec()
		_main.console.submit("level - 77")
		await _announced()
		await _loaded()
		_report("next planet at once, %s" % _named(str(_main.world.level_info().get("planet", ""))), from)
		await _wait(3.0)

	if "ship" in only:
		_main.console.submit("flight")
		await _until(func() -> bool: return _main.world.in_flight())
		await _wait(4.0)
		from = Time.get_ticks_usec()
		_main.console.submit("flight")
		await _announced()
		await _loaded()
		_report("next planet through the ship, %s" % _named(str(_main.world.level_info().get("planet", ""))), from)
		await _wait(3.0)

	if "rejoin" in only:
		await _leave()
		from = Time.get_ticks_usec()
		_main._address = ""
		_main._connect("127.0.0.1:%d" % _port)
		await _loaded()
		_report("back to the run, %s" % _named(str(_main.world.level_info().get("planet", ""))), from)
		await _wait(3.0)

	if "continue" in only:
		await _leave()
		Net.stop_local_server()
		await _wait(1.0)
		_port += 1
		await _start_server(["--continue"])
		if _main.world == null:
			await _in_lobby()
			from = Time.get_ticks_usec()
			_main._lobby.send_ready(true)
		else:
			from = Time.get_ticks_usec()
		await _loaded()
		_report("continuing the saved run, %s" % _named(str(_main.world.level_info().get("planet", ""))), from)
		await _wait(2.0)

	_main._leave_game()
	Net.stop_local_server()
	if Net.has_arg("csv"):
		var file := FileAccess.open(Net.arg("csv"), FileAccess.WRITE)
		file.store_string("loading,ms,process_ms,draw_ms,between_ms,gpu_ms,canvas,mesh,surface,drawn,spec,shown,time,steps\n"
			+ "\n".join(_csv) + "\n")
	for path: String in ["user://load_frames_settings.cfg", "user://load_frames_profile.json", "user://load_frames_run.json"]:
		DirAccess.remove_absolute(path)
	tree.quit(0)


func _start_server(more: PackedStringArray) -> void:
	print("[load] starting a server on %d %s" % [_port, more])
	if not Net.launch_local_server(_port, more):
		print("[load] the server did not start")
		get_tree().quit(1)
	await _wait(1.0)
	_main._connect("127.0.0.1:%d" % _port)


func _in_lobby() -> void:
	print("[load] waiting for the lobby")
	await _until(func() -> bool:
		return _main.world != null or (_main._lobby_screen != null and not _main._lobby.own_row().is_empty()))
	await _wait(2.0)


func _leave() -> void:
	Net.server_lost.disconnect(_main._on_server_lost)
	Net.disconnect_from_server()
	Net.server_lost.connect(_main._on_server_lost)
	_main._leave_world()
	_main._remove_lobby()
	_main._show_menu()
	await _wait(1.0)


func _announced() -> void:
	await _until(func() -> bool: return _main.world != null and _main.world.loading_screen != null)


## Until the match is there and its loading screen has gone.
func _loaded() -> void:
	var screen: Array = [0]
	await _until(func() -> bool:
		var world: World = _main.world
		if world == null:
			return false
		if screen[0] == 0:
			screen[0] = world.loading_screen.get_instance_id() if world.loading_screen else 0
			return false
		return not is_instance_id_valid(screen[0]) and world.loading_screen == null)


## The frames of the loading begun after `from`: how long each was, and what made the longest.
func _report(what: String, from: int) -> void:
	print("[load] measured: %s" % what)
	var steps: Array = Perf.steps
	var begun := -1
	for s: Array in steps:
		if s[0] >= from and (s[1] == "client: match setup" or s[1] == "client: loading screen"):
			begun = s[0]
			break
	if begun < 0:
		print("[load] %s: never announced" % what)
		return
	var rows: Array = []  # [ms, text]
	var gaps: Array[float] = []
	var at := 0
	var doing := ""
	var last := begun
	for i in range(1, _frames.size()):
		var frame := _frames[i]
		var start: int = _frames[i - 1][2]
		var end: int = frame[2]
		if end < begun:
			continue
		last = end
		while at < steps.size() and steps[at][0] < start:
			if steps[at][1] != "":
				doing = steps[at][1]
			at += 1
		var mark := start
		var label := "after " + doing
		var parts: Array = []  # [ms, step]
		var j := at
		while j < steps.size() and steps[j][0] < end:
			parts.append([(steps[j][0] - mark) / 1000.0, label])
			mark = steps[j][0]
			if steps[j][1] != "":
				doing = steps[j][1]
				label = steps[j][1]
			else:
				label = "after " + doing
			j += 1
		parts.append([(end - mark) / 1000.0, label])
		parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var ms := (end - start) / 1000.0
		gaps.append(ms)
		var between: float = (frame[0] - start) / 1000.0
		var scripts: float = (frame[1] - frame[0]) / 1000.0
		var draw: float = (end - frame[1]) / 1000.0
		var pipes: Array = frame[5]
		var made := parts.slice(0, 3).filter(func(part: Array) -> bool: return part[0] >= 1.0)
		var said := ", ".join(made.map(func(part: Array) -> String: return "%s %.0f" % [part[1], part[0]]))
		_csv.append("%s,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%.3f,%.3f,\"%s\"" % [what.replace(",", ""), ms, scripts,
			draw, between, frame[3], pipes[0], pipes[1], pipes[2], pipes[3], pipes[4], frame[6], frame[7], said])
		var nodes: float = maxf(frame[8] - frame[0], 0) / 1000.0
		var deferred: float = maxf(frame[9] - frame[8], 0) / 1000.0
		var flush: float = maxf(frame[10] - frame[9], 0) / 1000.0
		var timers: float = maxf(frame[11] - frame[10], 0) / 1000.0
		var frees: float = maxf(frame[12] - maxi(frame[11], frame[10]), 0) / 1000.0
		rows.append([ms, "at %5.2f s: physics %d x %4.0f, net %4.0f, pre %4.0f, nodes %4.0f, deferred %4.0f, flush %4.0f, timers %4.0f, frees %4.0f, draw %4.0f, gpu %3.0f | pipes %s | %s" % [
			(start - begun) / 1000000.0, frame[13], frame[14] / 1000.0, frame[15] / 1000.0, between, nodes, deferred, flush, timers, frees, draw, frame[3],
			"/".join(pipes.map(func(n: int) -> String: return str(n))), said]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var sorted := gaps.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var over := func(limit: float) -> int: return gaps.filter(func(g: float) -> bool: return g > limit).size()
	print("[load] %s: %.0f ms, %d frames, median %.1f, longest %.0f ms, over 33/60/100 ms: %d/%d/%d" % [what,
		(last - begun) / 1000.0, gaps.size(), median, rows[0][0] if not rows.is_empty() else 0.0, over.call(AIM_MS),
		over.call(LOADED_AIM_MS), over.call(STOPPED_MS)])
	for row: Array in rows.slice(0, int(Net.arg("rows", "12"))):
		if row[0] > float(Net.arg("floor", "25")):
			print("    %6.1f ms  %s" % row)


static func _named(id: String) -> String:
	return id if id != "" else "the first planet"


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable) -> void:
	for i in 2400:
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout
	print("[load] gave up waiting")
