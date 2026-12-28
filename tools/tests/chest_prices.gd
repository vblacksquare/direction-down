extends Node
## Chests grow dearer with each one a player buys: the price of each player, what the server takes, what does not count,
## the fields a mod gives an object and the rule over them, who comes back, a saved run, a new run, and a client that
## joins over loopback ENet and sees the same prices. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chest_prices.gd

const JOIN_PORT := 27261

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	var api := ModApi.new(_mod())
	api.map_object({"id": "test_shrine", "cost": 20.0, "price_growth": 0.5})
	api.map_object({"id": "test_free", "group": "chest", "cost": 0.0, "weight": 0.0, "price_growth": 1.0})
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _mod() -> ModInfo:
	var info := ModInfo.new()
	info.id = "test"
	return info


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	await _run()


func _run() -> void:
	_check_table()
	_check_buying()
	_check_free()
	_check_mod_field()
	_check_saved()
	_check_new_run()
	await _check_network()
	print("[test] chest_prices: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_table() -> void:
	var p := _player(1)
	var prices := func(difficulty: float, bought: int) -> Array:
		_world.difficulty = difficulty
		p.bought = {"chest": bought}
		return ["chest_small", "chest_large", "chest_rare"].map(func(kind: String) -> int:
			return _world.objects.cost_of({"kind": kind}, p))
	_check("the first chest of a run costs what it did", prices.call(1.0, 0), [25, 90, 200])
	_check("the tenth", prices.call(1.0, 9), [37, 133, 296])
	_check("the thirtieth", prices.call(1.0, 29), [139, 499, 1109])
	_check("the difficulty does not make them dearer", prices.call(4.0, 0), [25, 90, 200])
	_check("... only what was bought does", prices.call(4.0, 59), [1424, 5127, 11393])
	Dials.set_rule("price_bend", 0.0)
	_check("without the bend the rise is straight", prices.call(1.0, 20), [50, 180, 400])
	Dials.reset_rule("price_bend")
	var stage: Variant = _world.stages.info.get("stage", 0)
	_world.stages.info.stage = 4
	_check("a later planet asks the same", prices.call(1.0, 29), [139, 499, 1109])
	_check("... and pays more", [snappedf(_world.objects.pay_step(), 0.01), snappedf(_world.gold_paid(10.0), 0.01)],
		[11.4, 79.8])
	_world.stages.info.stage = stage
	_check("the first planet pays its plain sum less", [_world.objects.pay_step(), snappedf(_world.gold_paid(10.0), 0.01)],
		[1.0, 7.0])
	p.bought = {"chest": 59}
	_check("the altar of chance follows the chests",
		_world.objects.cost_of({"kind": "altar_chance", "tries": 0}, p), 684)
	_check("without a player, the price of the first", _world.objects.cost_of({"kind": "chest_small"}), 25)
	_world.difficulty = 1.0
	_remove_player(p)


func _check_buying() -> void:
	_fresh()
	var a := _player(1)
	var b := _player(2)
	a.gold = 1000.0
	b.gold = 1000.0
	var chests: Array = range(3).map(func(i: int) -> Dictionary: return _object("chest_small", i))
	_check("both see the same price before", [_world.objects.price_of(a, chests[0]).price, _world.objects.price_of(b, chests[0]).price], [25, 25])
	for i in 2:
		var asked: int = _world.objects.price_of(a, chests[i]).price
		var had := a.gold
		_world.objects.use(a, chests[i])
		_check("chest %d: the server takes the price shown" % (i + 1), [had - a.gold, chests[i].used], [float(asked), true])
	_check("they are counted for the group", a.bought, {"chest": 2})
	_check("dearer for the buyer only", [_world.objects.price_of(a, chests[2]).price, _world.objects.price_of(b, chests[2]).price], [28, 25])
	var short := _object("chest_small", 3)
	a.gold = 26.0
	_world.objects.use(a, short)
	_check("who has less than their price is refused", [short.used, a.gold, a.bought.chest], [false, 26.0, 2])
	_remove_player(a)
	_remove_player(b)


func _check_free() -> void:
	_fresh()
	var p := _player(1)
	p.gold = 100.0
	_world.objects.use(p, _object("test_free", 0))
	_check("a free chest is not counted", p.bought, {})
	var keys := func(ctx: Dictionary) -> void:
		ctx.currency = "test_key"
		ctx.price = 0
	Hooks.on("object.price", keys)
	_world.objects.use(p, _object("chest_small", 1))
	Hooks.off("object.price", keys)
	_check("nor one a mod opens for something else than gold", [p.bought, p.gold], [{}, 100.0])
	var barrel := _object("barrel", 2)
	_world.objects.use(p, barrel)
	_check("nor a barrel", p.bought, {})
	_remove_player(p)


func _check_mod_field() -> void:
	_fresh()
	var p := _player(1)
	p.gold = 1000.0
	var def: MapObjectDef = Content.map_objects.test_shrine
	_check("a mod gives an object a growth of its own", [def.price_growth, def.price_difficulty], [0.5, MapObjects.PRICE_POWER])
	_world.objects.use(p, _object("test_shrine", 0))
	_check("counted under its id, without a group", p.bought, {"test_shrine": 1})
	var next := _object("test_shrine", 1)
	_check("half as much again", _world.objects.cost_of(next, p), 30)
	Dials.set_rule("price_growth_scale", 2.0)
	_check("the rule scales it", _world.objects.cost_of(next, p), 40)
	Dials.set_rule("price_growth_scale", 0.0)
	_check("... or takes it away", _world.objects.cost_of(next, p), 20)
	Dials.reset_rule("price_growth_scale")
	_remove_player(p)


func _check_saved() -> void:
	var p := _player(1)
	p.bought = {"chest": 7}
	var state := p.save_state()
	var back := _player(2)
	back.restore_state(state)
	_check("who comes back keeps the count", [back.bought, _world.objects.cost_of({"kind": "chest_small"}, back)], [{"chest": 7}, 34])
	var entry := RunKeeper.player_entry(state)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("a saved run keeps it", [r.ok, read.bought], [true, {"chest": 7}])
	entry.erase("bought")
	r = RunSave.Reader.new()
	read = RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("one from before has bought nothing", [r.ok, read.bought], [true, {}])
	_remove_player(p)
	_remove_player(back)


func _check_new_run() -> void:
	var p := _player(1)
	p.bought = {"chest": 7}
	_world._reset_run()
	_check("a new run starts from the first price", p.bought, {})
	_remove_player(p)


func _check_network() -> void:
	_world.queue_free()
	await get_tree().process_frame
	var server := _side("PriceServer")
	var client := _side("PriceClient")
	(client.world as World).set_physics_process(false)
	var peer := ENetMultiplayerPeer.new()
	_check("the server listens", peer.create_server(JOIN_PORT, 2), OK)
	(server.api as SceneMultiplayer).multiplayer_peer = peer
	var host: World = server.world
	host.setup_server(1)
	host.set_physics_process(false)
	_world = host
	var early := _player(99)
	early.gold = 500.0
	for i in 4:
		host.objects.use(early, _object("chest_small", i))
	var out := ENetMultiplayerPeer.new()
	out.create_client("127.0.0.1", JOIN_PORT)
	(client.api as SceneMultiplayer).multiplayer_peer = out
	await _until(func() -> bool: return out.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	await _until(func() -> bool: return not (server.api as SceneMultiplayer).get_peers().is_empty())
	Net.accepted_peers[out.get_unique_id()] = "Late"
	var mirror: World = client.world
	mirror.setup_client({"seed": 1}, true)
	mirror.set_physics_process(true)
	await _until(func() -> bool: return mirror.local_player != null and mirror.players.has(99) and not mirror.objects.list.is_empty())
	var joined: Player = host.players[out.get_unique_id()]
	var chest := func(world: World, peer_id: int) -> int:
		return world.objects.price_of(world.players[peer_id], {"kind": "chest_small"}).price
	await _until(func() -> bool: return not mirror.players[99].bought.is_empty())
	_check("a late joiner sees the price of one who was here, as a spectator would", [chest.call(mirror, 99), chest.call(host, 99)], [30, 30])
	_check("and their own", [chest.call(mirror, joined.peer_id), mirror.local_player.bought], [25, {}])
	joined.gold = 500.0
	var own := _object("chest_small", 10)
	host.objects.use(joined, own)
	await _until(func() -> bool: return mirror.local_player.bought.get("chest", 0) == 1)
	_check("after a chest the client's price is the server's", [chest.call(mirror, joined.peer_id), chest.call(host, joined.peer_id)], [26, 26])
	Net.accepted_peers.erase(out.get_unique_id())
	out.close()
	peer.close()


## A World with a multiplayer of its own, at the same path under its root as the real one.
func _side(side: String) -> Dictionary:
	var root := Node.new()
	root.name = side
	get_tree().root.add_child(root)
	var api := SceneMultiplayer.new()
	get_tree().set_multiplayer(api, root.get_path())
	var world := World.new()
	world.name = "World"
	root.add_child(world)
	return {"api": api, "world": world}


func _until(done: Callable) -> void:
	for i in 600:
		if done.call():
			return
		await get_tree().process_frame
	_check("waited for the network", false, true)


func _fresh() -> void:
	_world.objects.list.clear()
	_world.pickups.clear()


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	return p


func _remove_player(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.free()


func _object(kind: String, i: int) -> Dictionary:
	var id := 1000 + i
	_world.objects.list[id] = {"id": id, "pos": Vector3(0.0, 0.0, -1.5), "kind": kind, "used": false, "tries": 0,
		"wins": 0, "state": {}}
	return _world.objects.list[id]


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
