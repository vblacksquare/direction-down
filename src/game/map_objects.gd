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
## The item of a structure lands this far past the corner of its body, metres, or farther.
const PAST_BODY := 0.6
## A shot that stopped this close to an object's body hit it.
const SKIN := 0.1
## The most of its health a player can be asked for.
const HEALTH_SHARE_MAX := 0.9
## The power of the difficulty that prices grow by unless an object says otherwise (MapObjectDef.price_difficulty), and
## that what containers and camps pay grows by: 0, gold does not lose its value with time, as kill gold does not (rule
## "kill_gold_exponent"). A price grows with what a player has bought in the run (growth), what gold is paid with the
## planet (pay_step); what cards name in gold follows that step too (card_gold).
const PRICE_POWER := 0.0

## While spawn() fills the map; ids added or removed that are about to be sent.
var _spawning := false
var _changed: Dictionary = {}
## Id -> {from, to, time, seconds, follow (the ground)} of the objects on their way (move()).
var _moving: Dictionary = {}
var world: World
## id -> {id, pos, kind, used, tries, wins, state (plain values, the clients get them too), busy (server: a
## deferred deal is running), visitors (server: names of the players who have opened its panel), body (if solid),
## node (clients with visuals)}
var list: Dictionary = {}
## The last line a deal said, [object id, key, values]: for tests and mods.
var last_note: Array = []
## The last panel of choices opened, [object id, peer]: for tests.
var last_panel: Array = []
## Server: peer -> the first visit under way (_enter), {id (the object's), since (run time), had (seconds of
## invulnerability before it), inside, after (MapObjectDef.safe_inside, safe_after)}.
var _visits: Dictionary = {}
## Server: group id -> how many players it has been dealt for.
var _dealt: Dictionary = {}
## Server: what the extra chests of a larger group keep clear of: where everything stood when they were first asked
## for, and the extras since. What is added later does not move them, so any order of joining, and a restored save,
## put them in the same places.
var _kept: Array = []
var _kept_taken := false


func _init(p_world: World) -> void:
	world = p_world


## A price or an amount of currency at this difficulty.
static func price(base: float, difficulty: float, power: float = PRICE_POWER) -> int:
	return roundi(base * pow(difficulty, power))


## A sum a card pays, keeps or asks for, on the planet `world` stands on (without one: the one in this process; with no
## match: the first): the card's number times the pay step, so that it keeps up with what the planet pays. Payments and the texts that name them both read it here (Trigger.pay, ItemDef.gold_values).
static func card_gold(base: float, world: World = null) -> float:
	if world == null:
		world = ModMessages.world
	var step := world.objects.pay_step() if is_instance_valid(world) and world.objects else 1.0
	return snappedf(base * step, 0.1)


## What a player's paid uses are counted under (Player.bought): the object's group, or its id if it has none.
static func bought_key(def: MapObjectDef) -> String:
	return def.group if def.group != "" else def.id


## How many times its price is for `p`, by what they have bought in the run of its group, or of the one it follows
## (MapObjectDef.price_curve, price_growth, price_follows).
static func growth(def: MapObjectDef, p: Player) -> float:
	if p == null or not def.price_curve and def.price_growth == 0.0:
		return 1.0
	var counted := def.price_follows if def.price_follows != "" else bought_key(def)
	var n := int(p.bought.get(counted, 0))
	var rise := price_rise(n) if def.price_curve else def.price_growth * n
	return maxf(1.0 + rise * Dials.of("price_growth_scale"), 0.0)


## The share of its first price added to an object with `price_curve` for a player who has bought `n`: a straight part
## and a bend (rules "price_*").
static func price_rise(n: int) -> float:
	return Dials.of("price_step") * n \
		+ Dials.of("price_bend") * pow(n / Dials.of("price_bend_at"), Dials.of("price_bend_power"))


static func def_of(object: Dictionary) -> MapObjectDef:
	return Content.map_objects.get(object.kind)


## How many times more a planet pays than the first, the same from landing to leaving (rules "gold_pay_step",
## "gold_pay_bend", "gold_pay_bend_power"). 1 on the first and in modes without a journey, whatever the level counts.
## The same on both sides.
func pay_step() -> float:
	if not GameModeDef.now().journey:
		return 1.0
	var behind := maxi(int(world.level_info().get("stage", 0)), 0)
	return 1.0 + Dials.of("gold_pay_step") * behind \
		+ Dials.of("gold_pay_bend") * pow(behind, Dials.of("gold_pay_bend_power"))


## How far from its middle a player can use the object, metres.
static func use_range(object: Dictionary) -> float:
	var def := def_of(object)
	return def.use_range() if def else RANGE


## The gold (or currency) `object` asks of `p` before hooks; without a player, of one who has bought nothing.
func cost_of(object: Dictionary, p: Player = null) -> int:
	var def := def_of(object)
	var base := def.cost * pow(def.cost_growth, int(object.get("tries", 0))) * growth(def, p)
	return price(base, world.difficulty, def.price_difficulty)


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


## The nearest object still to be used within max_dist, or {}; by default within the reach of each.
func nearest(pos: Vector3, max_dist: float = 0.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := INF
	for o: Dictionary in list.values():
		if o.used:
			continue
		var d2 := pos.distance_squared_to(o.pos)
		if d2 >= best_d2:
			continue
		var far := max_dist if max_dist > 0.0 else use_range(o)
		if d2 < far * far:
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
	body.transform = _seat(object.pos, def)
	world.add_child(body)
	object["body"] = body
	if def.obstacle and not _moving.has(object.id):
		_stand_on_ground(object, def)


## An obstacle's box on the height map, where its body is.
func _stand_on_ground(object: Dictionary, def: MapObjectDef) -> void:
	var size := def.body_size * def.scale
	world.level.put_box("object:%d" % object.id, object.pos + Vector3(0.0, size.y * 0.5, 0.0), size,
		_turn(object.pos, def))


func _off_ground(object: Dictionary) -> void:
	if world.level:
		world.level.take_box("object:%d" % object.id)


## An object that is gone once used stops nobody any more.
func _drop_body(object: Dictionary, def: MapObjectDef) -> void:
	if def.remove_on_use and object.has("body"):
		object.body.queue_free()
		object.erase("body")
		_off_ground(object)


func _clear() -> void:
	_dealt.clear()
	_kept.clear()
	_kept_taken = false
	for id: int in list.keys():
		_discard(id)
	_moving.clear()
	_visits.clear()


func _discard(id: int) -> void:
	var object: Dictionary = list.get(id, {})
	for part: String in ["body", "node"]:
		if object.has(part):
			object[part].queue_free()
	if object.has("body"):
		_off_ground(object)
	_moving.erase(id)
	list.erase(id)


# --- Server ------------------------------------------------------------------

## Fills the map anew: first the groups in the order of their registration, then the rest. A group is dealt its
## "count", as to one player; `fill` adds the share of the others.
func spawn() -> void:
	_clear()
	_spawning = true
	world.objects_rng = world.rng.state
	for group_id: String in Content.map_object_groups:
		var members := _members(group_id)
		if members.is_empty():
			continue
		for i in int(Content.map_object_groups[group_id].count):
			_place(_draw(members, world.rng), world.rng)
		_dealt[group_id] = 1
	for def: MapObjectDef in Content.map_objects.values():
		if (def.group == "" or not Content.map_object_groups.has(def.group)) and _belongs(def):
			for i in def.count:
				_place(def, world.rng)
	_spawning = false


## Server: the extra chests of a larger group: the share "per_player" of a group's "count" for every player after the
## first (ModApi.map_object_group), for `least` players or those who take part, whichever is more. Call it after
## everything else is placed, and again as players come. Every player's share has a generator of its own, seeded by
## the level and the player's ordinal: it draws nothing from the world's, and one that finds no free place is left out.
func fill(least: int = 1) -> void:
	if not _kept_taken:
		_kept_taken = true
		_kept = list.values().map(func(o: Dictionary) -> Dictionary: return {"pos": o.pos, "kind": o.kind})
	var party := maxi(world.run_player_count(), least)
	for group_id: String in Content.map_object_groups:
		var members := _members(group_id)
		# Only spawn deals a level its objects: whoever comes to a level without them brings none.
		if members.is_empty() or not _dealt.has(group_id):
			continue
		var group: Dictionary = Content.map_object_groups[group_id]
		var count := int(group.count)
		var share := float(group.get("per_player", 0.0))
		for ordinal in range(int(_dealt[group_id]) + 1, party + 1):
			var r := RandomNumberGenerator.new()
			r.seed = hash([int(world.level_info().get("seed", 0)), "extra", group_id, ordinal])
			for i in roundi(count * (1.0 + share * (ordinal - 1))) - roundi(count * (1.0 + share * (ordinal - 2))):
				_place(_draw(members, r), r, true)
			_dealt[group_id] = ordinal


## Server: how many players the groups of this level have been dealt for.
func dealt_for() -> int:
	var out := 1
	for n: int in _dealt.values():
		out = maxi(out, n)
	return out


func _members(group_id: String) -> Array[MapObjectDef]:
	var out: Array[MapObjectDef] = []
	for def: MapObjectDef in Content.map_objects.values():
		if def.group == group_id and _belongs(def):
			out.append(def)
	return out


## One of them, by weight.
func _draw(members: Array[MapObjectDef], r: RandomNumberGenerator) -> MapObjectDef:
	var total := 0.0
	for def in members:
		total += def.weight
	var roll := r.randf() * total
	for def in members:
		roll -= def.weight
		if roll <= 0.0:
			return def
	return members[0]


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
	var def := def_of(list[id])
	if def and def.obstacle and not _spawning:
		_make_room(list[id], def)
	_resend(id)
	return id


func _make_room(object: Dictionary, def: MapObjectDef) -> void:
	var size := def.body_size * def.scale
	if size != Vector3.ZERO and world.solids:
		world.solids.make_room(object.pos + Vector3(0.0, size.y * 0.5, 0.0), size, _turn(object.pos, def), true, true)


## Server: takes an object off the map.
func remove(id: int) -> void:
	if not list.has(id):
		return
	_discard(id)
	_resend(id)


## The clients are told of each object added or removed, at the end of the frame, so that what the caller still sets in
## it goes with it.
func _resend(id: int) -> void:
	if _spawning or not world.is_server or world.ready_peers.is_empty():
		return
	if _changed.is_empty():
		_send_changes.call_deferred()
	_changed[id] = true


func _send_changes() -> void:
	var ids := _changed.keys()
	_changed.clear()
	for peer: int in world.ready_peers:
		if not world._reachable(peer):
			continue
		for id: int in ids:
			if list.has(id):
				world._s_object_added.rpc_id(peer, _pack(list[id]))
			else:
				world._s_object_removed.rpc_id(peer, id)


## Server: an object goes to `to` in `seconds` of the match, in a straight line, or along the ground if it stands on it at
## both ends. An obstacle is off the ground on the way and on it again where it stops.
func move(id: int, to: Vector3, seconds: float) -> void:
	if not world.is_server or not list.has(id) or not to.is_finite() or not is_finite(seconds):
		return
	var from: Vector3 = list[id].pos
	apply_move(id, from, to, maxf(seconds, 0.0))
	for peer: int in world.ready_peers:
		world._s_object_moved.rpc_id(peer, id, from, to, maxf(seconds, 0.0))


## Both sides: starts a move; `tick` carries it on.
func apply_move(id: int, from: Vector3, to: Vector3, seconds: float) -> void:
	var o: Dictionary = list.get(id, {})
	if o.is_empty():
		return
	_off_ground(o)
	var layout := world.level.layout
	var follow := absf(from.y - layout.terrain_at(from.x, from.z)) < 0.3 and absf(to.y - layout.terrain_at(to.x, to.z)) < 0.3
	_moving[id] = {"from": from, "to": to, "time": 0.0, "seconds": seconds, "follow": follow}
	var way := to - from
	o["moving"] = Vector3(way.x, 0.0, way.z).normalized()
	_update(o)
	if seconds <= 0.0:
		tick(0.0)


func tick(delta: float) -> void:
	if _moving.is_empty():
		return
	for id: int in _moving.keys():
		var m: Dictionary = _moving[id]
		# A mod's `update` may have removed it on this very step.
		if not list.has(id):
			continue
		var o: Dictionary = list[id]
		m.time += delta
		var share := 1.0 if m.seconds <= 0.0 else minf(m.time / m.seconds, 1.0)
		var at: Vector3 = (m.from as Vector3).lerp(m.to, share)
		if share >= 1.0:
			at = m.to
			_moving.erase(id)
		elif m.follow:
			at.y = world.level.layout.terrain_at(at.x, at.z)
		o.pos = at
		for part: String in ["body", "node"]:
			if o.has(part):
				o[part].transform = _seat(at, def_of(o))
		if share >= 1.0:
			o.erase("moving")
			var def := def_of(o)
			if def and def.obstacle and o.has("body"):
				_stand_on_ground(o, def)
				_make_room(o, def)
			_update(o)


func _update(o: Dictionary) -> void:
	var def := def_of(o)
	if o.has("node") and def and def.update.is_valid():
		def.update.call(o.node, o)


## What `object` costs `p`: {"currency" ("" gold), "price"}. Both sides ask; hook "object.price" may change it.
func price_of(p: Player, object: Dictionary) -> Dictionary:
	var def := def_of(object)
	var out := {"currency": def.currency, "price": cost_of(object, p)}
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


## Server: one more paid for in gold: the prices of its group may rise for this player, whose clients are told.
func _count_bought(p: Player, def: MapObjectDef) -> void:
	var key := bought_key(def)
	p.bought[key] = int(p.bought.get(key, 0)) + 1
	world.send_bought(p)


## `extra`: a chest of a larger group. It keeps clear of `_kept`, and is left out where there is no free place.
func _place(def: MapObjectDef, r: RandomNumberGenerator, extra: bool = false) -> void:
	var among: Array = _kept if extra else list.values()
	var spot: Variant = null
	var free := false
	for attempt in PLACE_ATTEMPTS:
		spot = _spot(def, r)
		if spot == null:
			break
		free = _free(spot, def, among)
		if free:
			break
	if spot == null or (extra and not free):
		return
	# A handler that moves it must draw from "rng", or it would shift what is drawn after.
	var ctx := {"world": world, "def_id": def.id, "position": spot, "rng": r, "cancel": false}
	Hooks.emit("object.spawn", ctx)
	if ctx.cancel or not Content.map_objects.has(ctx.def_id):
		return
	if extra:
		# Something added since the arrival may stand there, or a handler moved it onto another.
		if not _free(ctx.position, Content.map_objects[ctx.def_id], list.values()):
			return
		_kept.append({"pos": ctx.position, "kind": ctx.def_id})
	add(ctx.def_id, ctx.position)


func _spot(def: MapObjectDef, r: RandomNumberGenerator) -> Variant:
	var level := world.level
	if def.placement is Callable:
		return (def.placement as Callable).call(level, r)
	match str(def.placement):
		"high":
			return level.chest_point(r, 1.0)
		"mixed":
			return level.chest_point(r, def.high_share)
	return level.ground_point(r, def.footprint() if def.upright else 0.0)


func _free(pos: Vector3, def: MapObjectDef, among: Array) -> bool:
	var room := def.footprint() if def.upright else 0.0
	if Vector2(pos.x, pos.z).length() < START_CLEAR + room:
		return false
	for o: Dictionary in among:
		var other := def_of(o)
		var apart := SPACING + room + (other.footprint() if other and other.upright else 0.0)
		if pos.distance_squared_to(o.pos) < apart * apart:
			return false
	return true


## What clients are sent.
func pack() -> Array:
	return list.values().map(_pack)


func _pack(o: Dictionary) -> Array:
	var out := [o.id, o.pos, o.kind, o.used, o.get("tries", 0), o.get("wins", 0), o.get("state", {})]
	if _moving.has(o.id):
		var m: Dictionary = _moving[o.id]
		out.append([m.to, maxf(m.seconds - m.time, 0.0)])
	return out


## The player uses an object (interact, or a hit on a breakable one).
func use(p: Player, object: Dictionary) -> void:
	if p == null or not p.alive or object.used or world.paused or world.run_over:
		return
	var def := def_of(object)
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "id": object.id,
		"def_id": def.id, "position": object.pos, "cost": cost_of(object, p),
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
	if asked.currency == "" and int(ctx.cost) > 0:
		_count_bought(p, def)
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
			world._share_gold(ctx.gold, object.pos, world.team_of(p.peer_id))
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
	_enter(p, object, def)
	if p.peer_id in world.ready_peers:
		world._s_object_panel.rpc_id(p.peer_id, object.id)


## The panel covers the fight, so for a while nothing hurts who opens it: at the first visit only.
func _enter(p: Player, object: Dictionary, def: MapObjectDef) -> void:
	# Another panel took the place of the one that was open.
	if _visits.has(p.peer_id):
		leave(p, _visits[p.peer_id].id)
	# By name: one who lost the connection comes back as another peer.
	var visitors: Dictionary = object.get_or_add("visitors", {})
	if visitors.has(p.player_name):
		return
	visitors[p.player_name] = true
	var had := float(p.motor["invuln_time"])
	_visits[p.peer_id] = {"id": object.id, "since": world.run_time, "had": had, "inside": def.safe_inside,
		"after": def.safe_after}
	p.motor["invuln_time"] = maxf(had, def.safe_inside)


## Server: a player has closed the panel of the object `id`. What was left of the safety inside gives way to that after
## it, so closing at once gains nothing.
func leave(p: Player, id: int) -> void:
	if p == null or not _visits.has(p.peer_id) or _visits[p.peer_id].id != id:
		return
	var visit: Dictionary = _visits[p.peer_id]
	_visits.erase(p.peer_id)
	if not p.alive:
		return
	var lasted: float = world.run_time - visit.since
	var safe := maxf(visit.after, visit.had - lasted)
	# Past its time inside, what is left came from elsewhere and stays.
	if lasted >= visit.inside:
		safe = maxf(safe, float(p.motor["invuln_time"]))
	p.motor["invuln_time"] = safe


## Server: a player has left the match.
func forget_peer(peer: int) -> void:
	_visits.erase(peer)


## Server: a player has picked a row of an object's panel. Returns why not as a text key, "" once it is done.
func choose(p: Player, id: int, key: Variant) -> String:
	var object: Dictionary = list.get(id, {})
	if p == null or not p.alive or object.is_empty() or object.used or world.paused or world.run_over:
		return "HUD_TRADE_GONE"
	var def := def_of(object)
	# A little past the reach of the interact key: the player may have moved while the choice was on its way.
	if not def.choose.is_valid() or p.position.distance_to(object.pos) > use_range(object) + TradePanel.LEASH:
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
	if def.currency == "" and int(result.cost) > 0:
		_count_bought(p, def)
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
		world._share_gold(ctx.gold, object.pos, world.team_of(p.peer_id) if p else "")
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
		takers = world.players.values().filter(func(q: Player) -> bool:
			return q.alive and not Teams.apart(world.team_of(p.peer_id), world.team_of(q.peer_id)))
	var item_id := ""
	for taker: Player in takers:
		item_id = roll_item(def.roll_tier, rarities, [], taker)
		# Every taker draws from packs of their own: nothing for one says nothing of the others.
		if item_id == "":
			continue
		var item: ItemDef = Content.items.get(item_id)
		# A hidden item is never seen as a pickup: the player gets it at once.
		if item == null or item.hidden:
			world.give_item(taker, item_id)
		else:
			world.pickups.launch(item_id, object.pos, taker, def.footprint() + PAST_BODY if def.upright else 0.0)
	return item_id


## First the pack, by the chance of each (PackDef.weight), then an item inside it: its rarity by the weights of the
## object, then any item of that rarity. Packs and rarities that have nothing to give are left out of the draw;
## items in no pack never come out.
## player: whom it is for, where there is one; "chest.roll" is told. The packs are that player's, or, without one,
## those at least one player of the run has on (World.shared_packs_off). An item nobody here may take any more of is not
## drawn.
func roll_item(tier: String, weights: Dictionary, without: Array = [], player: Player = null) -> String:
	var whom := {"kind": "player", "id": player.peer_id} if player else {"kind": "none", "id": 0}
	var left_out: Array = player.packs_off if player else world.shared_packs_off()
	var ctx := {"world": world, "tier": tier, "packs": Content.pack_weights(left_out), "rarities": weights.duplicate(),
		"item": "", "player": whom}
	Hooks.emit("chest.roll", ctx)
	if ctx.item != "" and ctx.item not in without:
		return ctx.item
	var cards := {}  # pack -> rarity -> [ItemDef]
	var shut := world.unlocks.shut("item")
	for def: ItemDef in Content.items.values():
		if def.chest_allowed and def.id not in without and float(ctx.packs.get(def.pack, 0.0)) > 0.0 \
				and float(ctx.rarities.get(def.rarity, 0.0)) > 0.0 and not shut.has(def.id) and _wanted(def):
			var of_pack: Dictionary = cards.get_or_add(def.pack, {})
			(of_pack.get_or_add(def.rarity, []) as Array).append(def)
	if cards.is_empty():
		return ""
	var inside: Dictionary = cards[_draw_id(cards.keys(), ctx.packs)]
	var pool: Array = inside[_draw_id(inside.keys(), ctx.rarities)]
	return (pool[world.rng.randi() % pool.size()] as ItemDef).id


## Whether anyone in the run may still take a copy (ItemDef.max_copies, characters).
func _wanted(def: ItemDef) -> bool:
	if def.max_copies == 0 and def.characters.is_empty() or world.players.is_empty():
		return true
	return world.players.values().any(func(p: Player) -> bool: return def.room(p.character, int(p.items.get(def.id, 0))) > 0)


## One of `ids`, by its weight in `weights`.
func _draw_id(ids: Array, weights: Dictionary) -> String:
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
		if absf(to.y) > 2.0 * maxf(p.growth(), 1.0) or flat.length() > reach + def.hit_radius:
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
	return size != Vector3.ZERO and box.has_point(_seat(object.pos, def_of(object)).affine_inverse() * point)


func _breakable() -> Array:
	return list.values().filter(func(o: Dictionary) -> bool:
		return not o.used and def_of(o) != null and def_of(o).breakable)


# --- Client ------------------------------------------------------------------

func apply(entries: Array, visuals: bool) -> void:
	_clear()
	for e: Array in entries:
		_take_in(e, visuals)


## Client: one more object.
func apply_added(entry: Array, visuals: bool) -> void:
	_discard(entry[0])
	_take_in(entry, visuals)


func apply_removed(id: int) -> void:
	_discard(id)


func _take_in(e: Array, visuals: bool) -> void:
	var o := {"id": e[0], "pos": e[1], "kind": e[2], "used": e[3], "tries": e[4], "wins": e[5], "state": e[6]}
	var def := def_of(o)
	if def == null:
		return
	list[o.id] = o
	if visuals:
		o["node"] = MapObjectView.make(def)
		world.add_child(o.node)
		o.node.transform = _seat(o.pos, def)
		if o.used:
			MapObjectView.set_used(o.node, def)
		elif def.health_cost > 0.0 or o.state.get("awake", false):
			MapObjectView.show_state(o.node, def, o)
		if def.voice != "" and not o.used:
			var voice := Sfx.loop(def.voice, o.node)
			if voice:
				voice.name = "Voice"
	if not (o.used and def.remove_on_use):
		_make_solid(o)
	if e.size() > 7:
		apply_move(o.id, o.pos, e[7][0], e[7][1])
	else:
		_update(o)


## Where an object stands: on open ground a little sunk and leaning with the slope, on a platform upright, as a structure
## (MapObjectDef.upright) is everywhere.
func _seat(pos: Vector3, def: MapObjectDef) -> Transform3D:
	var layout := world.level.layout if world.level else null
	var turned := Basis(Vector3.UP, _turn(pos, def))
	if layout == null or absf(pos.y - layout.terrain_at(pos.x, pos.z)) > 0.3:
		return Transform3D(turned, pos)
	if def and def.upright:
		return Transform3D(turned, Vector3(pos.x, layout.terrain_at(pos.x, pos.z) - SUNK, pos.z))
	var d := 0.6
	var up := Vector3(layout.terrain_at(pos.x - d, pos.z) - layout.terrain_at(pos.x + d, pos.z), 2.0 * d,
			layout.terrain_at(pos.x, pos.z - d) - layout.terrain_at(pos.x, pos.z + d)).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * turned
	return Transform3D(basis, Vector3(pos.x, layout.terrain_at(pos.x, pos.z) - SUNK, pos.z))


## How far an object standing at `pos` is turned about its middle, radians (MapObjectDef.turn).
func _turn(pos: Vector3, def: MapObjectDef) -> float:
	return float(def.turn.call(world.level, pos)) if def and def.turn.is_valid() and world.level else 0.0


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
	_update(o)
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
		# Spent: it has nothing left to say.
		var voice: Node = o.node.get_node_or_null("Voice")
		if voice:
			voice.queue_free()
	_update(o)
	if def.sound != "":
		Sfx.play_at(def.sound, o.pos)
