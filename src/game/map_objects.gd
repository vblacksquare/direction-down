class_name MapObjects
extends RefCounted
## The objects of one match (chests, barrels, whatever mods register as MapObjectDef). The server places
## them and decides every use; a client holds the same list, with a node each, and draws it.

## Objects stand this deep in the ground (metres).
const SUNK := 0.05
## A player this close (metres) can use an object or take a pickup.
const RANGE := 2.5
## Objects are placed at least this far apart.
const SPACING := 2.0
const PLACE_ATTEMPTS := 8
## Clear ground kept round the start of the map, metres from its middle: players appear there.
const START_CLEAR := 7.0
## A shot that stopped this close to an object's body hit it.
const SKIN := 0.1

var world: World
var list: Dictionary = {}  # id -> {id, pos, kind, used, body (if solid), node (clients with visuals)}


func _init(p_world: World) -> void:
	world = p_world


## A price or an amount of currency at this difficulty.
static func price(base: float, difficulty: float) -> int:
	return roundi(base * pow(difficulty, 1.25))


static func def_of(object: Dictionary) -> MapObjectDef:
	return Content.map_objects.get(object.kind)


func cost_of(object: Dictionary) -> int:
	return price(def_of(object).cost, world.difficulty)


## The nearest object still to be used within max_dist, or {}.
func nearest(pos: Vector3, max_dist: float = RANGE) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := max_dist * max_dist
	for o: Dictionary in list.values():
		if o.used:
			continue
		var d2 := pos.distance_squared_to(o.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = o
	return best


# --- Bodies (server, and clients: they predict their player against them) -----

## Gives an object the box of its definition, on the layer of the level: it stops players, shots and the camera.
func _make_solid(object: Dictionary) -> void:
	var def := def_of(object)
	if def == null or def.body_size == Vector3.ZERO:
		return
	var box := BoxShape3D.new()
	box.size = def.body_size * def.scale
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(shape)
	body.transform = _seat(object.pos)
	world.add_child(body)
	object["body"] = body


## An object that is gone once used stops nobody any more.
func _drop_body(object: Dictionary, def: MapObjectDef) -> void:
	if def.remove_on_use and object.has("body"):
		object.body.queue_free()
		object.erase("body")


func _clear() -> void:
	for o: Dictionary in list.values():
		for part: String in ["body", "node"]:
			if o.has(part):
				o[part].queue_free()
	list.clear()


# --- Server ------------------------------------------------------------------

## Fills the map anew: first the groups in the order of their registration, then the rest.
func spawn() -> void:
	_clear()
	for group_id: String in Content.map_object_groups:
		var members: Array[MapObjectDef] = []
		var total := 0.0
		for def: MapObjectDef in Content.map_objects.values():
			if def.group == group_id:
				members.append(def)
				total += def.weight
		if members.is_empty():
			continue
		for i in int(Content.map_object_groups[group_id].count):
			var roll := world.rng.randf() * total
			var chosen := members[0]
			for def in members:
				roll -= def.weight
				if roll <= 0.0:
					chosen = def
					break
			_place(chosen)
	for def: MapObjectDef in Content.map_objects.values():
		if def.group == "" or not Content.map_object_groups.has(def.group):
			for i in def.count:
				_place(def)


## Adds one object at a position of the caller's choice (mods: from a hook on the server, before the
## players arrive). Returns its id.
func add(kind: String, pos: Vector3) -> int:
	var id := list.size()
	list[id] = {"id": id, "pos": pos, "kind": kind, "used": false}
	_make_solid(list[id])
	return id


func _place(def: MapObjectDef) -> void:
	var spot: Variant = null
	for attempt in PLACE_ATTEMPTS:
		spot = _spot(def)
		if spot == null or _free(spot):
			break
	if spot == null:
		return
	var ctx := {"world": world, "def_id": def.id, "position": spot, "cancel": false}
	Hooks.emit("object.spawn", ctx)
	if not ctx.cancel and Content.map_objects.has(ctx.def_id):
		add(ctx.def_id, ctx.position)


func _spot(def: MapObjectDef) -> Variant:
	var level := world.level
	if def.placement is Callable:
		return (def.placement as Callable).call(level, world.rng)
	match str(def.placement):
		"high":
			return level.chest_point(world.rng, 1.0)
		"mixed":
			return level.chest_point(world.rng, def.high_share)
	return level.ground_point(world.rng)


func _free(pos: Vector3) -> bool:
	if Vector2(pos.x, pos.z).length() < START_CLEAR:
		return false
	for o: Dictionary in list.values():
		if pos.distance_squared_to(o.pos) < SPACING * SPACING:
			return false
	return true


## What clients are sent.
func pack() -> Array:
	var out: Array = []
	for o: Dictionary in list.values():
		out.append([o.id, o.pos, o.kind, o.used])
	return out


## The player opens an object (interact, or a hit on a breakable one).
func use(p: Player, object: Dictionary) -> void:
	var def := def_of(object)
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "id": object.id,
		"def_id": def.id, "position": object.pos, "cost": price(def.cost, world.difficulty),
		"gold": price(def.gold, world.difficulty), "rarities": def.rarities.duplicate(), "cancel": false}
	Hooks.emit("object.use", ctx)
	if ctx.cancel or object.used:
		return
	if p.gold < ctx.cost:
		world.push_event(["msg", p.peer_id, "HUD_NOT_ENOUGH_GOLD"])
		return
	p.gold -= ctx.cost
	object.used = true
	_drop_body(object, def)
	if def.group == "chest":
		world.counters.chests += 1
	world.counters.objects_used += 1
	for rp: int in world.ready_peers:
		world._s_object_used.rpc_id(rp, object.id)
	if ctx.gold > 0:
		world._share_gold(ctx.gold)
	var item_id := ""
	if not (ctx.rarities as Dictionary).is_empty():
		item_id = _roll_item(def.roll_tier, ctx.rarities)
		if item_id != "":
			var item: ItemDef = Content.items.get(item_id)
			# A hidden item is never seen as a pickup: the player gets it at once.
			if item == null or item.hidden:
				world.give_item(p, item_id)
			else:
				world.pickups.launch(item_id, object.pos, p)
	if def.on_use.is_valid():
		def.on_use.call(world, p, object)
	print("[server] %s used %s (gold %d, item %s)" % [p.player_name, def.id, ctx.gold, item_id if item_id else "-"])
	ctx["item"] = item_id
	Hooks.emit("object.used", ctx)


## First the pack, by the chance of each (PackDef.weight), then an item inside it: its rarity by the weights of the
## object, then any item of that rarity. Packs and rarities that have nothing to give are left out of the draw;
## items in no pack never come out.
func _roll_item(tier: String, weights: Dictionary) -> String:
	var ctx := {"world": world, "tier": tier, "packs": Content.pack_weights(), "rarities": weights.duplicate(), "item": ""}
	Hooks.emit("chest.roll", ctx)
	if ctx.item != "":
		return ctx.item
	var cards := {}  # pack -> rarity -> [ItemDef]
	for def: ItemDef in Content.items.values():
		if def.chest_allowed and float(ctx.packs.get(def.pack, 0.0)) > 0.0 and float(ctx.rarities.get(def.rarity, 0.0)) > 0.0:
			var of_pack: Dictionary = cards.get_or_add(def.pack, {})
			(of_pack.get_or_add(def.rarity, []) as Array).append(def)
	if cards.is_empty():
		return ""
	var inside: Dictionary = cards[_draw(cards.keys(), ctx.packs)]
	var pool: Array = inside[_draw(inside.keys(), ctx.rarities)]
	return (pool[world.rng.randi() % pool.size()] as ItemDef).id


## One of `ids`, by its weight in `weights`.
func _draw(ids: Array, weights: Dictionary) -> String:
	var total := 0.0
	for id: String in ids:
		total += float(weights[id])
	var roll := world.rng.randf() * total
	for id: String in ids:
		roll -= float(weights[id])
		if roll <= 0.0:
			return id
	return ids[-1]


## A blow sweeping the front of the player: breaks what is breakable in it.
func strike_cone(p: Player, reach: float, half_angle: float) -> void:
	var ahead := PlayerMotor.aim_dir(p.yaw, 0.0)
	var min_cos := cos(deg_to_rad(half_angle))
	for o: Dictionary in _breakable():
		var def := def_of(o)
		var to: Vector3 = o.pos - p.position
		var flat := Vector3(to.x, 0.0, to.z)
		if absf(to.y) > 2.0 * maxf(p.size_scale(), 1.0) or flat.length() > reach + def.hit_radius:
			continue
		if flat.length() < def.hit_radius or flat.normalized().dot(ahead) >= min_cos:
			use(p, o)


## A shot of the player's from `from` to `to` (where it stopped): breaks what it passed through.
func strike_ray(p: Player, from: Vector3, to: Vector3) -> void:
	if p == null:
		return
	for o: Dictionary in _breakable():
		var def := def_of(o)
		var centre: Vector3 = o.pos + Vector3(0.0, def.hit_radius, 0.0)
		if centre.distance_to(Geometry3D.get_closest_point_to_segment(centre, from, to)) <= def.hit_radius or _stopped_at(o, to):
			use(p, o)


## Whether `point` lies on (or in) the body of an object.
func _stopped_at(object: Dictionary, point: Vector3) -> bool:
	var size := def_of(object).body_size * def_of(object).scale
	var box := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size).grow(SKIN)
	return size != Vector3.ZERO and box.has_point(_seat(object.pos).affine_inverse() * point)


func _breakable() -> Array:
	return list.values().filter(func(o: Dictionary) -> bool:
		return not o.used and def_of(o) != null and def_of(o).breakable)


# --- Client ------------------------------------------------------------------

func apply(entries: Array, visuals: bool) -> void:
	_clear()
	for e: Array in entries:
		var o := {"id": e[0], "pos": e[1], "kind": e[2], "used": e[3]}
		var def := def_of(o)
		if def == null:
			continue
		if visuals:
			o["node"] = MapObjectView.make(def)
			world.add_child(o.node)
			o.node.transform = _seat(o.pos)
			if o.used:
				MapObjectView.set_used(o.node, def)
		if not (o.used and def.remove_on_use):
			_make_solid(o)
		list[o.id] = o


## Where an object stands: on open ground a little sunk and leaning with the slope, on a platform upright.
func _seat(pos: Vector3) -> Transform3D:
	var layout := world.level.layout if world.level else null
	if layout == null or absf(pos.y - layout.terrain_at(pos.x, pos.z)) > 0.3:
		return Transform3D(Basis(), pos)
	var d := 0.6
	var up := Vector3(layout.terrain_at(pos.x - d, pos.z) - layout.terrain_at(pos.x + d, pos.z), 2.0 * d,
			layout.terrain_at(pos.x, pos.z - d) - layout.terrain_at(pos.x, pos.z + d)).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up))
	return Transform3D(basis, Vector3(pos.x, layout.terrain_at(pos.x, pos.z) - SUNK, pos.z))


func mark_used(id: int) -> void:
	var o: Dictionary = list.get(id, {})
	if o.is_empty():
		return
	o.used = true
	var def := def_of(o)
	_drop_body(o, def)
	if o.has("node"):
		MapObjectView.open(o.node, def)
	if def.sound != "":
		Sfx.play_at(def.sound, o.pos)
