extends Node
## The blow of a telegraphed attack over the network: a real server process, and this client, whose telegraphs' clock
## the test turns by hand. A blow that lands is shown once, whether the server's word that the attack is over comes
## before the client's own clock reaches the blow or after it; an attack that is called off shows none. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/telegraph_blows_net.gd

## The attacks, and the server's part: it casts and calls off what the client asks for.
const HELPER := """extends ModBase

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

## Seconds from the telegraph to the blow.
const WINDUP := 1.0

var blows: Dictionary = {}  # client: attack id -> how often its blow was shown
var replies: Array = []  # client: the server's answers
var _caster := -1  # server

func _mod_init() -> void:
	api.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	api.enemy({"id": "helper_brute", "health": 1000.0, "speed": 0.1, "damage": 0.0, "height": 3.0, "radius": 1.0})
	api.attack_shape({"id": "helper_last", "outline": func(_t: Dictionary) -> Array: return [],
		"strike": func(world: World, _t: Dictionary, enemy: int) -> void: world.enemy_attacks.end_casts_of(enemy)})
	for d: Dictionary in [{"id": "helper_slam"}, {"id": "helper_cancelled"}, {"id": "helper_own", "shape": "helper_last"},
			{"id": "helper_wave", "shape": "wave", "duration": 0.3}, {"id": "helper_beams", "shape": "beams", "duration": 0.3},
			{"id": "helper_long", "shape": "beams", "duration": 30.0}]:
		var id: String = d.id
		d.merge({"windup": WINDUP, "radius": 3.0, "damage": 0.0,
			"strike_view": func(_w: World, _t: Dictionary) -> void: blows[id] = blows.get(id, 0) + 1})
		api.enemy_attack(d)
	api.on("enemy.strike", func(ctx: Dictionary) -> void:
		if ctx.attack == "helper_cancelled":
			ctx.cancel = true)
	api.receive_on_server("do", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var what: String = ctx.data[0]
		match what:
			"ready":
				if ctx.player.id not in world.ready_peers or world.paused:
					return
			"cast":
				_caster = world.enemies.spawn("helper_brute", world.level.player_spawn_point(world.rng), {}, 1.0)
				world.enemy_attacks.cast(Content.enemy_attacks[ctx.data[1]], _caster, world.enemies.pos[_caster])
			"kill":
				world.enemies.kill(_caster)
			"call_off":
				world.enemy_attacks.end_casts_of(_caster)
			"call_off_all":
				world.enemy_attacks.end_casts()
			"join_late":
				for t: Dictionary in world.enemy_attacks.telegraphs():
					world._s_telegraph.rpc_id(ctx.player.id, t)
		api.send_to_client(ctx.player.id, "done", what))
	api.receive_on_client("done", func(ctx: Dictionary) -> void: replies.append(ctx.data))
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_telegraph_blows_%d" % OS.get_process_id())
var _welcomed: Array = []
var _mod: ModBase
var _view: BossView


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["no-lobby"] = "true"
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join("helper.pck"))
	packer.add_file_from_buffer("res://mods/helper/mod.json",
		'{"id": "helper", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer())
	packer.add_file_from_buffer("res://mods/helper/main.gd", HELPER.to_utf8_buffer())
	packer.flush()
	Mods.load_all("client")
	_run()


func _run() -> void:
	await get_tree().process_frame
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] telegraph_blows_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_match() -> void:
	for instance: ModBase in Mods._instances:
		if instance.api.mod.id == "helper":
			_mod = instance
	# The RPCs need the same paths as in the game: /root/Main/Lobby and /root/Main/World.
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	var starts: Array = []
	lobby.start_requested.connect(func() -> void: starts.append(true))
	Net.welcomed.connect(func(info: Dictionary) -> void: _welcomed.append(info))
	Net.player_name = "Tester"
	var port := Net.find_free_port()
	_check("the server starts", Net.launch_local_server(port), true)
	_check("the client joins", await _connect(port), true)
	if _welcomed.is_empty():
		return
	lobby.send_join("", "")
	await _until(func() -> bool: return not starts.is_empty())
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	world.setup_client(_welcomed[0], true)
	await _until(func() -> bool: return world.boss_view != null and world.enemy_view != null)
	for i in 300:
		if "ready" in _mod.replies:
			break
		_mod.api.send_to_server("do", ["ready"])
		await get_tree().create_timer(0.2).timeout
	_check("the server takes the client in", "ready" in _mod.replies, true)
	if "ready" not in _mod.replies:
		return
	# A bare client like this one is not told that the level it was sent is ready (no test here needs it to be), so
	# the stop for loading it would hold the telegraphs' clock for ever: lifted here once the level is built.
	await get_tree().create_timer(0.5).timeout
	await _until(func() -> bool: return not world._building and world._next_level_in == 0)
	world.paused = false
	_view = world.boss_view
	_view.set_process(false)  # its clock turns only when the test says
	# A test bot draws nothing and so has no ground tracks, without which no blow is shown.
	world.tracks = GroundTracks.new()

	# The server's word comes before the client's own clock is there.
	for attack: String in ["helper_slam", "helper_own", "helper_wave", "helper_beams"]:
		var id := await _cast(attack)
		await _ended(id)
		_check("%s: over before the client's clock got to the blow, shown once" % attack, _blows(attack), 1)

	# The client's clock is there first.
	for attack: String in ["helper_slam", "helper_wave", "helper_beams"]:
		var before := _blows(attack)
		var id := await _cast(attack)
		_view._process(5.0)
		_check("%s: the client's own clock shows the blow" % attack, _blows(attack) - before, 1)
		await _ended(id)
		_view._process(5.0)
		_check("%s: ... and the word that it is over no second one" % attack, _blows(attack) - before, 1)

	# Called off before the blow.
	for how: String in ["kill", "call_off", "call_off_all"]:
		var before := _blows("helper_slam")
		var id := await _cast("helper_slam")
		_mod.api.send_to_server("do", [how])
		await _ended(id)
		_check("called off (%s): no blow" % how, _blows("helper_slam") - before, 0)
	var cancelled := await _cast("helper_cancelled")
	await _ended(cancelled)
	_check("a hook cancels the blow: none is shown", _blows("helper_cancelled"), 0)

	# Whoever joins after the blow did not see it land, and is shown none as the attack ends.
	var long := await _cast("helper_long")
	_view._process(5.0)
	var shown := _blows("helper_long")
	# The server's clock has to be past the blow too.
	await get_tree().create_timer(2.0).timeout
	_view.telegraphs.erase(long)
	_mod.api.send_to_server("do", ["join_late"])
	await _until(func() -> bool: return _view.telegraphs.has(long))
	_mod.api.send_to_server("do", ["call_off_all"])
	await _ended(long)
	_check("who joins after the blow is shown none", [shown, _blows("helper_long")], [1, 1])
	world.tracks.free()
	world.tracks = null
	main.free()


func _blows(attack: String) -> int:
	return _mod.blows.get(attack, 0)


## Asks the server for the attack and gives the id of its telegraph once the client has it.
func _cast(attack: String) -> int:
	_mod.api.send_to_server("do", ["cast", attack])
	var found: Array = []
	await _until(func() -> bool:
		for id: int in _view.telegraphs:
			if _view.telegraphs[id].data.attack == attack:
				found.append(id)
				return true
		return false)
	_check("%s is telegraphed" % attack, not found.is_empty(), true)
	return -1 if found.is_empty() else found[0]


## Waits for the server's word that the attack is over.
func _ended(id: int) -> void:
	await _until(func() -> bool: return not _view.telegraphs.has(id))
	if _view.telegraphs.has(id):
		_check("telegraph %d ends" % id, false, true)


func _connect(port: int) -> bool:
	for attempt in 40:
		if Net.connect_to("127.0.0.1", port) != OK:
			continue
		for i in 20:
			await get_tree().create_timer(0.1).timeout
			if not _welcomed.is_empty():
				return true
		Net.disconnect_from_server()
	return false


func _until(done: Callable) -> void:
	for i in 1200:
		if done.call():
			return
		await get_tree().create_timer(0.05).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
