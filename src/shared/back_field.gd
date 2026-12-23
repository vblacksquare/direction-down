class_name BackField
extends RefCounted
## Enemies' backs as one floor for players to stand on: not a collider per enemy but a coarse height map,
## each cell holding the highest back over it. A back covers a little more than its enemy, so a packed crowd
## merges into one surface without gaps to fall through. EnemyWorld (server) and EnemyView (predicting
## client) build it from where their enemies are; PlayerMotor reads it.

## Cell side, metres, and how far past its radius a back reaches.
const CELL := 0.5
const MERGE := 0.25

## The backs as added: the floor is asked for under one player, a few times a step, so a question looks through
## them rather than every back being laid into cells beforehand.
var _at := PackedVector2Array()
var _reach := PackedFloat64Array()
var _top := PackedFloat64Array()


func clear() -> void:
	_at.clear()
	_reach.clear()
	_top.clear()


## The back of an enemy standing at `p` with this radius and height.
func add(p: Vector3, radius: float, height: float) -> void:
	_at.append(Vector2(p.x, p.z))
	_reach.append(radius + MERGE)
	_top.append(p.y + height)


## Height of the highest back over the cell of (x, z), or -INF where there is none.
func top_at(x: float, z: float) -> float:
	var cx := (floori(x / CELL) + 0.5) * CELL
	var cz := (floori(z / CELL) + 0.5) * CELL
	var best := -INF
	for i in _at.size():
		var at := _at[i]
		var r := _reach[i]
		var dx := cx - at.x
		var dz := cz - at.y
		if dx * dx + dz * dz <= r * r and _top[i] > best:
			best = _top[i]
	return best


func is_empty() -> bool:
	return _at.is_empty()
