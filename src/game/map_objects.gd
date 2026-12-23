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
## The most of its health a player can be asked for.
const HEALTH_SHARE_MAX := 0.9

## While spawn() fills the map; a change of the list is being sent.
var _spawning := false
var _resending := false
var world: World
## id -> {id, pos, kind, used, tries, wins, state (plain values, the clients get them too), busy (server: a
## deferred deal is running), body (if solid), node (clients with visuals)}
var list: Dictionary = {}
## The last line a deal said, [object id, key, values]: for tests and mods.
var last_note: Array = []
## The last panel of choices opened, [object id, peer]: for tests.
var last_panel: Array = []


func _init(p_world: World) -> void:
	world = p_world


## A price or an amount of currency at this difficulty.
static func price(base: float, difficulty: float) -> int:
	return roundi(base * pow(difficulty, 1.25))


static func def_of(object: Dictionary) -> MapObjectDef:
	return Content.map_objects.get(object.kind)


func cost_of(object: Dictionary) -> int:
	var def := def_of(object)
	return price(def.cost * pow(def.cost_growth, int(object.get("tries", 0))), world.difficulty)


## The share of its current health (0..1) the next try asks of a player.
static func health_share(object: Dictionary) -> float:
	var def := def_of(object)
	if def.health_cost <= 0.0:
		return 0.0
	return minf(def.health_cost * pow(def.cost_growth, int(object.get("tries", 0))), HEALTH_SHARE_MAX)


## The health a try takes from a player with `hp` of it, 0 if it cannot be paid: at least one point always stays.
static func health_price(hp: float, share: float) -> float:
	var pay := floorf(hp * share)
	return pay if pay >= 1.0 and hp - pay >= 1.0 else 0.0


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
	_spawning = true
	world.objects_rng = world.rng.state
	for group_id: String in Content.map_object_groups:
		var members: Array[MapObjectDef] = []
		var total := 0.0
		for def: MapObjectDef in Content.map_objects.values():
			if def.group == group_id and _belongs(def):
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
		if (def.group == "" or not Content.map_object_groups.has(def.group)) and _belongs(def):
			for i in def.count:
				_place(def)
	_spawning = false


## Whether this level and this mode are among those the object is placed in by itself.
func _belongs(def: MapObjectDef) -> bool:
	var planet := PlanetDef.current
	return (def.planets.is_empty() or (planet.id if planet else "") in def.planets) \
		and (def.modes.is_empty() or GameModeDef.now().id in def.modes)


## Server: adds one object at a position of the caller's choice (mods, from a hook); during a match everybody
## sees it appear. Returns its id.
func add(kind: String, pos: Vector3) -> int:
	var id := 0
	for taken: int in list:
		id = maxi(id, taken + 1)
	list[id] = {"id": id, "pos": pos, "kind": kind, "used": false, "tries": 0, "wins": 0, "state": {}}
	_make_solid(list[id])
	_resend()
	return id


## Server: takes an object off the map.
func remove(id: int) -> void:
	var object: Dictionary = list.get(id, {})
	if object.is_empty():
		return
	for part: String in ["body", "node"]:
		if object.has(part):
			object[part].queue_free()
	list.erase(id)
	_resend()


## The clients build the map anew from the whole list, once however many changed this frame.
func _resend() -> void:
	if _spawning or _resending or not world.is_server or world.ready_peers.is_empty():
		return
	_resending = true
	(func() -> void:
		_resending = false
		for peer: int in world.ready_peers:
			if world._reachable(peer):
				world._s_objects.rpc_id(peer, pack())).call_deferred()


## What `object` costs `p`: {"currency" ("" gold), "price"}. Both sides ask; hook "object.price" may change it.
func price_of(p: Player, object: Dictionary) -> Dictionary:
	var def := def_of(object)
	var out := {"currency": def.currency, "price": cost_of(object)}
	if Hooks.has_handlers("object.price"):
		var ctx := {"world": world, "player": p, "object": object, "def_id": def.id, "currency": out.currency,
			"price": out.price}
		Hooks.emit("object.price", ctx)
		out = {"currency": str(ctx.currency), "price": maxi(int(ctx.price), 0)}
	return out


## Server: takes the price from those who pay it: the user, unless hook "object.pay" names others. False, and
## nothing taken, if one of them has too little.
func _pay(p: Player, object: Dictionary, currency: String, price: int) -> bool:
	var ctx := {"world": world, "player": p, "object": object, "def_id": object.kind, "currency": currency,
		"price": price, "payers": [{"peer": p.peer_id, "amount": price}], "cancel": false}
	if price > 0 and Hooks.has_handlers("object.pay"):
		Hooks.emit("object.pay", ctx)
	if ctx.cancel:
		return false
	var owed: Dictionary = {}
	for share: Dictionary in ctx.payers:
		var who: Player = world.players.get(int(share.get("peer", 0)))
		if who == null or float(share.get("amount", -1.0)) < 0.0:
			return false
		owed[who] = float(owed.get(who, 0.0)) + float(share.amount)
	for who: Player in owed:
		if (who.gold if ctx.currency == "" else world.currencies.of(who, ctx.currency)) < owed[who]:
			return false
	for who: Player in owed:
		if ctx.currency == "":
			who.gold -= owed[who]
		else:
			world.currencies.spend(who, ctx.currency, owed[who])
	return true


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
		out.append([o.id, o.pos, o.kind, o.used, o.get("tries", 0), o.get("wins", 0), o.get("state", {})])
	return out


## The player uses an object (interact, or a hit on a breakable one).
func use(p: Player, object: Dictionary) -> void:
	if p == null or not p.alive or object.used or world.paused or world.run_over:
		return
	var def := def_of(object)
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "id": object.id,
		"def_id": def.id, "position": object.pos, "cost": cost_of(object),
		"gold": price(def.gold, world.difficulty), "rarities": def.rarities.duplicate(),
		"health": health_share(object), "chance": def.chance, "item_chance": def.item_chance, "cancel": false}
	Hooks.emit("object.use", ctx)
	if ctx.cancel or object.used:
		return
	var refusal := "HUD_OBJECT_BUSY" if object.get("busy", false) else ""
	if refusal == "" and def.can_use.is_valid():
		refusal = str(def.can_use.call(world, p, object))
	if refusal == "" and def.choose.is_valid():
		_offer(p, object, def)
		return
	var asked := price_of(p, object)
	ctx.cost = asked.price
	var health := 0.0
	if refusal == "" and ctx.health > 0.0:
		health = health_price(p.hp, minf(ctx.health, HEALTH_SHARE_MAX))
		if health <= 0.0:
			refusal = "HUD_NOT_ENOUGH_HEALTH"
	if refusal == "" and not _pay(p, object, asked.currency, int(ctx.cost)):
		refusal = "HUD_NOT_ENOUGH_GOLD" if asked.currency == "" else "HUD_NOT_ENOUGH_CURRENCY"
	if refusal != "":
		world.push_event(["msg", p.peer_id, refusal])
		return
	p.hp -= health
	object["tries"] = int(object.get("tries", 0)) + 1
	if def.deferred:
		object["busy"] = true
		object["deal"] = ctx
		if def.on_use.is_valid():
			def.on_use.call(world, p, object)
		print("[server] %s started %s" % [p.player_name, def.id])
		# The handler may have completed it at once.
		if not object.used:
			refresh(object)
		return
	var was_from := world.gain_from
	world.gain_from = object.pos
	# The dice are rolled only where there is a chance to lose, so that everything else draws as before.
	var won: bool = ctx.chance >= 1.0 or world.rng.randf() < ctx.chance
	var item_id := ""
	if won:
		object["wins"] = int(object.get("wins", 0)) + 1
		if int(object.wins) >= def.uses:
			_spend(object, def)
		if ctx.gold > 0:
			world._share_gold(ctx.gold, object.pos)
		if ctx.item_chance >= 1.0 or world.rng.randf() < ctx.item_chance:
			item_id = _reward_item(def, ctx.rarities, object, p)
		if def.on_use.is_valid():
			def.on_use.call(world, p, object)
	if not object.used:
		refresh(object)
	print("[server] %s used %s (cost %d, health %d, %s, gold %d, item %s)" % [p.player_name, def.id, ctx.cost, health,
		"won" if won else "lost", ctx.gold if won else 0, item_id if item_id else "-"])
	_report(p, object, def, {"won": won, "cost": ctx.cost, "health": int(health), "gold": ctx.gold if won else 0,
		"item": item_id, "spent": object.used})
	ctx["won"] = won
	ctx["item"] = item_id
	Hooks.emit("object.used", ctx)
	world.gain_from = was_from


## A use of an object with choices: it gets ready (`on_use`), everybody gets its state, the player its panel.
func _offer(p: Player, object: Dictionary, def: MapObjectDef) -> void:
	if def.on_use.is_valid():
		def.on_use.call(world, p, object)
	refresh(object)
	last_panel = [object.id, p.peer_id]
	if p.peer_id in world.ready_peers:
		world._s_object_panel.rpc_id(p.peer_id, object.id)


## Server: a player has picked a row of an object's panel. Returns why not as a text key, "" once it is done.
func choose(p: Player, id: int, key: Variant) -> String:
	var object: Dictionary = list.get(id, {})
	if p == null or not p.alive or object.is_empty() or object.used or world.paused or world.run_over:
		return "HUD_TRADE_GONE"
	var def := def_of(object)
	# A little past the reach of the interact key: the player may have moved while the choice was on its way.
	if not def.choose.is_valid() or p.position.distance_to(object.pos) > RANGE + TradePanel.LEASH:
		return "HUD_TRADE_GONE"
	# The panel was opened past these, but a choice can be sent without it: asked again.
	var refusal := "HUD_OBJECT_BUSY" if object.get("busy", false) else ""
	if refusal == "" and def.can_use.is_valid():
		refusal = str(def.can_use.call(world, p, object))
	if refusal != "":
		if p.peer_id in world.ready_peers:
			world.push_event(["msg", p.peer_id, refusal])
		return refusal
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "id": id, "def_id": def.id,
		"position": object.pos, "key": key, "cancel": false}
	if Hooks.emit("object.choose", ctx).cancel or object.used:
		return "HUD_TRADE_GONE"
	var was_from := world.gain_from
	world.gain_from = object.pos
	var result: Dictionary = def.choose.call(world, p, object, ctx.key)
	world.gain_from = was_from
	if result.has("error"):
		if p.peer_id in world.ready_peers:
			world.push_event(["msg", p.peer_id, result.error])
		return result.error
	object["tries"] = int(object.get("tries", 0)) + 1
	object["wins"] = int(object.get("wins", 0)) + 1
	if int(object.wins) >= def.uses:
		_spend(object, def)
	refresh(object)
	result.merge({"won": true, "cost": 0, "health": 0, "gold": 0, "item": "", "spent": object.used})
	print("[server] %s chose at %s (cost %d, item %s)" % [p.player_name, def.id, result.cost, result.item])
	_report(p, object, def, result)
	ctx.merge({"cost": result.cost, "item": result.item, "won": true}, true)
	Hooks.emit("object.used", ctx)
	return ""


## Server: a deferred deal (MapObjectDef.deferred) is done: what `object.use` had promised is handed out and one use
## is gone. `p` is the player told and thrown the item (null: any living one).
func complete(object: Dictionary, p: Player = null) -> void:
	if not object.get("busy", false) or object.used:
		return
	var def := def_of(object)
	var ctx: Dictionary = object.deal
	object["busy"] = false
	object.erase("deal")
	object["wins"] = int(object.get("wins", 0)) + 1
	var living: Array = world.players.values().filter(func(q: Player) -> bool: return q.alive)
	if p == null or not p.alive:
		p = living[0] if not living.is_empty() else null
	if int(object.wins) >= def.uses:
		_spend(object, def)
	var was_from := world.gain_from
	world.gain_from = object.pos
	if ctx.gold > 0:
		world._share_gold(ctx.gold, object.pos)
	var item_id := ""
	if p and (ctx.item_chance >= 1.0 or world.rng.randf() < ctx.item_chance):
		item_id = _reward_item(def, ctx.rarities, object, p)
	if not object.used:
		refresh(object)
	if p:
		_report(p, object, def, {"won": true, "cost": ctx.cost, "health": 0, "gold": ctx.gold, "item": item_id,
			"spent": object.used})
	ctx["player"] = {"kind": "player", "id": p.peer_id if p else 0}
	ctx["won"] = true
	ctx["item"] = item_id
	Hooks.emit("object.used", ctx)
	world.gain_from = was_from


## Server: every client is told the tries, wins and `state` of an object again.
func refresh(object: Dictionary) -> void:
	for rp: int in world.ready_peers:
		world._s_object_state.rpc_id(rp, object.id, int(object.get("tries", 0)), int(object.get("wins", 0)),
			object.get("state", {}))


## Server: a short line on the screen of one player, or of everyone (peer 0). `key` is a translation key,
## `values` fill its %d and %s.
func tell(peer: int, object: Dictionary, key: String, values: Array = []) -> void:
	last_note = [object.id, key, values]
	for rp: int in world.ready_peers:
		if peer == 0 or rp == peer:
			world._s_object_note.rpc_id(rp, object.id, key, values)


func _report(p: Player, object: Dictionary, def: MapObjectDef, result: Dictionary) -> void:
	if not def.report.is_valid():
		return
	var note: Array = def.report.call(world, p, object, result)
	if not note.is_empty():
		tell(p.peer_id, object, note[0], note.slice(1))


## The object has given all it had.
func _spend(object: Dictionary, def: MapObjectDef) -> void:
	object.used = true
	_drop_body(object, def)
	if def.group == "chest":
		world.counters.chests += 1
	world.counters.objects_used += 1
	for rp: int in world.ready_peers:
		world._s_object_used.rpc_id(rp, object.id)


## Draws the item of a reward and hands it out; returns the last one drawn, "" for none.
func _reward_item(def: MapObjectDef, rarities: Dictionary, object: Dictionary, p: Player) -> String:
	if rarities.is_empty():
		return ""
	var takers: Array = [p]
	if def.per_player:
		takers = world.players.values().filter(func(q: Player) -> bool: return q.alive)
	var item_id := ""
	for taker: Player in takers:
		item_id = roll_item(def.roll_tier, rarities, [], taker)
		if item_id == "":
			break
		var item: ItemDef = Content.items.get(item_id)
		# A hidden item is never seen as a pickup: the player gets it at once.
		if item == null or item.hidden:
			world.give_item(taker, item_id)
		else:
			world.pickups.launch(item_id, object.pos, taker)
	return item_id


## First the pack, by the chance of each (PackDef.weight), then an item inside it: its rarity by the weights of the
## object, then any item of that rarity. Packs and rarities that have nothing to give are left out of the draw;
## items in no pack never come out.
## player: whom it is for, where there is one; "chest.roll" is told. An item nobody here may take any more of is not drawn.
func roll_item(tier: String, weights: Dictionary, without: Array = [], player: Player = null) -> String:
	var whom := {"kind": "player", "id": player.peer_id} if player else {"kind": "none", "id": 0}
	var ctx := {"world": world, "tier": tier, "packs": Content.pack_weights(), "rarities": weights.duplicate(), "item": "",
		"player": whom}
	Hooks.emit("chest.roll", ctx)
	if ctx.item != "" and ctx.item not in without:
		return ctx.item
	var cards := {}  # pack -> rarity -> [ItemDef]
	for def: ItemDef in Content.items.values():
		if def.chest_allowed and def.id not in without and float(ctx.packs.get(def.pack, 0.0)) > 0.0 \
				and float(ctx.rarities.get(def.rarity, 0.0)) > 0.0 and world.unlocks.allows_item(def.id) and _wanted(def):
			var of_pack: Dictionary = cards.get_or_add(def.pack, {})
			(of_pack.get_or_add(def.rarity, []) as Array).append(def)
	if cards.is_empty():
		return ""
	var inside: Dictionary = cards[_draw(cards.keys(), ctx.packs)]
	var pool: Array = inside[_draw(inside.keys(), ctx.rarities)]
	return (pool[world.rng.randi() % pool.size()] as ItemDef).id


## Whether anyone in the run may still take a copy (ItemDef.max_copies, characters).
func _wanted(def: ItemDef) -> bool:
	if def.max_copies == 0 and def.characters.is_empty() or world.players.is_empty():
		return true
	return world.players.values().any(func(p: Player) -> bool: return def.room(p.character, int(p.items.get(def.id, 0))) > 0)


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
		var o := {"id": e[0], "pos": e[1], "kind": e[2], "used": e[3], "tries": e[4], "wins": e[5], "state": e[6]}
		var def := def_of(o)
		if def == null:
			continue
		if visuals:
			o["node"] = MapObjectView.make(def)
			world.add_child(o.node)
			o.node.transform = _seat(o.pos)
			if o.used:
				MapObjectView.set_used(o.node, def)
			elif def.health_cost > 0.0 or o.state.get("awake", false):
				MapObjectView.show_state(o.node, def, o)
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


## Client: a try that did not spend the object, or a change of its state.
func apply_state(id: int, tries: int, wins: int, state: Dictionary) -> void:
	var o: Dictionary = list.get(id, {})
	if o.is_empty():
		return
	var tried: bool = tries > int(o.get("tries", 0))
	o["tries"] = tries
	o["wins"] = wins
	o["state"] = state
	var def := def_of(o)
	if o.has("node"):
		MapObjectView.show_state(o.node, def, o)
		if tried:
			MapObjectView.pulse(o.node, def)
	if tried and def.sound != "":
		Sfx.play_at(def.sound, o.pos)


## Client: the line a deal says.
func show_note(id: int, key: String, values: Array) -> void:
	last_note = [id, key, values]
	if world.hud:
		world.hud.toast(String(TranslationServer.translate(key)) % values)
		Sfx.play("hud_message")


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
