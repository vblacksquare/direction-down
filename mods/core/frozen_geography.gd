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
const CREST := 0.84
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
const RIVER_HALF := 7.0
const RIVER_DEEP := 2.4
const BANK_SLOPE := 0.45
const RIVER_FALL := 0.04
const RIVER_STEEP := 0.16
const RIVER_STEP := 6.0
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
	var way := Vector2.from_angle(float(seed_value % 360) / 360.0 * TAU)
	var at := Vector2(p.dot(way) / 1.9, p.dot(way.orthogonal()))
	return (LevelNoise.fbm(at.x + 900.0, at.y - 400.0, 120.0, 3, seed_value) - 0.5) * 210.0


## PlanetDef.shape.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], _rules: Dictionary, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x46525A4E
	var wind := Vector2.from_angle(rng.randf() * TAU)
	# A lake lies where nothing big stands; what small stood there, or in the river's way, is cleared off it.
	var lakes := _lakes(rng, layout, _kept(layout, pieces, false))
	for lake: Dictionary in lakes:
		lake["y"] = layout.terrain_at(lake.at.x, lake.at.y) - LAKE_DEPTH
	var river := _river(rng, layout, lakes)
	_clear(layout, pieces, lakes, river)
	var keep := _kept(layout, pieces, true)
	for lake: Dictionary in lakes:
		lake["y"] = _level(layout, lake, keep)
	var line := PackedVector2Array()
	for p in river:
		line.append(Vector2(p.x, p.z))
	river = _iced(layout, lakes, line)
	var segments := _banks(rng, layout, lakes, river) + _walls(rng, layout, lakes, river)

	var lake := _lake_mask(layout, lakes)
	var apron := PackedFloat32Array()
	apron.resize(layout.samples() * layout.samples())
	var ridge := _raise(layout, segments, wind, run_seed, apron)
	for k in ridge.size():
		ridge[k] *= 1.0 - keep[k]
	_open_pockets(layout, ridge)

	var was := layout.terrain.duplicate()
	var calm := _calm(layout, pieces)
	# Drifts on the open ground, ice flat in the lakes, the river cut into both, the walls over all.
	var dunes := _dunes(layout, wind, run_seed)
	# The drifts die down toward the ice.
	for k in dunes.size():
		layout.terrain[k] += dunes[k] * (1.0 - keep[k]) * (1.0 - lake[k]) * (1.0 - calm[k])
	for k in apron.size():
		layout.terrain[k] += apron[k] * (1.0 - keep[k]) * (1.0 - lake[k]) * (1.0 - calm[k])
	_flood(layout, lakes, keep)
	var bare := _carve(layout, river, keep)
	_hold(layout, lakes)
	_drop_moved(layout, pieces, was)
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
	out.append({"at": best, "r": best_r, "seed": rng.randi() % 100000})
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
		out.append({"at": at, "r": r, "seed": rng.randi() % 100000})
	return out


## The height a lake's ice may stand at: LAKE_DEPTH under the ground in its middle, and lower where something that
## keeps its ground stands low by its shore, so that the ice nowhere hangs over the land.
static func _level(layout: LevelGenerator.Layout, lake: Dictionary, keep: PackedFloat32Array) -> float:
	var n := layout.samples()
	var half := layout.outer_half()
	var at: Vector2 = lake.at
	var r: float = lake.r
	var out: float = lake.y
	var reach := r * 1.2 + 4.0
	for j in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
		for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
			var k := j * n + i
			if keep[k] < 0.05 or layout.terrain[k] >= out:
				continue
			var away := Vector2(-half + i, -half + j) - at
			if away.length() < r * shore(lake, away.angle()) + 3.0:
				out = minf(out, layout.terrain[k] + 0.3 / keep[k])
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
		river: PackedVector3Array) -> Array:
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
				or layout.target_rect.grow(20.0).has_point(point)
			before = point
	return out


## Long walls from one side of the map to the other, meandering, with a pass every so often. They end where they meet
## a lake's banks.
static func _walls(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array,
		river: PackedVector3Array) -> Array:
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
				or _near_river(river, point, RIVER_HALF + 7.0)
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


## Cuts the river's bed into the ground: flat under its ice (filled where the ground lay lower), its banks climbing at
## BANK_SLOPE. What stands there keeps its ground. Returns the samples of its ice, 1 on it.
static func _carve(layout: LevelGenerator.Layout, river: PackedVector3Array, keep: PackedFloat32Array) -> PackedByteArray:
	var n := layout.samples()
	var half := layout.outer_half()
	var bed := PackedFloat32Array()
	bed.resize(n * n)
	bed.fill(INF)
	var ice := PackedByteArray()
	ice.resize(n * n)
	var reach := RIVER_HALF + 10.0 / BANK_SLOPE
	for k in range(1, river.size()):
		var a := Vector2(river[k - 1].x, river[k - 1].z)
		var b := Vector2(river[k].x, river[k].z)
		var way := b - a
		var len2 := maxf(way.length_squared(), 0.001)
		for j in range(maxi(floori(minf(a.y, b.y) - reach + half), 0), mini(ceili(maxf(a.y, b.y) + reach + half), n - 1) + 1):
			var z := -half + j
			for i in range(maxi(floori(minf(a.x, b.x) - reach + half), 0), mini(ceili(maxf(a.x, b.x) + reach + half), n - 1) + 1):
				var p := Vector2(-half + i, z)
				var u := clampf((p - a).dot(way) / len2, 0.0, 1.0)
				var d := p.distance_to(a + way * u)
				if d >= reach:
					continue
				var y := lerpf(river[k - 1].y, river[k].y, u) + maxf(d - RIVER_HALF, 0.0) * BANK_SLOPE
				var o := j * n + i
				bed[o] = minf(bed[o], y)
				if d <= RIVER_HALF:
					ice[o] = 1
	for k in n * n:
		if ice[k] == 1:
			layout.terrain[k] = maxf(lerpf(bed[k], layout.terrain[k], keep[k]), bed[k])
		elif bed[k] < layout.terrain[k]:
			layout.terrain[k] = lerpf(bed[k], layout.terrain[k], keep[k])
	return ice


# --- Fields ------------------------------------------------------------------------------------------------------

## Per terrain sample, 0 to 1: how much the ground there must stay as it is, round everything that stands on it.
static func _kept(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], small: bool) -> PackedFloat32Array:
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
	return _mask(layout, rects)


## Round the pieces that shape the land themselves (more than a block of drift, ridge or bluff), 0 to 1: the drifts laid
## over the whole map stay off them, or their crests would be buried to a line.
static func _calm(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> PackedFloat32Array:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rects: Array = []
	for pl: Dictionary in layout.placements:
		# The composed scenes too, small as they are: they are there to be seen.
		if pl.kind != "piece" or not by_id.has(pl.id) or (_is_small(by_id[pl.id]) and not by_id[pl.id].has_tag("scene")):
			continue
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		rects.append([Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size), 0.0, 7.0])
	return _mask(layout, rects)


## Per terrain sample the most of what each of `rects` says there: [rect, full out to, then fading over], metres.
static func _mask(layout: LevelGenerator.Layout, rects: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var out := PackedFloat32Array()
	out.resize(n * n)
	for entry: Array in rects:
		var r: Rect2 = entry[0]
		var near: float = entry[1]
		var far: float = near + float(entry[2])
		var i0 := maxi(floori(r.position.x - far + half), 0)
		var i1 := mini(ceili(r.end.x + far + half), n - 1)
		var j0 := maxi(floori(r.position.y - far + half), 0)
		var j1 := mini(ceili(r.end.y + far + half), n - 1)
		for j in range(j0, j1 + 1):
			var z := -half + j
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			for i in range(i0, i1 + 1):
				var x := -half + i
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var d := dx * dx + dz * dz
				if d >= far * far:
					continue
				var k := j * n + i
				out[k] = maxf(out[k], 1.0 - LevelNoise.smooth(near, far, sqrt(d)))
	return out


static func _is_small(piece: LevelPieceDef) -> bool:
	return piece.size == Vector2i.ONE and not piece.is_structure()


## Takes the small pieces that stood where ice now lies out of the level.
static func _clear(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], lakes: Array,
		river: PackedVector3Array) -> void:
	_remove(layout, pieces, func(piece: LevelPieceDef, rect: Rect2) -> bool:
		var c := rect.get_center()
		return _is_small(piece) and (_near_river(river, c, RIVER_HALF + 4.0) or lakes.any(func(l: Dictionary) -> bool:
			return c.distance_to(l.at) < float(l.r) * shore(l, (c - (l.at as Vector2)).angle()) + 4.0)))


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
	var of_block := func(x: float, z: float) -> Vector2i:
		return Vector2i(floori(x / LevelPieceDef.BLOCK), floori(z / LevelPieceDef.BLOCK))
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
## shows the metres of the ground's grid as teeth).
static func _raise(layout: LevelGenerator.Layout, segments: Array, wind: Vector2, run_seed: int,
		apron: PackedFloat32Array) -> PackedFloat32Array:
	var n := layout.samples()
	var half := layout.outer_half()
	var out := PackedFloat32Array()
	out.resize(n * n)
	var jag := {}  # sample -> the jaggedness there, made once
	for seg: Dictionary in segments:
		var a: Vector2 = seg.a
		var b: Vector2 = seg.b
		var way := b - a
		var len2 := maxf(way.length_squared(), 0.001)
		var high: float = seg.h
		var lee := way.normalized().orthogonal()
		if lee.dot(wind) < 0.0:
			lee = -lee
		var i0 := maxi(floori(minf(a.x, b.x) - APRON_RUN + half), 0)
		var i1 := mini(ceili(maxf(a.x, b.x) + APRON_RUN + half), n - 1)
		var j0 := maxi(floori(minf(a.y, b.y) - APRON_RUN + half), 0)
		var j1 := mini(ceili(maxf(a.y, b.y) + APRON_RUN + half), n - 1)
		for j in range(j0, j1 + 1):
			var z := -half + j
			for i in range(i0, i1 + 1):
				var x := -half + i
				var p := Vector2(x, z)
				var u := clampf((p - a).dot(way) / len2, 0.0, 1.0)
				var from := p - (a + way * u)
				var d := from.length()
				if d >= APRON_RUN:
					continue
				var k := j * n + i
				var into := from.dot(lee) < 0.0
				if into:
					var t := 1.0 - d / APRON_RUN
					apron[k] = maxf(apron[k], high * APRON * t * t * t)
				var foot := FOOT_WIND if into else FOOT
				if d >= foot:
					continue
				if not jag.has(k):
					jag[k] = 1.0 + (LevelNoise.fbm(x, z, 38.0, 2, run_seed + 61) - 0.5) * 2.0 * HEIGHT_JAG
				var rise := minf((1.0 - d / foot) / CREST, 1.0)
				# A ledge part of the way up, where snow lies.
				rise = minf(rise, 0.42) + maxf(rise - 0.58, 0.0) * 0.58 / 0.42
				out[k] = maxf(out[k], high * float(jag[k]) * rise)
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
	var out := PackedFloat32Array()
	out.resize(n * n)
	const COARSE := 3
	var cn := (n - 1) / COARSE + 2
	var coarse := PackedFloat32Array()
	coarse.resize(cn * cn)
	for j in cn:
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
			var climb := maxf(absf(layout.terrain_at(x + 4.0, z) - layout.terrain_at(x - 4.0, z)),
				absf(layout.terrain_at(x, z + 4.0) - layout.terrain_at(x, z - 4.0))) / 8.0
			strong *= 1.0 - LevelNoise.smooth(0.1, 0.3, climb)
			coarse[j * cn + i] = DUNE_HIGH * wave * strong
	for j in n:
		var cj := j / COARSE
		var fj := float(j % COARSE) / COARSE
		for i in n:
			var ci := i / COARSE
			var fi := float(i % COARSE) / COARSE
			var a := cj * cn + ci
			out[j * n + i] = lerpf(lerpf(coarse[a], coarse[a + 1], fi), lerpf(coarse[a + cn], coarse[a + cn + 1], fi), fj)
	return out


## Per terrain sample: 0 dry land, up to 1 in the ice of a lake; which lake is found again by _flood.
static func _lake_mask(layout: LevelGenerator.Layout, lakes: Array) -> PackedFloat32Array:
	var n := layout.samples()
	var out := PackedFloat32Array()
	out.resize(n * n)
	for lake: Dictionary in lakes:
		_each_in_lake(layout, lake, func(k: int, w: float) -> void: out[k] = maxf(out[k], w))
	return out


## Calls fn(sample, 0..1) for every sample of a lake: 1 on its ice, falling away up its shore. Its outline is uneven.
static func _each_in_lake(layout: LevelGenerator.Layout, lake: Dictionary, fn: Callable) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var at: Vector2 = lake.at
	var r: float = lake.r
	var reach := r * 1.25 + 6.0
	var i0 := maxi(floori(at.x - reach + half), 0)
	var i1 := mini(ceili(at.x + reach + half), n - 1)
	var j0 := maxi(floori(at.y - reach + half), 0)
	var j1 := mini(ceili(at.y + reach + half), n - 1)
	for j in range(j0, j1 + 1):
		var z := -half + j
		for i in range(i0, i1 + 1):
			var x := -half + i
			var away := Vector2(x, z) - at
			var d := away.length()
			if d >= reach:
				continue
			var edge := r * shore(lake, away.angle())
			var w := 1.0 - LevelNoise.smooth(edge - 3.0, edge + 4.0, d)
			if w > 0.0:
				fn.call(j * n + i, w)


## The outline of a lake: its radius at `angle`, as a share of its r.
static func shore(lake: Dictionary, angle: float) -> float:
	var on := Vector2.from_angle(angle) * 1.7
	return 0.82 + 0.36 * LevelNoise.fbm(on.x + 4.0, on.y + 4.0, 1.0, 2, int(lake.seed))


## Sinks every lake to its ice, or raises it: flat inside its outline, and from there the ground comes back no steeper
## than LAKE_BANK, however high it stands. What stands in it keeps its ground.
static func _flood(layout: LevelGenerator.Layout, lakes: Array, keep: PackedFloat32Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for lake: Dictionary in lakes:
		var at: Vector2 = lake.at
		var r: float = lake.r
		var floor_y: float = lake.y
		var reach := r * 1.2 + 14.0 / LAKE_BANK
		for j in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
			var z := -half + j
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				var away := Vector2(-half + i, z) - at
				var d := away.length()
				if d >= reach:
					continue
				var rise := maxf(d - r * shore(lake, away.angle()) - 1.0, 0.0) * LAKE_BANK
				var k := j * n + i
				var y := clampf(layout.terrain[k], floor_y - rise, floor_y + rise)
				layout.terrain[k] = lerpf(y, layout.terrain[k], keep[k])
				# Nobody stands under the ice: what keeps lower ground there is frozen in up to it.
				if rise <= 0.0:
					layout.terrain[k] = maxf(layout.terrain[k], floor_y)


## Keeps the shore under each lake's ice where the river's bed, passing by lower down, has cut into it: a bank falls
## away from the outline at BANK_SLOPE.
static func _hold(layout: LevelGenerator.Layout, lakes: Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for lake: Dictionary in lakes:
		var at: Vector2 = lake.at
		var reach := float(lake.r) * 1.2 + 14.0 / BANK_SLOPE
		for j in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				var k := j * n + i
				if layout.terrain[k] >= float(lake.y) - 0.3:
					continue
				var away := Vector2(-half + i, -half + j) - at
				var out := away.length() - float(lake.r) * shore(lake, away.angle()) - 2.0
				layout.terrain[k] = maxf(layout.terrain[k], float(lake.y) - 0.3 - maxf(out, 0.0) * BANK_SLOPE)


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
