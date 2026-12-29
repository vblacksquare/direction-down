extends Node
## Map objects and item passing on a real server-side World with the base game: what is placed where, chest
## prices and rolls, barrel currency, reachability of the secret spots, dropping and taking items, and a
## client joining late over loopback ENet. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/loot.gd

const SEEDS := [2, 4, 9]
const JOIN_PORT := 27231
const DRAWS := 20000

var _world: World
var _frames := 0
var _failed := 0
var _rolls: Array[Dictionary] = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Content.register_item(ItemDef.new({"id": "test_dash_charge", "charges": {"dash": 1}}, "test"))
	var api := ModApi.new(_mod())
	# A mod's own object, placed by its own count.
	api.map_object({"id": "test_urn", "count": 3, "gold": 5.0, "name_key": "OBJECT_BARREL_NAME"})
	Hooks.on("chest.roll", func(ctx: Dictionary) -> void: _rolls.append(ctx.duplicate(true)))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# The sums checked here are the plain ones.
	Dials.set_rule("gold_pay_start", 1.0, "console")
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
	_check_definitions()
	_check_placement()
	_check_chests()
	_check_packs()
	_check_barrels()
	_check_drop()
	_check_take()
	await _check_sheet()
	await _check_ledge()
	await _check_secrets()
	await _check_late_join()
	print("[test] loot: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_definitions() -> void:
	var want := {"chest_small": [25, 85.0, "small"], "chest_large": [90, 11.0, "large"], "chest_rare": [200, 4.0, "rare"]}
	for id: String in want:
		var def: MapObjectDef = Content.map_objects[id]
		_check("%s: price, weight, tier" % id, [MapObjects.price(def.cost, 1.0), def.weight, def.roll_tier], want[id])
		for d: float in [1.7, 3.4]:
			_check("%s: the same at difficulty %s" % [id, d], MapObjects.price(def.cost, d), want[id][0])
	_check("chest rarities", [Content.map_objects.chest_small.rarities, Content.map_objects.chest_large.rarities,
		Content.map_objects.chest_rare.rarities], [{"white": 263.0 / 3.0, "green": 28.0 / 3.0, "epic": 8.0 / 3.0, "red": 1.0 / 3.0},
		{"green": 68.0, "epic": 26.0, "red": 6.0}, {"epic": 200.0 / 3.0, "red": 100.0 / 3.0}])
	_check_red_shares()
	_check("36 chests", Content.map_object_groups.chest.count, 36)


## The share of legendary cards in every source, in per cent (docs/rebalance/rarity.md).
func _check_red_shares() -> void:
	var want := {"chest_small": 1.0 / 3.0, "chest_large": 6.0, "chest_rare": 100.0 / 3.0, "altar_blood": 1.0 / 3.0,
		"altar_chance": 2.0 / 3.0, "altar_challenge": 10.0 / 3.0, "nest_cache": 0.5, "outpost_cache": 25.0 / 6.0,
		"key_cache": 7.0 / 6.0}
	var wrong: Array = []
	for id: String in want:
		var shares: Dictionary = (Content.map_objects[id] as MapObjectDef).rarities
		if not is_equal_approx(_red_share(shares), want[id]):
			wrong.append([id, _red_share(shares)])
	var terminal: Dictionary = (Content.map_objects.terminal as MapObjectDef).params.rarities
	if not is_equal_approx(_red_share(terminal), 5.0 / 6.0):
		wrong.append(["terminal", _red_share(terminal)])
	var relics: GDScript = load("res://mods/core/relics_pack.gd")
	if not is_equal_approx(_red_share(relics.PARCEL_ODDS), 5.0 / 6.0):
		wrong.append(["parcel", _red_share(relics.PARCEL_ODDS)])
	_check("red as rare as decided, from every source", wrong, [])
	var weights: Array = ["white", "green", "epic", "red"].map(func(id: String) -> float:
		return (Content.rarities[id] as RarityDef).weight)
	_check("... and by the rarities' own weights", weights, [263.0 / 3.0, 28.0 / 3.0, 8.0 / 3.0, 1.0 / 3.0])
	_check("a bloom goes up one rarity at a time", relics.BLOOMS,
		{"white": "green", "green": "epic", "epic": "red"})


func _red_share(shares: Dictionary) -> float:
	var total := 0.0
	for id: String in shares:
		total += float(shares[id])
	return 100.0 * float(shares.get("red", 0.0)) / total


func _check_placement() -> void:
	var count := {}
	for o: Dictionary in _world.objects.list.values():
		count[o.kind] = int(count.get(o.kind, 0)) + 1
	_check("chests", int(count.get("chest_small", 0)) + int(count.get("chest_large", 0)) + int(count.get("chest_rare", 0)), 36)
	_check("barrels and crates", [count.get("barrel"), count.get("crate")], [30, 24])
	_check("a mod's object is placed", count.get("test_urn"), 3)
	var level := _world.level
	var bad := 0
	var high := 0
	var close := 0
	var all: Array = _world.objects.list.values()
	for i in all.size():
		var pos: Vector3 = all[i].pos
		if level.distance_outside(pos) > 0.0 or level.is_water(pos.x, pos.z) or level.target_rect.has_point(Vector2(pos.x, pos.z)):
			bad += 1
		if pos.y - level.layout.terrain_at(pos.x, pos.z) >= Level.HIGH_MIN:
			high += 1
			if not str(all[i].kind).begins_with("chest"):
				bad += 1
		for j in range(i + 1, all.size()):
			if pos.distance_to(all[j].pos) < MapObjects.SPACING:
				close += 1
	_check("all inside the map, dry, off the target; only chests up high", bad, 0)
	_check("objects stand apart", close, 0)
	_check("some chests are up high", high > 3 and high < 30, true)


func _check_chests() -> void:
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var chest := _object("chest_small", Vector3(0.0, 0.0, -1.0))
	a.gold = 24.0
	_world.player_interact(a)
	_check("too little gold: the chest stays shut", [chest.used, a.gold], [false, 24.0])
	a.gold = 40.0
	var before := _count(a.items)
	_rolls.clear()
	_world.player_interact(a)
	_check("opened for 25", [chest.used, a.gold], [true, 15.0])
	_check("an item flew out, nobody has it yet", [_count(a.items), _world.pickups.list.size()], [before, 1])
	_world.player_interact(a)
	_check("... it can't be taken in the air", _count(a.items), before)
	_take_landed(a)
	_check("... and is taken once it lies there", [_count(a.items), _world.pickups.list.size()], [before + 1, 0])
	_check("chest.roll saw the tier", _rolls.map(func(c: Dictionary) -> String: return c.tier), ["small"])
	var forced := func(ctx: Dictionary) -> void: ctx.item = "blood_circuit"
	Hooks.on("chest.roll", forced)
	_object("chest_rare", Vector3(0.0, 0.0, -1.0))
	# One chest is bought already, so the rare one asks more than its first price.
	a.gold = 230.0
	_world.player_interact(a)
	_take_landed(a)
	_check("chest.roll can force the item", a.items.get("blood_circuit", 0) > 0, true)
	Hooks.off("chest.roll", forced)
	var cancel := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("object.use", cancel)
	var shut := _object("barrel", Vector3(0.0, 0.0, -1.0))
	_world.player_interact(a)
	_check("object.use can cancel", shut.used, false)
	Hooks.off("object.use", cancel)
	_check_throw(a)
	_remove_player(a)


## Where items land, and that one from a chest is a new item, unlike a dropped one.
func _check_throw(a: Player) -> void:
	var sides := {}
	var bad := 0
	for i in 40:
		_world.pickups.launch("armor_plate", Vector3.ZERO, a)
		var at: Vector3 = _world.pickups.list.values()[-1].pos
		sides[Vector2(signf(at.x), signf(at.z))] = true
		if Vector2(at.x, at.z).length() > Pickups.THROW_FAR + 0.01 or absf(at.y) > Pickups.THROW_STEP:
			bad += 1
		_world.pickups.list.clear()
	_check("items land near the chest", bad, 0)
	_check("... on every side of it", sides.size(), 4)
	for i in Pickups.MAX_COUNT:
		_world.pickups.launch("armor_plate", Vector3.ZERO, a)
	a.items["armor_plate"] = 1
	_check("chests' items leave room for a player's drop", _drop(a, "armor_plate"), true)
	_world.pickups.clear()
	var picked: Array[String] = []
	var on_picked := func(ctx: Dictionary) -> void: picked.append(ctx.item)
	Hooks.on("item.picked", on_picked)
	a.items.erase("vitality_gel")
	a.recompute_stats()
	a.hp = 40.0
	_world.pickups.launch("vitality_gel", a.position + Vector3(0.0, 0.0, -1.0), a)
	_take_landed(a)
	Hooks.off("item.picked", on_picked)
	_check("it is a new item: item.picked, and its health counts", [picked, a.hp], [["vitality_gel"] as Array[String], 65.0])
	_check_flight()


## The picture of it: out of the chest, down on its spot, turning.
func _check_flight() -> void:
	var view := PickupView.new()
	view.setup(_world, Content.items["armor_plate"])
	add_child(view)
	view.position = Vector3(2.0, 0.0, 1.0)
	view.fly(Vector3.ZERO)
	view._process(Pickups.LAUNCH_DELAY * 0.5)
	_check("not seen before the lid opens", view.visible, false)
	view._process(Pickups.LAUNCH_DELAY * 0.5 + Pickups.FLIGHT * 0.5)
	_check("halfway it is up in the air", view.visible and view.position.y > 1.0 and absf(view.position.x - 1.0) < 0.05, true)
	view._process(Pickups.FLIGHT)
	_check("it ends on its spot", view.position, Vector3(2.0, 0.0, 1.0))
	var turned := view._body.rotation.y
	view._process(0.5)
	_check("it turns slowly", view._body.rotation.y - turned, PickupView.TURN * 0.5, 0.001)
	view.free()


## The pack is drawn first, by its own chance, then the card inside it by the rarities of the chest.
func _check_packs() -> void:
	var mod := ModApi.new(_mod())
	mod.pack({"id": "test_pack", "weight": 50.0, "name_key": "PACK_BASE"})
	mod.item({"id": "test_white", "pack": "test_pack", "rarity": "white"})
	mod.item({"id": "test_red", "pack": "test_pack", "rarity": "red"})
	mod.item({"id": "test_loose", "rarity": "white"})
	mod.pack({"id": "test_never", "weight": 0.0, "name_key": "PACK_BASE"})
	mod.item({"id": "test_hidden_away", "pack": "test_never", "rarity": "white"})
	var small: Dictionary = Content.map_objects.chest_small.rarities
	var got := _draws(small)
	var total := 0.0
	# Only packs with a card that is open: nobody here has earned the locked ones.
	var packs := Content.pack_weights()
	for id: String in packs:
		if Content.items.values().any(func(d: ItemDef) -> bool: return d.pack == id and _world.unlocks.allows_item(d.id)):
			total += float(packs[id])
	_check("small chest: base pack", got.packs.get("base", 0.0), 100.0 / total, 0.015)
	_check("... a second pack by its weight", got.packs.get("test_pack", 0.0), 50.0 / total, 0.015)
	_check("... items in no pack never", got.packs.has(""), false)
	_check("... a pack of weight 0 never", got.packs.has("test_never"), false)
	# Shared out among the rarities that have a card to give: the base pack's are those open to this run.
	var held := {}
	for d: ItemDef in Content.items.values():
		if d.pack == "base" and d.chest_allowed and _world.unlocks.allows_item(d.id) and small.has(d.rarity):
			held[d.rarity] = float(small[d.rarity])
	var sum := 0.0
	for weight: float in held.values():
		sum += weight
	_check("... rarities inside the base pack", got.base_green, float(held.get("green", 0.0)) / sum, 0.015)
	_check("... a rarity a pack lacks is shared out", got.test_red,
		float(small.red) / (float(small.white) + float(small.red)), 0.005)
	# The chest's own odds of red are too small to show it: with even ones the pack's two halve what the three had.
	_check("... half and half with even odds", _draws({"white": 1.0, "green": 1.0, "red": 1.0}).test_red, 0.5, 0.06)
	got = _draws({"green": 100.0})
	_check("a pack without the chest's rarity is left out", got.packs.has("test_pack"), false)
	var only := func(ctx: Dictionary) -> void: ctx.packs = {"test_pack": 1.0}
	Hooks.on("chest.roll", only)
	_check("chest.roll can change the packs", _draws(small).packs.keys(), ["test_pack"])
	Hooks.off("chest.roll", only)
	_check("nothing to give: no item", _world.objects.roll_item("small", {"no_such": 1.0}), "")
	for id: String in ["test_white", "test_red", "test_hidden_away", "test_loose"]:
		Content.items.erase(id)
	for id: String in ["test_pack", "test_never"]:
		Content.packs.erase(id)


## Shares of the packs in many draws, and of one rarity inside two of them.
func _draws(rarities: Dictionary) -> Dictionary:
	var packs := {}
	var green := 0
	var red := 0
	for i in DRAWS:
		var def: ItemDef = Content.items[_world.objects.roll_item("small", rarities)]
		packs[def.pack] = int(packs.get(def.pack, 0)) + 1
		green += int(def.pack == "base" and def.rarity == "green")
		red += int(def.id == "test_red")
	var out := {"base_green": float(green) / maxi(packs.get("base", 0), 1), "test_red": float(red) / maxi(packs.get("test_pack", 0), 1), "packs": {}}
	for id: String in packs:
		out.packs[id] = float(packs[id]) / DRAWS
	return out


func _check_barrels() -> void:
	_world.objects.list.clear()
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var b := _player(2, Vector3(20.0, 0.1, 0.0))
	var c := _player(3, Vector3(-20.0, 0.1, 0.0))
	c.alive = false
	var barrel := _object("barrel", Vector3(0.0, 0.0, -1.5))
	_world.player_interact(a)
	_check("a barrel opens for free", barrel.used, true)
	_check("its gold is shared between the living", [a.gold, b.gold, c.gold], [3.0, 3.0, 0.0])
	_world.difficulty = 2.0
	a.gold = 0.0
	b.gold = 0.0
	var crate := _object("crate", Vector3(0.0, 0.0, -1.5))
	_world.player_interact(a)
	_check("the difficulty does not change what a crate pays", [crate.used, a.gold + b.gold], [true, 9.0])
	_world.difficulty = 1.0
	var behind := _object("barrel", Vector3(0.0, 0.0, 1.5))
	var front := _object("barrel", Vector3(0.0, 0.0, -2.0))
	a.yaw = 0.0
	_world.melee_targets(a, 3.0, 60.0)
	_check("a blow breaks the barrel in front, not behind", [front.used, behind.used], [true, false])
	var shot := _object("barrel", Vector3(0.0, 0.0, -9.0))
	_world.objects.strike_ray(a, Vector3(0.0, 0.55, 0.0), Vector3(0.0, 0.55, -30.0))
	_check("a shot through a barrel breaks it", shot.used, true)
	_check("a crate does not break", Content.map_objects.crate.breakable, false)
	for p: Player in [a, b, c]:
		_remove_player(p)


func _check_drop() -> void:
	_world.objects.list.clear()
	_world.run_time = 0.0
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	_world.set_character(a, "navij")
	a.items["armor_plate"] = 2
	a.recompute_stats()
	for id: String in ["spear", "ghost_hand", "skill_jump", "skill_dash", "nothing", "leg_servos"]:
		_check("%s can't be dropped" % id, _drop(a, id), false)
	_check("nothing lies around", _world.pickups.list.size(), 0)
	_check("one copy is dropped", _drop(a, "armor_plate"), true)
	_check("... and only one", [a.items.armor_plate, _world.pickups.list.size()], [1, 1])
	var entry: Dictionary = _world.pickups.list.values()[0]
	_check("... in front, within reach", entry.pos.z < -1.0 and a.position.distance_to(entry.pos) < MapObjects.RANGE, true)
	_check("a second drop at once is refused", _world.pickups.drop(a, "armor_plate"), false)
	_world.pickups.clear()
	for i in Pickups.MAX_COUNT + 3:
		a.items["armor_plate"] = 2
		_drop(a, "armor_plate")
	_check("no more than the limit lies around", _world.pickups.list.size(), Pickups.MAX_COUNT)
	_check("... and a refused drop keeps the item", a.items.armor_plate, 2)
	_world.pickups.clear()
	_remove_player(a)


func _check_take() -> void:
	var a := _player(1, Vector3(0.0, 0.1, 0.0))
	var b := _player(2, Vector3(0.5, 0.1, 0.0))
	a.items.merge({"test_dash_charge": 1, "leg_servos": 1})
	a.recompute_stats()
	a.hp = 40.0
	_drop(a, "test_dash_charge")
	var charges: int = a.ability_state.dash[0]
	_world.player_interact(a)
	_check("taking it back gives no ready charge", [a.ability_state.dash[0], a.ability_state.dash[2]], [charges, charges + 1])
	_check("... and no health", a.hp, 40.0)
	_drop(a, "leg_servos")
	var before := int(b.items.get("leg_servos", 0))
	# The same moment: both press the key in one tick.
	_world.player_interact(a)
	_world.player_interact(b)
	_check("two takers, one item", int(a.items.get("leg_servos", 0)) + int(b.items.get("leg_servos", 0)) - before, 1)
	_check("... and nothing left", _world.pickups.list.size(), 0)
	_drop(a, "leg_servos")
	_world.ready_peers.clear()
	_world._on_peer_left(1, "T1")
	_world.paused = false
	_check("a pickup survives its owner leaving", _world.pickups.list.size(), 1)
	_world._reset_run()
	_check("a new run clears them", _world.pickups.list.size(), 0)
	_remove_player(b)


## The character sheet: the drop key asks for the item under the cursor to be dropped.
func _check_sheet() -> void:
	InputSetup.apply()
	var p := _player(1, Vector3(0.0, 0.1, 0.0))
	p.is_local = true  # only one's own cards are dropped
	p.items["leg_servos"] = 1
	p.items["armor_plate"] = 2
	p.recompute_stats()
	var sheet := StatSheet.new()
	add_child(sheet)
	sheet.visible = true
	sheet.refresh(p)
	var asked: Array[String] = []
	sheet.drop_requested.connect(func(id: String) -> void: asked.append(id))
	for i in 3:
		await get_tree().process_frame
	_check("the cards are listed, not the weapon", "spear" in sheet._shown, false)
	_check("nothing under the cursor yet", sheet.hovered_item(), "")
	sheet.hover((sheet._cells.find_key("armor_plate") as Control).get_global_rect().get_center())
	_check("the cursor is on a card", sheet.hovered_item(), "armor_plate")
	_press(sheet, "drop_item")
	_check("the drop key asks for the item under the cursor", asked, ["armor_plate"] as Array[String])
	await get_tree().process_frame
	sheet.queue_free()
	_remove_player(p)


func _press(sheet: StatSheet, action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	sheet._input(e)


## The height Reachability lets a chest stand above its step is one the hero really climbs.
func _check_ledge() -> void:
	var ledge := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, Reachability.STEP, 4.0)
	shape.shape = box
	ledge.add_child(shape)
	_world.add_child(ledge)
	ledge.position = Vector3(0.0, Reachability.STEP * 0.5, -5.0)
	var p := _player(1, Vector3(0.0, 0.1, -1.0))
	await get_tree().physics_frame
	for i in 90:
		var buttons := NetConst.BTN_JUMP if i == 12 else 0
		p.receive_input([[i + 1, 0.0, -1.0 if i < 60 else 0.0, 0.0, 0.0, buttons, [], 0]])
		p.server_tick(NetConst.PHYS_DT)
	_check("a default jump climbs a ledge of %.2f m" % Reachability.STEP, p.position.y, Reachability.STEP, 0.1)
	_remove_player(p)
	ledge.free()


## Every secret spot is reached by a search of its own: from the spawn over the whole height map.
func _check_secrets() -> void:
	for seed_value: int in SEEDS:
		var level := Level.new()
		add_child(level)
		level.build(seed_value, false)
		var spots := level.high_points()
		var seen := _flood(level)
		var side := int(level.outer_half * 2.0 / Level.HCELL)
		var lost := 0
		for s in spots:
			var x := floori((s.x + level.outer_half) / Level.HCELL)
			var z := floori((s.z + level.outer_half) / Level.HCELL)
			if seen[z * side + x] == 0:
				lost += 1
		_check("seed %d: secret spots (%d) out of reach from the spawn" % [seed_value, spots.size()], lost, 0)
		_check("seed %d: there are secret spots" % seed_value, spots.size() > 5, true)
		level.queue_free()
		await get_tree().process_frame


func _flood(level: Level) -> PackedByteArray:
	var side := int(level.outer_half * 2.0 / Level.HCELL)
	var seen := PackedByteArray()
	seen.resize(side * side)
	var start := (side / 2) * side + side / 2
	seen[start] = 1
	var queue := PackedInt32Array([start])
	var i := 0
	var h := level.heights
	while i < queue.size():
		var k := queue[i]
		i += 1
		for n: int in [k - 1, k + 1, k - side, k + side]:
			if n >= 0 and n < seen.size() and seen[n] == 0 and h[n] - h[k] <= PlayerMotor.DEFAULT_JUMP_HEIGHT:
				seen[n] = 1
				queue.append(n)
	return seen


func _check_late_join() -> void:
	_world.queue_free()
	await get_tree().process_frame
	var server := _side("LootServer")
	var client := _side("LootClient")
	# Not before it is set up.
	(client.world as World).set_physics_process(false)
	var peer := ENetMultiplayerPeer.new()
	_check("the server listens", peer.create_server(JOIN_PORT, 2), OK)
	(server.api as SceneMultiplayer).multiplayer_peer = peer
	var host: World = server.world
	host.setup_server(1)
	host.set_physics_process(false)
	var a := host._create_player(99, "Early", false, Vector3(0.0, 0.1, 0.0))
	a.items = {"armor_plate": 1, "leg_servos": 1}
	a.recompute_stats()
	host.pickups.drop(a, "armor_plate")
	var used: Dictionary = host.objects.list[0]
	used.used = true
	var out := ENetMultiplayerPeer.new()
	out.create_client("127.0.0.1", JOIN_PORT)
	(client.api as SceneMultiplayer).multiplayer_peer = out
	await _until(func() -> bool: return out.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	await _until(func() -> bool: return not (server.api as SceneMultiplayer).get_peers().is_empty())
	Net.accepted_peers[out.get_unique_id()] = "Late"
	var mirror: World = client.world
	mirror.setup_client({"seed": 1}, true)
	mirror.set_physics_process(true)
	await _until(func() -> bool: return mirror.local_player != null and not mirror.pickups.list.is_empty())
	_check("a late joiner sees the pickup", mirror.pickups.list.values().map(func(p: Dictionary) -> String: return p.item), ["armor_plate"])
	# The second player's extra chests follow the list the joiner was sent.
	await _until(func() -> bool: return mirror.objects.list.size() == host.objects.list.size())
	_check("a second player finds more chests", host.objects.list.values().filter(func(o: Dictionary) -> bool:
		return str(o.kind).begins_with("chest_")).size(), 58)
	_check("... and every map object", mirror.objects.list.size(), host.objects.list.size())
	_check("... with what was used", mirror.objects.list[0].used, true)
	# The same over the wire: the request to drop, then the take.
	var joined: Player = host.players[out.get_unique_id()]
	joined.items["leg_servos"] = 1
	joined.recompute_stats()
	host.run_time += 1.0
	mirror.request_drop("leg_servos")
	await _until(func() -> bool: return mirror.pickups.list.size() == 2)
	_check("a client's drop reaches the server and back", [host.pickups.list.size(), joined.items.has("leg_servos")], [2, false])
	host.player_interact(joined)
	await _until(func() -> bool: return mirror.pickups.list.size() == 1)
	_check("... and so does the take", mirror.pickups.list.size(), 1)
	host.pickups.launch("power_cell", joined.position, joined)
	await _until(func() -> bool: return mirror.pickups.list.size() == 2)
	var thrown: Dictionary = mirror.pickups.list.values()[-1]
	_check("a client sees what a chest threw out, not takeable yet",
		[thrown.item, thrown.pos == host.pickups.list.values()[-1].pos, thrown.lands_at > mirror.run_time], ["power_cell", true, true])
	Net.accepted_peers.erase(out.get_unique_id())
	out.close()
	peer.close()


## A World with a multiplayer of its own, at the same path under its root as the real one.
func _side(side_name: String) -> Dictionary:
	var root := Node.new()
	root.name = side_name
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

func _player(peer: int, pos: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	for i in 30:
		p.server_tick(NetConst.PHYS_DT)
	return p


func _remove_player(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.free()


func _object(kind: String, pos: Vector3) -> Dictionary:
	var id := _world.objects.list.size() + 1000
	_world.objects.list[id] = {"id": id, "pos": pos, "kind": kind, "used": false}
	return _world.objects.list[id]


## Drops with the cooldown past.
func _drop(p: Player, item_id: String) -> bool:
	_world.run_time += 1.0
	return _world.pickups.drop(p, item_id)


## The item just thrown out lands, the player walks up to it and presses the key.
func _take_landed(p: Player) -> void:
	_world.run_time += Pickups.LAUNCH_DELAY + Pickups.FLIGHT + 0.01
	var back := p.position
	p.position = _world.pickups.list.values()[-1].pos
	_world.player_interact(p)
	p.position = back


func _count(items: Dictionary) -> int:
	var n := 0
	for id: String in items:
		n += int(items[id])
	return n


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
