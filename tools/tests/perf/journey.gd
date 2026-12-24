extends Node
## A whole journey as a player sees it, frame by frame: the real renderer without a window, the server in its own
## process, the hero driven by the game's test bot, two more bots beside it. Loading, each planet with a fight and its
## boss, the escape, the ship, the way home, the results, in real time. Every frame over 33 ms is written down with
## what ran in it, and a table says how many there were on each planet. A frame in which either process was not being
## run at all (tools/tests/lib/heartbeat.gd) is marked as the machine's: it says nothing about the game.
##
## Usage: tools/tests/journey_frames.sh out.md [switches]
##        --planet=N      only the Nth planet of the journey (1, 2, 3), with what follows it: the escape and the ship, or
##                        after the third the way home and the results; default: all of it
##        --planets=N     the journey's first N planets (a game without the third one)
##        --loading       only the loadings: the first start, the hero appearing, and the next planet at once
##        --bots=N        bots beside the client (default 2; 0 with --loading)
##        --seed=N        the seed of the match (default 21)
##        --roam=S --fight=S --boss=S   seconds of each stage of a planet (default 50, 30, 75)
## PORT=... picks the server's port. It uses nothing of the game that was not there on 24 December 2026 (6e616333),
## so that the same file measures that game too.

const Heartbeat := preload("res://tools/tests/lib/heartbeat.gd")
## A frame this long is written down, ms.
const LONG := 33.0
const STEPS_OF := [33.0, 50.0, 100.0]
const ORDERS := "user://journey_orders"
const STALLS := "user://journey_server_stalls"
const BOTS := 2
const PIPELINES := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
const TIME_LIMIT := 1500.0

var _main: Node
var _heart := Heartbeat.new()
var _bots: Array[int] = []
var _part := "loading"
var _stage := "loading"
var _last := 0
var _began := 0
var _on := false
var _going := ""  # the step under way as the frame began
var _pipes_before := [0, 0, 0, 0, 0]
var _resources_before := 0.0
var _added: Dictionary = {}  # kind -> nodes of it added since the last frame
var _frames: Dictionary = {}  # part -> Array of ms, outside loading screens
var _long: Array[Dictionary] = []
var _stalls: Array = []  # of this process, [unix end, ms]
## When, in the frame under way, the scripts were done, the drawing began and ended, and the next physics step began
## (usec, 0 if it has not).
var _scripted := 0
var _drawing := 0
var _drawn := 0
var _physics := 0
var _had_hero := false
var _load_before := ""


func _ready() -> void:
	Perf.tracing = true
	Net.args["settings"] = "user://journey_settings.cfg"
	Net.args["profile"] = "user://journey_profile.json"
	Net.args["no-announce"] = "true"
	Net.args["no-lobby"] = "true"
	Net.args["character"] = "spearman"
	Net.args["name"] = "Probe"
	process_priority = -1000
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	_heart.start()
	_load_before = _load()
	tree.process_frame.connect(_frame)
	tree.node_added.connect(_on_node_added)
	# Who runs after every other node says when the scripts were done.
	var tail := Tail.new()
	tail.process_priority = 1000000
	tail.process_mode = Node.PROCESS_MODE_ALWAYS
	tail.done = func() -> void: _scripted = Time.get_ticks_usec()
	add_child(tail)
	RenderingServer.frame_pre_draw.connect(func() -> void: _drawing = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _drawn = Time.get_ticks_usec())
	tree.physics_frame.connect(func() -> void:
		if _physics == 0:
			_physics = Time.get_ticks_usec())
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_began = Time.get_ticks_usec()
	_last = _began
	_on = true
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	await _wait(1.0)
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	if not _start_server(port):
		printerr("[journey] the server does not start")
		tree.quit(1)
		return
	await _wait(1.5)
	_main.console.answered.connect(func(text: String, failed: bool) -> void:
		if failed:
			print("[journey] console: %s" % text))
	_main._connect("127.0.0.1:%d" % port)
	if not await _until(_in_match, 240.0):
		printerr("[journey] never got into the match")
		_finish(1)
		return
	_start_bots(port, int(Net.arg("bots", "0" if Net.has_arg("loading") else str(BOTS))))
	_world().autoplay = not Net.has_arg("loading")
	_cmd("undying on")
	_cmd("gold 3000")
	await _wait(8.0)
	if Net.has_arg("loading"):
		await _jump(Journey.planet_at(1))
		_finish(0)
		return
	var planets: Array[String] = []
	for i in int(Net.arg("planets", "3")):
		var id := Journey.planet_at(i)
		if not planets.is_empty() and id == Journey.planet_at(0):
			break  # round again: this game has fewer
		planets.append(id)
	var only := int(Net.arg("planet", "0"))
	var from := only - 1 if only > 0 else 0
	var to := only if only > 0 else planets.size()
	for i in range(from, to):
		if only > 1:
			await _jump(planets[i])
		# The third planet is where this journey turns home.
		var home := i == 2
		await _planet(i + 1)
		await _escape(i + 1, home)
		if not home:
			await _ship(i + 1)
	if only == 3 or (only == 0 and planets.size() > 2):
		_part = "way home and results"
		_stage = "results"
		await _wait(10.0)
	_finish(0)


func _exit_tree() -> void:
	_heart.stop()
	for pid in _bots:
		OS.kill(pid)


# --- The journey ---------------------------------------------------------------------

func _jump(planet: String) -> void:
	_part = "loading"
	_stage = "loading"
	_cmd("level %s" % planet)
	await _until(func() -> bool: return _world().loading_screen != null, 10.0)
	await _until(_in_match, 120.0)
	await _wait(5.0)


func _planet(n: int) -> void:
	_part = "planet %d" % n
	_stage = "planet %d: roam" % n
	_cmd("director on")
	_cmd("gold 3000")
	await _wait(float(Net.arg("roam", "50")))
	_stage = "planet %d: fight" % n
	_cmd("difficulty 6")
	await _wait(float(Net.arg("fight", "30")))
	_cmd("difficulty auto")
	_stage = "planet %d: boss" % n
	_cmd("tp boss")
	await _wait(2.0)
	_cmd("boss start")
	var view := _world().boss_view
	await _until(func() -> bool: return view.state.stage == "fight", 30.0)
	var seconds := float(Net.arg("boss", "75"))
	await _until(func() -> bool: return view.state.stage != "fight", seconds)
	if view.state.stage == "fight":
		_cmd("boss kill")
	_cmd("director off")


func _escape(n: int, home: bool) -> void:
	_part = "planet %d" % n
	_stage = "planet %d: escape" % n
	_cmd("killall")
	var view := _world().evacuation_view
	if not await _until(func() -> bool: return view.state.stage == "open", 90.0):
		print("[journey] planet %d: the landing zone never opened (%s)" % [n, view.state.stage])
		return
	if home:
		_order("home")
	# The bots walk there by themselves, the hero among them; whoever is lost on the way is put there.
	if not await _until(func() -> bool: return view.state.stage != "open", 30.0):
		_order("gather")
		await _wait(1.0)
	var gone := func() -> bool: return _world().in_flight() or _world().run_over
	if not await _until(gone, 30.0):
		_order("gather")
		await _until(gone, 200.0)


func _ship(n: int) -> void:
	_part = "ship %d" % n
	_stage = "ship %d" % n
	var there := func() -> bool: return not _world().in_flight() and _world().loading_screen == null
	if not await _until(there, 60.0):
		_cmd("flight")
		await _until(there, 60.0)
	await _wait(5.0)


func _in_match() -> bool:
	var world := _world()
	return world != null and world.local_player != null and world.loading_screen == null \
		and world.get_node_or_null("EffectWarmup") == null


func _start_server(port: int) -> bool:
	var a := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script",
		"res://tools/tests/run.gd", "--", "res://tools/tests/perf/journey_server.gd", "--server", "--local",
		"--port=%d" % port, "--no-lobby", "--no-announce", "--seed=%s" % Net.arg("seed", "21"),
		"--run-save=%s" % ProjectSettings.globalize_path("user://journey_run.json")])
	Net._local_secret = Crypto.new().generate_random_bytes(16).hex_encode()
	Net._local_server_port = port
	OS.set_environment(Net.HOST_SECRET_ENV, Net._local_secret)
	Net.local_server_pid = OS.create_process(OS.get_executable_path(), a)
	OS.unset_environment(Net.HOST_SECRET_ENV)
	if Net.local_server_pid <= 0:
		return false
	Net._record_local_server()
	return true


func _start_bots(port: int, count: int) -> void:
	for i in count:
		_bots.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "--", "--connect=127.0.0.1:%d" % port, "--bot", "--name=Bot%d" % i,
			"--settings=user://journey_bot%d.cfg" % i, "--profile=user://journey_bot%d.json" % i]))


func _order(what: String) -> void:
	var file := FileAccess.open(ORDERS, FileAccess.WRITE)
	file.store_string(what)
	file.close()


func _world() -> World:
	return _main.world if _main else null


func _cmd(line: String) -> void:
	_main.console.submit(line)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > until:
			return false
		await get_tree().process_frame
	return true


# --- The frames ----------------------------------------------------------------------

static func _load() -> String:
	var out: Array = []
	OS.execute("uptime", [], out)
	return "?" if out.is_empty() else str(out[0]).get_slice("average", 1).get_slice(":", 1).strip_edges()


func _on_node_added(node: Node) -> void:
	var script: Script = node.get_script()
	var kind: String = script.resource_path.get_file() if script else node.get_class()
	_added[kind] = _added.get(kind, 0) + 1


func _frame() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	# Where the frame's time went, the parts in the order they come.
	var scripts := maxf((_scripted - _last) / 1000.0, 0.0)
	var deferred := maxf((_drawing - _scripted) / 1000.0, 0.0) if _scripted > _last and _drawing > _scripted else 0.0
	var draw := maxf((_drawn - _drawing) / 1000.0, 0.0) if _drawing > _last else 0.0
	var physics := (now - _physics) / 1000.0 if _physics > 0 else 0.0
	var waiting := maxf(ms - scripts - deferred - draw - physics, 0.0)
	_physics = 0
	_last = now
	# What the player sees: the loading screen, the world by itself before the hero is in it, or the game.
	var world := _world()
	var covered := world != null and world.get_children().any(func(n: Node) -> bool: return n is LoadingScreen)
	var up := world == null or world.loading_screen != null
	var hero := world != null and world.local_player != null
	var appears := hero and not _had_hero
	_had_hero = hero
	var screen := "up" if up else "fading" if covered else "gone, no hero" if not hero \
		else "gone, the hero appears" if appears else "gone"
	var loading := up or covered
	var entrance := not loading and (not hero or appears)
	# What ran in it: the step under way as it began and every one begun since.
	var steps: Dictionary = {}
	var read_backs := 0
	# A step of the loading may last many frames; one of the play is over with its frame.
	if _going != "" and (loading or entrance):
		steps[_going] = true
	for step: Array in Perf.steps:
		var name: String = step[1]
		if name != "":
			steps[name] = true
			read_backs += int(name.begins_with("read back"))
		_going = name
	Perf.steps.clear()
	var pipes: Array = []
	var built := ""
	for i in PIPELINES.size():
		pipes.append(RenderingServer.get_rendering_info(PIPELINES[i]))
		var more: int = pipes[i] - _pipes_before[i]
		if more > 0:
			built += "%s%d " % ["cmsdx"[i], more]
	var resources := Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	var added := _added
	_added = {}
	var rid := get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_stalls.append_array(_heart.take())
	if _on:
		var part := "loading" if loading else "entrance" if entrance else _part
		(_frames.get_or_add(part, []) as Array).append(ms)
		if ms > LONG:
			var kinds: Array = added.keys()
			kinds.sort_custom(func(a: String, b: String) -> bool: return added[a] > added[b])
			var nodes := 0
			for kind: String in added:
				nodes += added[kind]
			_long.append({"part": part, "stage": part if loading or entrance else _stage, "screen": screen, "ms": ms,
				"t": (now - _began) / 1e6, "end": Time.get_unix_time_from_system(), "steps": steps.keys(),
				"pipes": built.strip_edges(), "read_backs": read_backs, "nodes": nodes,
				"made": ", ".join(kinds.slice(0, 3).map(func(k: String) -> String: return "%s x%d" % [k, added[k]])),
				"resources": int(resources - _resources_before), "scripts": scripts, "deferred": deferred, "draw": draw,
				"physics": physics, "waiting": waiting, "gpu": gpu})
	_pipes_before = pipes
	_resources_before = resources


# --- The report ----------------------------------------------------------------------

## How long, of the frame that ended at `end` (unix) and took `ms`, the worst stall among `stalls` covers.
static func _covered(stalls: Array, end: float, ms: float) -> float:
	var worst := 0.0
	for stall: Array in stalls:
		var both := minf(end, stall[0]) - maxf(end - ms / 1000.0, float(stall[0]) - float(stall[1]) / 1000.0)
		worst = maxf(worst, both * 1000.0)
	return worst


func _finish(code: int) -> void:
	_on = false
	var server: Array = []
	if FileAccess.file_exists(STALLS):
		for line: String in FileAccess.get_file_as_string(STALLS).split("\n", false):
			server.append([float(line.get_slice(" ", 0)), float(line.get_slice(" ", 1))])
	var typical: Dictionary = {}
	for part: String in _frames:
		var sorted: Array = (_frames[part] as Array).duplicate()
		sorted.sort()
		typical[part] = sorted[sorted.size() / 2]
	for record: Dictionary in _long:
		var client := _covered(_stalls, record.end, record.ms)
		var other := _covered(server, record.end, record.ms)
		var past: float = (record.ms - typical[record.part]) * 0.5
		record.machine = ""
		if client >= past or other >= past:
			record.machine = "client %.0f, server %.0f" % [client, other]
	var out := PackedStringArray([
		"| Part | Frames | Typical, ms | Over 33 ms | Over 50 ms | Over 100 ms | Longest, ms | Over 33 the machine's |",
		"|---|---:|---:|---:|---:|---:|---:|---:|"])
	for part: String in _frames:
		var all: Array = _frames[part]
		var counts: Array = STEPS_OF.map(func(limit: float) -> int:
			return all.filter(func(ms: float) -> bool: return ms > limit).size())
		var machine := _long.filter(func(r: Dictionary) -> bool: return r.part == part and r.machine != "").size()
		var row := "| %s | %d | %.1f | %d | %d | %d | %.0f | %d |" % ([part, all.size(), typical[part]] + counts
			+ [float(all.max()), machine])
		out.append(row)
		print("[journey] row %s" % row)
	out.append("")
	out.append("The loadings took %.1f s together." % ((_frames.get("loading", []) as Array).reduce(
		func(sum: float, ms: float) -> float: return sum + ms, 0.0) / 1000.0))
	out.append("")
	out.append("Frames over %d ms (at most 300, the longest first):" % int(LONG))
	out.append("")
	out.append("Of a frame's time: the scripts' processing, what they put off (deletions, tweens), drawing on the CPU,"
		+ " physics, and waiting (for the card, the screen or a processor). GPU is the card's work on the picture.")
	out.append("")
	out.append("Pipelines built: c canvas, m mesh, s surface, d at draw time (these hold the frame), x in the background.")
	out.append("Load of the machine as it began and ended: %s; %s. Shader cache: %s." % [_load_before, _load(),
		"the machine's" if OS.get_environment("COLD") == "0" else "empty at the start"])
	out.append("")
	out.append("| Stage | At, s | ms | Scripts | Put off | Draw | Physics | Waiting | GPU | The machine's (stalled ms) |"
		+ " Screen | Pipelines built | Read back | Nodes made | Resources made | Steps | Most made |")
	out.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---|---|---|---:|---:|---:|---|---|")
	var sorted := _long.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
	for r: Dictionary in sorted.slice(0, 300):
		var times: Array = [r.ms, r.scripts, r.deferred, r.draw, r.physics, r.waiting, r.gpu].map(func(v: float) -> String:
			return "%.0f" % v)
		out.append("| %s | %.1f | %s | %s | %s | %s | %d | %d | %d | %s | %s |" % [r.stage, r.t, " | ".join(times),
			r.machine, r.screen, r.pipes, r.read_backs, r.nodes, r.resources, "; ".join(r.steps.slice(0, 4)), r.made])
	var path := Net.arg("out", "user://journey.md")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string("\n".join(out) + "\n")
		file.close()
	print("[journey] table: %s" % ProjectSettings.globalize_path(path))
	_main._leave_game()
	Net.stop_local_server()
	get_tree().quit(code)


## Runs last of all nodes.
class Tail extends Node:
	var done: Callable

	func _process(_delta: float) -> void:
		done.call()
