extends Node
## Allies over the network: a real server process with mods_src/example_necromancer, and this client, which joins
## after allies and factions are already there. Then its bell and its thread are used and the client follows: the
## minion and the charmed enemy show as allies, and the charm wears off. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_necromancer.gd

## Sets the scene on the server when the client asks.
const HELPER := """extends ModBase

## Every wait is long enough for a machine busy with other work (run.gd reads this).
const TIME_LIMIT := 240.0

var got: Dictionary = {}

func _mod_init() -> void:
	api.enemy({"id": "helper_walker", "speed": 0.5, "damage": 0.0, "health": 100000.0, "height": 3.0, "radius": 0.8})
	api.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	api.receive_on_server("before_join", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var at := world.level.player_spawn_point(world.rng)
		var ally := world.spawn_ally("helper_walker", at + Vector3(3.0, 0.0, 0.0))
		var rat := world.enemies.spawn("helper_walker", at + Vector3(6.0, 0.0, 0.0), {}, 1.0)
		world.enemies.set_side(rat, "rats")
		var foe := world.enemies.spawn("helper_walker", at + Vector3(9.0, 0.0, 0.0), {}, 1.0)
		api.send_to_client(ctx.player.id, "before_join", [ally, rat, foe]))
	api.receive_on_server("ring", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var p: Player = world.players[ctx.player.id]
		var victim := world.enemies.spawn("helper_walker", p.position + Vector3(2.0, 0.0, 0.0), {}, 1.0)
		Combat.deal(world, ctx.player, {"kind": "enemy", "id": victim}, 1e9, "pure", 0.0)
		var before := world.enemies.sides.allies
		Content.abilities["example_raise"].use.call(world, ctx.player, 1)
		var slot := -1
		for i in world.enemies.size:
			if world.enemies.alive[i] == 1 and world.enemies.owner_of(i) == ctx.player:
				slot = i
		api.send_to_client(ctx.player.id, "ring", [slot, world.enemies.sides.allies - before]))
	api.receive_on_server("charm", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		var aim := world.ref_aim(ctx.player)
		var at: Vector3 = aim.origin + (aim.dir as Vector3) * 5.0
		var slot := world.enemies.spawn("helper_walker", at, {}, 1.0)
		# Its middle on the line of sight, whatever the ground does there.
		world.enemies.pos[slot] = at - Vector3(0.0, 1.5, 0.0)
		Content.abilities["example_charm"].use.call(world, ctx.player, 1)
		api.send_to_client(ctx.player.id, "charm", [slot, world.enemies.side_of(slot)]))
	for name in ["before_join", "ring", "charm"]:
		api.receive_on_client(name, func(ctx: Dictionary) -> void: got[name] = ctx.data)
"""

var _failed := 0
var _dir := OS.get_temp_dir().path_join("dd_necromancer_%d" % OS.get_process_id())
var _welcomed: Array = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	Net.args["mods-dir"] = _dir
	Net.args["mods-cfg"] = _dir.path_join("mods.cfg")
	Net.args["no-lobby"] = "true"
	_pack("helper", {"mod.json": '{"id": "helper", "version": "1.0.0", "api": "1.18"}'.to_utf8_buffer(),
		"main.gd": HELPER.to_utf8_buffer()})
	var example := {}
	for f: String in ["mod.json", "main.gd", "lang/ru.json"]:
		example[f] = FileAccess.get_file_as_bytes("res://mods_src/example_necromancer/" + f)
	_pack("example_necromancer", example)
	Mods.load_all("client")
	_run()


func _pack(id: String, files: Dictionary) -> void:
	var packer := PCKPacker.new()
	packer.pck_start(_dir.path_join(id + ".pck"))
	for f: String in files:
		packer.add_file_from_buffer("res://mods/%s/%s" % [id, f], files[f])
	packer.flush()


func _run() -> void:
	await get_tree().process_frame
	_check("the mod loads without a complaint", Mods.problems.filter(
		func(p: String) -> bool: return p.begins_with("example_necromancer")), [])
	await _check_match()
	Net.disconnect_from_server()
	Net.stop_local_server()
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	print("[test] example_necromancer: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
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
	var ally: int = mod.got.before_join[0]
	var rat: int = mod.got.before_join[1]
	var foe: int = mod.got.before_join[2]
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	world.setup_client(_welcomed[0], true)
	var drawn := func() -> bool:
		var cur: Dictionary = world.enemy_view.cur if world.enemy_view else {}
		return cur.has(ally) and cur.has(rat) and cur.has(foe)
	await _until(drawn)
	var view := world.enemy_view
	_check("who joins late sees the ally", [view.is_ally(ally), view.spared(ally)], [true, true])
	_check("... a faction that is not theirs", [view.is_ally(rat), view.spared(rat), view.sides.has(rat)],
		[false, false, true])
	_check("... and an ordinary enemy", [view.is_ally(foe), view.sides.has(foe)], [false, false])
	_check_looks(world, ally, foe)
	var me := multiplayer.get_unique_id()
	mod.api.send_to_server("ring", 0)
	await _until(func() -> bool: return mod.got.has("ring"))
	var minion: int = mod.got.get("ring", [-1, 0])[0]
	_check("the bell raises the dead enemy", [minion >= 0, mod.got.get("ring", [-1, 0])[1]], [true, 1])
	await _until(func() -> bool: return view.is_ally(minion))
	_check("the client shows the minion as its own ally", [view.is_ally(minion), view.owner_peer(minion)], [true, me])
	mod.api.send_to_server("charm", 0)
	await _until(func() -> bool: return mod.got.has("charm"))
	var charmed: int = mod.got.get("charm", [-1, ""])[0]
	_check("the thread wins an enemy over", mod.got.get("charm", [-1, ""])[1], "players")
	await _until(func() -> bool: return view.is_ally(charmed))
	_check("... and the client sees it", view.is_ally(charmed), true)
	await _until(func() -> bool: return not view.sides.has(charmed))
	_check("ten seconds later it is an enemy again", [view.is_ally(charmed), view.cur.has(charmed)], [false, true])
	_check("the minion still serves", view.is_ally(minion), true)
	main.free()


## What a client does with what it was told: the bar names an ally, and aim and blows pass over it.
func _check_looks(world: World, ally: int, foe: int) -> void:
	TranslationServer.set_locale("ru")
	var view := world.enemy_view
	var bars := EnemyBars.new()
	bars.world = world
	add_child(bars)
	var at: Vector3 = view.cur[ally][2]
	var names := {}
	for bar: Dictionary in bars.build(at, true):
		for slot: int in bar.slots:
			names[slot] = bar.name
	_check("its bar says it is an ally", [str(names.get(ally)).begins_with("СОЮЗНИК"),
		str(names.get(foe)).begins_with("СОЮЗНИК")], [true, false])
	bars.free()
	var near := view.in_cone(at + Vector3(0.0, 1.0, 0.0), Vector3.FORWARD, 40.0, -1.0)
	_check("melee drawn on the client passes over it", [near.has(ally), near.has(foe)], [false, true])
	_check("and aim assist does not pull to it", view.aim_targets(at, 40.0).size(), view.living(at, 40.0).size() - 1)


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
