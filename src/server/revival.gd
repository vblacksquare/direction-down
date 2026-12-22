class_name Revival
extends RefCounted
## Server: living players bring fallen teammates back by standing next to the body and holding the interact
## key. How far that has come is Player.revive_progress of the fallen one, which clients get with its snapshot.

## Seconds the key has to be held.
const TIME := 4.0
## How close to the body the reviver has to stay, metres.
const RANGE := MapObjects.RANGE
## Share of its health the fallen player gets back.
const HEALTH := 0.5

var world: World
## Reviver's peer id -> the fallen player's: a reviver between two bodies stays with the one it began with.
var _pairs: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world


func clear() -> void:
	_pairs.clear()
	for p: Player in world.players.values():
		p.revive_progress = 0.0


## Whether `fallen` left a body that `p` can reach. One who joined late (Player.waiting) has none.
static func in_reach(p: Player, fallen: Player) -> bool:
	return p.alive and not fallen.alive and not fallen.waiting \
		and p.position.distance_squared_to(fallen.position) <= RANGE * RANGE


## The nearest fallen player `p` could revive from where it stands, or null. Clients ask too, for the hint.
static func nearest(p_world: World, p: Player) -> Player:
	var best: Player = null
	for other: Player in p_world.players.values():
		if in_reach(p, other) and (best == null
				or p.position.distance_squared_to(other.position) < p.position.distance_squared_to(best.position)):
			best = other
	return best


## Every tick of the match. Several revivers of one body are no faster than one; a body nobody holds the key
## at starts over.
func step(delta: float) -> void:
	var pairs := {}
	var helped := {}  # fallen peer id -> the reviver it is credited to
	for p: Player in world.players.values():
		if not p.holds_interact():
			continue
		var fallen: Player = world.players.get(_pairs.get(p.peer_id, 0))
		if fallen == null or not in_reach(p, fallen):
			fallen = nearest(world, p)
		if fallen:
			pairs[p.peer_id] = fallen.peer_id
			if not helped.has(fallen.peer_id):
				helped[fallen.peer_id] = p.peer_id
	_pairs = pairs
	for p: Player in world.players.values():
		if not helped.has(p.peer_id):
			p.revive_progress = 0.0
			continue
		p.revive_progress = minf(p.revive_progress + delta / TIME, 1.0)
		if p.revive_progress >= 1.0:
			world.revive_player({"kind": "player", "id": p.peer_id},
				{"kind": "player", "id": helped[p.peer_id]}, HEALTH, true)
