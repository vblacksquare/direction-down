class_name BackField
extends RefCounted
## Enemies' backs as one floor for players to stand on: not a collider per enemy but a coarse height map,
## each cell holding the highest back over it. A back covers a little more than its enemy, so a packed crowd
## merges into one surface without gaps to fall through. EnemyWorld (server) and EnemyView (predicting
## client) build it from where their enemies are; PlayerMotor reads it.

## Cell side, metres, and how far past its radius a back reaches.
const CELL := 0.5
const MERGE := 0.25

var _tops: Dictionary = {}  # Vector2i cell -> height of the highest back over it


func clear() -> void:
	_tops.clear()


## The back of an enemy standing at `p` with this radius and height.
func add(p: Vector3, radius: float, height: float) -> void:
	var r := radius + MERGE
	var top := p.y + height
	for cz in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
		for cx in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			var dx := (cx + 0.5) * CELL - p.x
			var dz := (cz + 0.5) * CELL - p.z
			if dx * dx + dz * dz > r * r:
				continue
			var key := Vector2i(cx, cz)
			if top > float(_tops.get(key, -INF)):
				_tops[key] = top


## Height of the highest back over (x, z), or -INF where there is none.
func top_at(x: float, z: float) -> float:
	return float(_tops.get(Vector2i(floori(x / CELL), floori(z / CELL)), -INF))


func is_empty() -> bool:
	return _tops.is_empty()
