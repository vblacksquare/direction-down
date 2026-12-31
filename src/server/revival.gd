class_name Revival
extends RefCounted
## Server: living players bring fallen teammates back by standing next to the body and holding the interact
## key. How far that has come is Player.revive_progress of the fallen one, which clients get with its snapshot.
## The rules "revive_time", "revive_range" and "revive_health" (Dials) say how long, how near and with how much health,
## "revival_allowed" whether at all;
## the hook "revive.compute" says it body by body.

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
	var reach := Dials.of("revive_range")
	return p.alive and not fallen.alive and not fallen.waiting and Dials.of("revival_allowed") > 0.5 \
		and p.world.teams.team_of(p.peer_id) == p.world.teams.team_of(fallen.peer_id) \
		and p.position.distance_squared_to(fallen.position) <= reach * reach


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
		# Whoever holds a place of the finale does not leave it for this.
		if not p.holds_interact() or p.motor.get("holding", false):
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
		var by := {"kind": "player", "id": helped[p.peer_id]}
		var target := {"kind": "player", "id": p.peer_id}
		var ctx := {"world": world, "player": by, "target": target, "time": Dials.of("revive_time"),
			"health": Dials.of("revive_health")}
		if Hooks.has_handlers("revive.compute"):
			Hooks.emit("revive.compute", ctx)
		p.revive_progress = minf(p.revive_progress + delta / maxf(float(ctx.time), 0.01), 1.0)
		if p.revive_progress >= 1.0:
			world.revive_player(target, by, clampf(float(ctx.health), 0.0, 1.0), true)
