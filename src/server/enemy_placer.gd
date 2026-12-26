class_name EnemyPlacer
extends RefCounted
## Server: which square of the neighbour grid each enemy stands in, how hard it is to move there and how wide the widest are,
## found for many at once on as many cores as the server has taken (ServerCores), a placer to each. EnemyWorld then puts
## them into the squares one after another (_rebuild_grid). As EnemyThinker it writes only what is the enemy's own and
## holds every array itself.

## The square of each, by slot, -1 for none: the same array for all placers.
var cells: PackedInt32Array
## Of those it was given: the radius of the widest, that of the widest grown past its type's, and the slots of the wide ones.
var max_radius := 0.0
var widest := 0.0
var giants := PackedInt32Array()

var _alive: PackedByteArray
var _elite: PackedByteArray
var _etype: PackedInt32Array
var _pos: PackedVector3Array
var _vel: PackedVector3Array
var _tossed: PackedByteArray
var _hold_time: PackedFloat32Array
var _flight: PackedFloat64Array
var _rooted: PackedFloat32Array
var _appearing: PackedFloat32Array
var _body_scale: PackedFloat32Array
var _radius: PackedFloat64Array
var _mass: PackedFloat64Array
var _weight: PackedFloat64Array
var _leaps: PackedByteArray
var _half := 0.0
var _grid_w := 0


func take(e: EnemyWorld, p_cells: PackedInt32Array) -> void:
	cells = p_cells
	max_radius = 0.0
	widest = 0.0
	giants.clear()
	_alive = e.alive
	_elite = e.elite
	_etype = e.etype
	_pos = e.pos
	_vel = e.vel
	_tossed = e.tossed
	_hold_time = e.hold_time
	_flight = e.hunt.flight
	_rooted = e.rooted
	_appearing = e.appearing
	_body_scale = e.body_scale
	_radius = e._radius
	_mass = e._mass
	_weight = e._weight
	_leaps = e._leaps
	_half = e._half
	_grid_w = e._grid_w


## The slots from .. to - 1. On any thread.
func run(from: int, to: int) -> void:
	var side := _grid_w
	for i in range(from, to):
		if _alive[i] == 0:
			cells[i] = -1
			continue
		var radius := _radius[i]
		if _tossed[i] != 0 or _hold_time[i] > 0.0 or _flight[i] > 0.0 or (_leaps[_etype[i]] == 1 and _vel[i].y != 0.0):
			_weight[i] = -1.0  # in the air on its own way: in nobody's
		else:
			_weight[i] = EnemyWorld.UNMOVABLE if _rooted[i] > 0.0 or _appearing[i] > 0.0 else _mass[i]
		if radius > max_radius:
			max_radius = radius
		if radius > EnemyWorld.BACK_WIDE:
			giants.append(i)
		if _body_scale[i] > 1.0 and _elite[i] == 0:
			widest = maxf(widest, radius)
		var p := _pos[i]
		cells[i] = clampi(floori((p.z + _half) / EnemyWorld.CELL), 0, side - 1) * side \
			+ clampi(floori((p.x + _half) / EnemyWorld.CELL), 0, side - 1)
