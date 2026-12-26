extends RefCounted
## The game's own kinds of marks (PingDef): a place, an enemy, the boss and its point, a fallen teammate, an item
## on the ground and the objects of the map (a chest with its price, a terminal...).

## Metres above a thing's feet where its sign hangs.
const OVER_HEAD := 0.45
const OVER_OBJECT := 1.5
const OVER_ITEM := 0.9
const OVER_POINT := 2.8
## An enemy the crosshair passes this close to (metres from its body) is the one meant.
const ENEMY_WIDE := 0.6


static func register(api: ModApi) -> void:
	api.ping_kind({"id": "boss", "order": 5, "icon": "cross", "sound": "ping_enemy", "where": _enemy_where,
		"label": _enemy_label})
	api.ping_kind({"id": "enemy", "order": 10, "icon": "triangle", "sound": "ping_enemy", "find": _enemy,
		"where": _enemy_where, "label": _enemy_label})
	api.ping_kind({"id": "fallen", "order": 15, "icon": "ring", "sound": "ping_enemy", "seconds": 20.0,
		"find": _fallen, "where": _fallen_where,
		"label": func(w: World, m: Dictionary) -> String:
			var p: Player = w.players.get(m.data.peer)
			return Describe.t("PING_FALLEN") % (p.player_name if p else "?")})
	api.ping_kind({"id": "item", "order": 20, "icon": "circle", "find": _item, "where": _item_where,
		"label": _item_label, "seconds": 25.0})
	# Objects are found by one kind and told apart into the ones below.
	api.ping_kind({"id": "object", "order": 30, "icon": "circle", "find": _object, "where": _object_where,
		"label": _object_label, "seconds": 25.0})
	for row: Array in [["chest", "square"], ["terminal", "square"]]:
		api.ping_kind({"id": row[0], "order": 31, "icon": row[1], "where": _object_where, "label": _object_label,
			"seconds": 25.0})
	api.ping_kind({"id": "evacuation", "order": 35, "icon": "ring", "seconds": 25.0, "find": _evacuation,
		"where": _evacuation_where, "label": _evacuation_label})
	api.ping_kind({"id": "boss_point", "order": 40, "icon": "ring", "seconds": 25.0, "find": _boss_point,
		"where": _boss_point_where})
	api.ping_kind({"id": "place", "order": Pings.FALLBACK_ORDER, "icon": "diamond", "find": _place})


static func _enemy(world: World, p: Player, origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
	# As the player saw them (lag compensation), and a little generously.
	var hit := world.aim_ray(origin, dir, reach, {"kind": "player", "id": p.peer_id}, ENEMY_WIDE)
	if hit.enemy < 0:
		return {}
	var slot: int = hit.enemy
	var enemies := world.enemies
	var height := enemies.height_of(slot)
	var found := {"ref": "%d.%d" % [slot, enemies.gen[slot]],
		"position": enemies.pos[slot] + Vector3(0.0, height + OVER_HEAD, 0.0), "distance": hit.distance, "radius": 2.0,
		"data": {"slot": slot, "gen": enemies.gen[slot], "type": enemies.defs[enemies.etype[slot]].id, "height": height}}
	if world.boss_fight.is_boss(slot):
		found["kind"] = "boss"
	return found


static func _enemy_where(world: World, m: Dictionary) -> Variant:
	var feet: Variant = world.pings.enemy_spot(m.data.slot, m.data.gen)
	return null if feet == null else (feet as Vector3) + Vector3(0.0, float(m.data.height) + OVER_HEAD, 0.0)


static func _enemy_label(_world: World, m: Dictionary) -> String:
	var def: EnemyDef = Content.enemies.get(m.data.type)
	return Describe.label(def.name_key, def.id) if def else ""


static func _fallen(world: World, p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
	var found := {}
	for q: Player in world.players.values():
		if q == p or q.alive or q.waiting:
			continue
		var t := Pings.along(origin, dir, q.position + Vector3(0.0, 0.6, 0.0), 1.0)
		if t > 0.0 and (found.is_empty() or t < found.distance):
			found = {"ref": str(q.peer_id), "position": q.position + Vector3(0.0, OVER_ITEM, 0.0), "distance": t,
				"radius": 1.0, "data": {"peer": q.peer_id}}
	return found


static func _fallen_where(world: World, m: Dictionary) -> Variant:
	var p: Player = world.players.get(m.data.peer)
	return null if p == null or p.alive else p.position + Vector3(0.0, OVER_ITEM, 0.0)


static func _item(world: World, _p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
	var found := {}
	for entry: Dictionary in world.pickups.list.values():
		var t := Pings.along(origin, dir, entry.pos + Vector3(0.0, 0.4, 0.0), 0.7)
		if t > 0.0 and (found.is_empty() or t < found.distance):
			found = {"ref": str(entry.id), "position": entry.pos + Vector3(0.0, OVER_ITEM, 0.0), "distance": t,
				"radius": 0.7, "data": {"id": entry.id, "item": entry.item}}
	return found


static func _item_where(world: World, m: Dictionary) -> Variant:
	var entry: Variant = world.pickups.list.get(m.data.id)
	return null if entry == null else (entry.pos as Vector3) + Vector3(0.0, OVER_ITEM, 0.0)


static func _item_label(_world: World, m: Dictionary) -> String:
	var item: ItemDef = Content.items.get(m.data.item)
	return Describe.label(item.name_key, item.id) if item else ""


static func _object(world: World, _p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
	var found := {}
	for o: Dictionary in world.objects.list.values():
		var def := MapObjects.def_of(o)
		if o.used or def == null or def.ping == "-":
			continue
		var height := maxf(def.body_size.y * def.scale, 0.8)
		var radius := maxf(def.hit_radius, def.body_size.x * def.scale * 0.6)
		var t := Pings.along(origin, dir, o.pos + Vector3(0.0, height * 0.5, 0.0), maxf(radius, height * 0.5))
		if t <= 0.0 or (not found.is_empty() and t >= found.distance):
			continue
		var kind: String = def.ping
		if kind == "":
			# A terminal is an object with choices to make; a chest belongs to the chests' group.
			var choose: Variant = def.get("choose")
			kind = "terminal" if choose is Callable and (choose as Callable).is_valid() \
				else "chest" if def.group == "chest" else "object"
		found = {"ref": str(o.id), "position": o.pos + Vector3(0.0, OVER_OBJECT, 0.0), "distance": t,
			"radius": radius, "data": {"id": o.id}, "kind": kind}
	return found


static func _object_where(world: World, m: Dictionary) -> Variant:
	var o: Variant = world.objects.list.get(m.data.id)
	return null if o == null or o.used else (o.pos as Vector3) + Vector3(0.0, OVER_OBJECT, 0.0)


## The object's name, and what it costs now.
static func _object_label(world: World, m: Dictionary) -> String:
	var o: Variant = world.objects.list.get(m.data.id)
	if o == null:
		return ""
	var def := MapObjects.def_of(o)
	var text := Describe.label(def.name_key, def.id)
	if def.cost > 0.0:
		text += " · " + Describe.t("HUD_GOLD") % world.objects.cost_of(o, world.hud.seen_player() if world.hud and world.local_player else world.local_player)
	return text


static func _boss_spot(world: World) -> Vector3:
	var c := world.level.target_center()
	c.y = world.level.height_at(c.x, c.z)
	return c


static func _boss_point(world: World, _p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
	if not world.pings.boss_waits() or not world.level.target_rect.has_area():
		return {}
	var at := _boss_spot(world)
	var t := Pings.along(origin, dir, at + Vector3(0.0, 1.2, 0.0), 1.6)
	if t <= 0.0:
		return {}
	return {"ref": "boss", "position": at + Vector3(0.0, OVER_POINT, 0.0), "distance": t, "radius": 1.6}


static func _boss_point_where(world: World, m: Dictionary) -> Variant:
	return m.position if world.pings.boss_waits() else null


## The landing zone as this side knows it, empty while there is none.
static func _zone(world: World) -> Dictionary:
	var state := world.evacuation_state()
	return state if state.stage in ["open", "leaving"] else {}


static func _evacuation(world: World, _p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
	var zone := _zone(world)
	if zone.is_empty():
		return {}
	var center: Vector3 = zone.center
	var t := Pings.along(origin, dir, center + Vector3(0.0, 1.0, 0.0), 2.5)
	if t <= 0.0:
		return {}
	return {"ref": "zone", "position": center + Vector3(0.0, OVER_POINT, 0.0), "distance": t, "radius": 2.5}


static func _evacuation_where(world: World, m: Dictionary) -> Variant:
	return null if _zone(world).is_empty() else m.position


## With the votes to fly home, if there are any.
static func _evacuation_label(world: World, _m: Dictionary) -> String:
	var text := Describe.t("PING_EVACUATION")
	var votes: int = _zone(world).get("home", []).size()
	if votes > 0:
		text += " · " + Describe.t("PING_EVACUATION_HOME") % votes
	return text


static func _place(world: World, p: Player, origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
	# Level or enemy, whichever is first; an enemy under the crosshair has been taken by its own kind before.
	var hit := world.aim_ray(origin, dir, reach, {"kind": "player", "id": p.peer_id})
	if not hit.hit:
		return {}
	return {"ref": "", "position": hit.position, "distance": hit.distance, "radius": 0.5}
