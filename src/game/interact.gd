class_name Interact
## What mods offer the interact key besides the game's own things: hook "interact.find" (both sides) asks for
## candidates, the client words the hint for the nearest one in reach, the server uses it.


## The candidates for `p`: {"position": Vector3, "reach": float, "hint": String, "key": Variant, "use": Callable}.
static func candidates(world: World, p: Player) -> Array:
	var found: Array = []
	if not world.entities.list.is_empty():
		world.entities.offer(p, found)
	if Hooks.has_handlers("interact.find"):
		Hooks.emit("interact.find", {"world": world, "player": p, "candidates": found})
	return found


## The mods' candidate the key goes to: the nearest in its reach, unless the pickup or the map object the key would take
## otherwise is nearer. {} if none.
static func pick(world: World, p: Player, pickup: Dictionary, object: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := INF
	for c: Variant in candidates(world, p):
		if not (c is Dictionary and c.get("position") is Vector3):
			continue
		var d2 := p.position.distance_squared_to(c.position)
		var reach := float(c.get("reach", MapObjects.RANGE))
		if d2 <= reach * reach and d2 < best_d2:
			best = c
			best_d2 = d2
	for other: Dictionary in [pickup, object]:
		if not other.is_empty() and p.position.distance_squared_to(other.pos) < best_d2:
			return {}
	return best


## Server: uses the candidate pick() chose.
static func use(world: World, p: Player, candidate: Dictionary) -> void:
	var run: Variant = candidate.get("use")
	if run is Callable and (run as Callable).is_valid():
		(run as Callable).call(world, p, candidate)
