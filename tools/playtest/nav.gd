extends RefCounted
## Ways over a level for the playtest bot: a grid over the height map, which is what a player sees of the ground.
## A step goes up no higher than the hero's jump and down any height.

const CELL := 2.0
## Ground higher than this above a cell is not climbed from it.
const CLIMB := 1.3
## What a metre of water costs next to a metre of ground.
const WATER_COST := 2.5

var level: Level
var climb := CLIMB
var _half := 0.0
var _side := 0
var _heights := PackedFloat32Array()
var _astar := AStar2D.new()


func _init(p_level: Level, p_climb: float = CLIMB) -> void:
	level = p_level
	climb = p_climb
	_half = level.map_half
	_side = maxi(ceili(_half * 2.0 / CELL), 1)
	_heights.resize(_side * _side)
	_astar.reserve_space(_side * _side)
	for j in _side:
		for i in _side:
			var at := _center(i, j)
			var id := j * _side + i
			_heights[id] = level.height_at(at.x, at.y)
			_astar.add_point(id, at, WATER_COST if level.is_water(at.x, at.y) else 1.0)
	for j in _side:
		for i in _side:
			var id := j * _side + i
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var x := i + step.x
				var y := j + step.y
				if x < 0 or y < 0 or x >= _side or y >= _side:
					continue
				var other := y * _side + x
				_link(id, other, step, i, j)
				_link(other, id, -step, x, y)


## A one way link from `from` to `to`, if a player can walk or jump it. A slanted step takes both its sides.
func _link(from: int, to: int, step: Vector2i, i: int, j: int) -> void:
	if _heights[to] - _heights[from] > climb:
		return
	if step.x != 0 and step.y != 0:
		if _heights[j * _side + i + step.x] - _heights[from] > climb \
				or _heights[(j + step.y) * _side + i] - _heights[from] > climb:
			return
	_astar.connect_points(from, to, false)


func _center(i: int, j: int) -> Vector2:
	return Vector2(-_half + (i + 0.5) * CELL, -_half + (j + 0.5) * CELL)


func _cell(at: Vector3) -> int:
	var i := clampi(floori((at.x + _half) / CELL), 0, _side - 1)
	var j := clampi(floori((at.z + _half) / CELL), 0, _side - 1)
	return j * _side + i


## Points from `from` to `to` (x, z). Where there is no way up, the way leads as near as it gets.
func path(from: Vector3, to: Vector3) -> PackedVector2Array:
	return _astar.get_point_path(_cell(from), _cell(to), true)


## The nearest ground at least `height` high, searched in growing rings; `from` itself if there is none.
func ground_above(from: Vector3, height: float) -> Vector3:
	for ring in range(2, 40):
		var best := from
		var best_d := INF
		for k in 24:
			var at := from + Vector3(ring * CELL, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 24.0)
			if level.distance_outside(at) > 0.0:
				continue
			at.y = level.height_at(at.x, at.z)
			if at.y >= height and absf(at.y - from.y) < best_d:
				best_d = absf(at.y - from.y)
				best = at
		if best_d < INF:
			return best
	return from
