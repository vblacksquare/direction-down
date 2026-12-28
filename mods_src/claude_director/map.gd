extends RefCounted
## What stands on the map, for Claude: chests, altars, terminals and whatever mods add, and whether they are opened; the
## camps, the ruins, the landing zone of the ship.

var world: World


func _init(p_world: World) -> void:
	world = p_world


func whole() -> Dictionary:
	var objects := []
	var small := {}
	for o: Dictionary in world.objects.list.values():
		var def := MapObjects.def_of(o)
		if def == null:
			continue
		if def.breakable:
			# Barrels and the like: dozens of them, gone once used.
			if not o.used:
				if not small.has(def.id):
					small[def.id] = []
				small[def.id].append(_point(o.pos))
			continue
		objects.append(_object(o, def))
	var out := {"half_size_metres": int(world.level.map_half), "objects": objects, "unbroken": small, "camps": _camps(), "ruins": _ruins()}
	var zone := world.evacuation
	if zone.stage != "none":
		out["landing_zone"] = {"at": _point(zone.center), "stage": zone.stage}
	return out


## Where an object stands, null if there is none of that id.
func place_of(id: int) -> Variant:
	var o: Dictionary = world.objects.list.get(id, {})
	return null if o.is_empty() else o.pos


## What to tell of the hook "object.used", "" for what is not worth it.
func used(ctx: Dictionary) -> String:
	var def: MapObjectDef = Content.map_objects.get(ctx.def_id)
	if def == null or def.breakable:
		return ""
	return "used %s, object %d at %s" % [ctx.def_id, int(ctx.id), _point(ctx.position)]


## The kind of what stands nearest to a place within 20 m, "" for nothing.
func nearest(to: Vector3) -> String:
	var best := 20.0
	var out := ""
	for o: Dictionary in world.objects.list.values():
		var def := MapObjects.def_of(o)
		if def != null and not def.breakable and o.pos.distance_to(to) < best:
			best = o.pos.distance_to(to)
			out = def.id
	return out


func _object(o: Dictionary, def: MapObjectDef) -> Dictionary:
	var out := {"object": int(o.id), "kind": def.id, "name": tr(def.name_key), "at": _point(o.pos), "state": _state(o)}
	if def.uses > 1 and not o.used:
		out["uses_left"] = def.uses - int(o.get("wins", 0))
	if not o.used and def.cost > 0.0:
		# Each player has a price of their own; the first one's is told.
		var buyer: Player = world.players.values()[0] if not world.players.is_empty() else null
		out["price"] = world.objects.cost_of(o, buyer)
		if def.currency != "":
			out["currency"] = def.currency
	return out


## "closed": nobody has used it; "opened": somebody has, and there is more in it; "running": its trial or deal is on;
## "locked": its camp has to fall first; "spent": nothing is left in it.
func _state(o: Dictionary) -> String:
	if o.used:
		return "spent"
	if o.get("busy", false):
		return "running"
	var state: Dictionary = o.get("state", {})
	if state.has("camp") and not state.get("open", false):
		return "locked"
	return "opened" if int(o.get("tries", 0)) > 0 or not (o.get("visitors", {}) as Variant).is_empty() else "closed"


func _camps() -> Array:
	var out := []
	for camp: Dictionary in world.camps.list:
		var alive := 0
		for member: Dictionary in camp.members:
			var slot := int(member.slot)
			if slot >= 0 and world.enemies.alive[slot] == 1 and world.enemies.gen[slot] == int(member.gen):
				alive += 1
		out.append({"kind": camp.kind, "at": _point(camp.center), "guards_alive": alive,
			"state": "cleared" if camp.cleared else ("awake" if camp.awake else "asleep")})
	return out


## The big things of the landscape itself: nothing to open, but walls to fight round.
func _ruins() -> Array:
	var out := []
	if world.level.layout == null:
		return out
	var structures := {}
	for piece: LevelPieceDef in PlanetDef.pieces_of(PlanetDef.current):
		if piece.is_structure():
			structures[piece.id] = true
	for piece: Dictionary in world.level.layout.placements:
		if piece.kind == "piece" and piece.props and structures.has(piece.id):
			out.append({"piece": piece.id, "at": _point(piece.center)})
	return out


static func _point(p: Vector3) -> Array:
	return [int(p.x), int(p.z)]
