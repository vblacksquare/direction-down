class_name EnemyScout
extends RefCounted
## Server: what the enemies' step has to know of every enemy before it decides for one after another, found for all of
## them at once and shared out among the server's cores (ServerCores), a scout to each: who the nearest player is,
## whether the straight way there is open (for those about to look), and how long nothing happens to its effects. Like
## EnemyMover it calls no hooks, throws no dice, touches no nodes and writes only what is the enemy's own.

## What the scouts found, by slot.
class Findings:
	extends RefCounted

	## What the slot's gen was, plus 1; 0 for one that was not looked at.
	var known := PackedInt32Array()
	## Index in the targets, -1 for none; and how far, squared.
	var target := PackedInt32Array()
	var far_sq := PackedFloat64Array()
	## The straight way there: 0 not looked at, 1 open, 2 something is in it.
	var way := PackedByteArray()
	## Seconds until an effect ends or does its harm.
	var quiet := PackedFloat64Array()
	## Those whose effects only grow older in this step, and by how much.
	var ageing := PackedInt32Array()
	var older := PackedFloat64Array()

	func fit(size: int) -> void:
		for of: Variant in [known, target, far_sq, way, quiet, older]:
			of.resize(size)


var _first := 0
var _stride := 1
var _step_count := 0
var _effects := 0
var _at := PackedVector3Array()
var _pos: PackedVector3Array
var _alive: PackedByteArray
var _gen: PackedByteArray
var _etype: PackedInt32Array
var _next_step: PackedInt32Array
var _look_at: PackedInt32Array
var _fx_mask: PackedInt64Array
var _fx_time: PackedFloat32Array
var _fx_dot_timer: PackedFloat32Array
var _known: PackedInt32Array
var _target: PackedInt32Array
var _far_sq: PackedFloat64Array
var _way: PackedByteArray
var _quiet: PackedFloat64Array
var _ageing: PackedInt32Array
var _older: PackedFloat64Array
var _walks: PackedByteArray
var _rise: PackedFloat64Array
var _wide: PackedFloat64Array
var _heights: PackedFloat32Array
var _side_cells := 0
var _half := 0.0


## What scouts write to in EnemyWorld.
static func written(e: EnemyWorld) -> Array:
	return [e.fx_time, e.fx_dot_timer]


## Takes hold of the match. The enemies are the slots first, first + stride and so on; at: where the targets are.
func take(e: EnemyWorld, first: int, stride: int, at: PackedVector3Array) -> void:
	var found := e.findings
	_first = first
	_stride = stride
	_at = at
	_step_count = e._step_count
	_effects = e._fx_n
	_pos = e.pos
	_alive = e.alive
	_gen = e.gen
	_etype = e.etype
	_next_step = e._next_step
	_look_at = e.look_at
	_fx_mask = e.fx_mask
	_fx_time = e.fx_time
	_fx_dot_timer = e.fx_dot_timer
	_known = found.known
	_target = found.target
	_far_sq = found.far_sq
	_way = found.way
	_quiet = found.quiet
	_older = found.older
	_walks = e.kinds.walks
	_rise = e.kinds.rise
	_wide = e.kinds.wide
	_heights = e.world.level.heights
	_side_cells = e.world.level._hsize
	_half = e.world.level.outer_half


## Looks at the enemies from .. to - 1 of those it was told of. On any thread.
func run(from: int, to: int) -> void:
	for n in range(from, to):
		var i := _first + n * _stride
		if _alive[i] == 0 or _step_count < _next_step[i]:
			_known[i] = 0
			continue
		var p := _pos[i]
		var target := -1
		var least := INF
		for t in _at.size():
			var d2 := p.distance_squared_to(_at[t])
			if d2 < least:
				least = d2
				target = t
		_known[i] = _gen[i] + 1
		_target[i] = target
		_far_sq[i] = least
		var mask := _fx_mask[i]
		if mask != 0:
			var quiet := _fx_dot_timer[i]
			var k := i * _effects
			var end := k + _effects
			while mask != 0 and k < end:
				if mask & 1 != 0:
					quiet = minf(quiet, _fx_time[k])
				mask >>= 1
				k += 1
			_quiet[i] = quiet
		var kind := _etype[i]
		if target < 0 or _step_count < _look_at[i] or _walks[kind] == 0:
			_way[i] = 0
		else:
			_way[i] = 2 if _blocked(kind, p, _at[target]) else 1


## SwarmNav.blocked, by the tables.
func _blocked(kind: int, p: Vector3, to: Vector3) -> bool:
	var flat := Vector2(to.x - p.x, to.z - p.z)
	var dist := flat.length()
	if dist < 1.0 or dist > SwarmNav.RANGE:
		return false
	if _probe(p, flat, dist, _rise[kind]):
		return true
	if _wide[kind] == 0.0:
		return false
	var side := Vector2(-flat.y, flat.x) / dist * _wide[kind]
	var offset := Vector3(side.x, 0.0, side.y)
	return _probe(p + offset, flat, dist, _rise[kind]) or _probe(p - offset, flat, dist, _rise[kind])


## SwarmNav._probe.
func _probe(p: Vector3, flat: Vector2, dist: float, rise: float) -> bool:
	var n := ceili(dist / SwarmNav.PROBE)
	var dx := flat.x / n / Level.HCELL
	var dz := flat.y / n / Level.HCELL
	var side := _side_cells
	var x := (p.x + _half) / Level.HCELL
	var z := (p.z + _half) / Level.HCELL
	var y := p.y
	for k in n:
		x += dx
		z += dz
		if x < 0.0 or z < 0.0 or x >= side or z >= side:
			return true
		var h := _heights[int(z) * side + int(x)]
		if h - y > rise:
			return true
		y = h
	return false


## Those whose effects age() makes older.
func take_ageing(slots: PackedInt32Array) -> void:
	_ageing = slots


## The effects of findings.ageing[from .. to - 1] grow older: nothing else happens to them in this step. On any thread.
func age(from: int, to: int) -> void:
	for n in range(from, to):
		var i := _ageing[n]
		var dt := _older[i]
		var mask := _fx_mask[i]
		if mask == 0:
			continue
		_fx_dot_timer[i] -= dt
		var k := i * _effects
		var end := k + _effects
		while mask != 0 and k < end:
			if mask & 1 != 0:
				_fx_time[k] -= dt
			mask >>= 1
			k += 1
