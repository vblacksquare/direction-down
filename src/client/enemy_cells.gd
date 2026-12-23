class_name EnemyCells
extends RefCounted
## Where the enemies of a horde are, by square of ground, so that what asks for the few near a point does not walk
## thousands of them (EnemyView). Kept up as snapshots tell of them; positions are the newest heard of, which the drawn
## ones trail or lead by a little: ask with that much to spare.

const CELL := 4.0
## Metres either way a body may be drawn from the square it is kept in: asked for on top of every radius.
const SPARE := 6.0
## A body this wide is in every answer: it may reach far from the square its middle is in.
const BIG := 2.0

var _cells: Dictionary = {}  # Vector2i -> {slot: true}
var _of: Dictionary = {}  # slot -> Vector2i
var _big: Dictionary = {}  # slot -> true


func clear() -> void:
	_cells.clear()
	_of.clear()
	_big.clear()


## Enemy `slot` is at `at`, `radius` wide.
func place(slot: int, at: Vector3, radius: float) -> void:
	var key := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	var was: Variant = _of.get(slot)
	if was != key:
		if was != null:
			_leave(slot, was)
		_of[slot] = key
		var in_it: Variant = _cells.get(key)
		if in_it == null:
			_cells[key] = {slot: true}
		else:
			in_it[slot] = true
	if radius > BIG:
		_big[slot] = true
	elif not _big.is_empty():
		_big.erase(slot)


func remove(slot: int) -> void:
	var was: Variant = _of.get(slot)
	if was == null:
		return
	_leave(slot, was)
	_of.erase(slot)
	_big.erase(slot)


func _leave(slot: int, key: Vector2i) -> void:
	var in_it: Dictionary = _cells[key]
	in_it.erase(slot)
	if in_it.is_empty():
		_cells.erase(key)


## The square of a slot (the far corner of nowhere for one not placed).
func square_of(slot: int) -> Vector2i:
	return _of.get(slot, Vector2i.MAX)


## The slots that may be within `radius` of `at` (flat): more than that, never fewer (with `spare` 0, of positions as
## heard of only). No particular order.
func near(at: Vector3, radius: float, spare := SPARE) -> Array:
	var reach := radius + spare
	var out: Array = _big.keys()
	var from := Vector2i(floori((at.x - reach) / CELL), floori((at.z - reach) / CELL))
	var to := Vector2i(floori((at.x + reach) / CELL), floori((at.z + reach) / CELL))
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var in_it: Variant = _cells.get(Vector2i(x, z))
			if in_it != null:
				_take(out, in_it)
	return out


## The same along the way from `from` to `to`.
func along(from: Vector3, to: Vector3) -> Array:
	var seen: Dictionary = {}
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var length := flat.length()
	var steps := ceili(length / CELL)
	var span := ceili(SPARE / CELL)
	var out: Array = _big.keys()
	for n in steps + 1:
		var t := float(n) / maxi(steps, 1)
		var x := floori((from.x + flat.x * t) / CELL)
		var z := floori((from.z + flat.y * t) / CELL)
		for dz in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var key := Vector2i(x + dx, z + dz)
				if seen.has(key):
					continue
				seen[key] = true
				var in_it: Variant = _cells.get(key)
				if in_it != null:
					_take(out, in_it)
	return out


func _take(out: Array, in_it: Dictionary) -> void:
	if _big.is_empty():
		out.append_array(in_it.keys())
		return
	for slot: int in in_it:
		if not _big.has(slot):
			out.append(slot)


## Vector2i square -> {slot: true}: to be read only.
func squares() -> Dictionary:
	return _cells
