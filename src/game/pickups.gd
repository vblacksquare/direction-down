class_name Pickups
extends RefCounted
## Items lying in the world: thrown out by an opened container, or one copy a player dropped from the character
## sheet. Anybody may take them. The server owns them; a client holds the same list, with a node each.

## Most dropped by players lying around at once: a drop past that is refused, so nobody can flood the network.
## What containers throw out does not count and is never refused.
const MAX_COUNT := 48
## Seconds of match time between two drops of one player.
const DROP_COOLDOWN := 0.25
## How far ahead of the player a drop lands.
const DROP_DISTANCE := 1.6
## Drops keep this far apart where there is room.
const SPACING := 0.6
## An item leaves an opened container this long after the use (the lid is falling open by then), and flies this long.
const LAUNCH_DELAY := 0.2
const FLIGHT := 0.75
## How far from its container an item lands: the first tries go far, the later ones closer.
const THROW_FAR := 2.8
const THROW_NEAR := 1.3
const THROW_TRIES := 16
## It lands no further than this above or below the container, so one up on a tower does not lose its item.
const THROW_STEP := 1.2
const DIRECTIONS := [0.0, 40.0, -40.0, 80.0, -80.0, 130.0, -130.0, 180.0]

var world: World
## id -> {id, item, pos, lands_at (run time it can be taken from), fresh (server: new, nobody has had it yet),
## node (clients with visuals)}
var list: Dictionary = {}
var _next_id := 0
var _last_drop: Dictionary = {}  # peer id -> run time


func _init(p_world: World) -> void:
	world = p_world


## Innate and hidden items and the weapons a character starts with stay with their owner.
static func can_drop(character_id: String, item_id: String) -> bool:
	var def: ItemDef = Content.items.get(item_id)
	if def == null or def.hidden or def.innate or not def.droppable:
		return false
	if def.ability == "":
		return true
	for kit: KitDef in Content.kits.values():
		if kit.character == character_id and kit.items.has(item_id):
			return false
	var character := Content.character(character_id)
	return not (character and character.items.has(item_id))


## The nearest pickup within max_dist that has landed, or {}.
func nearest(pos: Vector3, max_dist: float = MapObjects.RANGE) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := max_dist * max_dist
	for p: Dictionary in list.values():
		if float(p.get("lands_at", 0.0)) > world.run_time:
			continue
		var d2 := pos.distance_squared_to(p.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


# --- Server ------------------------------------------------------------------

func pack() -> Array:
	var out: Array = []
	for p: Dictionary in list.values():
		out.append([p.id, p.item, p.pos])
	return out


func clear() -> void:
	list.clear()
	_last_drop.clear()


func drop(p: Player, item_id: String) -> bool:
	if p == null or not p.alive or world.paused or world.run_over:
		return false
	if int(p.items.get(item_id, 0)) < 1 or not can_drop(p.character, item_id):
		return false
	if world.in_flight():
		# It would stay behind at the jump.
		world.push_event(["msg", p.peer_id, "HUD_FLIGHT_NO_DROP"])
		return false
	if world.run_time - float(_last_drop.get(p.peer_id, -DROP_COOLDOWN)) < DROP_COOLDOWN:
		return false
	if _dropped_count() >= MAX_COUNT:
		world.push_event(["msg", p.peer_id, "HUD_TOO_MANY_PICKUPS"])
		return false
	var me := {"kind": "player", "id": p.peer_id}
	var ctx := {"world": world, "player": me, "item": item_id, "cancel": false}
	Hooks.emit("item.drop", ctx)
	if ctx.cancel:
		return false
	_last_drop[p.peer_id] = world.run_time
	var health := p.hp
	var before := p.items.duplicate()
	p.items[item_id] = int(p.items[item_id]) - 1
	if p.items[item_id] <= 0:
		p.items.erase(item_id)
	p.recompute_stats()
	# Parting with an item never heals or hurts more than the new maximum asks.
	p.hp = minf(health, p.stats["max_health"])
	_send_items(p)
	world.builds.changed(p, before)
	var entry := {"id": _next_id, "item": item_id, "pos": _landing(p)}
	_next_id += 1
	list[entry.id] = entry
	for rp: int in world.ready_peers:
		world._s_pickup_added.rpc_id(rp, entry.id, entry.item, entry.pos)
	world.counters.drops += 1
	print("[server] %s dropped %s" % [p.player_name, item_id])
	Hooks.emit("item.dropped", {"world": world, "player": me, "item": item_id, "position": entry.pos})
	return true


## A container standing at `from` throws an item out in a random direction, for whoever takes it first.
func launch(item_id: String, from: Vector3, opener: Player, clear: float = 0.0) -> void:
	if not Content.items.has(item_id):
		push_warning("[items] no item '%s' to throw: a mod may have removed it" % item_id)
		return
	var entry := {"id": _next_id, "item": item_id, "pos": _throw_spot(from, opener, clear), "fresh": true,
		"lands_at": world.run_time + LAUNCH_DELAY + FLIGHT}
	_next_id += 1
	list[entry.id] = entry
	for rp: int in world.ready_peers:
		world._s_pickup_launched.rpc_id(rp, entry.id, item_id, from, entry.pos)


## Server: puts an item at `at` for whoever takes it, new to them (no player or container behind it). Returns its id,
## -1 if there is no such item, or it is hidden (hidden items are given straight to a player: world.give_item).
func place(item_id: String, at: Vector3) -> int:
	var def: ItemDef = Content.items.get(item_id)
	if not world.is_server or def == null or def.hidden or not at.is_finite():
		return -1
	# Nothing is put down over a void: it lands on the nearest ground.
	at = world.level.firm_near(at, 0.5)
	var entry := {"id": _next_id, "item": item_id, "pos": at, "fresh": true}
	_next_id += 1
	list[entry.id] = entry
	for rp: int in world.ready_peers:
		world._s_pickup_added.rpc_id(rp, entry.id, item_id, at)
	return entry.id


## Server: puts a pickup elsewhere (a wall has come up where it lay).
func shift(id: int, at: Vector3) -> void:
	var entry: Dictionary = list.get(id, {})
	if not world.is_server or entry.is_empty():
		return
	entry.pos = at
	for rp: int in world.ready_peers:
		world._s_pickup_removed.rpc_id(rp, id)
		world._s_pickup_added.rpc_id(rp, id, entry.item, at)


## Gone from the world before anybody else can reach for it: one item, one taker. One who may not take it (ItemDef,
## "item.before_take") is told why, and it stays.
func take(p: Player, entry: Dictionary) -> bool:
	if not list.has(entry.id):
		return false
	var item_id: String = entry.item
	var allowed := world.builds.terms(p, item_id, 1, "pickup")
	if allowed.count < 1:
		world.builds.tell(p, allowed.why)
		return false
	list.erase(entry.id)
	for rp: int in world.ready_peers:
		world._s_pickup_removed.rpc_id(rp, entry.id)
	if entry.get("fresh", false):
		print("[server] %s took %s" % [p.player_name, item_id])
		world.builds.add(p, item_id, allowed.count)
		return true
	var health := p.hp
	var before := p.ability_state.duplicate(true)
	var had_items := p.items.duplicate()
	p.items[item_id] = int(p.items.get(item_id, 0)) + allowed.count
	p.recompute_stats()
	# A passed item brings no health and no ready charges, or passing it back and forth would refill both.
	p.hp = minf(health, p.stats["max_health"])
	for id: String in p.ability_state:
		var state: Array = p.ability_state[id]
		var had := int(before[id][0]) if before.has(id) else 0
		if state[0] > had:
			state[0] = had
			var ability: AbilityDef = Content.abilities[id]
			if state[1] <= 0.0:
				state[1] = ability.reload_at(p.level_of(id, "reload")) if ability.weapon \
					else Abilities.cooldown_of(ability, p.stats, p.level_of(id, "cooldown"))
	_send_items(p)
	world.builds.changed(p, had_items)
	world.push_event(["pickup", p.peer_id, item_id])
	world.counters.takes += 1
	print("[server] %s took %s" % [p.player_name, item_id])
	Hooks.emit("item.taken", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "item": item_id})
	return true


func _send_items(p: Player) -> void:
	for rp: int in world.ready_peers:
		world._s_player_items.rpc_id(rp, p.peer_id, p.items, p.raised)


## A spot in front of the player, on this side of any wall, on the ground, clear of other pickups.
func _landing(p: Player) -> Vector3:
	var space := world.get_world_3d().direct_space_state
	var from := p.position + Vector3(0.0, 1.0, 0.0)
	var spot := p.position
	for angle: float in DIRECTIONS:
		var dir := PlayerMotor.aim_dir(p.yaw + deg_to_rad(angle), 0.0)
		var to := from + dir * DROP_DISTANCE
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		if not wall.is_empty():
			to = (wall.position as Vector3) - dir * 0.3
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * 40.0, 1))
		spot = floor_hit.position if not floor_hit.is_empty() else Vector3(to.x, p.position.y, to.z)
		if not _crowded(spot):
			break
	return world.level.firm_near(spot, 0.5)


## Where an item thrown out of a container lands: any side of it, in plain reach: no wall between, about as high
## as the container, dry, on the map, clear of other pickups. With no such spot, at the feet of the opener.
func _throw_spot(from: Vector3, opener: Player, clear: float) -> Vector3:
	var space := world.get_world_3d().direct_space_state
	var above := from + Vector3(0.0, THROW_STEP, 0.0)
	for i in THROW_TRIES:
		var angle := world.rng.randf() * TAU
		var to := above + Vector3(cos(angle), 0.0, sin(angle)) \
			* maxf(lerpf(THROW_FAR, THROW_NEAR, float(i) / (THROW_TRIES - 1)), 0.0 if clear <= 0.0 else clear + i % 3 * 0.4)
		if world.level.is_water(to.x, to.z) or world.level.distance_outside(to) > 0.0 \
				or not world.level.layout.is_firm(to.x, to.z, 0.5):
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(above, to, 1)).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * THROW_STEP * 2.0, 1)
		var floor_hit := space.intersect_ray(down)
		if not floor_hit.is_empty() and not _crowded(floor_hit.position):
			return floor_hit.position
	return _landing(opener)


## Whether another pickup lies, or is about to land, too close to `spot`.
func _crowded(spot: Vector3) -> bool:
	return list.values().any(func(p: Dictionary) -> bool: return spot.distance_to(p.pos) < SPACING)


func _dropped_count() -> int:
	return list.values().filter(func(p: Dictionary) -> bool: return not p.get("fresh", false)).size()


# --- Client ------------------------------------------------------------------

func apply(entries: Array, visuals: bool) -> void:
	for id: int in list.keys():
		remove(id)
	for e: Array in entries:
		add(e[0], e[1], e[2], visuals)


## from: the container it flies out of, or null for one that already lies there.
func add(id: int, item_id: String, pos: Vector3, visuals: bool, from: Variant = null) -> void:
	remove(id)
	var entry := {"id": id, "item": item_id, "pos": pos}
	if from != null:
		entry["lands_at"] = world.run_time + LAUNCH_DELAY + FLIGHT
	if visuals and Content.items.has(item_id):
		var node := PickupView.new()
		node.setup(world, Content.items[item_id])
		world.add_child(node)
		node.position = pos
		if from != null:
			node.fly(from)
		entry["node"] = node
	list[id] = entry


## Takes a pickup away; on the server for everybody (a mod may, without a player).
func remove(id: int) -> void:
	var entry: Dictionary = list.get(id, {})
	if world.is_server and not entry.is_empty():
		for rp: int in world.ready_peers:
			world._s_pickup_removed.rpc_id(rp, id)
	if entry.has("node"):
		entry.node.queue_free()
	list.erase(id)
