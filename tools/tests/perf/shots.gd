extends Node
## Client profile: a real match against a crowd that shoots (1000 wisps by default) on a client that draws without a
## window, with a headless server of its own. The hero cannot die and stands or walks in the middle of it, so the shots,
## their impacts, marks and sounds come as thick as they ever do. It prints the frame, what the graphics card and the
## scripts take of it, what each view's own frame costs, how many events come, and then the frame with each part of the
## picture taken out by turns.
##
## Usage: tools/tests/perf.sh shots [enemies] [options]    (tools/tests/perf/shots.sh starts it)
##        --enemy=ID     who they are (wisp)
##        --seconds=N    how long the fight is measured (12)
##        --reps=N       how many times each part is taken out (3; 0: not at all)
##        --shots=DIR    saves pictures of the fight there
##        --walk         the hero walks in a circle

const PART_TIME := 1.2
const SETTLE := 0.4

var _main: Node
var _frames: Array = []
var _last := 0
var _recording := false
var _spent: Dictionary = {}  # what -> [usec, longest]
var _events: Dictionary = {}
var _views: Array = []
var _drawing := 0
var _yaw := 0.0
var _clock := 0.0


func _ready() -> void:
	# Before every view, so that it runs their frames itself.
	process_priority = -1000
	Net.args["settings"] = "user://shots_settings.cfg"
	Net.args["profile"] = "user://shots_profile.json"
	Net.args["no-announce"] = "true"
	Net.args["no-lobby"] = "true"
	Net.args["character"] = "navij"
	Net.args["name"] = "Probe"
	Net.args["perf"] = "true"
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	await _wait(1.0)
	var port := int(OS.get_environment("PORT"))
	var enemy := Net.arg("enemy", "wisp")
	var count := int(Net.arg("enemies", "1000"))
	if not Net.launch_local_server(port, PackedStringArray(["--seed=21", "--bench-enemies=%d" % count,
			"--test-enemy=%s" % enemy, "--invulnerable", "--perf", "--tick-budget=0"])):
		printerr("[shots] the server does not start")
		tree.quit(1)
		return
	await _wait(1.5)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_main._connect("127.0.0.1:%d" % port)
	if not await _until(func() -> bool: return _hero() != null and _world().loading_screen == null, 240.0):
		printerr("[shots] never got into the match")
		_quit(1)
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_hero().scripted_input = _drive
	# Until they are all there and the shots come steadily.
	await _until(func() -> bool: return _world().enemy_view.cur.size() >= count * 0.95, 90.0)
	await _wait(float(Net.arg("warmup", "10")))
	_look_at_most()
	await _wait(1.0)
	_take_over()
	await _picture("fight")
	_clear()
	_recording = true
	var from := Time.get_ticks_usec()
	await _wait(float(Net.arg("seconds", "12")))
	_recording = false
	_report(enemy, (Time.get_ticks_usec() - from) / 1e6)
	await _parts(int(Net.arg("reps", "3")))
	_quit(0)


func _quit(code: int) -> void:
	Net.stop_local_server()
	get_tree().quit(code)


# --- The frame ----------------------------------------------------------------------

## Every node with a frame of its own: this one runs them itself, to time them one by one, and the network with them.
## Those that come later (an effect, a sound) run by themselves and count as "the rest of the frame".
func _take_over() -> void:
	var from: Array[Node] = [get_tree().root]
	while not from.is_empty():
		var node: Node = from.pop_back()
		from.append_array(node.get_children())
		if node != self and node.get_script() and node.is_processing() and node.has_method("_process"):
			_views.append(node)
			node.set_process(false)
	_views.sort_custom(func(a: Node, b: Node) -> bool: return a.process_priority < b.process_priority)
	get_tree().multiplayer_poll = false
	RenderingServer.frame_pre_draw.connect(func() -> void: _drawing = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		if _drawing > 0:
			_add("(drawing, with the wait for the card)", Time.get_ticks_usec() - _drawing))
	Hooks.on("client.event", func(ctx: Dictionary) -> void:
		_events[ctx.kind] = int(_events.get(ctx.kind, 0)) + 1)


func _process(delta: float) -> void:
	_clock += delta
	if _views.is_empty():
		return
	_time("network and events", multiplayer.poll)
	for view: Variant in _views:
		if is_instance_valid(view) and view.is_inside_tree() and view.can_process():
			var script := view.get_script() as Script
			_time(script.get_global_name() if script.get_global_name() != &"" else script.resource_path.get_file(),
				view._process.bind(delta))
	if not _recording:
		return
	var now := Time.get_ticks_usec()
	var rid := get_viewport().get_viewport_rid()
	if _last > 0:
		var view := _world().projectile_view
		_frames.append([(now - _last) / 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			float(view.flying_count() if view.has_method("flying_count") else view._flying.size()),
			float(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)),
			float(get_tree().get_node_count()), EffectLoad.level])
	_last = now


func _time(what: String, work: Callable) -> void:
	var t := Time.get_ticks_usec()
	work.call()
	_add(what, Time.get_ticks_usec() - t)


func _add(what: String, took: int) -> void:
	if _recording:
		var sum: Array = _spent.get_or_add(what, [0, 0])
		sum[0] += took
		sum[1] = maxi(sum[1], took)


func _clear() -> void:
	_frames = []
	_spent = {}
	_events = {}
	_last = 0


func _report(enemy: String, seconds: float) -> void:
	var n := _frames.size()
	print("[shots] %d %s, %dx%d, %s: %d frames in %.1f s, %.0f a second" % [_world().enemy_view.cur.size(), enemy,
		get_window().size.x, get_window().size.y,
		RenderingServer.get_video_adapter_name(), n, seconds, n / seconds])
	for part: Array in [["frame ms", 0], ["gpu ms", 1], ["render cpu ms", 2], ["process ms", 3], ["physics ms", 4],
			["shots in the air", 5], ["draw calls", 6], ["nodes", 7], ["effects level", 8]]:
		var column: Array = _frames.map(func(f: Array) -> float: return f[part[1]])
		column.sort()
		print("[shots]   %-18s middle %8.2f   95%% %8.2f   worst %8.2f" % [part[0], column[n / 2], column[int(n * 0.95)],
			column[-1]])
	var spent := _spent.keys()
	spent.sort_custom(func(a: String, b: String) -> bool: return _spent[a][0] > _spent[b][0])
	for what: String in spent:
		if _spent[what][0] / n < 20:
			continue
		print("[shots]   %-38s %7.3f ms a frame, longest %7.2f" % [what, _spent[what][0] / 1000.0 / n,
			_spent[what][1] / 1000.0])
	var crowd := _world().enemy_view
	print("[shots]   enemies animated by the script now: %d of %d" % [crowd._busy.size() if crowd._crowded else crowd.cur.size(),
		crowd.cur.size()])
	var heard: Array = []
	for kind: String in _events:
		heard.append("%s %.0f" % [kind, _events[kind] / seconds])
	print("[shots]   events a second: %s" % ", ".join(heard))


# --- Parts of the picture taken out ---------------------------------------------------

func _parts(reps: int) -> void:
	var world := _world()
	var motes := world.projectile_view.get_node_or_null(FxMotes.NAME) as Node3D
	var parts := {
		"shots": func(on: bool) -> void:
			# (The view as a whole: it shows and hides its layers itself.)
			world.projectile_view.visible = on,
		"motes": func(on: bool) -> void:
			for layer: Node3D in motes._layers if motes else []:
				layer.transparency = 0.0
				layer.position.y = 0.0 if on else -10000.0,
		"flames": func(on: bool) -> void: (world.get_node("Flames") as Node3D).visible = on,
		"marks": func(on: bool) -> void: world.tracks.visible = on,
		"enemies": func(on: bool) -> void: world.enemy_view.visible = on,
		"hud": func(on: bool) -> void: world.hud.visible = on,
	}
	for what: String in parts:
		var saved: Array = []
		var whole: Array = []
		for rep in reps:
			var with_it := await _gpu()
			(parts[what] as Callable).call(false)
			var without := await _gpu()
			(parts[what] as Callable).call(true)
			whole.append(with_it)
			saved.append(with_it - without)
		if reps > 0:
			saved.sort()
			whole.sort()
			print("[shots]   part %-10s gpu %6.2f ms (%.2f..%.2f) of %.2f" % [what, saved[reps / 2], saved[0], saved[-1],
				whole[reps / 2]])


## The middle time of the graphics card over a while.
func _gpu() -> float:
	await _wait(SETTLE)
	var rid := get_viewport().get_viewport_rid()
	var times: Array = []
	var until := Time.get_ticks_msec() + int(PART_TIME * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	times.sort()
	return times[times.size() / 2]


func _picture(name: String) -> void:
	var dir := Net.arg("shots", "")
	if dir == "":
		return
	for n in 3:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [dir, name, n])
		await _wait(0.5)


# --- The hero -------------------------------------------------------------------------

## Turns him to where most of them are.
func _look_at_most() -> void:
	var at := _hero().position
	var most := -1
	for k in 24:
		var way := Vector3(-sin(TAU * k / 24.0), 0.0, -cos(TAU * k / 24.0))
		var seen := 0
		for c: Array in _world().enemy_view.cur.values():
			var to: Vector3 = (c[2] as Vector3) - at
			to.y = 0.0
			if to.normalized().dot(way) > 0.75:
				seen += 1
		if seen > most:
			most = seen
			_yaw = TAU * k / 24.0
	print("[shots] %d of them before the hero" % most)


func _drive() -> Array:
	var p := _hero()
	if Net.has_arg("walk"):
		_yaw += get_physics_process_delta_time() * 0.4
	return [p.seq, 0.0, -1.0 if Net.has_arg("walk") else 0.0, _yaw, 0.05, 0, [],
		p.world.enemy_view.view_tick(Time.get_ticks_msec() / 1000.0)]


func _world() -> World:
	return _main.world if _main else null


func _hero() -> Player:
	var world := _world()
	return world.local_player if world else null


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable, seconds := 60.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > until:
			return false
		await get_tree().process_frame
	return true
