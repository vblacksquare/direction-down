extends RefCounted
## The land of the Frozen Reach (PlanetDef.shape of planet_frozen_reach.gd): long wind-carved drifts over the raised land
## of the generator (`high` draws its shape), wide lakes of ice between walls that only a few passes go through, a frozen
## river that winds from lake to lake and ends at the boss's site, walls of ice and rock across the map, and the lake
## where the great chest of the ancients stands. Laid over the ground the generator made; what stands on it keeps its own
## ground.
##
## Pure: the server and every client run it with the same result. What the game, the chest and the client's view need
## to know of the land is put on the layout (META).

## Layout meta: {"chest": Vector2, "wind": Vector2, "lakes": [{"at": Vector2, "r": float, "y": float, "seed": int}],
## "walls": [{"a": Vector2, "b": Vector2, "h": float}], "river": PackedVector3Array (x, ice height, z, every RIVER_STEP
## metres along it)}; RIDGE: PackedFloat32Array, per terrain sample, how much a wall
## raised the ground there.
const META := "frozen_land"
const RIDGE := "frozen_ridge"

## A wall: its half width at the foot, metres, on the side the wind drops off, and how high it stands (give or take
## HEIGHT_JAG, over long waves). Into the wind its foot is wider, and snow is banked against it: this share of its
## height, running out this many metres from the crest.
const FOOT := 3.8
const FOOT_WIND := 5.6
const APRON := 0.34
const APRON_RUN := 13.0
const HEIGHT := Vector2(6.0, 9.0)
const HEIGHT_JAG := 0.34
## The share of the slope, from the foot, at which the crest is reached.
const CREST := 0.74
## How far a wall's face is pushed in and out, metres, and over what length: an even face on the ground's grid of
## metres reads as a row of teeth.
const WALL_ROUGH := 1.5
const WALL_ROUGH_LENGTH := 3.5
## Half the length of a pass through a bank or a wall, metres, from middle to the ends of the walls beside it.
const PASS_HALF := 11.5
## The drifts: from crest to crest and how high, metres. The wind climbs a long slope and drops off a short steep one.
const DUNE_EVERY := 46.0
const DUNE_HIGH := 4.2
const DUNE_LEE := 0.78
## The lake's ice lies this far under the ground round it.
const LAKE_DEPTH := 0.9
## A lake is laid where the ground varies by no more than this, metres; how steeply its shore climbs, metres per metre.
const LAKE_FLAT := 5.5
const LAKE_BANK := 0.4
## The frozen river: its half width, how deep it lies under the land it cuts, how steeply its banks climb (metres per
## metre, walked up), how fast its ice may fall along it, and the metres between its points.
## A piece whose ground the shaping has moved by more than this is taken out, metres.
const SUNK := 0.7
## How far the river or a lake may move the ground under a small piece before the piece goes, metres.
const STEP_MOST := 1.2
## The angles a lake's outline is worked out at, once, when the lake is laid.
const OUTLINE := 512
const RIVER_HALF := 7.0
const RIVER_DEEP := 2.4
const BANK_SLOPE := 0.45
## How deep the river's bed may lie under the land beside it and still have its banks brought down to it, metres.
const BANK_MOST := 22.0
## How steeply the ground may leave the level something keeps, metres per metre, and how far out that still holds.
const LEE_SLOPE := 0.6
const LEE_REACH := 24.0
## A disc over a square, in halves of its side.
const ROUND := 1.1
## How far the ground is bent aside, how long its bends are, how far round a crease is rounded off, and how high and
## long the drifts along a brow are, metres.
const WARP := 4.0
const WARP_LENGTH := 18.0
const SOFT_STEP := 2
const ROUND_OFF := 6.0
const BROW := 0.7
const BROW_LENGTH := 10.0
const SOFT_CUT := 0.45
const RIVER_FALL := 0.04
const RIVER_STEEP := 0.16
const RIVER_STEP := 6.0
## Over this many of its last points the river's ice comes up to the land: ending deep, its bed was a square-headed pit.
const RIVER_TAIL := 6
## The great chest's lake: its distance from the landing, metres, and the radius round the chest that stays clear.
const CHEST_FROM := Vector2(140.0, 180.0)
const CHEST_CLEAR := 13.0
## Nothing is walled this near the middle of the map.
const SPAWN_CLEAR := 52.0
## The grid the walls are checked on for closed pockets, metres, and what rise blocks a way (metres).
const CHECK := 2
const BLOCKS_AT := 1.2


## The shape of the raised land (LevelRelief "field"): long banks of it drawn out along one way, metres into it.
static func high(p: Vector2, _map_half: float, seed_value: int) -> float:
	var way := Vector2.from_angle(float(posmod(seed_value, 360)) / 360.0 * TAU)
	var at := Vector2(p.dot(way) / 1.9, p.dot(way.orthogonal()))
	return (LevelNoise.fbm(at.x + 900.0, at.y - 400.0, 120.0, 3, seed_value) - 0.5) * 210.0


## PlanetDef.shape.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], _rules: Dictionary, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x46525A4E
	var wind := Vector2.from_angle(rng.randf() * TAU)
	_stand_vistas(layout, pieces)
	# A lake lies where nothing big stands; what small stood there, or in the river's way, is cleared off it.
	var lakes := _lakes(rng, layout, _kept(layout, pieces, false))
	for lake: Dictionary in lakes:
		lake["y"] = layout.terrain_at(lake.at.x, lake.at.y) - LAKE_DEPTH
	var river := _river(rng, layout, lakes)
	_clear(layout, pieces, lakes, river)
	var lee := _leeway(layout, _held(layout, pieces))
	for lake: Dictionary in lakes:
		lake["y"] = _level(layout, lake, lee)
	var line := PackedVector2Array()
	for p in river:
		line.append(Vector2(p.x, p.z))
	river = _iced(layout, lakes, line)
	# A wall ends before what is there to be seen; what is small and lies where a wall will stand goes.
	var stand := _standing(layout, pieces)
	var rooms: Array[Rect2] = []
	for rect: Rect2 in stand:
		rooms.append(rect.grow(APRON_RUN * 0.5))
	var segments := _banks(rng, layout, lakes, river, rooms) + _walls(rng, layout, lakes, river, rooms)
	_clear_walls(layout, pieces, segments)
	var keep := _kept(layout, pieces, true)
	lee = _leeway(layout, _held(layout, pieces))

	var lake := _lake_mask(layout, lakes)
	var apron := PackedFloat32Array()
	var ridge := _raise(layout, segments, wind, run_seed, apron)
	var held: Array = [[layout.spawn_rect, 6.0, 14.0], [layout.target_rect, 8.0, 12.0]]
	for rect: Rect2 in stand:
		held.append([rect, 2.0, 8.0])
	var whole := _mask(layout, held)
	for k in ridge.size():
		ridge[k] *= 1.0 - whole[k]
	_open_pockets(layout, ridge)

	var was := layout.terrain.duplicate()
	var calm := _calm(layout, pieces)
	# Drifts on the open ground, ice flat in the lakes, the river cut into both, the walls over all.
	var dunes := _dunes(layout, wind, run_seed)
	# The drifts die down toward the ice.
	var bare_ground := layout.terrain
	var n := layout.samples()
	layout.terrain = _field(layout, n, func(j: int) -> PackedFloat32Array:
		var row := bare_ground.slice(j * n, (j + 1) * n)
		for i in n:
			var k := j * n + i
			row[i] += (dunes[k] + apron[k]) * (1.0 - keep[k]) * (1.0 - lake[k]) * (1.0 - calm[k])
		return row)
	_flood(layout, lakes, lee)
	var bare := _carve(layout, river, _leeway_round(layout, _held(layout, pieces)))
	_soften(layout, pieces, run_seed, lake, river)
	_hold(layout, lakes)
	_drop_moved(layout, pieces, was)
	_drop_bare(layout, pieces)
	for k in ridge.size():
		layout.terrain[k] += ridge[k]
	# No grass through the ice.
	for k in lake.size():
		if lake[k] >= 1.0:
			bare[k] = 1
	layout.set_meta(LevelGenerator.BARE, bare)

	var chest: Vector2 = lakes[0].at
	layout.set_meta(RIDGE, ridge)
	layout.set_meta(META, {"chest": chest, "wind": wind, "lakes": lakes, "walls": segments, "river": river})


## The generator lays its raised land and its pads with ruled edges, and a bank cut against what keeps its ground runs
## along its rect: in the snow each reads as a cut step. Clear of the ice (`lake`, `river`) and of what stands solid,
## the ground is bent a little aside and its creases are rounded off.
static func _soften(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], run_seed: int, lake: PackedFloat32Array,
		river: PackedVector3Array) -> void:
	var solid: Array = [[layout.spawn_rect, 6.0, 14.0], [layout.target_rect, 8.0, 12.0]]
	for rect: Rect2 in _standing(layout, pieces):
		solid.append([rect, 2.0, 8.0])
	for b: Array in layout.boxes:
		solid.append([Rect2(b[0] - b[3] * 0.5, b[2] - b[5] * 0.5, b[3], b[5]), 0.5, 5.0])
	for p in river:
		solid.append([Rect2(p.x - RIVER_HALF, p.z - RIVER_HALF, RIVER_HALF * 2.0, RIVER_HALF * 2.0), 0.0, 5.0])
	var hard := _mask(layout, solid)
	var n := layout.samples()
	var half := layout.outer_half()
	var ground := layout.terrain
	# The bent and rounded ground is worked out for every other metre and read between: a quarter of the work, and it is
	# smooth either way.
	var cn := (n - 1) / SOFT_STEP + 2
	var soft := _field(layout, cn, func(j: int) -> PackedFloat32Array:
		var row := PackedFloat32Array()
		row.resize(cn)
		for i in cn:
			var u := Vector2(i, j) * SOFT_STEP - Vector2(half, half)
			var x := i * SOFT_STEP + (LevelNoise.fbm(u.x, u.y, WARP_LENGTH, 2, run_seed + 81) - 0.5) * 2.0 * WARP
			var z := j * SOFT_STEP + (LevelNoise.fbm(u.x, u.y, WARP_LENGTH, 2, run_seed + 83) - 0.5) * 2.0 * WARP
			var here := _sample(ground, n, x, z)
			var mean := (here * 2.0 + _sample(ground, n, x - ROUND_OFF, z) + _sample(ground, n, x + ROUND_OFF, z)
				+ _sample(ground, n, x, z - ROUND_OFF) + _sample(ground, n, x, z + ROUND_OFF)) / 6.0
			# Drifts lie along a brow and in the foot of a bank, so neither runs as if ruled.
			var brow := minf(absf(here - mean) * 2.5, BROW)
			if brow > 0.05:
				mean += (LevelNoise.fbm(u.x, u.y, BROW_LENGTH, 2, run_seed + 85) - 0.5) * 4.0 * brow
			row[i] = mean
		return row)
	layout.terrain = _field(layout, n, func(j: int) -> PackedFloat32Array:
		var row := ground.slice(j * n, (j + 1) * n)
		var k := int(float(j) / SOFT_STEP) * cn
		var v := float(posmod(j, SOFT_STEP)) / SOFT_STEP
		for i in n:
			var at := j * n + i
			var free := (1.0 - hard[at]) * (1.0 - lake[at])
			if free <= 0.0:
				continue
			var c := k + int(float(i) / SOFT_STEP)
			var u := float(posmod(i, SOFT_STEP)) / SOFT_STEP
			var eased := lerpf(lerpf(soft[c], soft[c + 1], u), lerpf(soft[c + cn], soft[c + cn + 1], u), v)
			# Never far down: the snow and ice a brow draws along its edge stay where the model has them.
			row[i] = maxf(lerpf(row[i], eased, free), row[i] - SOFT_CUT)
		return row)


## The field of `n` by `n` samples read between its samples, clamped at its edges.
static func _sample(field: PackedFloat32Array, n: int, x: float, z: float) -> float:
	var i := clampi(int(x), 0, n - 2)
	var j := clampi(int(z), 0, n - 2)
	var u := clampf(x - i, 0.0, 1.0)
	var v := clampf(z - j, 0.0, 1.0)
	var k := j * n + i
	return lerpf(lerpf(field[k], field[k + 1], u), lerpf(field[k + n], field[k + n + 1], u), v)


# --- Where things are ----------------------------------------------------------------------------------------------

## The lakes: the first is the chest's, a long walk from the landing and away from the boss's site; the rest lie where
## there is room.
static func _lakes(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, keep: PackedFloat32Array) -> Array:
	var out := []
	var reach := layout.map_half() - 30.0
	var boss := layout.target_rect.get_center()
	var away := (-boss).angle() if boss.length() > 1.0 else rng.randf() * TAU
	# The best of many spots: nothing that keeps its own ground at its middle, as little as may be on its ice, and
	# ground that is level enough.
	var best := Vector2.ZERO
	var best_r := 0.0
	var least := INF
	for t in 200:
		var at := Vector2.from_angle(away + rng.randf_range(-1.9, 1.9)) * rng.randf_range(CHEST_FROM.x, CHEST_FROM.y)
		var r := rng.randf_range(38.0, 46.0)
		if absf(at.x) >= reach or absf(at.y) >= reach or at.distance_to(boss) <= r + 45.0:
			continue
		var cost := (0.0 if _free(layout, keep, at) else 10.0) + _taken(layout, keep, at, r) * 4.0 \
			+ maxf(_spread(layout, at, r) - LAKE_FLAT, 0.0) * 0.2
		if cost < least:
			least = cost
			best = at
			best_r = r
	if least == INF:
		# Never met: the far side from the boss's site is always inside the map.
		best = (Vector2.from_angle(away) * CHEST_FROM.x).clamp(Vector2(-reach, -reach), Vector2(reach, reach))
		best_r = 40.0
	out.append(_lake(best, best_r, rng.randi() % 100000))
	var want := rng.randi_range(3, 4)
	var spots := []  # [cost, order, at, r]
	for t in 600:
		var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var r := rng.randf_range(30.0, 52.0)
		if at.length() < r + SPAWN_CLEAR or at.distance_to(boss) < r + 36.0:
			continue
		var cost := _taken(layout, keep, at, r) * 4.0 + maxf(_spread(layout, at, r) - LAKE_FLAT, 0.0) * 0.2
		if cost < 2.2:
			spots.append([cost, t, at, r])
	# The clearest first; the order they were tried in settles a tie.
	spots.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	for spot: Array in spots:
		if out.size() > want:
			break
		var at: Vector2 = spot[2]
		var r: float = spot[3]
		if out.any(func(o: Dictionary) -> bool: return at.distance_to(o.at) < r + float(o.r) + 30.0):
			continue
		out.append(_lake(at, r, rng.randi() % 100000))
	return out


static func _lake(at: Vector2, r: float, seed_value: int) -> Dictionary:
	var outline := PackedFloat32Array()
	outline.resize(OUTLINE + 1)
	for k in OUTLINE + 1:
		var on := Vector2.from_angle(TAU * k / OUTLINE) * 1.7
		outline[k] = 0.82 + 0.36 * LevelNoise.fbm(on.x + 4.0, on.y + 4.0, 1.0, 2, seed_value)
	return {"at": at, "r": r, "seed": seed_value, "outline": outline}


## The height a lake's ice may stand at: LAKE_DEPTH under the ground in its middle, and lower where something that
## keeps its ground stands low by its shore, so that the ice nowhere hangs over the land.
static func _level(layout: LevelGenerator.Layout, lake: Dictionary, lee: PackedFloat32Array) -> float:
	var n := layout.samples()
	var half := layout.outer_half()
	var at: Vector2 = lake.at
	var r: float = lake.r
	var out: float = lake.y
	var reach := r * 1.2 + 4.0
	for j in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
		for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
			var k := j * n + i
			if lee[k] == INF or layout.terrain[k] >= out:
				continue
			var away := Vector2(-half + i, -half + j) - at
			if away.length() < r * shore(lake, away.angle()) + 3.0:
				out = minf(out, layout.terrain[k] + 0.3 + lee[k])
	return out


## The share of a disc of radius `r` round `at` that keeps its own ground.
static func _taken(layout: LevelGenerator.Layout, keep: PackedFloat32Array, at: Vector2, r: float) -> float:
	var n := layout.samples()
	var half := layout.outer_half()
	var sum := 0.0
	for k in 16:
		for share: float in [0.3, 0.55, 0.8]:
			var p := at + Vector2.from_angle(TAU * k / 16.0) * r * share
			sum += keep[clampi(roundi(p.y + half), 0, n - 1) * n + clampi(roundi(p.x + half), 0, n - 1)]
	return sum / 48.0


## How much the ground varies over a disc of radius `r` round `at`, metres.
static func _spread(layout: LevelGenerator.Layout, at: Vector2, r: float) -> float:
	var lo := INF
	var hi := -INF
	for k in 12:
		for share: float in [0.35, 0.7, 1.0]:
			var p := at + Vector2.from_angle(TAU * k / 12.0) * r * share
			var y := layout.terrain_at(p.x, p.y)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return hi - lo


## Whether nothing that keeps its own ground comes near a chest standing at `at`.
static func _free(layout: LevelGenerator.Layout, keep: PackedFloat32Array, at: Vector2) -> bool:
	var n := layout.samples()
	var half := layout.outer_half()
	var reach := int(CHEST_CLEAR)
	for dz in range(-reach, reach + 1, 2):
		for dx in range(-reach, reach + 1, 2):
			if keep[roundi(at.y + dz + half) * n + roundi(at.x + dx + half)] > 0.0:
				return false
	return true


## Banks of black rock round the lakes: a ring broken by passes, and on all but the chest's by one broad gap besides.
static func _banks(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array,
		river: PackedVector3Array, rooms: Array[Rect2]) -> Array:
	var out := []
	for k in lakes.size():
		var lake: Dictionary = lakes[k]
		var at: Vector2 = lake.at
		var ring := float(lake.r) + 11.0
		var passes := 3 if k == 0 else rng.randi_range(3, 4)
		var first := rng.randf() * TAU
		if k == 0:
			# One way in looks toward the landing.
			first = (-at).angle()
		var gaps: Array[Vector2] = []  # (middle, half) in radians
		for p in passes:
			gaps.append(Vector2(first + TAU * p / passes + rng.randf_range(-0.25, 0.25) * (0.0 if p == 0 else 1.0),
				PASS_HALF / ring))
		if k > 0:
			gaps.append(Vector2(rng.randf() * TAU, rng.randf_range(0.5, 0.95)))
		var steps := int(TAU * ring / 7.0)
		var high := rng.randf_range(HEIGHT.x, HEIGHT.y)
		var before := Vector2.ZERO
		var open := true
		for s in steps + 1:
			var a := TAU * s / steps
			var wobble := (LevelNoise.value(a * 5.0, 0.5 + k * 7.0, int(lake.seed)) - 0.5) * 9.0
			var point := at + Vector2.from_angle(a) * (ring + wobble)
			var inside := gaps.any(func(g: Vector2) -> bool: return absf(angle_difference(a, g.x)) < g.y) \
				or _near_river(river, point, RIVER_HALF + 6.0)
			if not inside and not open:
				out.append({"a": before, "b": point, "h": high})
			open = inside or point.length() < SPAWN_CLEAR \
				or layout.target_rect.grow(20.0).has_point(point) \
				or rooms.any(func(r: Rect2) -> bool: return r.has_point(point))
			before = point
	return out


## Long walls from one side of the map to the other, meandering, with a pass every so often. They end where they meet
## a lake's banks.
static func _walls(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array,
		river: PackedVector3Array, rooms: Array[Rect2]) -> Array:
	var out := []
	var reach := layout.map_half() + 20.0
	var base := rng.randf() * PI
	var off := [-155.0, -62.0, 55.0, 158.0]
	for w in off.size():
		var along := Vector2.from_angle(base + rng.randf_range(-0.25, 0.25) + (PI * 0.5 if w % 2 == 1 else 0.0))
		var across := along.orthogonal()
		var shift := float(off[w]) + rng.randf_range(-22.0, 22.0)
		var high := rng.randf_range(HEIGHT.x, HEIGHT.y)
		var next_gap := rng.randf_range(20.0, 60.0)
		var before := Vector2.ZERO
		var open := true
		var t := -reach
		while t <= reach:
			var wander := (LevelNoise.fbm(t, w * 311.0, 130.0, 2, int(rng.seed & 0xFFFF)) - 0.5) * 110.0
			var point := along * t + across * (shift + wander)
			var run := t + reach
			var in_pass := run > next_gap and run < next_gap + PASS_HALF * 2.0
			if run >= next_gap + PASS_HALF * 2.0:
				next_gap += rng.randf_range(78.0, 122.0)
			var blocked := in_pass or point.length() < SPAWN_CLEAR + 8.0 \
				or layout.target_rect.grow(24.0).has_point(point) or absf(point.x) > reach or absf(point.y) > reach \
				or lakes.any(func(l: Dictionary) -> bool: return point.distance_to(l.at) < float(l.r) + 24.0) \
				or _near_river(river, point, RIVER_HALF + 7.0) \
				or rooms.any(func(r: Rect2) -> bool: return r.has_point(point))
			if not blocked and not open:
				out.append({"a": before, "b": point, "h": high})
			open = blocked
			before = point
			t += 7.0
	return out


# --- The river ----------------------------------------------------------------------------------------------------

## The frozen river: from the edge of the map through the lakes, one after the other, to the boss's site. Its points are
## (x, the height of its ice, z); it bends round the landing and never runs through the boss's site.
static func _river(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array) -> PackedVector3Array:
	var reach := layout.map_half() + 25.0
	var chest: Vector2 = lakes[0].at
	var marks: Array[Vector2] = [chest * (reach / maxf(maxf(absf(chest.x), absf(chest.y)), 1.0))]
	var left := lakes.duplicate()
	var at := chest
	marks.append(chest)
	left.remove_at(0)
	while not left.is_empty():
		var best := 0
		for k in range(1, left.size()):
			if at.distance_to(left[k].at) < at.distance_to(left[best].at):
				best = k
		at = left[best].at
		marks.append(at)
		left.remove_at(best)
	var site := layout.target_rect.get_center()
	marks.append(site + (at - site).normalized() * (layout.target_rect.size.x * 0.5 + 12.0))

	var line := PackedVector2Array([marks[0]])
	var seed_x := rng.randi() & 0xFFFF
	for m in range(1, marks.size()):
		var from := marks[m - 1]
		var to := marks[m]
		var side := (to - from).orthogonal().normalized()
		var steps := maxi(roundi(from.distance_to(to) / RIVER_STEP), 1)
		for s in range(1, steps + 1):
			var t := float(s) / steps
			var p := from.lerp(to, t)
			p += side * (LevelNoise.fbm(p.x, p.y, 60.0, 2, seed_x) - 0.5) * 70.0 * sin(t * PI)
			# Round the landing, not over it.
			if p.length() < SPAWN_CLEAR + 14.0:
				p = (p if p.length() > 1.0 else side).normalized() * (SPAWN_CLEAR + 14.0)
			if layout.target_rect.grow(RIVER_HALF + 6.0).has_point(p):
				p = site + (p - site).normalized() * (layout.target_rect.size.x * 0.75 + RIVER_HALF + 6.0)
			line.append(p.clamp(Vector2(-reach, -reach), Vector2(reach, reach)))
	return _iced(layout, lakes, line)


## The height of the ice along the line: under the land it crosses, level in the lakes, falling slowly in between.
static func _iced(layout: LevelGenerator.Layout, lakes: Array, line: PackedVector2Array) -> PackedVector3Array:
	var n := line.size()
	var height := PackedFloat32Array()
	height.resize(n)
	var fixed := PackedByteArray()
	fixed.resize(n)
	for k in n:
		var p := line[k]
		var side := (line[mini(k + 1, n - 1)] - line[maxi(k - 1, 0)]).normalized().orthogonal() * RIVER_HALF
		height[k] = minf(layout.terrain_at(p.x, p.y), minf(layout.terrain_at(p.x + side.x, p.y + side.y),
			layout.terrain_at(p.x - side.x, p.y - side.y))) - RIVER_DEEP
		for lake: Dictionary in lakes:
			if p.distance_to(lake.at) < float(lake.r) * shore(lake, (p - (lake.at as Vector2)).angle()) + RIVER_STEP + 3.0:
				height[k] = lake.y
				fixed[k] = 1
	var most := RIVER_FALL * RIVER_STEP
	for k in range(1, n):
		if fixed[k] == 0:
			height[k] = minf(height[k], height[k - 1] + most)
	for k in range(n - 2, -1, -1):
		if fixed[k] == 0:
			height[k] = minf(height[k], height[k + 1] + most)
	# Out of a high lake it comes down no steeper than a walker can climb back.
	var steep := RIVER_STEEP * RIVER_STEP
	for k in range(1, n):
		if fixed[k] == 0:
			height[k] = maxf(height[k], height[k - 1] - steep)
	for k in range(n - 2, -1, -1):
		if fixed[k] == 0:
			height[k] = maxf(height[k], height[k + 1] - steep)
	for k in range(maxi(n - RIVER_TAIL, 0), n):
		if fixed[k] == 0:
			var up := smoothstep(float(n - 1 - RIVER_TAIL), float(n - 1), float(k))
			height[k] = lerpf(height[k], maxf(layout.terrain_at(line[k].x, line[k].y) - 0.1, height[k]), up)
	var out := PackedVector3Array()
	for k in n:
		out.append(Vector3(line[k].x, height[k], line[k].y))
	return out


static func _near_river(river: PackedVector3Array, p: Vector2, within: float) -> bool:
	for k in range(1, river.size()):
		var a := Vector2(river[k - 1].x, river[k - 1].z)
		var b := Vector2(river[k].x, river[k].z)
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < within:
			return true
	return false


## Cuts the river's bed into the ground: flat under its ice, its banks climbing at BANK_SLOPE, and falling away at it
## where the land lay lower than the ice. What stands there keeps its ground. Returns the samples of its ice, 1 on it.
static func _carve(layout: LevelGenerator.Layout, river: PackedVector3Array, lee: PackedFloat32Array) -> PackedByteArray:
	var n := layout.samples()
	var half := layout.outer_half()
	var reach := RIVER_HALF + BANK_MOST / BANK_SLOPE
	var near := _by_row(n, half, range(1, river.size()), func(k: int) -> Vector2:
		return Vector2(minf(river[k - 1].z, river[k].z) - reach, maxf(river[k - 1].z, river[k].z) + reach))
	var was := layout.terrain
	var ice_rows := []
	ice_rows.resize(n)
	layout.terrain = _field(layout, n, func(row: int) -> PackedFloat32Array:
		var out := was.slice(row * n, (row + 1) * n)
		var bed := PackedFloat32Array()
		bed.resize(n)
		bed.fill(INF)
		var fill := PackedFloat32Array()
		fill.resize(n)
		fill.fill(-INF)
		var ice := PackedByteArray()
		ice.resize(n)
		var z := -half + row
		for k: int in near[row]:
			var a := Vector2(river[k - 1].x, river[k - 1].z)
			var b := Vector2(river[k].x, river[k].z)
			var way := b - a
			var len2 := maxf(way.length_squared(), 0.001)
			for i in range(maxi(floori(minf(a.x, b.x) - reach + half), 0), mini(ceili(maxf(a.x, b.x) + reach + half), n - 1) + 1):
				var p := Vector2(-half + i, z)
				var u := clampf((p - a).dot(way) / len2, 0.0, 1.0)
				var d := p.distance_to(a + way * u)
				if d >= reach:
					continue
				var level := lerpf(river[k - 1].y, river[k].y, u)
				var past := maxf(d - RIVER_HALF, 0.0) * BANK_SLOPE
				bed[i] = minf(bed[i], level + past)
				fill[i] = maxf(fill[i], level - past)
				if d <= RIVER_HALF:
					ice[i] = 1
		for i in n:
			if ice[i] == 1 or bed[i] < out[i]:
				out[i] = maxf(bed[i], out[i] - lee[row * n + i])
			elif fill[i] > out[i]:
				out[i] = minf(minf(fill[i], bed[i]), out[i] + lee[row * n + i])
		ice_rows[row] = ice
		return out)
	var all := PackedByteArray()
	for ice: PackedByteArray in ice_rows:
		all.append_array(ice)
	return all


# --- Fields ------------------------------------------------------------------------------------------------------

## Per terrain sample, 0 to 1: how much the ground there must stay as it is, round everything that stands on it.
static func _kept(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], small: bool) -> PackedFloat32Array:
	return _mask(layout, _held(layout, pieces, small))


## What keeps its ground: [rect, full out to, then fading over], metres.
static func _held(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], small: bool = true) -> Array:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rects: Array = [[layout.spawn_rect, 6.0, 14.0], [layout.target_rect, 8.0, 12.0]]
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not by_id.has(pl.id) or not pl.props:
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if not small and _is_small(piece):
			continue
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		var rect := Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size)
		if piece.is_structure() or piece.is_mega() or (piece.size.x > 1 and not piece.boxes.is_empty()):
			rects.append([rect, 2.0, 8.0])
		elif not piece.boxes.is_empty():
			rects.append([rect.grow(-3.0), 1.0, 3.0])
	return rects


## Per terrain sample, how far the ground may be moved from where it is, metres: nothing where something keeps it, more
## the further off, INF well clear of everything. Lakes and the river cut their banks within it, so that no step is left.
static func _leeway(layout: LevelGenerator.Layout, rects: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var rows := _by_row(n, half, range(rects.size()), func(k: int) -> Vector2:
		var r: Rect2 = rects[k][0]
		var far := float(rects[k][1]) + LEE_REACH
		return Vector2(r.position.y - far, r.end.y + far))
	return _field(layout, n, func(j: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n)
		out.fill(INF)
		var z := -half + j
		for k: int in rows[j]:
			var r: Rect2 = rects[k][0]
			var near: float = rects[k][1]
			var far := near + LEE_REACH
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			for i in range(maxi(floori(r.position.x - far + half), 0), mini(ceili(r.end.x + far + half), n - 1) + 1):
				if out[i] <= 0.0:
					continue
				var x := -half + i
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var d := dx * dx + dz * dz
				if d < far * far:
					out[i] = minf(out[i], maxf(sqrt(d) - near, 0.0) * LEE_SLOPE)
		return out)


## Round the pieces that shape the land themselves (more than a block of drift, ridge or bluff), 0 to 1: the drifts laid
## over the whole map stay off them, or their crests would be buried to a line. Off loose rocks too: a drift cut away
## over the few metres a rock keeps would leave a square pit round it.
static func _calm(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> PackedFloat32Array:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rects: Array = []
	for pl: Dictionary in layout.placements:
		# The composed scenes too, small as they are: they are there to be seen.
		if pl.kind != "piece" or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if _is_small(piece) and piece.boxes.is_empty() and not piece.has_tag("scene"):
			continue
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		rects.append([Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size), 0.0, 7.0])
	return _mask(layout, rects)


## The leeway of the river: what keeps its ground is taken for a disc over it, or a capsule over a long one. Measured
## from the rect itself, the banks cut against it stood as straight walls in a square pit.
static func _leeway_round(layout: LevelGenerator.Layout, rects: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var rows := _by_row(n, half, range(rects.size()), func(k: int) -> Vector2:
		var box: Rect2 = (rects[k][0] as Rect2).grow(float(rects[k][1]) + LEE_REACH + (rects[k][0] as Rect2).size.length())
		return Vector2(box.position.y, box.end.y))
	return _field(layout, n, func(j: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n)
		out.fill(INF)
		var z := -half + j
		for k: int in rows[j]:
			var r: Rect2 = rects[k][0]
			var near: float = rects[k][1]
			var core := minf(r.size.x, r.size.y) * 0.5
			var mid := r.get_center()
			var inner := r.size * 0.5 - Vector2(core, core)
			var far := near + LEE_REACH + core * ROUND
			var dz := maxf(absf(z - mid.y) - inner.y, 0.0)
			if dz >= far:
				continue
			for i in range(maxi(floori(mid.x - inner.x - far + half), 0), mini(ceili(mid.x + inner.x + far + half), n - 1) + 1):
				var dx := maxf(absf(-half + i - mid.x) - inner.x, 0.0)
				out[i] = minf(out[i], maxf(sqrt(dx * dx + dz * dz) - core * ROUND - near, 0.0) * LEE_SLOPE)
		return out)


## Per terrain sample the most of what each of `rects` says there: [rect, full out to, then fading over], metres.
static func _mask(layout: LevelGenerator.Layout, rects: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var rows := _by_row(n, half, range(rects.size()), func(k: int) -> Vector2:
		var r: Rect2 = rects[k][0]
		var far := float(rects[k][1]) + float(rects[k][2])
		return Vector2(r.position.y - far, r.end.y + far))
	return _field(layout, n, func(j: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n)
		var z := -half + j
		for k: int in rows[j]:
			var r: Rect2 = rects[k][0]
			var near: float = rects[k][1]
			var far: float = near + float(rects[k][2])
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			for i in range(maxi(floori(r.position.x - far + half), 0), mini(ceili(r.end.x + far + half), n - 1) + 1):
				if out[i] >= 1.0:
					continue
				var x := -half + i
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var d := dx * dx + dz * dz
				if d < far * far:
					out[i] = maxf(out[i], 1.0 - LevelNoise.smooth(near, far, sqrt(d)))
		return out)


## One value per terrain sample, made a row at a time on the worker threads: `row_of(j)` returns the `n` values of row
## j, and must write nothing that another row reads, so the field is the same however many threads there are. A level
## made ahead while a match goes on keeps to the calling thread, or the match would stutter.
static func _field(layout: LevelGenerator.Layout, n: int, row_of: Callable) -> PackedFloat32Array:
	var rows := []
	rows.resize(n)
	LevelTerrain.each(n, func(j: int) -> void: rows[j] = row_of.call(j), layout.parallel)
	var out := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		out.append_array(row)
	return out


## For each of the `n` rows of samples, those of `things` whose span(thing) -> (from, to) in z takes it in.
static func _by_row(n: int, half: float, things: Array, span: Callable) -> Array:
	var rows := []
	rows.resize(n)
	for j in n:
		rows[j] = []
	for thing: int in things:
		var z: Vector2 = span.call(thing)
		for j in range(maxi(floori(z.x + half), 0), mini(ceili(z.y + half), n - 1) + 1):
			(rows[j] as Array).append(thing)
	return rows


static func _is_small(piece: LevelPieceDef) -> bool:
	return piece.size == Vector2i.ONE and not piece.is_structure()


## The generator leaves out the model of a vista where the ground round its rocks steps too much. It is what one looks
## toward, so it stands here all the same, sunk to the lowest ground under its rocks.
static func _stand_vistas(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> void:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or pl.props or not by_id.has(pl.id) or not by_id[pl.id].has_tag(LevelPieceDef.TAG_VISTA):
			continue
		var boxes: Array = (by_id[pl.id] as LevelPieceDef).rotated_boxes(pl.rot)
		var low := INF
		for b: Array in boxes:
			for dx: float in [-0.5, 0.0, 0.5]:
				for dz: float in [-0.5, 0.0, 0.5]:
					low = minf(low, layout.terrain_at(pl.center.x + b[0] + b[3] * dx, pl.center.z + b[2] + b[5] * dz))
		pl.props = true
		pl.lift = low
		for b: Array in boxes:
			if b.size() < 7 or bool(b[6]):
				layout.boxes.append([pl.center.x + b[0], b[1] + low, pl.center.z + b[2], b[3], b[4], b[5]])


## Takes the small pieces that stood where ice now lies out of the level, and those on a bank: the ground they would
## keep there would stand as a square step over the river or the lake.
static func _clear(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], lakes: Array,
		river: PackedVector3Array) -> void:
	_remove(layout, pieces, func(piece: LevelPieceDef, rect: Rect2) -> bool:
		if not _is_small(piece):
			return false
		var c := rect.get_center()
		var y := layout.terrain_at(c.x, c.y)
		for lake: Dictionary in lakes:
			var d := c.distance_to(lake.at) - float(lake.r) * shore(lake, (c - (lake.at as Vector2)).angle())
			# What it keeps reaches some metres out from its middle, nearer the water than the middle is.
			if d < 4.0 or absf(y - float(lake.y)) - maxf(d - 6.0, 0.0) * LAKE_BANK > STEP_MOST:
				return true
		var reach := RIVER_HALF + BANK_MOST / BANK_SLOPE
		for k in range(1, river.size()):
			if absf(river[k].x - c.x) > reach + RIVER_STEP * 2.0 or absf(river[k].z - c.y) > reach + RIVER_STEP * 2.0:
				continue
			var a := Vector2(river[k - 1].x, river[k - 1].z)
			var b := Vector2(river[k].x, river[k].z)
			var on := Geometry2D.get_closest_point_to_segment(c, a, b)
			var d := on.distance_to(c)
			if d < RIVER_HALF + 4.0:
				return true
			var u := a.distance_to(on) / maxf(a.distance_to(b), 0.001)
			if y - lerpf(river[k - 1].y, river[k].y, u) - maxf(d - RIVER_HALF - 5.0, 0.0) * BANK_SLOPE > STEP_MOST:
				return true
		return false)


## Takes the small pieces out from where the walls will stand: a wall cut away round one would end square.
static func _clear_walls(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], segments: Array) -> void:
	_remove(layout, pieces, func(piece: LevelPieceDef, rect: Rect2) -> bool:
		if not _is_small(piece):
			return false
		var c := rect.get_center()
		return segments.any(func(s: Dictionary) -> bool:
			return Geometry2D.get_closest_point_to_segment(c, s.a, s.b).distance_to(c) < FOOT_WIND + 4.0))


## Where stands what is there to be seen from far off: the structures, the giants and the vistas.
static func _standing(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> Array[Rect2]:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var out: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not by_id.has(pl.id) or not pl.props:
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if piece.is_structure() or piece.is_mega() or piece.has_tag(LevelPieceDef.TAG_VISTA) or piece.id.begins_with("fr_spire_"):
			var size := Vector2(pl.size) * LevelPieceDef.BLOCK
			out.append(Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size))
	return out


## Takes out what the level left without its solid part: its decor would still be drawn, the snow and the icicles of
## stone that is not there, at the height it was to stand at.
static func _drop_bare(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> void:
	var ids := {}
	for piece in pieces:
		ids[piece.id] = true
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and not pl.props and ids.has(pl.id):
			pl.id = ""


## Takes out whatever the lakes, the river and the drifts have moved the ground from (`was`: the ground before them):
## cut from under it, its model would hang in the air; heaped over what is only drawn, a crest would show as a line.
static func _drop_moved(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], was: PackedFloat32Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	_remove(layout, pieces, func(piece: LevelPieceDef, rect: Rect2) -> bool:
		if piece.is_structure():
			return false
		var inner := rect.grow(-2.0)
		var buried := piece.boxes.is_empty() and piece.tags.is_empty()
		for j in range(maxi(floori(inner.position.y + half), 0), mini(ceili(inner.end.y + half), n - 1) + 1, 2):
			for i in range(maxi(floori(inner.position.x + half), 0), mini(ceili(inner.end.x + half), n - 1) + 1, 2):
				var k := j * n + i
				var fell := was[k] - layout.terrain[k]
				if fell > SUNK or (buried and -fell > SUNK * 1.5):
					return true
		return false)


## Takes every piece `goes` says so of out of the level: its model and its boxes. Its placement is left without an id:
## with only `props` off (some already are, before the land is shaped) the level would still draw the piece's decor.
static func _remove(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], goes: Callable) -> void:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var gone := {}  # block -> true
	# The blocks of the level's own grid: counted from the middle of the map they lie half a block off it, and the
	# boxes of the pieces beside what went were lost with it.
	var half := layout.outer_half()
	var of_block := func(x: float, z: float) -> Vector2i:
		return Vector2i(floori((x + half) / LevelPieceDef.BLOCK), floori((z + half) / LevelPieceDef.BLOCK))
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not by_id.has(pl.id):
			continue
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		var rect := Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size)
		if goes.call(by_id[pl.id], rect):
			pl.props = false
			pl.id = ""
			var from: Vector2i = of_block.call(rect.position.x + 1.0, rect.position.y + 1.0)
			var to: Vector2i = of_block.call(rect.end.x - 1.0, rect.end.y - 1.0)
			for j in range(from.y, to.y + 1):
				for i in range(from.x, to.x + 1):
					gone[Vector2i(i, j)] = true
	var left := layout.boxes.filter(func(b: Array) -> bool: return not gone.has(of_block.call(b[0], b[2])))
	layout.boxes.assign(left)


## How high each wall raises the ground: steep enough that nobody walks up it, with a narrow level crest (a sharp one
## shows the metres of the ground's grid as teeth). `apron` is given the long rise of snow on each wall's windward side.
static func _raise(layout: LevelGenerator.Layout, segments: Array, wind: Vector2, run_seed: int,
		apron: PackedFloat32Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var near := _by_row(n, half, range(segments.size()), func(k: int) -> Vector2:
		var seg: Dictionary = segments[k]
		return Vector2(minf(seg.a.y, seg.b.y) - APRON_RUN, maxf(seg.a.y, seg.b.y) + APRON_RUN))
	var aprons := []
	aprons.resize(n)
	var out := _field(layout, n, func(j: int) -> PackedFloat32Array:
		var row := PackedFloat32Array()
		row.resize(n)
		var snow := PackedFloat32Array()
		snow.resize(n)
		var jag := PackedFloat32Array()  # the jaggedness at each sample, made once; 0 until then
		jag.resize(n)
		var z := -half + j
		for s: int in near[j]:
			var seg: Dictionary = segments[s]
			var a: Vector2 = seg.a
			var b: Vector2 = seg.b
			var way := b - a
			var len2 := maxf(way.length_squared(), 0.001)
			var high: float = seg.h
			var lee := way.normalized().orthogonal()
			if lee.dot(wind) < 0.0:
				lee = -lee
			for i in range(maxi(floori(minf(a.x, b.x) - APRON_RUN + half), 0),
					mini(ceili(maxf(a.x, b.x) + APRON_RUN + half), n - 1) + 1):
				var x := -half + i
				var p := Vector2(x, z)
				var u := clampf((p - a).dot(way) / len2, 0.0, 1.0)
				var from := p - (a + way * u)
				var d := from.length()
				if d >= APRON_RUN:
					continue
				var into := from.dot(lee) < 0.0
				if into:
					var t := 1.0 - d / APRON_RUN
					snow[i] = maxf(snow[i], high * APRON * t * t * t)
				var foot := FOOT_WIND if into else FOOT
				if d >= foot:
					continue
				if jag[i] == 0.0:
					jag[i] = 1.0 + (LevelNoise.fbm(x, z, 38.0, 2, run_seed + 61) - 0.5) * 2.0 * HEIGHT_JAG
				d = maxf(d + (LevelNoise.value(x / WALL_ROUGH_LENGTH, z / WALL_ROUGH_LENGTH, run_seed + 63) - 0.5) * WALL_ROUGH, 0.0)
				var rise := clampf((1.0 - d / foot) / CREST, 0.0, 1.0)
				# A ledge part of the way up, where snow lies: here and there, or it would run as ruled as the foot.
				var ledge := minf(rise, 0.42) + maxf(rise - 0.58, 0.0) * 0.58 / 0.42
				rise = lerpf(rise, ledge, LevelNoise.smooth(0.45, 0.7, LevelNoise.value(x / 12.0, z / 12.0, run_seed + 65)))
				row[i] = maxf(row[i], high * jag[i] * rise)
		aprons[j] = snow
		return row)
	apron.clear()
	for snow: PackedFloat32Array in aprons:
		apron.append_array(snow)
	return out


## Cuts a way through the walls to every piece of open ground they have closed in.
static func _open_pockets(layout: LevelGenerator.Layout, ridge: PackedFloat32Array) -> void:
	var n := layout.samples()
	var half := int(layout.outer_half())
	var reach := int(layout.map_half()) - 4
	var side := reach * 2 / CHECK
	var cell_sample := func(c: int) -> int:
		var x: int = c % side * CHECK - reach + half
		var z: int = c / side * CHECK - reach + half
		return z * n + x
	for attempt in 24:
		var open := PackedByteArray()
		open.resize(side * side)
		for c in side * side:
			open[c] = 1 if ridge[cell_sample.call(c)] < BLOCKS_AT else 0
		var seen := PackedByteArray()
		seen.resize(side * side)
		var mid := side / 2 * side + side / 2
		_flood_cells(open, seen, side, mid, 1)
		var lost := -1
		for c in side * side:
			if open[c] == 1 and seen[c] == 0:
				# Only a room big enough to matter: a few cells between jags of one wall are not.
				if _flood_cells(open, seen, side, c, 2) >= 12:
					lost = c
					break
		if lost < 0:
			return
		for c in _way(seen, side, lost):
			_cut(layout, ridge, c % side * CHECK - reach, c / side * CHECK - reach)


## Marks `mark` on the open cells joined to `from`; returns how many there are.
static func _flood_cells(open: PackedByteArray, seen: PackedByteArray, side: int, from: int, mark: int) -> int:
	var queue := PackedInt32Array([from])
	seen[from] = mark
	var at := 0
	while at < queue.size():
		var c := queue[at]
		at += 1
		var i := c % side
		for next: int in [c - 1 if i > 0 else -1, c + 1 if i < side - 1 else -1, c - side, c + side]:
			if next < 0 or next >= side * side or seen[next] != 0 or open[next] == 0:
				continue
			seen[next] = mark
			queue.append(next)
	return queue.size()


## The shortest way, over anything, from the ground that is reached (mark 1) to `to`.
static func _way(seen: PackedByteArray, side: int, to: int) -> PackedInt32Array:
	var from := PackedInt32Array()
	from.resize(side * side)
	from.fill(-1)
	var queue := PackedInt32Array([to])
	from[to] = to
	var at := 0
	while at < queue.size():
		var c := queue[at]
		at += 1
		if seen[c] == 1:
			var out := PackedInt32Array()
			while c != to:
				out.append(c)
				c = from[c]
			out.append(to)
			return out
		var i := c % side
		for next: int in [c - 1 if i > 0 else -1, c + 1 if i < side - 1 else -1, c - side, c + side]:
			if next < 0 or next >= side * side or from[next] >= 0:
				continue
			from[next] = c
			queue.append(next)
	return PackedInt32Array()


static func _cut(layout: LevelGenerator.Layout, ridge: PackedFloat32Array, x: int, z: int) -> void:
	var n := layout.samples()
	var half := int(layout.outer_half())
	for dz in range(-7, 8):
		for dx in range(-7, 8):
			var i := x + dx + half
			var j := z + dz + half
			if i < 0 or j < 0 or i >= n or j >= n:
				continue
			# Flat in the middle of the way, the walls coming back past five metres.
			var keep := LevelNoise.smooth(4.5, 7.0, sqrt(dx * dx + dz * dz))
			ridge[j * n + i] *= keep


static func _dunes(layout: LevelGenerator.Layout, wind: Vector2, run_seed: int) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	const COARSE := 3
	var cn := (n - 1) / COARSE + 2
	var ground := layout.terrain
	var coarse := _field(layout, cn, func(j: int) -> PackedFloat32Array:
		var row := PackedFloat32Array()
		row.resize(cn)
		var z := -half + j * COARSE
		for i in cn:
			var x := -half + i * COARSE
			var warp := (LevelNoise.fbm(x, z, 70.0, 2, run_seed + 71) - 0.5) * 36.0
			var u := Vector2(x, z).dot(wind) + warp
			var t := fposmod(u / DUNE_EVERY, 1.0)
			# A long slope into the wind and a short steep face behind the crest.
			var wave := LevelNoise.smooth(0.0, DUNE_LEE, t) if t < DUNE_LEE else 1.0 - LevelNoise.smooth(DUNE_LEE, 1.0, t)
			var strong := LevelNoise.smooth(0.38, 0.66, LevelNoise.fbm(x, z, 130.0, 2, run_seed + 73))
			# On a hillside the two slopes would add up to a wall.
			# Read from the samples: asking the layout for every height is half the cost of the whole field.
			var u4 := mini(j * COARSE, n - 1) * n
			var i4 := mini(i * COARSE, n - 1)
			var climb := maxf(absf(ground[u4 + mini(i4 + 4, n - 1)] - ground[u4 + maxi(i4 - 4, 0)]),
				absf(ground[mini(j * COARSE + 4, n - 1) * n + i4] - ground[clampi(j * COARSE - 4, 0, n - 1) * n + i4])) / 8.0
			strong *= 1.0 - LevelNoise.smooth(0.1, 0.3, climb)
			row[i] = DUNE_HIGH * wave * strong
		return row)
	return _field(layout, n, func(j: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n)
		var from := int(float(j) / COARSE) * cn
		var fj := float(posmod(j, COARSE)) / COARSE
		var between := PackedFloat32Array()
		between.resize(cn)
		for i in cn:
			between[i] = lerpf(coarse[from + i], coarse[from + cn + i], fj)
		for i in n:
			var c := int(float(i) / COARSE)
			out[i] = lerpf(between[c], between[c + 1], float(posmod(i, COARSE)) / COARSE)
		return out)


## Per terrain sample: 0 dry land, 1 in the ice of a lake, falling away up its shore. Its outline is uneven.
static func _lake_mask(layout: LevelGenerator.Layout, lakes: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	return _field(layout, n, func(j: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n)
		var z := -half + j
		for lake: Dictionary in lakes:
			var at: Vector2 = lake.at
			var r: float = lake.r
			var reach := r * 1.25 + 6.0
			if absf(z - at.y) >= reach:
				continue
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				var away := Vector2(-half + i, z) - at
				var d := away.length()
				if d >= reach:
					continue
				var edge := r * shore(lake, away.angle())
				out[i] = maxf(out[i], 1.0 - LevelNoise.smooth(edge - 3.0, edge + 4.0, d))
		return out)


## The outline of a lake: its radius at `angle`, as a share of its r.
static func shore(lake: Dictionary, angle: float) -> float:
	var outline: PackedFloat32Array = lake.outline
	var t := fposmod(angle, TAU) / TAU * OUTLINE
	var k := mini(int(t), OUTLINE - 1)
	return lerpf(outline[k], outline[k + 1], t - k)


## Sinks every lake to its ice, or raises it: flat inside its outline, and from there the ground comes back no steeper
## than LAKE_BANK, however high it stands. What stands in it keeps its ground.
static func _flood(layout: LevelGenerator.Layout, lakes: Array, lee: PackedFloat32Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var was := layout.terrain
	layout.terrain = _field(layout, n, func(row: int) -> PackedFloat32Array:
		var out := was.slice(row * n, (row + 1) * n)
		var z := -half + row
		for lake: Dictionary in lakes:
			var at: Vector2 = lake.at
			var r: float = lake.r
			var floor_y: float = lake.y
			var reach := r * 1.2 + 14.0 / LAKE_BANK
			if absf(z - at.y) >= reach:
				continue
			# No outline reaches further than this.
			var widest := r * 1.18 + 1.0
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				var away := Vector2(-half + i, z) - at
				var d := away.length()
				if d >= reach or (d > widest and absf(out[i] - floor_y) <= (d - widest) * LAKE_BANK):
					continue
				var rise := maxf(d - r * shore(lake, away.angle()) - 1.0, 0.0) * LAKE_BANK
				var room := lee[row * n + i]
				out[i] = clampf(clampf(out[i], floor_y - rise, floor_y + rise), out[i] - room, out[i] + room)
				# Nobody stands under the ice: what keeps lower ground there is frozen in up to it.
				if rise <= 0.0:
					out[i] = maxf(out[i], floor_y)
		return out)


## Keeps the shore under each lake's ice where the river's bed, passing by lower down, has cut into it: a bank falls
## away from the outline at BANK_SLOPE.
static func _hold(layout: LevelGenerator.Layout, lakes: Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var was := layout.terrain
	layout.terrain = _field(layout, n, func(row: int) -> PackedFloat32Array:
		var out := was.slice(row * n, (row + 1) * n)
		var z := -half + row
		for lake: Dictionary in lakes:
			var at: Vector2 = lake.at
			var reach := float(lake.r) * 1.2 + 14.0 / BANK_SLOPE
			if absf(z - at.y) >= reach:
				continue
			var under := float(lake.y) - 0.3
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				if out[i] >= under:
					continue
				var away := Vector2(-half + i, z) - at
				var past := away.length() - float(lake.r) * shore(lake, away.angle()) - 2.0
				out[i] = maxf(out[i], under - maxf(past, 0.0) * BANK_SLOPE)
		return out)


## Whether a wall stands at (x, z): for who must not put anything there.
static func on_wall(layout: LevelGenerator.Layout, x: float, z: float, margin: float = 1.0) -> bool:
	if not layout.has_meta(RIDGE):
		return false
	var ridge: PackedFloat32Array = layout.get_meta(RIDGE)
	var n := layout.samples()
	var half := layout.outer_half()
	for dz: float in [-margin, 0.0, margin]:
		for dx: float in [-margin, 0.0, margin]:
			var i := clampi(roundi(x + dx + half), 0, n - 1)
			var j := clampi(roundi(z + dz + half), 0, n - 1)
			if ridge[j * n + i] > 0.5:
				return true
	return false
