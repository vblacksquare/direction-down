class_name Reachability
## Can a player with the default jump get to a spot? Searches the level's height map from the spot
## outwards, going back the way a player would come, until it meets open ground.

## Highest ledge climbed with the default jump, with a margin for the edge (PlayerMotor.DEFAULT_JUMP_HEIGHT).
const STEP := PlayerMotor.DEFAULT_JUMP_HEIGHT - 0.1
## How far from the spot the way up may start, metres.
const RADIUS := 14.0
## A cell this close to the terrain is open ground.
const GROUND_EPSILON := 0.1


static func from_ground(level: Level, spot: Vector3) -> bool:
	if level.layout.is_void(spot.x, spot.z):
		return false
	var cell := Level.HCELL
	var start := Vector2i(floori(spot.x / cell), floori(spot.z / cell))
	# Something stands on top of the spot.
	if _height(level, start) > spot.y + 0.05:
		return false
	var reach := int(RADIUS / cell)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		var h := _height(level, c)
		if h <= level.layout.terrain_at((c.x + 0.5) * cell, (c.y + 0.5) * cell) + GROUND_EPSILON:
			return true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if seen.has(n) or absi(n.x - start.x) > reach or absi(n.y - start.y) > reach:
				continue
			# From n the player has to climb up to c.
			if h - _height(level, n) <= STEP:
				seen[n] = true
				queue.append(n)
	return false


static func _height(level: Level, c: Vector2i) -> float:
	return level.height_at((c.x + 0.5) * Level.HCELL, (c.y + 0.5) * Level.HCELL)
