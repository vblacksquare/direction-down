extends ModBase
## Example mod: things built while the run goes on (since API 1.18). A walled, roofed vault near the start with treasure
## in it, a lever that opens its door, a winch that raises a bridge between two blocks, and a merchant who walks up and
## down in front of it all.

const ITEM := "armor_plate"
const PRICE := 30.0
const WALL := 3.5
const SINK := 1.0
## The merchant's way from one end to the other, seconds, and the rest at each end.
const WALK := 8.0
const REST := 4.0
## Half the ground the whole thing takes, x and z, around its middle.
const HALF := Vector2(15.0, 10.0)


func _mod_init() -> void:
	api.map_object({"id": "dungeon_lever", "body_size": Vector3(0.6, 1.0, 0.6), "uses": 1000000, "bot": false,
		"look": _lever_look, "update": _lever_update, "hint": _lever_hint, "on_use": _pull})
	api.map_object({"id": "dungeon_merchant", "body_size": Vector3.ZERO, "uses": 1000000, "bot": false,
		"color": Color(0.35, 0.22, 0.12), "choices": _wares, "choose": _buy, "hint": _merchant_hint})
	# The winch is no map object: a lever of the mod's own making, offered to the interact key.
	api.on("interact.find", _find_winch)
	api.on("run.started", _on_run)
	api.on("level.changed", _on_level)


# --- Building (server) -----------------------------------------------------------

func _on_run(ctx: Dictionary) -> void:
	_build(ctx.world, not ctx.resumed)


func _on_level(ctx: Dictionary) -> void:
	_build(ctx.world, true)


## `fresh`: not a saved run, so what is given once (the treasure) is given. Solids are not saved: they are built anew.
func _build(world: World, fresh: bool) -> void:
	var at := _flat_spot(world)
	# What the planet put here makes way.
	for o: Dictionary in world.objects.list.values():
		if o.kind.begins_with("dungeon_") or (absf(o.pos.x - at.x) < HALF.x and absf(o.pos.z - at.z) < HALF.y):
			world.objects.remove(o.id)

	# The vault: 10 by 10 metres, the door in its near (+z) side. Walls stand on the ground, the roof is overhead.
	var vault := at + Vector3(-6.0, 0.0, -2.0)
	var floor_y := vault.y
	_box(world, vault + Vector3(0.0, 0.0, -5.0), Vector3(11.0, WALL, 1.0))
	_box(world, vault + Vector3(-5.0, 0.0, 0.0), Vector3(1.0, WALL, 9.0))
	_box(world, vault + Vector3(5.0, 0.0, 0.0), Vector3(1.0, WALL, 9.0))
	_box(world, vault + Vector3(-3.5, 0.0, 5.0), Vector3(4.0, WALL, 1.0))
	_box(world, vault + Vector3(3.5, 0.0, 5.0), Vector3(4.0, WALL, 1.0))
	var door := world.solids.add({"center": vault + Vector3(0.0, WALL * 0.5, 5.0), "size": Vector3(3.0, WALL, 0.8),
		"color": Color(0.45, 0.3, 0.16)})
	world.solids.add({"center": Vector3(vault.x, floor_y + WALL + 0.2, vault.z), "size": Vector3(11.0, 0.4, 11.0),
		"walkable": false, "color": Color(0.22, 0.23, 0.27)})
	var lever := world.objects.add("dungeon_lever", vault + Vector3(2.6, 0.0, 6.4))
	world.objects.list[lever].state = {"door": door, "open": false}
	if fresh:
		world.pickups.place(ITEM, vault + Vector3(0.0, 0.0, -3.0))

	# Two blocks with stairs up to the near one, and a bridge between them that starts sunk out of the way.
	var near := at + Vector3(8.0, 0.0, 3.0)
	var far := at + Vector3(8.0, 0.0, -7.0)
	_box(world, near, Vector3(4.0, 1.8, 3.0))
	_box(world, far, Vector3(4.0, 1.8, 3.0))
	for step: int in 2:
		_box(world, near + Vector3(0.0, 0.0, 2.0 + (1 - step) * 1.0), Vector3(2.0, 0.6 * (step + 1), 1.0))
	var winch := near + Vector3(-3.0, 0.0, 0.0)
	# `data` goes to the clients with the solid: it is how they know where the winch is.
	var bridge := at + Vector3(8.0, 0.9, -2.0)
	world.solids.add({"center": bridge, "size": Vector3(2.0, 1.8, 7.0), "open": true, "color": Color(0.4, 0.3, 0.2),
		"data": {"winch": winch}})
	_box(world, winch, Vector3(0.6, 0.9, 0.6))

	# The merchant.
	var ends := [at + Vector3(-8.0, 0.0, 7.0), at + Vector3(10.0, 0.0, 7.0)]
	var merchant := world.objects.add("dungeon_merchant", ends[0])
	_walk(world, merchant, ends, 1)


## A box whose top is size.y over `foot`, sunk a metre into the ground so that nothing shows under it.
func _box(world: World, foot: Vector3, size: Vector3) -> int:
	return world.solids.add({"center": foot + Vector3(0.0, (size.y - SINK) * 0.5, 0.0),
		"size": size + Vector3(0.0, SINK, 0.0)})


## The flattest of a few spots near the start, at the height of its highest ground.
func _flat_spot(world: World) -> Vector3:
	var best := Vector3.ZERO
	var best_spread := INF
	for k in 8:
		var spot := Vector3(0.0, 0.0, 30.0).rotated(Vector3.UP, TAU * k / 8.0)
		var low := INF
		var high := -INF
		for x in range(-int(HALF.x), int(HALF.x) + 1, 2):
			for z in range(-int(HALF.y), int(HALF.y) + 1, 2):
				var y := world.level.height_at(spot.x + x, spot.z + z)
				low = minf(low, y)
				high = maxf(high, y)
		if high - low < best_spread:
			best_spread = high - low
			best = Vector3(spot.x, high, spot.z)
	return best


# --- The lever -------------------------------------------------------------------

func _pull(world: World, _p: Player, object: Dictionary) -> void:
	var door: int = object.state.get("door", -1)
	world.solids.open(door, not world.solids.is_open(door))
	# Everybody is sent the state after the use.
	object.state.open = world.solids.is_open(door)


func _lever_hint(_world: World, _p: Player, object: Dictionary) -> String:
	return tr("DUNGEON_LEVER_CLOSE" if object.state.get("open", false) else "DUNGEON_LEVER_OPEN")


func _lever_look(_def: MapObjectDef) -> Node3D:
	var root := Node3D.new()
	var foot := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.5, 0.6)
	foot.mesh = box
	foot.position.y = 0.25
	root.add_child(foot)
	var handle := Node3D.new()
	handle.name = "Handle"
	handle.position.y = 0.5
	var rod := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.1, 0.9, 0.1)
	rod.mesh = bar
	rod.position.y = 0.45
	handle.add_child(rod)
	root.add_child(handle)
	return root


## Client: the handle shows which way the lever is, also to one who joins later.
func _lever_update(node: Node3D, object: Dictionary) -> void:
	var handle := node.get_node_or_null("Look/Handle") as Node3D
	if handle:
		handle.rotation.x = 0.6 if object.state.get("open", false) else -0.6


# --- The winch -------------------------------------------------------------------

## Both sides: the hint on the client, the use on the server.
func _find_winch(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for s: Dictionary in world.solids.list.values():
		if s.data.has("winch"):
			ctx.candidates.append({"position": s.data.winch, "reach": 2.5,
				"hint": "DUNGEON_WINCH_RAISE" if s.open else "DUNGEON_WINCH_LOWER", "use": _turn_winch.bind(s.id)})


func _turn_winch(world: World, _p: Player, _candidate: Dictionary, bridge: int) -> void:
	world.solids.open(bridge, not world.solids.is_open(bridge))


# --- The merchant ----------------------------------------------------------------

## Server: walks to one end, rests, walks back. world.after is dropped with the level and the run, and so is this.
func _walk(world: World, id: int, ends: Array, to: int) -> void:
	if world.objects.list.get(id, {}).get("kind") != "dungeon_merchant":
		return
	world.objects.move(id, ends[to], WALK)
	world.after(WALK + REST, _walk.bind(world, id, ends, 1 - to))


func _merchant_hint(_world: World, _p: Player, _object: Dictionary) -> String:
	return tr("DUNGEON_MERCHANT")


func _wares(world: World, p: Player, _object: Dictionary) -> Array:
	var price := MapObjects.price(PRICE, world.difficulty)
	return [{"key": 0, "item": ITEM, "cost": price, "enabled": p.gold >= price}]


func _buy(world: World, p: Player, _object: Dictionary, key: Variant) -> Dictionary:
	if typeof(key) != TYPE_INT or key != 0:
		return {"error": "HUD_TRADE_GONE"}
	var price := MapObjects.price(PRICE, world.difficulty)
	if p.gold < price:
		return {"error": "HUD_NOT_ENOUGH_GOLD"}
	p.gold -= price
	world.give_item(p, ITEM)
	return {"item": ITEM, "cost": price}
