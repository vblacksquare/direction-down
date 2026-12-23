class_name BackField
extends RefCounted
## Enemies' backs as one floor for players to stand on: not a collider per enemy but a round flat top for each, and
## how it moves, so that whoever stands on one is carried along. A back covers a little more than its enemy, so a packed
## crowd merges into one surface without gaps to fall through. EnemyWorld (server) and EnemyView (predicting client)
## build it from where their enemies are (as that player sees them); PlayerMotor and SurfaceWalk read it.

## How far past its radius a back reaches, metres.
const MERGE := 0.3

## The backs as added: the floor is asked for under one player, a few times a step, so a question looks through them.
var _at := PackedVector2Array()
var _reach := PackedFloat64Array()
var _top := PackedFloat64Array()
var _bottom := PackedFloat64Array()
var _velocity := PackedVector3Array()


func clear() -> void:
	_at.clear()
	_reach.clear()
	_top.clear()
	_bottom.clear()
	_velocity.clear()


## The back of an enemy with its feet at `p`, of this radius and height, moving at `velocity` (m/s).
func add(p: Vector3, radius: float, height: float, velocity: Vector3 = Vector3.ZERO) -> void:
	_at.append(Vector2(p.x, p.z))
	_reach.append(radius + MERGE)
	_top.append(p.y + height)
	_bottom.append(p.y)
	_velocity.append(velocity)


## Height of the highest back over (x, z) that is no higher than `below`, or -INF where there is none. With `grounded`,
## only of those whose feet are no higher than that (not one flying overhead).
func top_at(x: float, z: float, below: float = INF, grounded: float = INF) -> float:
	var best := -INF
	for i in _at.size():
		var top := _top[i]
		if top <= best or top > below or _bottom[i] > grounded:
			continue
		var r := _reach[i]
		var at := _at[i]
		var dx := x - at.x
		var dz := z - at.y
		if dx * dx + dz * dz <= r * r:
			best = top
	return best


## How the back under feet at `p` moves (m/s): the highest one between `under` below them and `over` above; zero when
## there is none.
func velocity_at(p: Vector3, over: float, under: float) -> Vector3:
	var best := -INF
	var found := Vector3.ZERO
	for i in _at.size():
		var top := _top[i]
		if top <= best or top > p.y + over or top < p.y - under:
			continue
		var r := _reach[i]
		var at := _at[i]
		var dx := p.x - at.x
		var dz := p.z - at.y
		if dx * dx + dz * dz <= r * r:
			best = top
			found = _velocity[i]
	return found


## The backs within `margin` metres of (x, z), for keeping: how the field was round a player at one step.
func near(x: float, z: float, margin: float) -> BackField:
	var out := BackField.new()
	for i in _at.size():
		var r := _reach[i] + margin
		if _at[i].distance_squared_to(Vector2(x, z)) <= r * r:
			out._at.append(_at[i])
			out._reach.append(_reach[i])
			out._top.append(_top[i])
			out._bottom.append(_bottom[i])
			out._velocity.append(_velocity[i])
	return out


func is_empty() -> bool:
	return _at.is_empty()
