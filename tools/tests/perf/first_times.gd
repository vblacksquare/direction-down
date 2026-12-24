extends Node
## Client profile: every "first time" of a match, on a client that draws without a window, with a server of its own.
## For each it prints the longest frame, how much that is over the usual one, what was read from disk on the main thread
## and how many pipelines the renderer built. The table is sorted by the worst.
##
## Usage: tools/tests/perf.sh first_times [out.md] [switches]   (it starts the client with --embedded and a dummy debugger)
##        --only=a,b       only these parts: screens, heroes, enemies, objects, packs, alarms, weather, foreign, boss,
##                         escape, planet2, summary (default: all; planet2 without escape goes by the "level" command),
##                         and, only when named: appear (the heroes come, without their abilities), crab (nothing but
##                         the second planet's boss, on its planet), city (the third planet: its watchtowers and
##                         windows, and the Guardian with every attack) and grasp (the first hero's main ability,
##                         one use after another)
##        --again          does abilities, enemies and objects twice, so that what a thing costs anyway is told from
##                         what its first time costs
##        --out=file.md    where the table goes (default user://first_times.md)
##        --fps=N          paces the frames (default 0: as fast as they come, so that nothing hides in a waiting frame)
##        --seed=N         the seed of the match
##        --long-ticks=MS  the server says which of its ticks ran that long over (default 8)
## PORT=... picks the server's port.

const Spy := preload("res://tools/tests/lib/load_spy.gd")

var _main: Node
var _port := 0
var _only: PackedStringArray = []
var _rows: Array = []
## Frames of the step under way: {"ms", "cpu", "at"}.
var _frames: Array = []
var _last := 0
var _recording := false
## [usec, what] of what happened on the way, to say what the worst frame was doing.
var _events: Array = []
## The abilities whose keys were down in the last frame sent.
var _down: Array = []
## Nodes added since the last frame, what of their looks has been seen so far, and [usec, look] of each new one.
var _added: Array[Node] = []
var _seen: Dictionary = {}
var _new: Array = []
var _telegraphs: Dictionary = {}
var _boss_stage := ""
var _pipelines: Array = []
## What the hero is told to do (Player.scripted_input).
var _look_at: Variant = null  # Vector3 or null
var _move := Vector2.ZERO
var _press: Array[String] = []  # ability ids held or pressed
var _buttons := 0
var _once := 0
var _pitch := -0.15
var _yaw := 0.0
var _errors: Array[String] = []


func _ready() -> void:
	Spy.install()
	Perf.tracing = true
	var tree := get_tree()
	process_priority = -1000
	tree.process_frame.connect(_frame)
	tree.node_added.connect(func(node: Node) -> void:
		if node is GeometryInstance3D or node is CanvasItem:
			_added.append(node))
	Sfx.enabled = true
	Net.args["settings"] = "user://first_times_settings.cfg"
	Net.args["profile"] = "user://first_times_profile.json"
	Net.args["no-announce"] = "true"
	Net.args["no-lobby"] = "true"
	Net.args["character"] = "spearman"
	Net.args["name"] = "Probe"
	_only = Net.arg("only", "").split(",", false)
	_run.call_deferred()


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if _recording:
		var rid := get_viewport().get_viewport_rid()
		_frames.append({"ms": (now - _last) / 1000.0, "at": now, "pipes": _pipes(),
			"cpu": RenderingServer.viewport_get_measured_render_time_cpu(rid)
				+ RenderingServer.get_frame_setup_time_cpu()})
	_last = now
	_watch()
	_look_over(now)


## The kinds of material the renderer has not met before among what has just come: a new one is what makes it build.
func _look_over(now: int) -> void:
	for node in _added:
		if not is_instance_valid(node) or not node.is_inside_tree():
			continue
		for look: String in _looks_of(node):
			if not _seen.has(look):
				_seen[look] = true
				_new.append([now, "%s (%s)" % [look, node.get_class()]])
	_added = []


static func _looks_of(node: Node) -> Array[String]:
	var materials: Array = []
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D:
		mesh = node.multimesh.mesh if node.multimesh else null
	elif node is CPUParticles3D or node is GPUParticles3D:
		mesh = node.draw_pass_1 if node is GPUParticles3D else node.mesh
		if node is GPUParticles3D:
			materials.append(node.process_material)
	if node is GeometryInstance3D:
		materials.append(node.material_override)
		materials.append(node.material_overlay)
		if mesh:
			for i in mesh.get_surface_count():
				materials.append(node.get_surface_override_material(i) if node is MeshInstance3D
					and node.get_surface_override_material(i) else mesh.surface_get_material(i))
	elif node is CanvasItem:
		materials.append(node.material)
	var out: Array[String] = []
	for material: Variant in materials:
		if material is ShaderMaterial and material.shader:
			var shader: Shader = material.shader
			out.append(shader.resource_path if shader.resource_path != "" else "code %d" % hash(shader.code))
		elif material is BaseMaterial3D:
			var m := material as BaseMaterial3D
			out.append("standard t%d s%d c%d b%d%s%s%s%s%s%s" % [m.transparency, m.shading_mode, m.cull_mode, m.blend_mode,
				" emit" if m.emission_enabled else "", " tex" if m.albedo_texture else "",
				" billboard" if m.billboard_mode else "", " nodepth" if m.no_depth_test else "",
				" vertexcolor" if m.vertex_color_use_as_albedo else "", " metal" if m.metallic > 0.0 else ""])
	# The shape of the vertices and how they are drawn count too.
	var drawn := mesh.get_class() if mesh else node.get_class()
	if node is MultiMeshInstance3D or node is CPUParticles3D:
		drawn = "instanced " + drawn
	for i in out.size():
		out[i] = "%s on %s" % [out[i], drawn]
	return out


## What the server's news bring, so that the worst frame can be named.
func _watch() -> void:
	var world := _world()
	if world == null or world.boss_view == null:
		return
	for id: int in world.boss_view.telegraphs:
		if not _telegraphs.has(id):
			var data: Dictionary = world.boss_view.telegraphs[id].data
			_telegraphs[id] = true
			_note("attack %s" % data.get("attack", data.get("shape", "?")))
	var stage := "%s %d" % [world.boss_view.state.stage, world.boss_view.state.phase]
	if stage != _boss_stage:
		_boss_stage = stage
		_note("boss %s" % stage)


func _note(what: String) -> void:
	_events.append([Time.get_ticks_usec(), what])


## What the process holds: preloading more costs memory, and this says how much.
static func _print_memory(when: String) -> void:
	print("[first] memory %s: %.0f MB of the engine's, %.0f MB of textures and %.0f MB of buffers on the card" % [when,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1e6])


func _pipes() -> Array:
	var out: Array = []
	for what: int in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		out.append(RenderingServer.get_rendering_info(what))
	return out


# --- Running -------------------------------------------------------------------------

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


func _cmd(line: String) -> void:
	_main.console.submit(line)


## One "first time": `act` sets it off, and the frames of the next `seconds` are looked at.
## `loading`: it happens behind the loading screen, where a long frame is no hitch.
func _first(name: String, act: Callable, seconds := 1.5, settle := 0.5, loading := false) -> void:
	Engine.max_fps = int(Net.arg("fps", "0"))
	await _wait(settle)
	# The usual frame just before.
	_frames = []
	_recording = true
	await _wait(0.35)
	var usual := _median(_frames)
	_frames = []
	var pipes := _pipes()
	Perf.take_reads()
	_events = []
	_new = []
	var from := Time.get_ticks_usec()
	_last = from
	if act.is_valid():
		await act.call()
	await _wait(seconds)
	_recording = false
	var reads := Perf.take_reads()
	var after := _pipes()
	var worst := {}
	for frame: Dictionary in _frames:
		if worst.is_empty() or frame.ms > worst.ms:
			worst = frame
	if worst.is_empty():
		return
	var during := _median(_frames)
	var over: float = worst.ms - maxf(usual, during)
	var about := ""
	for event: Array in _events:
		if event[0] < worst.at:
			about = "%s %.1f s before" % [event[1], (worst.at - event[0]) / 1e6]
	# What came in the worst frame or just before it.
	var new_then: Array = []
	var began: float = worst.at - worst.ms * 1000.0 - 100000.0
	for e: Array in _new:
		if e[0] >= began and e[0] <= worst.at:
			new_then.append((e[1] as String).replace("res://", ""))
	var on_main := {}
	var off_main := 0
	for read: Array in reads:
		if read[1]:
			on_main[str(read[0])] = true
		else:
			off_main += 1
	var built: Array = []
	for i in pipes.size():
		built.append(int(after[i]) - int(pipes[i]))
	var long := 0
	for frame: Dictionary in _frames:
		if frame.ms - maxf(usual, during) > 8.0:
			long += 1
	var row := {"name": name, "worst": worst.ms, "usual": maxf(usual, during), "over": over, "cpu": worst.cpu,
		"long": long, "reads": on_main.keys(), "off": off_main, "built": built, "about": about, "loading": loading, "new": new_then}
	_rows.append(row)
	print("[first] %-46s worst %6.1f  over %6.1f  render cpu %6.1f  long %2d  built %s  main reads %d  %s" % [name,
		worst.ms, over, worst.cpu, long, _built(built), on_main.size(), about])
	if not loading:
		for path: String in on_main:
			print("[first]       read on the main thread: %s" % path)
		for look: String in new_then if over > 8.0 else []:
			print("[first]       new in that frame: %s" % look)


static func _built(built: Array) -> String:
	return "c%d m%d s%d d%d x%d" % built


static func _median(frames: Array) -> float:
	if frames.is_empty():
		return 0.0
	var times: Array = frames.map(func(f: Dictionary) -> float: return f.ms)
	times.sort()
	return times[times.size() / 2]


# --- The hero -----------------------------------------------------------------------

func _drive(p: Player) -> Array:
	var yaw := _yaw
	var pitch := _pitch
	if _look_at != null:
		var from := p.eye()
		var d: Vector3 = (_look_at as Vector3) - from
		yaw = PlayerMotor.yaw_to(from, _look_at)
		pitch = atan2(d.y, Vector2(d.x, d.z).length())
	# As the keys say it (player.gd): a held ability every frame it is pressed, the others only as the key goes down.
	var pressed: Array = []
	for id: String in _press:
		if p.ability_state.has(id) and ((Content.abilities[id] as AbilityDef).hold or id not in _down):
			pressed.append(Abilities.index_of(id))
	_down = _press.duplicate()
	var buttons := _buttons | _once
	_once = 0
	return [p.seq, _move.x, _move.y, yaw, pitch, buttons, pressed, p.world.enemy_view.view_tick(Time.get_ticks_msec() / 1000.0)]


func _take_hero() -> void:
	var p := _hero()
	if p:
		p.scripted_input = _drive.bind(p)
		p.yaw = _yaw
		p.pitch = _pitch


func _still() -> void:
	_look_at = null
	_move = Vector2.ZERO
	_press = []
	_buttons = 0


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame


func _ahead(metres: float, side := 0.0) -> Vector3:
	var p := _hero()
	var at := p.position + Basis(Vector3.UP, _yaw) * Vector3(side, 0.0, -metres)
	at.y = _world().level.height_at(at.x, at.z)
	return at


## The hero looks at the ground this far ahead: what the console places goes there.
func _aim_ground(metres: float) -> void:
	_look_at = _ahead(metres)
	await _wait(0.25)


func _clear() -> void:
	_cmd("killall")
	await _wait(0.2)
	_cmd("despawn")
	await _wait(0.8)


# --- The match ----------------------------------------------------------------------

func _run() -> void:
	var tree := get_tree()
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	await _wait(1.0)
	_port = int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	var planets := [Journey.planet_at(0), Journey.planet_at(1)]
	var more := PackedStringArray(["--seed=%s" % Net.arg("seed", "21"), "--test-evacuation=9", "--long-ticks=%s" % Net.arg("long-ticks", "8"),
		"--run-save=%s" % ProjectSettings.globalize_path("user://first_times_run.json")])
	var started := _start_server(_port, more) if "city" in _only else Net.launch_local_server(_port, more)
	if not started:
		printerr("[first] the server does not start")
		tree.quit(1)
		return
	await _wait(1.5)
	_main.console.answered.connect(func(text: String, failed: bool) -> void:
		if failed:
			_errors.append(text)
			print("[first] console: %s" % text))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _first("the match begins", func() -> void:
		_main._connect("127.0.0.1:%d" % _port)
		await _until(func() -> bool: return _hero() != null and _world().loading_screen == null, 240.0)
		, 3.0, 0.0, true)
	if _hero() == null:
		printerr("[first] never got into the match")
		_finish(1)
		return
	_print_memory("as the match begins")
	_take_hero()
	_cmd("director off")
	_cmd("gold 100000")
	await _clear()
	await _first("idle", Callable(), 3.0, 3.0)

	if _wants("screens"):
		await _screens()
	if _wants("heroes"):
		await _heroes(true)
	elif "appear" in _only:
		await _heroes(false)
	if "grasp" in _only:
		await _grasp()
	if _wants("enemies"):
		await _enemies(planets[0], "planet 1")
	if _wants("objects"):
		await _objects()
	if _wants("packs"):
		await _packs()
	if _wants("alarms"):
		await _alarms()
	if _wants("weather"):
		await _weathers("planet 1")
	if _wants("foreign"):
		await _foreign_boss(planets[1])
	if _wants("boss"):
		await _boss("planet 1")
		if _wants("escape"):
			await _escape("planet 1")
	if _wants("planet2"):
		await _second_planet(planets[1])
		if _wants("boss"):
			await _boss("planet 2")
			if _wants("escape"):
				await _escape("planet 2")
	if "crab" in _only:
		await _straight_to(planets[1])
		await _boss("planet 2")
	if "city" in _only:
		await _straight_to(Journey.planet_at(2))
		await _city()
	if _wants("summary"):
		await _summary()
	_finish(0)


func _wants(part: String) -> bool:
	return _only.is_empty() or part in _only


## The server that also takes the city part's orders (first_times_server.gd): started the way
## Net.launch_local_server starts one, but through run.gd, so that this player is still its host.
func _start_server(port: int, more: PackedStringArray) -> bool:
	var a := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script",
		"res://tools/tests/run.gd", "--", "res://tools/tests/perf/first_times_server.gd", "--server", "--local",
		"--port=%d" % port, "--invulnerable", "--no-lobby", "--no-announce"])
	a.append_array(more)
	Net._local_secret = Crypto.new().generate_random_bytes(16).hex_encode()
	Net._local_server_port = port
	OS.set_environment(Net.HOST_SECRET_ENV, Net._local_secret)
	Net.local_server_pid = OS.create_process(OS.get_executable_path(), a)
	OS.unset_environment(Net.HOST_SECRET_ENV)
	if Net.local_server_pid <= 0:
		return false
	Net._record_local_server()
	return true


func _order(what: String) -> void:
	var file := FileAccess.open("user://first_times_orders", FileAccess.WRITE)
	file.store_string(what)
	file.close()


## The last city: a watchtower that sees the hero, what it calls, its lamp shot out, the windows at their darkest,
## and the Guardian with every attack cast by name, twice, so that the first is told from the second.
func _city() -> void:
	await _first("city: idle", Callable(), 4.0, 2.0)
	var watch: GDScript = load("res://mods/core/city_watch.gd")
	var lamp: Dictionary = {}
	var from := _hero().position
	for e: Dictionary in _world().entities.list.values():
		if e.def == watch.LAMP and (lamp.is_empty()
				or from.distance_squared_to(e.position) < from.distance_squared_to(lamp.position)):
			lamp = e
	if lamp.is_empty():
		print("[first] city: no watchtower")
	else:
		var stand := func(seconds: float) -> void:
			for i in int(seconds / 0.2):
				var at: Vector3 = watch.spot(lamp.state, _world().run_time)
				_cmd("tp %f %f" % [at.x, at.z])
				_look_at = (lamp.position as Vector3) if i % 10 < 5 else _ahead(8.0)
				await _wait(0.2)
		await _first("city: the tower sees a hero", stand.bind(4.0), 1.0, 0.5)
		await _first("city: the tower calls again", stand.bind(10.0), 1.0, 0.0)
		await _first("city: what it called", Callable(), 6.0, 0.0)
		await _clear()
		_look_at = lamp.position
		await _first("city: a lamp is shot out", _order.bind("lamp %d" % lamp.id), 4.0)
	_cmd("time 600")
	await _first("city: the windows at their last", Callable(), 4.0, 0.0)
	_still()
	await _guardian()


func _guardian() -> void:
	await _clear()
	_cmd("tp boss")
	await _wait(1.5)
	var view := _world().boss_view
	_look_at = view.point() + Vector3(0.0, 6.0, 0.0)
	await _first("city: boss called", _cmd.bind("boss start"), 2.0, 1.5)
	await _first("city: boss lands", Callable(), 6.0, 0.0)
	await _until(func() -> bool: return view.state.stage == "fight", 30.0)
	_order("quiet q")
	await _wait(3.0)
	# [metres to stand off, attack], phase by phase; the shares of health that begin the next.
	var phases := [
		[[10.0, "guardian_lash"], [12.0, "guardian_hammer"], [18.0, "guardian_fissure"], [24.0, "guardian_leap"]],
		[[16.0, "guardian_toll"], [20.0, "guardian_masonry"], [13.0, "guardian_flail"], [24.0, "guardian_vault"]],
		[[24.0, "guardian_gaze"], [24.0, "guardian_crown"], [18.0, "guardian_quake"], [20.0, "guardian_erupt"]],
	]
	var shares := [0.62, 0.28]
	for i in phases.size():
		if i > 0:
			await _first("city: to phase %d" % (i + 1), _hurt_boss.bind(shares[i - 1]), 6.0)
			_order("quiet q")
			await _clear_around()
		for cast: Array in phases[i]:
			for round: String in ["", " (again)"]:
				await _stand_off(cast[0])
				await _first("city: %s%s" % [cast[1].trim_prefix("guardian_"), round],
					_order.bind("cast %s" % cast[1]), 6.0, 0.3)
			await _clear_around()
	await _first("city: boss dies", _cmd.bind("boss kill"), 9.0)


func _stand_off(metres: float) -> void:
	var view := _world().boss_view
	var at: Variant = view.boss_position()
	if at == null:
		return
	var away: Vector3 = (at as Vector3) + Vector3(0.0, 0.0, metres)
	_cmd("tp %f %f" % [away.x, away.z])
	await _wait(0.3)
	_look_at = (at as Vector3) + Vector3(0.0, 5.0, 0.0)


## Everything but the boss goes: what an attack or a tower brought would crowd the next one's picture.
func _clear_around() -> void:
	for kind: String in ["spider", "wisp", "army_bulwark", "army_mortar", "army_herald"]:
		_cmd("despawn %s" % kind)
	await _wait(0.3)


## To a planet by the "level" command and nothing else, for the second planet's boss alone.
func _straight_to(planet: String) -> void:
	_cmd("level %s" % planet)
	await _until(func() -> bool: return _world().loading_screen != null, 10.0)
	await _until(func() -> bool: return _world().loading_screen == null, 240.0)
	await _wait(5.0)
	_take_hero()
	_cmd("director off")
	_cmd("undying on")


func _rounds() -> Array[String]:
	return ["", " (again)"] if Net.has_arg("again") else [""]


## The boss of another planet, which the match has not loaded yet: called by the console here, by a mod in a game.
func _foreign_boss(planet: String) -> void:
	_still()
	await _clear()
	for id: String in BossFight.bosses(planet):
		await _aim_ground(14.0)
		_cmd("tp boss")
		await _wait(1.0)
		_look_at = _world().boss_view.point() + Vector3(0.0, 4.0, 0.0)
		await _first("another planet's boss %s is called" % id,
			_cmd.bind("eval world.boss_fight.call_boss(\"%s\", world.boss_fight.point())" % id), 6.0)
		await _clear()


func _screens() -> void:
	for i in 2:
		var tag := "first" if i == 0 else "second"
		await _first("Tab sheet (%s)" % tag, func() -> void: Input.action_press("stat_sheet"), 1.0)
		Input.action_release("stat_sheet")
		await _first("Tab sheet closed (%s)" % tag, Callable(), 0.6, 0.0)
	await _first("Esc menu", _key.bind(KEY_ESCAPE), 1.0)
	await _first("Esc menu closed", _key.bind(KEY_ESCAPE), 0.8)
	await _first("Esc menu (second)", _key.bind(KEY_ESCAPE), 0.8)
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	await _first("chat", _key.bind(KEY_ENTER), 0.8)
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	await _first("console", _key.bind(KEY_QUOTELEFT), 0.8)
	await _key(KEY_QUOTELEFT)
	await _wait(0.4)
	await _first("phrase wheel", func() -> void: Input.action_press(PhraseWheel.ACTION), 0.8)
	Input.action_release(PhraseWheel.ACTION)
	await _wait(0.4)
	await _first("ping", func() -> void:
		Input.action_press(Pings.ACTION)
		await get_tree().process_frame
		Input.action_release(Pings.ACTION), 1.0)


## Every hero's abilities at a few tough enemies.
func _heroes(casting: bool) -> void:
	for character: CharacterDef in Content.characters.values():
		if not character.selectable:
			continue
		_still()
		await _clear()
		await _first("hero %s appears" % character.id, _cmd.bind("character %s" % character.id), 2.5)
		if not casting:
			continue
		_take_hero()
		_cmd("undying on")
		_cmd("infinitemana on")
		_cmd("nocooldowns on")
		await _wait(1.0)
		for id: String in _hero().ability_state.keys():
			var def: AbilityDef = Content.abilities[id]
			for again: String in _rounds():
				await _aim_ground(7.0)
				_cmd("spawn golem 2 fiery 20")
				await _wait(1.6)
				_look_at = _ahead(6.0) + Vector3(0.0, 1.0, 0.0)
				await _first("%s: %s%s" % [character.id, id, again], func() -> void:
					if def.zone > 0.0:
						_press = [id]
						await _wait(0.4)
						Input.action_press(ZoneAim.CONFIRM)
						await get_tree().process_frame
						await get_tree().process_frame
						Input.action_release(ZoneAim.CONFIRM)
					else:
						_press = [id]
					, 2.0)
				_press = []
				await _wait(0.3)
				await _clear()
		_cmd("nocooldowns off")
	_cmd("character spearman")
	await _wait(2.0)
	_take_hero()


## The first hero's main ability, one use after another: on nobody, and on a knot of enemies.
func _grasp() -> void:
	_cmd("character spearman")
	await _wait(2.0)
	_take_hero()
	for cheat: String in ["undying on", "infinitemana on", "nocooldowns on"]:
		_cmd(cheat)
	for i in 6:
		await _aim_ground(9.0)
		if i >= 2:
			_cmd("spawn spider 12")
			_cmd("spawn golem 4")
			await _wait(1.6)
		_look_at = _ahead(8.0) + Vector3(0.0, 1.0, 0.0)
		await _first("grasp %d, on %s" % [i, "nobody" if i < 2 else "a knot"], func() -> void:
			_press = ["ghost_grasp"]
			await _wait(0.4)
			Input.action_press(ZoneAim.CONFIRM)
			await get_tree().process_frame
			await get_tree().process_frame
			Input.action_release(ZoneAim.CONFIRM)
			, 2.5)
		_press = []
		await _wait(1.0)
		await _clear()


func _enemies(planet: String, tag: String) -> void:
	_still()
	await _clear()
	var bosses: Array[String] = BossFight.bosses(planet)
	for def: EnemyDef in Content.enemies.values():
		if not def.boss.is_empty() or def.id in bosses:
			continue
		for again: String in _rounds():
			await _aim_ground(8.0)
			await _first("%s: enemy %s%s" % [tag, def.id, again], _cmd.bind("spawn %s 3" % def.id), 3.2)
			await _first("%s: enemy %s dies%s" % [tag, def.id, again], _cmd.bind("killall"), 1.2, 0.0)
			await _clear()
	for elite: EliteDef in Content.elites.values():
		for again: String in _rounds():
			await _aim_ground(8.0)
			await _first("%s: elite %s%s" % [tag, elite.id, again], _cmd.bind("spawn spider 3 %s" % elite.id), 3.0)
			await _first("%s: elite %s dies%s" % [tag, elite.id, again], _cmd.bind("killall"), 1.2, 0.0)
			await _clear()
	await _first("%s: 120 enemies at once" % tag, func() -> void:
		_cmd("spawn spider 90")
		_cmd("spawn wisp 30"), 3.0)
	await _clear()


func _objects() -> void:
	_still()
	await _clear()
	_cmd("gold 100000")
	for def: MapObjectDef in Content.map_objects.values():
		for again: String in _rounds():
			await _aim_ground(3.2)
			await _first("object %s placed%s" % [def.id, again], _cmd.bind("object %s" % def.id), 1.2)
			var at := _ahead(3.2)
			_look_at = at + Vector3(0.0, 0.8, 0.0)
			await _wait(0.4)
			await _first("object %s used%s" % [def.id, again], func() -> void:
				_once = NetConst.BTN_INTERACT
				await _wait(0.7)
				_once = NetConst.BTN_INTERACT, 2.0)
			var trade := _world().hud.get_node_or_null("TradePanel") if _world().hud else null
			if trade:
				trade.close()
			await _clear()
			_look_at = null
			_move = Vector2(0.0, -1.0)
			await _wait(0.6)
			_move = Vector2.ZERO
			_yaw = wrapf(_yaw + 0.5, -PI, PI)


## The cards of each pack, in a crowd that is being fought.
func _packs() -> void:
	_still()
	_cmd("undying on")
	_cmd("infinitemana on")
	_cmd("nocooldowns on")
	var packs: Dictionary = {}
	for def: ItemDef in Content.items.values():
		if def.pack != "" and not def.hidden and def.chest_allowed:
			(packs.get_or_add(def.pack, []) as Array).append(def.id)
	# The first blows of the match with no card at all, one thing at a time: what is compiled then is not a card's.
	await _clear()
	_cmd("clearitems")
	await _aim_ground(6.0)
	_cmd("spawn spider 30 - 4")
	_cmd("spawn golem 3 fiery 6")
	await _wait(1.0)
	for id: String in _hero().ability_state.keys():
		await _first("no cards: %s" % id, func() -> void:
			var target: Variant = _nearest()
			_look_at = target if target != null else _ahead(6.0)
			_press = [id]
			await _wait(0.55)
			_press = []
			, 1.5)
	await _first("no cards: jumped", func() -> void:
		_buttons = NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD
		await _wait(0.5)
		_buttons = 0
		, 1.0)
	for pack: String in packs:
		await _clear()
		_cmd("clearitems")
		await _aim_ground(6.0)
		await _first("pack %s: cards taken" % pack, func() -> void:
			for id: String in packs[pack]:
				_cmd("give %s 3" % id)
				await _wait(0.05)
			, 1.5)
		_cmd("spawn spider 30 - 4")
		_cmd("spawn golem 3 fiery 6")
		await _wait(1.0)
		await _first("pack %s: fought with" % pack, func() -> void:
			var ids: Array = _hero().ability_state.keys()
			for round in 2:
				for id: String in ids:
					var target: Variant = _nearest()
					_look_at = target if target != null else _ahead(6.0)
					_press = [id]
					await _wait(0.55)
					_press = []
			_buttons = NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD
			await _wait(0.5)
			_buttons = 0
			, 1.5)
	await _clear()
	_cmd("clearitems")
	_cmd("nocooldowns off")
	_still()


func _nearest() -> Variant:
	var found: Variant = _world().bot_find_enemy(_hero().position)
	return found + Vector3(0.0, 0.4, 0.0) if found != null else null


func _alarms() -> void:
	_still()
	await _clear()
	_cmd("director on")
	for def: AlarmDef in Content.alarms.values():
		await _first("alarm %s" % def.id, _cmd.bind("eval world.director.alarms.raise(\"%s\")" % def.id), 6.0)
		await _clear()
	_cmd("difficulty 8")
	await _first("director at difficulty 8", Callable(), 8.0, 0.0)
	_cmd("difficulty auto")
	_cmd("director off")
	await _clear()


func _weathers(tag: String) -> void:
	for def: WeatherDef in Content.weathers.values():
		_look_at = _ahead(20.0) + Vector3(0.0, 8.0, 0.0)
		await _first("%s: weather %s" % [tag, def.id], _cmd.bind("weather %s" % def.id), 5.0)
	_cmd("weather clear")
	_look_at = null


func _boss(tag: String) -> void:
	_still()
	await _clear()
	_cmd("cleareffects")
	_cmd("tp boss")
	await _wait(1.0)
	var at := _world().boss_view.point()
	_look_at = at + Vector3(0.0, 4.0, 0.0)
	_boss_stage = ""
	_telegraphs.clear()
	await _first("%s: boss called" % tag, _cmd.bind("boss start"), 3.0, 1.5)
	await _first("%s: boss lands" % tag, Callable(), 5.0, 0.0)
	var view := _world().boss_view
	await _until(func() -> bool: return view.state.stage == "fight", 20.0)
	await _first("%s: boss phase 1" % tag, _watch_boss, 18.0, 0.0)
	for share: float in [0.62, 0.3]:
		if view.state.stage != "fight":
			break
		await _first("%s: boss to %d%%" % [tag, int(share * 100.0)], _hurt_boss.bind(share), 3.0)
		await _first("%s: boss attacks at %d%%" % [tag, int(share * 100.0)], _watch_boss, 18.0, 0.0)
	await _first("%s: boss dies" % tag, _cmd.bind("boss kill"), 5.0)


## Stands off the boss and looks at it, so that its attacks come into view.
func _watch_boss() -> void:
	var view := _world().boss_view
	for k in 3:
		var at: Variant = view.boss_position()
		if at == null:
			return
		var away: Vector3 = at + Basis(Vector3.UP, k * 1.9) * Vector3(0.0, 0.0, 16.0 if k != 1 else 7.0)
		_cmd("tp %f %f" % [away.x, away.z])
		for i in 12:
			await _wait(0.4)
			var now: Variant = view.boss_position()
			if now != null:
				_look_at = (now as Vector3) + Vector3(0.0, 3.0, 0.0)


func _hurt_boss(share: float) -> void:
	var state: Dictionary = _world().boss_view.state
	var by: float = float(state.hp) - float(state.max_hp) * share
	if by > 0.0:
		_cmd("damage %f enemies pure" % by)


## The way off the planet: the zone, the countdown with the fog, the fire, and aboard the ship.
func _escape(tag: String) -> void:
	_still()
	var view := _world().evacuation_view
	await _first("%s: ship aims" % tag, Callable(), 4.0, 0.0)
	if not await _until(func() -> bool: return view.state.stage == "open", 60.0):
		print("[first] %s: the landing zone never opened (%s)" % [tag, view.state.stage])
		return
	var center: Vector3 = view.state.center
	_cmd("tp %f %f" % [center.x + 1.0, center.z + 1.0])
	await _wait(1.0)
	await _first("%s: countdown begins" % tag, func() -> void: _once = NetConst.BTN_INTERACT, 2.5)
	_look_at = center + Vector3(30.0, 6.0, 0.0)
	await _first("%s: fog closes in" % tag, Callable(), 5.0, 0.0)
	await _first("%s: departure and hellfire" % tag, func() -> void:
		await _until(func() -> bool: return view.state.stage in ["burning", "over", "none"] or _world().in_flight(), 30.0)
		, 6.0, 0.0)
	await _first("%s: aboard the ship" % tag, func() -> void:
		await _until(func() -> bool: return _world().in_flight() and _world().loading_screen == null, 40.0)
		, 3.0, 0.0)


func _second_planet(planet: String) -> void:
	_still()
	await _wait(1.0)
	_take_hero()
	if _world().in_flight():
		for i in 3:
			_yaw = i * 2.1
			await _first("ship: look around %d" % i, func() -> void: _look_at = _ahead(3.0, 1.0), 1.5)
		_look_at = null
		await _first("ship: jump to the next planet", func() -> void:
			_cmd("flight")
			await _until(func() -> bool: return not _world().in_flight() and _world().loading_screen == null, 60.0)
			, 3.0, 0.5, true)
	else:
		await _first("next planet", func() -> void:
			_cmd("level %s" % planet)
			await _until(func() -> bool: return _world().loading_screen != null, 10.0)
			await _until(func() -> bool: return _world().loading_screen == null, 60.0)
			, 3.0, 0.5, true)
	await _wait(3.0)
	_take_hero()
	_cmd("director off")
	_cmd("undying on")
	_cmd("gold 100000")
	await _clear()
	await _first("planet 2: idle", Callable(), 3.0, 1.0)
	await _enemies(planet, "planet 2")
	await _weathers("planet 2")
	var tide: LevelTide = _world().level.tide
	if tide:
		_look_at = _ahead(30.0)
		await _first("planet 2: the tide", func() -> void:
			for step in 8:
				_cmd("time +45")
				await _wait(0.8)
			, 2.0)
		_cmd("time 60")


func _summary() -> void:
	_still()
	await _wait(2.0)
	await _first("run summary", _cmd.bind("win"), 4.0)


# --- The report ----------------------------------------------------------------------

func _finish(code: int) -> void:
	_recording = false
	var again: Dictionary = {}
	for r: Dictionary in _rows:
		if r.name.ends_with(" (again)"):
			again[r.name.trim_suffix(" (again)")] = r
	var rows := _rows.filter(func(r: Dictionary) -> bool: return not r.name.ends_with(" (again)"))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.over > b.over if a.loading == b.loading else b.loading)
	var head := "| First time | Worst frame, ms | Over the usual, ms | Second time, over | Frames 8 ms over |" \
		+ " Render CPU of it, ms | Pipelines built (canvas, mesh, surface, draw, special) | Read on the main thread | When |"
	var out := PackedStringArray([head, "|---|---:|---:|---:|---:|---:|---|---|---|"])
	var over := 0
	for r: Dictionary in rows:
		# With a second time, what counts is how much more the first one costs than that.
		var more: float = r.over - maxf(again[r.name].over, 0.0) if again.has(r.name) else r.over
		over += int(more > 8.0 and not r.loading)
		var reads: Array = r.reads.map(func(p: String) -> String: return p.get_file())
		if reads.size() > 4:
			reads = reads.slice(0, 4) + ["+%d" % (reads.size() - 4)]
		var second: String = "%.1f" % again[r.name].over if again.has(r.name) else ""
		out.append("| %s | %.1f | %.1f | %s | %d | %.1f | %d %d %d %d %d | %s | %s |" % ([
			r.name + (" (loading screen)" if r.loading else ""), r.worst, r.over, second, r.long, r.cpu] + r.built
			+ [", ".join(reads), r.about]))
	out.append("")
	out.append("%d steps, %d over 8 ms; console errors: %d" % [rows.size(), over, _errors.size()])
	var path := Net.arg("out", "user://first_times.md")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string("\n".join(out) + "\n")
		file.close()
	print("\n".join(out.slice(0, 40)))
	print("[first] table: %s" % ProjectSettings.globalize_path(path))
	print(out[-1])
	_main._leave_game()
	Net.stop_local_server()
	get_tree().quit(code)
