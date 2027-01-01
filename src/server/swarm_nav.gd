class_name SwarmNav
extends RefCounted
## Shared pathfinding for enemies: one path field per group of nearby players and kind of body, so a swarm
## costs one search, not one per enemy. EnemyWorld asks a field only while the straight way to the target is
## blocked (blocked()), and otherwise heads straight.
##
## A field is a square of one-metre cells round its players, built from the level's height map (the terrain
## and the box props on it): a breadth-first search from the players outwards gives every cell its number of
## steps to them. A walker goes up no more than EnemyWorld.STEP_UP (or its leap) and drops down any height;
## a big body also keeps clear of walls; a climber goes up anything but the tall walls it is quicker to walk
## round. Where nothing on foot reaches the players (a high platform), the field leads to the foot of it.
## Flyers need no field.
##
## The work is spread over ticks (BUDGET per enemy step, shared by all fields), and a field being rebuilt
## goes on serving its previous result until the new one is complete. A field is rebuilt when its players
## have moved, and dropped when nobody has asked it for a while.

## Cells on a side of a field, and metres per cell (two cells of the height map).
const SIZE := 96
const CELL := 1.0
const FINE := 2
## Players this close to each other, level with each other, share their fields.
const GROUP_RANGE := 10.0
const GROUP_HEIGHT := 2.0
## A field is rebuilt once one of its players has moved this far from where it was built.
const REBUILD_MOVE := 1.5
## Work units per enemy step, over all fields: one unit is one cell searched, two cells of heights read.
const BUDGET := 500
## Enemy steps a field nobody asks is kept for.
const KEEP_STEPS := 90
## The highest wall a climber's field leads over, and the highest it is simply walked up on the straight way.
const CLIMB_RISE := 6.0
const CLIMB_STRAIGHT := 4.0
## Bodies this wide keep one cell clear of walls, and this wide two.
const LARGE_RADIUS := 0.8
const HUGE_RADIUS := 1.6
## How far above the feet the height of the cell a walker is in is taken at most.
const SLACK := 0.35
## Kept off the height a walker goes up in the search: a ledge just at the limit is not relied on.
const MARGIN := 0.05
## Straight way: how often the height under it is read, metres; and beyond this distance nothing is checked.
const PROBE := 0.5
const RANGE := 45.0
## Where no way reaches the players, the field leads to open ground within this many cells of them; those
## cells count as this many steps further, so that any real way wins.
const FALLBACK_CELLS := 4
const FALLBACK_STEPS := 10000
## The height of a cell over a void (LevelGenerator.Layout.abyss): lower than anyone steps down to.
const VOID := -1000000.0


## The field of one group of players for one class of body.
class Field:
	extends RefCounted

	enum Phase { IDLE, HEIGHTS, WIDEN, SEARCH, FALLBACK }

	var rise := 0.0
	var widen := 0
	var used := 0
	## The result being served: the world cell of its corner, cell heights and steps to the goal (-1: none).
	var ready := false
	var ox := 0
	var oz := 0
	var height := PackedFloat32Array()
	var steps := PackedInt32Array()
	## Where the players stood when the served or pending build started.
	var goals := PackedVector3Array()
	var phase := Phase.IDLE
	var _ox := 0
	var _oz := 0
	var _height := PackedFloat32Array()
	var _wide := PackedFloat32Array()
	var _steps := PackedInt32Array()
	var _queue := PackedInt32Array()
	var _head := 0
	var _tail := 0
	var _row := 0
	var _passes := 0
	var _level: Level

	func _init(p_level: Level, p_rise: float, p_widen: int) -> void:
		_level = p_level
		rise = p_rise
		widen = p_widen

	## True if the served or pending build no longer matches the players.
	func stale(at: PackedVector3Array) -> bool:
		if goals.size() != at.size():
			return true
		for i in at.size():
			if goals[i].distance_squared_to(at[i]) > SwarmNav.REBUILD_MOVE * SwarmNav.REBUILD_MOVE:
				return true
		return false

	func start(at: PackedVector3Array) -> void:
		goals = at.duplicate()
		var centre := Vector3.ZERO
		for p in at:
			centre += p
		centre /= at.size()
		_ox = floori((centre.x + _level.outer_half) / SwarmNav.CELL) - SwarmNav.SIZE / 2
		_oz = floori((centre.z + _level.outer_half) / SwarmNav.CELL) - SwarmNav.SIZE / 2
		var n := SwarmNav.SIZE * SwarmNav.SIZE
		_height.resize(n)
		_steps.resize(n)
		_queue.resize(n)
		_row = 0
		phase = Phase.HEIGHTS

	## Works for about `budget` units; returns what it used.
	func work(budget: int) -> int:
		var used_units := 0
		while used_units < budget and phase != Phase.IDLE:
			match phase:
				Phase.HEIGHTS:
					_read_row()
					used_units += SwarmNav.SIZE / 2
					_row += 1
					if _row == SwarmNav.SIZE:
						_passes = 0
						_row = 0
						if widen > 0:
							_wide.resize(_height.size())
							phase = Phase.WIDEN
						else:
							_seed()
				Phase.WIDEN:
					_widen_row()
					used_units += SwarmNav.SIZE / 2
					_row += 1
					if _row == SwarmNav.SIZE:
						var t := _height
						_height = _wide
						_wide = t
						_row = 0
						_passes += 1
						if _passes == widen:
							_seed()
				Phase.SEARCH, Phase.FALLBACK:
					var done := _search(budget - used_units)
					used_units += maxi(done, 1)
					if _head == _tail:
						if phase == Phase.SEARCH and _seed_fallback():
							phase = Phase.FALLBACK
						else:
							_publish()
		return used_units

	## One row of cell heights: the highest of the height map cells in each.
	func _read_row() -> void:
		var side := _level._hsize
		var fz := (_oz + _row) * SwarmNav.FINE
		var out := _row * SwarmNav.SIZE
		if fz < 0 or fz + 1 >= side:
			for x in SwarmNav.SIZE:
				_height[out + x] = Level.WALL_HEIGHT * 8.0
			return
		var row := fz * side
		var heights := _level.heights
		var vault := _level.vault
		var vaulted := not vault.is_empty()
		var abyss := _level.layout.abyss
		var holed := abyss > -INF
		for x in SwarmNav.SIZE:
			var fx := (_ox + x) * SwarmNav.FINE
			if fx < 0 or fx + 1 >= side:
				_height[out + x] = Level.WALL_HEIGHT * 8.0
				continue
			var k := row + fx
			_height[out + x] = maxf(maxf(heights[k], heights[k + 1]), maxf(heights[k + side], heights[k + side + 1]))
			# A cell with any of the void in it is no way anywhere.
			if holed and minf(minf(heights[k], heights[k + 1]), minf(heights[k + side], heights[k + side + 1])) < abyss:
				_height[out + x] = SwarmNav.VOID
				continue
			# Where the ground meets the vault nobody goes, however high they climb.
			if vaulted and minf(minf(vault[k] - heights[k], vault[k + 1] - heights[k + 1]),
					minf(vault[k + side] - heights[k + side], vault[k + side + 1] - heights[k + side + 1])) < Level.PASSAGE:
				_height[out + x] = Level.WALL_HEIGHT * 8.0

	## A wide body takes a cell for as high as its highest neighbour, so it keeps off walls.
	func _widen_row() -> void:
		var z := _row
		var s := SwarmNav.SIZE
		var holed := _level.layout.has_abyss()
		for x in s:
			var k := z * s + x
			var h := _height[k]
			if x > 0:
				h = maxf(h, _height[k - 1])
			if x < s - 1:
				h = maxf(h, _height[k + 1])
			if z > 0:
				h = maxf(h, _height[k - s])
			if z < s - 1:
				h = maxf(h, _height[k + s])
			# And it keeps off the edge of a void.
			if holed and (_height[k] == SwarmNav.VOID or (x > 0 and _height[k - 1] == SwarmNav.VOID) \
					or (x < s - 1 and _height[k + 1] == SwarmNav.VOID) or (z > 0 and _height[k - s] == SwarmNav.VOID) \
					or (z < s - 1 and _height[k + s] == SwarmNav.VOID)):
				h = SwarmNav.VOID
			_wide[k] = h

	## The goal cells: those round each player that are level with their feet, else the player's own.
	func _seed() -> void:
		_steps.fill(-1)
		_head = 0
		_tail = 0
		var s := SwarmNav.SIZE
		var around := widen + 1
		for p in goals:
			var gx := floori((p.x + _level.outer_half) / SwarmNav.CELL) - _ox
			var gz := floori((p.z + _level.outer_half) / SwarmNav.CELL) - _oz
			if gx < 0 or gz < 0 or gx >= s or gz >= s:
				continue
			var floor_y := _level.height_at(p.x, p.z)
			# One in the air over a void: the ground level with their feet, if there is any round them.
			if floor_y < _level.layout.abyss:
				floor_y = p.y
			var found := false
			for dz in range(-around, around + 1):
				for dx in range(-around, around + 1):
					var x := gx + dx
					var z := gz + dz
					if x < 0 or z < 0 or x >= s or z >= s:
						continue
					var k := z * s + x
					if _steps[k] < 0 and absf(_height[k] - floor_y) <= 0.35:
						_steps[k] = maxi(absi(dx), absi(dz))
						found = true
			var own := gz * s + gx
			if not found and _steps[own] < 0 and _height[own] != SwarmNav.VOID:
				_steps[own] = 0
		# The search needs the seeds in order of their steps.
		for d in around + 1:
			for k in _steps.size():
				if _steps[k] == d:
					_queue[_tail] = k
					_tail += 1
		phase = Phase.SEARCH

	## Ground near a player that the search never reached, below where they stand.
	func _seed_fallback() -> bool:
		var s := SwarmNav.SIZE
		var reach := SwarmNav.FALLBACK_CELLS
		var added := false
		_head = 0
		_tail = 0
		for p in goals:
			var gx := floori((p.x + _level.outer_half) / SwarmNav.CELL) - _ox
			var gz := floori((p.z + _level.outer_half) / SwarmNav.CELL) - _oz
			var floor_y := _level.height_at(p.x, p.z)
			for d in range(1, reach + 1):
				for dz in range(-d, d + 1):
					for dx in range(-d, d + 1):
						var x := gx + dx
						var z := gz + dz
						if maxi(absi(dx), absi(dz)) != d or x < 0 or z < 0 or x >= s or z >= s:
							continue
						var k := z * s + x
						if _steps[k] < 0 and _height[k] < floor_y - 0.35 and _height[k] != SwarmNav.VOID:
							_steps[k] = SwarmNav.FALLBACK_STEPS + d
							_queue[_tail] = k
							_tail += 1
							added = true
		return added

	## Takes up to `limit` cells off the queue; a neighbour gets in if a body there can move to the cell.
	func _search(limit: int) -> int:
		var s := SwarmNav.SIZE
		var last := s - 1
		var done := 0
		while done < limit and _head < _tail:
			var k := _queue[_head]
			_head += 1
			done += 1
			var x := k % s
			var d := _steps[k] + 1
			# A little less than the body manages: the feet may be lower than the highest point of the cell.
			var low := _height[k] - rise + SwarmNav.MARGIN
			if x > 0 and _steps[k - 1] < 0 and _height[k - 1] >= low:
				_steps[k - 1] = d
				_queue[_tail] = k - 1
				_tail += 1
			if x < last and _steps[k + 1] < 0 and _height[k + 1] >= low:
				_steps[k + 1] = d
				_queue[_tail] = k + 1
				_tail += 1
			if k >= s and _steps[k - s] < 0 and _height[k - s] >= low:
				_steps[k - s] = d
				_queue[_tail] = k - s
				_tail += 1
			if k < s * last and _steps[k + s] < 0 and _height[k + s] >= low:
				_steps[k + s] = d
				_queue[_tail] = k + s
				_tail += 1
		return done

	func _publish() -> void:
		var h := height
		height = _height
		_height = h
		var t := steps
		steps = _steps
		_steps = t
		ox = _ox
		oz = _oz
		ready = true
		phase = Phase.IDLE

	## The way on from p (flat, unit length), or ZERO where the field has none: at the goal, outside the
	## square, or cut off from it. `climber` bodies may stand lower than their cell, on the way up.
	func direction(p: Vector3, climber: bool) -> Vector3:
		if not ready:
			return Vector3.ZERO
		var s := SwarmNav.SIZE
		var half := _level.outer_half
		var x := floori((p.x + half) / SwarmNav.CELL) - ox
		var z := floori((p.z + half) / SwarmNav.CELL) - oz
		if x < 1 or z < 1 or x >= s - 1 or z >= s - 1:
			return Vector3.ZERO
		var k := z * s + x
		var here := height[k]
		var mine := steps[k]
		# Standing below the cell (at the foot of a wall the cell takes in), or in a cell no way leads through
		# (too close to a wall for a wide body): first to the best cell beside it that it can walk to.
		var off := mine < 0 or (not climber and here > p.y + SLACK + rise + 0.05)
		if off:
			here = p.y
			mine = 0x7fffffff
		elif mine == 0:
			return Vector3.ZERO
		# A cell's height is the highest in it (and round it, for a wide body), so it may be well above the feet:
		# the next cell must not be out of reach of where the body really is.
		var top := (here if climber else minf(here, p.y + SLACK)) + rise + 0.05
		var best := -1
		var best_steps := mine
		# The four sides first; a side that is open also opens the diagonals past it.
		var west := steps[k - 1] >= 0 and height[k - 1] <= top
		var east := steps[k + 1] >= 0 and height[k + 1] <= top
		var north := steps[k - s] >= 0 and height[k - s] <= top
		var south := steps[k + s] >= 0 and height[k + s] <= top
		if west and steps[k - 1] < best_steps:
			best = k - 1
			best_steps = steps[best]
		if east and steps[k + 1] < best_steps:
			best = k + 1
			best_steps = steps[best]
		if north and steps[k - s] < best_steps:
			best = k - s
			best_steps = steps[best]
		if south and steps[k + s] < best_steps:
			best = k + s
			best_steps = steps[best]
		# Diagonals, only past two open sides: no cutting a corner.
		if west and north and _diagonal(k - s - 1, k - 1, k - s, best_steps, top):
			best = k - s - 1
			best_steps = steps[best]
		if east and north and _diagonal(k - s + 1, k + 1, k - s, best_steps, top):
			best = k - s + 1
			best_steps = steps[best]
		if west and south and _diagonal(k + s - 1, k - 1, k + s, best_steps, top):
			best = k + s - 1
			best_steps = steps[best]
		if east and south and _diagonal(k + s + 1, k + 1, k + s, best_steps, top):
			best = k + s + 1
		if best < 0:
			return Vector3.ZERO
		var to := Vector3((ox + posmod(best, s) + 0.5) * SwarmNav.CELL - half - p.x, 0.0,
			(oz + int(float(best) / s) + 0.5) * SwarmNav.CELL - half - p.z)
		return to.normalized()

	## True if the diagonal cell n, past the sides a and b, is nearer the goal than best_steps and in reach.
	func _diagonal(n: int, a: int, b: int, best_steps: int, top: float) -> bool:
		return steps[n] >= 0 and steps[n] < best_steps and height[n] <= top \
			and height[n] <= height[a] + rise + 0.05 and height[n] <= height[b] + rise + 0.05


var level: Level
## Per enemy type, the class of its fields (-1 for flyers), and per class how high it goes up in one step
## and how far it keeps from walls (cells).
var class_of := PackedInt32Array()
var _classes: Array = []  # [rise, widen]
var _fields: Dictionary = {}  # group leader peer * 16 + class -> Field
## Player peer -> the peer leading their group, and leader -> where the group's players stand.
var _leader: Dictionary = {}
var _groups: Dictionary = {}
var _step := 0
var _turn := 0


func _init(p_level: Level, defs: Array[EnemyDef]) -> void:
	level = p_level
	for def in defs:
		# Flyers need no field, but under a vault: there they go round the rock as walkers do.
		if def.fly_height > 0.0 and not level.has_vault():
			class_of.append(-1)
			continue
		var entry := [EnemyWorld.STEP_UP, 0] if def.fly_height > 0.0 else [rise_of(def), widen_of(def)]
		var c := _classes.find(entry)
		if c < 0:
			c = _classes.size()
			_classes.append(entry)
		class_of.append(c)


static func rise_of(def: EnemyDef) -> float:
	return CLIMB_RISE if def.climbs else maxf(EnemyWorld.STEP_UP, def.jump_height)


static func widen_of(def: EnemyDef) -> int:
	if def.climbs or def.radius < LARGE_RADIUS:
		return 0
	return 1 if def.radius < HUGE_RADIUS else 2


## Under a vault: true if rock lies between p and `to`, for a flyer (no matter how the ground steps under it).
func walled(p: Vector3, to: Vector3) -> bool:
	var flat := Vector2(to.x - p.x, to.z - p.z)
	var dist := flat.length()
	if dist < 1.0 or dist > RANGE:
		return false
	var n := ceili(dist / PROBE)
	for i in range(1, n):
		var t := float(i) / n
		if level.room(p.x + flat.x * t, p.z + flat.y * t) < Level.PASSAGE:
			return true
	return false


## True if a ground body cannot walk (or climb) straight from p to a player at `to`: a wall is in the way, or
## they stand higher than it can get.
func blocked(def: EnemyDef, p: Vector3, to: Vector3) -> bool:
	var flat := Vector2(to.x - p.x, to.z - p.z)
	var dist := flat.length()
	if dist < 1.0 or dist > RANGE:
		return false
	var rise := CLIMB_STRAIGHT if def.climbs else rise_of(def)
	if _probe(p, flat, dist, rise):
		return true
	if widen_of(def) == 0:
		return false
	# A wide body also needs room on both sides.
	var side := Vector2(-flat.y, flat.x) / dist * def.radius * 0.7
	var offset := Vector3(side.x, 0.0, side.y)
	return _probe(p + offset, flat, dist, rise) or _probe(p - offset, flat, dist, rise)


func _probe(p: Vector3, flat: Vector2, dist: float, rise: float) -> bool:
	var n := ceili(dist / PROBE)
	var dx := flat.x / n / Level.HCELL
	var dz := flat.y / n / Level.HCELL
	# Reads the height map itself: this runs over every enemy, many cells each.
	var heights := level.heights
	var vault := level.vault
	var vaulted := not vault.is_empty()
	var abyss := level.layout.abyss
	var side := level._hsize
	var x := (p.x + level.outer_half) / Level.HCELL
	var z := (p.z + level.outer_half) / Level.HCELL
	var y := p.y
	for k in n:
		x += dx
		z += dz
		if x < 0.0 or z < 0.0 or x >= side or z >= side:
			return true
		var k2 := int(z) * side + int(x)
		var h := heights[k2]
		# The rock of a vault is a wall however high the body climbs.
		if h - y > rise or h < abyss or (vaulted and vault[k2] - h < Level.PASSAGE):
			return true
		y = h
	return false


## Call once per enemy step, before direction(): groups the players and does this step's share of the
## searching. targets: [[peer, position], ...].
func step(targets: Array) -> void:
	_step += 1
	_leader.clear()
	_groups.clear()
	for t: Array in targets:
		var at: Vector3 = t[1]
		var lead: int = t[0]
		for other: int in _groups:
			var first: Vector3 = _groups[other][0]
			if Vector2(at.x - first.x, at.z - first.z).length() <= GROUP_RANGE and absf(at.y - first.y) <= GROUP_HEIGHT:
				lead = other
				break
		_leader[t[0]] = lead
		if not _groups.has(lead):
			_groups[lead] = PackedVector3Array()
		var list: PackedVector3Array = _groups[lead]
		list.append(at)
		_groups[lead] = list
	var due: Array[Field] = []
	for key: int in _fields.keys():
		var field: Field = _fields[key]
		var lead := key >> 4
		if _step - field.used > KEEP_STEPS or not _groups.has(lead):
			_fields.erase(key)
			continue
		if field.phase == Field.Phase.IDLE:
			if not field.stale(_groups[lead]):
				continue
			field.start(_groups[lead])
		due.append(field)
	# One field after another gets the whole budget, so that the first result comes soon.
	var budget := BUDGET
	for k in due.size():
		if budget <= 0:
			break
		var field := due[_turn % due.size()]
		budget -= field.work(budget)
		if field.phase == Field.Phase.IDLE:
			_turn += 1


## The height map has changed in this square of the world (x, z): the fields that reach it are built anew. Their last
## result serves until then.
func invalidate(area: Rect2) -> void:
	for field: Field in _fields.values():
		var corner := Vector2(field.ox, field.oz) if field.phase == Field.Phase.IDLE else Vector2(field._ox, field._oz)
		var square := Rect2(corner * CELL - Vector2.ONE * level.outer_half, Vector2.ONE * (SIZE * CELL))
		if square.intersects(area, true):
			field.goals = PackedVector3Array()
			field.phase = Field.Phase.IDLE


## The way on for an enemy of type `t` at p after the player `peer`, or ZERO if there is none (yet).
func direction(t: int, p: Vector3, peer: int) -> Vector3:
	ask(t, peer)
	return direction_now(t, p, peer)


## direction() of a field that is there already, on any thread. ask() has to follow on the main one, or it is dropped.
func direction_now(t: int, p: Vector3, peer: int) -> Vector3:
	var c := class_of[t]
	if c < 0 or not _leader.has(peer):
		return Vector3.ZERO
	var leader: int = _leader[peer]
	var field: Field = _fields.get(leader * 16 + c)
	return field.direction(p, float(_classes[c][0]) == CLIMB_RISE) if field else Vector3.ZERO


## Sees to it that there is a field for bodies of type t after `peer`, and that it is kept.
func ask(t: int, peer: int) -> void:
	var c := class_of[t]
	if c < 0 or not _leader.has(peer):
		return
	var key: int = _leader[peer] * 16 + c
	var field: Field = _fields.get(key)
	if field == null:
		field = Field.new(level, _classes[c][0], _classes[c][1])
		_fields[key] = field
	field.used = _step


## Fields being kept, and how many of them are still being built.
func field_count() -> int:
	return _fields.size()


func building_count() -> int:
	var n := 0
	for field: Field in _fields.values():
		if field.phase != Field.Phase.IDLE or not field.ready:
			n += 1
	return n
