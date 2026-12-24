extends Node
## What a frame of a real match costs the client's processor, script by script (tools/views/match.sh): the game's own
## main scene joins a server, plays by itself (--autoplay), and every script's per-frame work is taken over and timed.
## Then what the whole frame costs with the interface and without it, by turns.
##
## Extra arguments: --frames=N measured frames, --settle=S seconds after the hero is in.

var _frames := 600
var _settle := 10.0
var _main: Node
var _waited := 0.0
var _count := 0
var _taken: Array = []  # [node, path]
var _taken_physics: Array = []
var _spent: Dictionary = {}  # path -> usec
var _drawn: Dictionary = {}  # path -> draw signals
var _sums := {"process": 0.0, "cpu": 0.0, "gpu": 0.0, "frame": 0.0, "draws": 0.0, "enemies": 0.0}
var _state := 0  # 0: waiting, 1: scripts, 2: interface on and off
var _last_usec := 0
var _turn := 0
var _turns: Array = [[], []]
var _turns_cpu: Array = [[], []]
var _block: Array = []
var _block_cpu: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After everything else: what it takes over runs where the engine would have run it, at the end of the frame.
	process_priority = 1000
	process_physics_priority = 1000
	_frames = int(Net.arg("frames", "600"))
	_settle = float(Net.arg("settle", "10"))
	if Net.has_arg("preset"):
		_preset.call_deferred(Net.arg("preset"))
	get_tree().change_scene_to_file.call_deferred("res://src/main.tscn")


## The preset to play with: put on once the game has read its settings.
func _preset(id: String) -> void:
	for i in 3:
		await get_tree().process_frame
	Settings.set_preset(id)


func _process(delta: float) -> void:
	_main = get_tree().current_scene
	var world: World = _main.get("world") if _main else null
	var in_match := world != null and world.local_player != null and world.loading_screen == null \
		and not world.loading_level
	match _state:
		0:
			if in_match:
				_waited += delta
			if _waited >= _settle:
				RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
				_take_over(get_tree().root)
				get_tree().node_added.connect(_take_later)
				_watch_draws(get_tree().root)
				_state = 1
		1:
			_drive(delta, _taken, "_process")
			_measure_frame(world)
			_count += 1
			if _count >= _frames:
				_report()
				_give_back()
				_state = 2
				_count = 0
		2:
			_alternate(world)


func _physics_process(delta: float) -> void:
	if _state == 1:
		_drive(delta, _taken_physics, "_physics_process")


func _drive(delta: float, list: Array, method: String) -> void:
	for i in range(list.size() - 1, -1, -1):
		if not is_instance_valid(list[i][0]):
			list.remove_at(i)
	for entry: Array in list:
		var node: Node = entry[0]
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.can_process():
			continue
		var t := Time.get_ticks_usec()
		node.call(method, delta)
		var key := "%s %s" % [entry[1], method.trim_prefix("_")]
		_spent[key] = _spent.get(key, 0) + Time.get_ticks_usec() - t


func _take_later(node: Node) -> void:
	_take_one.call_deferred(node)
	_watch_one.call_deferred(node)


func _take_over(node: Node) -> void:
	_take_one(node)
	for child: Node in node.get_children():
		_take_over(child)


func _take_one(node: Variant) -> void:
	if not is_instance_valid(node) or node == self:
		return
	var script: Script = node.get_script()
	if script == null:
		return
	var path := script.resource_path.get_file()
	if path == "":
		path = "%s (inner)" % node.get_class()
	if node.has_method("_process") and node.is_processing():
		node.set_process(false)
		_taken.append([node, path])
	if node.has_method("_physics_process") and node.is_physics_processing():
		node.set_physics_process(false)
		_taken_physics.append([node, path])


func _give_back() -> void:
	get_tree().node_added.disconnect(_take_later)
	for entry: Array in _taken:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).set_process(true)
	for entry: Array in _taken_physics:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).set_physics_process(true)


func _watch_draws(node: Node) -> void:
	_watch_one(node)
	for child: Node in node.get_children():
		_watch_draws(child)


func _watch_one(node: Variant) -> void:
	if not is_instance_valid(node) or not node is CanvasItem:
		return
	var script: Script = node.get_script()
	var key: String = script.resource_path.get_file() if script else node.get_class()
	var counted := func() -> void:
		if _state == 1:
			_drawn[key] = _drawn.get(key, 0) + 1
	(node as CanvasItem).draw.connect(counted)


func _measure_frame(world: World) -> void:
	var rid := get_viewport().get_viewport_rid()
	_sums.process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_sums.cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	_sums.gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_sums.draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_sums.enemies += world.enemy_view.cur.size() if world and world.enemy_view else 0
	var now := Time.get_ticks_usec()
	if _last_usec > 0:
		_sums.frame += (now - _last_usec) / 1000.0
	_last_usec = now


func _report() -> void:
	var n := float(_count)
	print("[match] frames=%d enemies=%.0f frame %.2f ms, process %.2f, render cpu %.2f, gpu %.2f, draws %.0f" % [
		_count, _sums.enemies / n, _sums.frame / n, _sums.process / n, _sums.cpu / n, _sums.gpu / n, _sums.draws / n])
	var keys := _spent.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _spent[a] > _spent[b])
	var total := 0.0
	for key: String in keys:
		var ms: float = _spent[key] / 1000.0 / n
		total += ms
		if ms >= 0.02:
			print("[match] script %-44s %7.3f ms/frame" % [key, ms])
	print("[match] scripts total %.2f ms/frame" % total)
	keys = _drawn.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _drawn[a] > _drawn[b])
	for key: String in keys:
		if _drawn[key] / n >= 0.05:
			print("[match] draws %-44s %6.2f redraws/frame" % [key, _drawn[key] / n])


## The whole frame with the interface shown and hidden, in blocks that take turns.
func _alternate(world: World) -> void:
	var rid := get_viewport().get_viewport_rid()
	_count += 1
	var at := _count % 90
	if at == 1:
		_turn = 1 - _turn
		if world and world.hud:
			world.hud.visible = _turn == 0
	elif at > 20:
		var now := Time.get_ticks_usec()
		if _last_usec > 0:
			_block.append((now - _last_usec) / 1000.0)
		_block_cpu.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			+ RenderingServer.viewport_get_measured_render_time_cpu(rid))
	if at == 0 or at > 20:
		_last_usec = Time.get_ticks_usec()
	if at == 0 and not _block.is_empty():
		_block.sort()
		_block_cpu.sort()
		_turns[_turn].append(_block[_block.size() / 2])
		_turns_cpu[_turn].append(_block_cpu[_block_cpu.size() / 2])
		_block = []
		_block_cpu = []
	if _count >= 90 * 12:
		for i in 2:
			_turns[i].sort()
			_turns_cpu[i].sort()
		print("[match] interface shown: frame %.2f ms, cpu %.2f; hidden: frame %.2f ms, cpu %.2f (middle of %d blocks)" % [
			_turns[0][_turns[0].size() / 2], _turns_cpu[0][_turns_cpu[0].size() / 2],
			_turns[1][_turns[1].size() / 2], _turns_cpu[1][_turns_cpu[1].size() / 2], _turns[0].size()])
		get_tree().quit(0)
