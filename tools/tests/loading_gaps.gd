extends Node
## The loading screen never stands still: the game as it is started by hand (main menu, local server, lobby), headless
## and paced as on a 60 Hz screen, with the longest gap between two frames and the step of the loading that made it
## (Perf.step), from the moment a level is announced until the screen has gone. Three loadings: the first start from
## the menu, the next planet of the journey, and a rejoin. Fails if a step of the loading holds the main thread for
## STEP_LIMIT_MS, or a frame that only waits lasts WAIT_LIMIT_MS.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/loading_gaps.gd
##        --planet=ashen_coast  starts there, so that the journey's next planet is the other one
##        --fps=0               frames as fast as they come instead of 60 a second
##        --rows=20             how many of the longest gaps of each loading are printed
## PORT=... in the environment picks the port of the server.

## A step of the loading may take this long, ms. The aim is 33 ms a frame; the rest is room for a busy machine, so that
## only a step grown back into one long piece fails.
const STEP_LIMIT_MS := 90.0
## "engine, after ...": no step of the loading was running, the frame waited for the engine or a thread. That is at the
## mercy of whatever else the machine does, so only a wait no busy machine explains fails.
const WAIT_LIMIT_MS := 250.0
const GAP_AIM_MS := 33.0

var _main: Node
## Every frame since the start: [usec it began].
var _frames: Array[int] = []
var _failed := 0
var _port := 0


func _ready() -> void:
	Perf.tracing = true
	var tree := get_tree()
	# First of all who wait for a frame: connected before anything else awaits one.
	tree.process_frame.connect(func() -> void: _frames.append(Time.get_ticks_usec()))
	Engine.max_fps = int(Net.arg("fps", "60"))
	# Headless plays no sound and would load none: here the files are read as in a game.
	Sfx.enabled = true
	Net.args["settings"] = "user://loading_gaps_settings.cfg"
	Net.args["profile"] = "user://loading_gaps_profile.json"
	Net.args["no-announce"] = "true"
	Net.args["lobby-countdown"] = "0.2"
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	var planet: String = Net.arg("planet", Journey.planet_at(0))
	var other := Journey.planet_at(1) if planet == Journey.planet_at(0) else Journey.planet_at(0)
	# As long as somebody looks at the menu before pressing "Play".
	await _wait(2.0)
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()

	var from := Time.get_ticks_usec()
	_check("the local server starts",
		Net.launch_local_server(_port, ["--test-planet=%s" % planet, "--test-next-planet=%s" % other]), true)
	await _wait(1.0)
	_main._connect("127.0.0.1:%d" % _port)
	await _until(func() -> bool: return _main._lobby_screen != null and not _main._lobby.own_row().is_empty())
	# A moment in the lobby, as a player takes.
	await _wait(2.0)
	from = Time.get_ticks_usec()
	_main._lobby.send_ready(true)
	await _loaded()
	_report("first start on %s" % _named(planet), from)
	await _wait(2.0)

	from = Time.get_ticks_usec()
	_main.console.submit("level - 77")
	await _until(func() -> bool: return _main.world.loading_screen != null)
	await _loaded()
	_report("next planet, %s" % _named(other), from)
	await _wait(2.0)

	Net.server_lost.disconnect(_main._on_server_lost)
	Net.disconnect_from_server()
	Net.server_lost.connect(_main._on_server_lost)
	_main._leave_world()
	_main._remove_lobby()
	_main._show_menu()
	await _wait(1.0)
	from = Time.get_ticks_usec()
	_main._address = ""
	_main._connect("127.0.0.1:%d" % _port)
	await _loaded()
	_report("rejoin on %s" % _named(other), from)
	_check("on the planet of the journey", str(_main.world.level_info().get("planet", "-")), other)

	_main._leave_game()
	Net.stop_local_server()
	print("[test] loading_gaps: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	for path: String in ["user://loading_gaps_settings.cfg", "user://loading_gaps_profile.json"]:
		DirAccess.remove_absolute(path)
	tree.quit(1 if _failed > 0 else 0)


## Until the match is there and its loading screen has gone.
func _loaded() -> void:
	# A freed screen compares equal to null: its id says whether there has been one.
	var screen: Array = [0]
	await _until(func() -> bool:
		var world: World = _main.world
		if world == null:
			return false
		if screen[0] == 0:
			screen[0] = world.loading_screen.get_instance_id() if world.loading_screen else 0
			return false
		return not is_instance_id_valid(screen[0]) and world.loading_screen == null)
	_check("the loading ends", _main.world != null and _main.world.loading_screen == null, true)


## The frames of the loading begun after `from`: the longest gaps, and the longest each step took in one frame.
func _report(what: String, from: int) -> void:
	var steps: Array = Perf.steps
	# Announced: the first step of the screen or of the match after `from`.
	var begun := -1
	for s: Array in steps:
		if s[0] >= from and (s[1] == "client: match setup" or s[1] == "client: loading screen"):
			begun = s[0]
			break
	if begun < 0:
		_check("%s: announced" % what, false, true)
		return
	var gaps: Array = []  # [ms, step, ms of the step]
	var longest_of := {}
	var at := 0
	var doing := ""  # the last named step
	var last_frame := 0
	var total := 0.0
	var long := 0
	for i in range(1, _frames.size()):
		var start: int = _frames[i - 1]
		var end: int = _frames[i]
		if end < begun:
			continue
		if last_frame == 0:
			total = 0.0
		last_frame = end
		while at < steps.size() and steps[at][0] < start:
			if steps[at][1] != "":
				doing = steps[at][1]
			at += 1
		var mark := start
		var label := "engine, after " + doing
		var parts: Array = []  # [ms, step]
		var j := at
		while j < steps.size() and steps[j][0] < end:
			parts.append([(steps[j][0] - mark) / 1000.0, label])
			mark = steps[j][0]
			if steps[j][1] != "":
				doing = steps[j][1]
				label = steps[j][1]
			else:
				label = "engine, after " + doing
			j += 1
		parts.append([(end - mark) / 1000.0, label])
		for part: Array in parts:
			longest_of[part[1]] = maxf(longest_of.get(part[1], 0.0), part[0])
		parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var gap: float = (end - start) / 1000.0
		if gap > GAP_AIM_MS:
			long += 1
		var made := parts.slice(0, int(Net.arg("parts", "3"))).filter(func(part: Array) -> bool: return part[0] >= 1.0)
		gaps.append([gap, ", ".join(made.map(func(part: Array) -> String: return "%s %.0f" % [part[1], part[0]]))])
	var span: float = (last_frame - begun) / 1000.0
	gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[test] %s: %.0f ms, %d frames, longest gap %.0f ms, %d over %.0f ms" % [what, span, gaps.size(),
		gaps[0][0] if not gaps.is_empty() else 0.0, long, GAP_AIM_MS])
	for row: Array in gaps.slice(0, int(Net.arg("rows", "12"))):
		if row[0] > 20.0:
			print("    %6.1f ms  %s" % row)
	var names := longest_of.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return longest_of[a] > longest_of[b])
	if Net.has_arg("steps"):
		for step: String in names:
			if longest_of[step] >= 2.0:
				print("      step %6.1f ms  %s" % [longest_of[step], step])
	for step: String in names:
		if longest_of[step] > (WAIT_LIMIT_MS if step.begins_with("engine, after") else STEP_LIMIT_MS):
			_check("%s: \"%s\" takes %.0f ms in one frame" % [what, step, longest_of[step]], false, true)


static func _named(id: String) -> String:
	return id if id != "" else "the first planet"


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable) -> void:
	for i in 1200:
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("FAILED %s: got %s, expected %s" % [what, got, want])
