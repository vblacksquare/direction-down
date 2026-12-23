extends ModBase
## Example mod: a planet that is won without a boss. Three beacons stand on it; the group holds each one for a while,
## and when all three are done the ship comes. The objectives show in the HUD, on the map and in the world.

const PLANET := "example_relay"
const BEACON := "example_beacon"
const COUNT := 3
## Seconds of standing by a beacon that take it, and how near one has to be, metres.
const HOLD := 20.0
const REACH := 6.0
const STEP := 0.25
const COLOR := Color(0.45, 0.85, 1.0)

## Server: where the beacons of this level were put, so that the next one stands away from them.
var _spots: Array[Vector3] = []
## Server: counts the levels, so that the loop of an old one stops.
var _round := 0


func _mod_init() -> void:
	# No bosses: the planet has no boss point at all.
	api.planet({"id": PLANET, "journey_order": 120, "bosses": []})
	# Placed on its planet only.
	api.map_object({"id": BEACON, "count": COUNT, "planets": [PLANET], "placement": _spot, "mark": "altar", "glow": COLOR,
		"body_size": Vector3(0.8, 2.4, 0.8), "bot": false, "can_use": _refuse, "hint": _hint})
	api.on("run.started", _begin)
	api.on("level.changed", _begin)


## The farthest of a few random points from the start and from the other beacons.
func _spot(level: Level, rng: RandomNumberGenerator) -> Variant:
	var best := Vector3.ZERO
	var far := -1.0
	for attempt in 12:
		var point := level.ground_point(rng)
		var near := point.length()
		for other in _spots:
			near = minf(near, point.distance_to(other))
		if near > far:
			far = near
			best = point
	_spots.append(best)
	return best


func _beacons(world: World) -> Array:
	return world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == BEACON)


func _begin(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_round += 1
	_spots.clear()
	var beacons := _beacons(world)
	if beacons.is_empty():
		return
	for i in beacons.size():
		world.objectives.set_objective("relay_%d" % i, {"text": "EXAMPLE_RELAY_POINT", "values": [i + 1],
			"position": beacons[i].pos, "progress": 0.0, "color": COLOR, "order": i})
	world.after(STEP, _hold.bind(world, _round, {}))


## Server, four times a second: a beacon somebody stands by, with no enemy at it, fills.
func _hold(world: World, id: int, held: Dictionary) -> void:
	if id != _round:
		return
	var done := 0
	var beacons := _beacons(world)
	for i in beacons.size():
		var beacon: Dictionary = beacons[i]
		var time: float = held.get(beacon.id, 0.0)
		if time < HOLD and world.players.values().any(func(p: Player) -> bool:
				return p.alive and p.position.distance_to(beacon.pos) <= REACH) \
				and world.enemies.nearest(beacon.pos, REACH, 1).is_empty():
			time += STEP
			held[beacon.id] = time
			world.objectives.set_objective("relay_%d" % i, {"progress": time / HOLD, "done": time >= HOLD})
		if time >= HOLD:
			done += 1
	if done < beacons.size():
		world.after(STEP, _hold.bind(world, id, held))
		return
	var ship := world.level.target_center()
	ship.y = world.level.height_at(ship.x, ship.z)
	world.objectives.set_objective("relay_ship", {"text": "EXAMPLE_RELAY_SHIP", "position": ship, "color": COLOR,
		"order": COUNT})
	world.evacuation.start(ship)


func _refuse(_world: World, _player: Player, _object: Dictionary) -> String:
	return "EXAMPLE_RELAY_STAND"


func _hint(_world: World, _player: Player, _object: Dictionary) -> String:
	return String(TranslationServer.translate("EXAMPLE_RELAY_STAND"))
