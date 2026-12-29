extends Node
## Several boss fights over the network: a real server process, and this client, which joins after two bosses have been
## called and a mini-boss has appeared. It hears of every fight as it stands, then follows: a phase, the health, a death
## and a fight taken away. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_fights_net.gd

## Sets the scene on the server when the client asks.
const HELPER := """extends ModBase

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var got: Dictionary = {}

func _mod_init() -> void:
	api.enemy({"id": "helper_brute", "health": 1000.0, "speed": 0.1, "damage": 0.0, "height": 3.0, "radius": 1.0,
		"boss": {"mini": true}})
	# A boss of two phases, to follow one change over.
	api.enemy({"id": "helper_two", "health": 4000.0, "speed": 0.1, "height": 9.0, "radius": 2.8,
		"boss": {"planets": ["nowhere"], "phases": [{"below": 1.0, "items": {}}, {"below": 0.65, "items": {}}]}})
	api.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	api.receive_on_server("before_join", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var at := world.boss_fight.point()
		var one := world.boss_fight.call_boss("rotten_treant", at + Vector3(10.0, 0.0, 0.0), {"group": "pair"})
		var two := world.boss_fight.call_boss("helper_two", at + Vector3(-10.0, 0.0, 0.0), {"group": "pair"})
		var brute := world.enemies.spawn("helper_brute", world.level.player_spawn_point(world.rng), {}, 1.0)
		api.send_to_client(ctx.player.id, "before_join", [one, two, world.boss_fight.fight_of(brute)]))
	api.receive_on_server("hurt", func(ctx: Dictionary) -> void:
		var fight: Dictionary = ctx.world.boss_fight.fight(ctx.data)
		ctx.world.enemies.hp[fight.slot] = fight.max_hp * 0.5)
	api.receive_on_server("kill", func(ctx: Dictionary) -> void:
		var slot: int = ctx.world.boss_fight.fight(ctx.data).slot
		ctx.world.enemies.hp[slot] = 0.0
		ctx.world.on_killed(ctx.player, {"kind": "enemy", "id": slot}, {}))
	api.receive_on_server("end", func(ctx: Dictionary) -> void: ctx.world.boss_fight.end_fight(ctx.data))
	api.receive_on_client("before_join", func(ctx: Dictionary) -> void: got["before_join"] = ctx.data)
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_boss_fights_%d" % OS.get_process_id())
var _welcomed: Array = []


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
	print("[test] boss_fights_net: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_match() -> void:
	var mod: ModBase = null
	for instance: ModBase in Mods._instances:
		if instance.api.mod.id == "helper":
			mod = instance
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
	mod.api.send_to_server("before_join", 0)
	await _until(func() -> bool: return mod.got.has("before_join"))
	if not mod.got.has("before_join"):
		_check("the server sets the scene", false, true)
		return
	var one: int = mod.got.before_join[0]
	var two: int = mod.got.before_join[1]
	var brute: int = mod.got.before_join[2]
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	world.setup_client(_welcomed[0], true)
	var view := func() -> BossView: return world.boss_view
	var fighting := func(id: int) -> bool:
		return view.call() != null and view.call().fights.get(id, {}).get("stage") == "fight"
	await _until(func() -> bool: return fighting.call(one) and fighting.call(two) and fighting.call(brute))
	_check("who joins late hears of every fight", [fighting.call(one), fighting.call(two), fighting.call(brute)],
		[true, true, true])
	if not fighting.call(two):
		return
	var fights: Dictionary = world.boss_view.fights
	_check("... the main one still waits", world.boss_view.state.stage, "idle")
	_check("... who they are", [fights[one].def_id, fights[two].def_id, fights[brute].mini], ["rotten_treant",
		"helper_two", true])
	# What is drawn comes by a way that may lose a packet, so not always with the word of the fight.
	await _until(func() -> bool: return world.enemy_view.cur.has(fights[one].slot))
	_check("... and draws them", world.enemy_view.cur.has(fights[one].slot), true)
	var bars := world.boss_view.bars(fights[one].position)
	_check("... one bar for the pair", bars.filter(func(b: Dictionary) -> bool: return b.key == "g:pair").map(
		func(b: Dictionary) -> int: return b.count), [2])
	var full: float = fights[two].hp
	mod.api.send_to_server("hurt", two)
	await _until(func() -> bool: return fights[two].phase == 2 and fights[two].hp < full)
	_check("a phase and the health follow", [world.boss_view.fights[two].phase, world.boss_view.fights[two].hp < full],
		[2, true])
	mod.api.send_to_server("kill", one)
	await _until(func() -> bool: return world.boss_view.fights.get(one, {}).get("stage") == "dead")
	_check("one of the pair falls: still counted", world.boss_view.fights.get(one, {}).get("stage"), "dead")
	mod.api.send_to_server("end", two)
	await _until(func() -> bool: return not world.boss_view.fights.has(two) and not world.boss_view.fights.has(one))
	_check("the other is taken away: the pair is gone", [world.boss_view.fights.has(one),
		world.boss_view.fights.has(two)], [false, false])
	mod.api.send_to_server("kill", brute)
	await _until(func() -> bool: return not world.boss_view.fights.has(brute))
	_check("the mini-boss falls", world.boss_view.fights, {})
	main.free()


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
	for i in 600:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
