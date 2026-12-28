extends Node
## The altars of the ancients on a real server-side World with the base game: where they stand, what each asks and
## gives, when it refuses, the pause and a new run, a mod's own altar, and a client joining late over loopback ENet.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/altars.gd

const Altars := preload("res://mods/core/altars.gd")
const JOIN_PORT := 27243
const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)
	# Amounts are checked against the whole of what is paid.
	Dials.set_rule("gold_income", 1.0, "console")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	await _run()


func _run() -> void:
	_check_placement()
	_check_blood()
	_check_chance()
	_check_challenge()
	_check_pause_and_reset()
	_check_mod_altar()
	await _check_views()
	await _check_network()
	print("[test] altars: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_placement() -> void:
	var count := {}
	var solid := 0
	for o: Dictionary in _world.objects.list.values():
		if str(o.kind).begins_with("altar_"):
			count[o.kind] = int(count.get(o.kind, 0)) + 1
			solid += int(o.has("body"))
	_check("two blood, two chance, one challenge", [count.get("altar_blood"), count.get("altar_chance"),
		count.get("altar_challenge")], [2, 2, 1])
	_check("all solid", solid, 5)
	for id: String in ["altar_blood", "altar_chance", "altar_challenge"]:
		var def: MapObjectDef = Content.map_objects[id]
		_check("%s: on the minimap, a model, a name, bots leave it" % id, [def.mark, ResourceLoader.exists(def.model),
			Describe.label(def.name_key, id) != def.name_key, def.bot], ["altar", true, true, false])


func _check_blood() -> void:
	_fresh()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var b := _player(2, Vector3(20.0, 0.1, 0.0))
	var altar := _object("altar_blood", Vector3(0.0, 0.0, -1.5))
	a.hp = 120.0
	var hint := InteractHint.text(_world, a)
	_check("the hint tells the cost and the reward", [hint.contains("60 здоровья"), hint.contains("50%"),
		hint.contains("$25"), hint.contains("25%")], [true, true, true, true])
	var no_item := func(ctx: Dictionary) -> void: ctx.item_chance = 0.0
	Hooks.on("object.use", no_item)
	_world.player_interact(a)
	_check("half of its health for $25 shared", [a.hp, a.gold, b.gold, altar.used, altar.wins], [60.0, 12.5, 12.5, false, 1])
	_check("... told with numbers", _note(), ["ALTAR_BLOOD_PAID", [60, 25, 2]])
	_check("the next asks more", MapObjects.health_share(altar), 0.65, 0.001)
	_world.player_interact(a)
	_check("... and takes it", [a.hp, altar.tries], [21.0, 2])
	Hooks.off("object.use", no_item)
	var item := func(ctx: Dictionary) -> void: ctx.item_chance = 1.0
	Hooks.on("object.use", item)
	a.hp = 1.5
	_world.player_interact(a)
	_check("with nearly no health it refuses", [a.hp, altar.tries, altar.used], [1.5, 2, false])
	a.hp = 2.0
	_world.player_interact(a)
	_check("it never takes the last point", [a.hp, a.alive], [1.0, true])
	_check("the third time spends it, with an item", [altar.used, _world.pickups.list.size()], [true, 1])
	_check("... told so", _note()[0], "ALTAR_BLOOD_ITEM")
	a.hp = 100.0
	_world.player_interact(a)
	_check("a spent altar takes nothing", a.hp, 100.0)
	Hooks.off("object.use", item)
	_check("health never pays a whole body", [MapObjects.health_price(100.0, 0.9), MapObjects.health_price(1.0, 0.9)], [90.0, 0.0])
	_remove_player(a)
	_remove_player(b)


func _check_chance() -> void:
	_fresh()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var altar := _object("altar_chance", Vector3(0.0, 0.0, -1.5))
	var hint := InteractHint.text(_world, a)
	_check("the hint tells the price, the chance and the wins left",
		[hint.contains("$12"), hint.contains("45%"), hint.contains("наград: 2")], [true, true, true])
	a.gold = 11.0
	_world.player_interact(a)
	_check("too little currency: no try", [a.gold, altar.tries], [11.0, 0])
	var odds := [0.0]
	var fixed := func(ctx: Dictionary) -> void: ctx.chance = odds[0]
	Hooks.on("object.use", fixed)
	a.gold = 1000.0
	_world.player_interact(a)
	_check("a miss takes the price and gives nothing", [a.gold, altar.wins, altar.used, _world.pickups.list.size()],
		[988.0, 0, false, 0])
	_check("... told with numbers", _note(), ["ALTAR_CHANCE_LOST", [12, 14]])
	_check("the price grows with each try", _world.objects.cost_of(altar), 14)
	odds[0] = 1.0
	_world.player_interact(a)
	_check("a win throws an item out", [a.gold, altar.wins, _world.pickups.list.size()], [974.0, 1, 1])
	_check("... told with numbers", _note(), ["ALTAR_CHANCE_WON", [14, 17, 1]])
	_world.player_interact(a)
	_check("the second win is the last", [altar.used, _world.pickups.list.size()], [true, 2])
	_check("... told so", _note(), ["ALTAR_CHANCE_LAST", [17]])
	Hooks.off("object.use", fixed)
	_world.difficulty = 2.0
	_check("the difficulty does not make it dearer", _world.objects.cost_of(_object("altar_chance", Vector3(9.0, 0.0, 0.0))),
		12)
	_world.difficulty = 1.0
	var cancel := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("object.use", cancel)
	_fresh()
	altar = _object("altar_chance", Vector3(0.0, 0.0, -1.5))
	a.gold = 100.0
	_world.player_interact(a)
	_check("object.use can cancel a try", [a.gold, altar.tries], [100.0, 0])
	Hooks.off("object.use", cancel)
	a.alive = false
	_world.objects.use(a, altar)
	_check("the dead make no deals", altar.tries, 0)
	_remove_player(a)


func _check_challenge() -> void:
	_fresh()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var altar := _object("altar_challenge", Vector3(0.0, 0.0, -1.5))
	var hint := InteractHint.text(_world, a)
	_check("the hint tells the guards and the reward", [hint.contains("(3, один из них элитный)"), hint.contains("3%")], [true, true])
	var b := _player(2, Vector3(1.0, 0.1, 0.0))
	var dead := _player(3, Vector3(30.0, 0.1, 0.0))
	dead.alive = false
	_check("more guards for more players", InteractHint.text(_world, a).contains("(5,"), true)
	var used: Array = []
	var on_used := func(ctx: Dictionary) -> void: used.append([ctx.def_id, ctx.won])
	Hooks.on("object.used", on_used)
	_world.player_interact(a)
	_check("the altar wakes, unspent", [altar.used, altar.busy, altar.state, used], [false, true, {"awake": true, "left": 5}, []])
	_check("... and says so", _note(), ["ALTAR_CHALLENGE_WOKE", [5]])
	_world.player_interact(b)
	_check("awake, it takes no second deal", altar.tries, 1)
	_check("... and the hint counts the guards", InteractHint.text(_world, a).contains("осталось 5"), true)
	_step(Altars.WAKE_TIME + 0.1)
	var slots := _slots()
	_check("five guards rise", slots.size(), 5)
	_check("one of them elite", slots.filter(func(i: int) -> bool: return _world.enemies.elite_of(i) != null).size(), 1)
	_check("near the altar", slots.all(func(i: int) -> bool:
		return Vector2(_world.enemies.pos[i].x, _world.enemies.pos[i].z).distance_to(Vector2(0.0, -1.5)) <= Altars.GUARD_RING.y + 0.01), true)
	for i in slots.size() - 1:
		_world.enemies.kill(slots[i])
	_step(Altars.WATCH_EVERY + 0.1)
	_check("one guard left: no reward yet", [altar.used, altar.state.left, _world.pickups.list.size()], [false, 1, 0])
	# A slot taken by somebody else is not the guard that stood in it.
	_world.enemies.kill(slots[-1])
	var other := _world.enemies.spawn("spider", Vector3(40.0, 0.0, 0.0), {}, 1.0)
	_step(Altars.WATCH_EVERY + 0.1)
	_check("the last guard falls: the altar pays", [altar.used, altar.wins], [true, 1])
	var rarities: Array = _world.pickups.list.values().map(func(p: Dictionary) -> String: return Content.items[p.item].rarity)
	_check("an item for every living player, green or better", [rarities.size(), rarities.all(func(r: String) -> bool:
		return r in ["green", "epic", "red"])], [2, true])
	_check("... told so", _note(), ["ALTAR_CHALLENGE_WON", [2]])
	_check("object.used once, when it is done", used, [["altar_challenge", true]])
	Hooks.off("object.used", on_used)
	_world.enemies.kill(other)
	for p: Player in [a, b, dead]:
		_remove_player(p)


func _check_pause_and_reset() -> void:
	_fresh()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var altar := _object("altar_challenge", Vector3(0.0, 0.0, -1.5))
	_world.paused = true
	_world.objects.use(a, altar)
	_check("no deals in a pause", altar.tries, 0)
	_world.paused = false
	_world.player_interact(a)
	_world.paused = true
	for i in 180:
		_world._server_tick(DT)
	_check("the guards wait out a pause", _slots().size(), 0)
	_world.paused = false
	_step(Altars.WAKE_TIME + 0.1)
	_check("... and rise after it", _slots().size(), 3)
	a.hp = 50.0
	_world._reset_run()
	var fresh: Array = _world.objects.list.values().filter(func(o: Dictionary) -> bool: return str(o.kind).begins_with("altar_"))
	_check("a new run: new altars, untouched", [fresh.size(), fresh.all(func(o: Dictionary) -> bool:
		return not o.used and o.tries == 0 and o.state.is_empty() and not o.get("busy", false))], [5, true])
	_check("... no guards", _world.enemies.alive_count, 0)
	_step(2.0)
	_check("... and nothing left over pays", _world.pickups.list.size(), 0)
	_remove_player(a)


## A mod's altar with a price of its own, and a change of a core one, by the calls core uses.
func _check_mod_altar() -> void:
	_fresh()
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var price := func(_w: World, p: Player, _o: Dictionary) -> String: return "" if p.mana >= 10.0 else "HUD_NOT_ENOUGH_GOLD"
	var pay := func(_w: World, p: Player, _o: Dictionary) -> void: p.mana -= 10.0
	api.map_object({"id": "test_altar", "name_key": "OBJECT_ALTAR_BLOOD_NAME", "can_use": price, "on_use": pay, "uses": 2,
		"per_player": true, "rarities": {"white": 1.0}})
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var altar := _object("test_altar", Vector3(0.0, 0.0, -1.5))
	a.mana = 25.0
	for i in 3:
		_world.player_interact(a)
	_check("a price of the mod's own, two uses", [a.mana, altar.used, _world.pickups.list.size()], [5.0, true, 2])
	altar = _object("test_altar", Vector3(0.0, 0.0, -1.5))
	_world.player_interact(a)
	_check("can_use refuses", [a.mana, altar.tries], [5.0, 0])
	var core: MapObjectDef = Content.map_objects.altar_chance
	Mods.problems.clear()
	var changed := {}
	for field: Dictionary in core.get_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.name != "mod_id":
			changed[field.name] = core.get(field.name)
	changed["cost"] = 30.0
	api.map_object(changed)
	_fresh()
	_check("a mod replaces a core altar", [_world.objects.cost_of(_object("altar_chance", Vector3(0.0, 0.0, -1.5))),
		Mods.problems], [30, []])
	Content.register_map_object(core)
	Content.map_objects.erase("test_altar")
	_fresh()
	_remove_player(a)


func _check_views() -> void:
	for id: String in ["altar_blood", "altar_chance", "altar_challenge"]:
		var def: MapObjectDef = Content.map_objects[id]
		var node := MapObjectView.make(def)
		add_child(node)
		var object := {"kind": id, "tries": 1, "state": {"awake": true}}
		MapObjectView.show_state(node, def, object)
		MapObjectView.pulse(node, def)
		MapObjectView.open(node, def)
		await get_tree().process_frame
		_check("%s: seen, price labels gone once spent" % id, [node.has_node("Model"),
			not node.has_node("Price") or not node.get_node("Price").visible,
			not node.has_node("Cost") or not node.get_node("Cost").visible], [true, true, true])
		node.free()


func _check_network() -> void:
	_world.queue_free()
	await get_tree().process_frame
	var server := _side("AltarServer")
	var client := _side("AltarClient")
	# Not before it is set up.
	(client.world as World).set_physics_process(false)
	var peer := ENetMultiplayerPeer.new()
	_check("the server listens", peer.create_server(JOIN_PORT, 2), OK)
	(server.api as SceneMultiplayer).multiplayer_peer = peer
	var host: World = server.world
	host.setup_server(1)
	host.set_physics_process(false)
	_world = host
	var early := _player(99, Vector3(0.0, 0.1, 0.0))
	var chance := _placed("altar_chance")
	var challenge := _placed("altar_challenge")
	var blood := _placed("altar_blood")
	var lose := func(ctx: Dictionary) -> void: ctx.chance = 0.0
	Hooks.on("object.use", lose)
	early.gold = 100.0
	host.objects.use(early, chance)
	Hooks.off("object.use", lose)
	host.objects.use(early, challenge)
	var out := ENetMultiplayerPeer.new()
	out.create_client("127.0.0.1", JOIN_PORT)
	(client.api as SceneMultiplayer).multiplayer_peer = out
	await _until(func() -> bool: return out.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	await _until(func() -> bool: return not (server.api as SceneMultiplayer).get_peers().is_empty())
	Net.accepted_peers[out.get_unique_id()] = "Late"
	var mirror: World = client.world
	mirror.setup_client({"seed": 1}, true)
	mirror.set_physics_process(true)
	await _until(func() -> bool: return mirror.local_player != null and not mirror.objects.list.is_empty())
	var seen: Dictionary = mirror.objects.list[chance.id]
	_check("a late joiner sees the tries and the price", [seen.tries, seen.used, mirror.objects.cost_of(seen)], [1, false, 14])
	_check("... and the altar that is awake", mirror.objects.list[challenge.id].state, {"awake": true, "left": 3})
	var joined: Player = host.players[out.get_unique_id()]
	joined.hp = 100.0
	host.objects.use(joined, blood)
	await _until(func() -> bool: return mirror.objects.list[blood.id].tries == 1 and not mirror.objects.last_note.is_empty())
	_check("a client sees a try and reads the result", [mirror.objects.last_note[0], mirror.objects.last_note[1].begins_with("ALTAR_BLOOD"),
		mirror.objects.last_note[2][0]], [blood.id, true, 50])
	_step(Altars.WAKE_TIME + 0.1)
	for i: int in _slots():
		host.enemies.kill(i)
	_step(Altars.WATCH_EVERY + 0.1)
	await _until(func() -> bool: return mirror.objects.list[challenge.id].used)
	_check("... and the challenge won", [mirror.objects.last_note[1], mirror.objects.last_note[2]], ["ALTAR_CHALLENGE_WON", [2]])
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


# --- Helpers -------------------------------------------------------------------

## No objects, no pickups, nothing waiting.
func _fresh() -> void:
	_world.objects.list.clear()
	_world.pickups.clear()
	_world.enemies.clear()
	_world._delayed.clear()


func _placed(kind: String) -> Dictionary:
	for o: Dictionary in _world.objects.list.values():
		if o.kind == kind:
			return o
	return {}


func _slots() -> Array:
	return range(_world.enemies.size).filter(func(i: int) -> bool: return _world.enemies.alive[i] == 1)


## Match time passes for what waits on it (World.after).
func _step(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_world._run_delayed(DT)


func _note() -> Array:
	return _world.objects.last_note.slice(1)


func _player(peer: int, pos: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	return p


func _remove_player(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.free()


func _object(kind: String, pos: Vector3) -> Dictionary:
	var id := _world.objects.list.size() + 1000
	_world.objects.list[id] = {"id": id, "pos": pos, "kind": kind, "used": false, "tries": 0, "wins": 0, "state": {}}
	return _world.objects.list[id]


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
