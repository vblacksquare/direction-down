extends RefCounted
## The land of the Frozen Reach (PlanetDef.shape of planet_frozen_reach.gd): frozen dunes, wide lakes of ice between
## banks of black rock that only a few passes go through, long walls across the map, and the lake where the great chest
## of the ancients stands. Laid over the ground the generator made; what stands on it keeps its own ground.
##
## Pure: the server and every client run it with the same result. What the game, the chest and the client's view need
## to know of the land is put on the layout (META).

## Layout meta: {"chest": Vector2, "wind": Vector2, "lakes": [{"at": Vector2, "r": float, "y": float, "seed": int}],
## "walls": [{"a": Vector2, "b": Vector2, "h": float}]}; RIDGE: PackedFloat32Array, per terrain sample, how much a wall
## raised the ground there.
const META := "frozen_land"
const RIDGE := "frozen_ridge"

## A wall: its half width at the foot, metres, and how high it stands (give or take HEIGHT_JAG).
const FOOT := 4.2
const HEIGHT := Vector2(6.5, 9.5)
const HEIGHT_JAG := 0.16
## The share of the slope, from the foot, at which the crest is reached.
const CREST := 0.84
## Half the length of a pass through a bank or a wall, metres, from middle to the ends of the walls beside it.
const PASS_HALF := 11.5
## The dunes: from crest to crest and how high, metres.
const DUNE_EVERY := 38.0
const DUNE_HIGH := 3.0
## The lake's ice lies this far under the ground round it.
const LAKE_DEPTH := 0.9
## The great chest's lake: its distance from the landing, metres, and the radius round the chest that stays clear.
const CHEST_FROM := Vector2(140.0, 180.0)
const CHEST_CLEAR := 13.0
## Nothing is walled this near the middle of the map.
const SPAWN_CLEAR := 52.0
## The grid the walls are checked on for closed pockets, metres, and what rise blocks a way (metres).
const CHECK := 2
const BLOCKS_AT := 1.2


## PlanetDef.shape.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], _rules: Dictionary, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x46525A4E
	var wind := Vector2.from_angle(rng.randf() * TAU)
	var keep := _kept(layout, pieces)
	var lakes := _lakes(rng, layout, keep)
	var segments := _banks(rng, layout, lakes) + _walls(rng, layout, lakes)

	var lake := _lake_mask(layout, lakes)
	var ridge := _raise(layout, segments, run_seed)
	for k in ridge.size():
		ridge[k] *= 1.0 - keep[k]
	_open_pockets(layout, ridge)

	# Dunes on the open ground, ice flat in the lakes, the walls over both.
	for k in lakes.size():
		lakes[k]["y"] = layout.terrain_at(lakes[k].at.x, lakes[k].at.y) - LAKE_DEPTH
	var dunes := _dunes(layout, wind, run_seed)
	# The dunes die down toward the ice.
	for k in dunes.size():
		layout.terrain[k] += dunes[k] * (1.0 - keep[k]) * (1.0 - lake[k])
	_flood(layout, lakes, keep)
	for k in ridge.size():
		layout.terrain[k] += ridge[k]

	var chest: Vector2 = lakes[0].at
	layout.set_meta(RIDGE, ridge)
	layout.set_meta(META, {"chest": chest, "wind": wind, "lakes": lakes, "walls": segments})


# --- Where things are ----------------------------------------------------------------------------------------------

## The lakes: the first is the chest's, a long walk from the landing and away from the boss's site; the rest lie where
## there is room.
static func _lakes(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, keep: PackedFloat32Array) -> Array:
	var out := []
	var reach := layout.map_half() - 30.0
	var boss := layout.target_rect.get_center()
	var away := (-boss).angle() if boss.length() > 1.0 else rng.randf() * TAU
	for t in 200:
		var at := Vector2.from_angle(away + rng.randf_range(-1.9, 1.9)) * rng.randf_range(CHEST_FROM.x, CHEST_FROM.y)
		var r := rng.randf_range(38.0, 46.0)
		if absf(at.x) < reach and absf(at.y) < reach and at.distance_to(boss) > r + 45.0 and _free(layout, keep, at):
			out.append({"at": at, "r": r, "seed": rng.randi() % 100000})
			break
	if out.is_empty():
		# Never met: the far side from the boss's site is always inside the map.
		var at := Vector2.from_angle(away) * CHEST_FROM.x
		out.append({"at": at.clamp(Vector2(-reach, -reach), Vector2(reach, reach)), "r": 40.0, "seed": rng.randi() % 100000})
	var want := rng.randi_range(3, 4)
	for t in 400:
		if out.size() > want:
			break
		var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var r := rng.randf_range(30.0, 52.0)
		if at.length() < r + SPAWN_CLEAR or at.distance_to(boss) < r + 36.0:
			continue
		if out.any(func(o: Dictionary) -> bool: return at.distance_to(o.at) < r + float(o.r) + 30.0):
			continue
		out.append({"at": at, "r": r, "seed": rng.randi() % 100000})
	return out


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
static func _banks(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array) -> Array:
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
			var inside := gaps.any(func(g: Vector2) -> bool: return absf(angle_difference(a, g.x)) < g.y)
			if not inside and not open:
				out.append({"a": before, "b": point, "h": high})
			open = inside or point.length() < SPAWN_CLEAR \
				or layout.target_rect.grow(20.0).has_point(point)
			before = point
	return out


## Long walls from one side of the map to the other, meandering, with a pass every so often. They end where they meet
## a lake's banks.
static func _walls(rng: RandomNumberGenerator, layout: LevelGenerator.Layout, lakes: Array) -> Array:
	var out := []
	var reach := layout.map_half() + 20.0
	var base := rng.randf() * PI
	var off := [-135.0, 20.0, 150.0]
	for w in off.size():
		var along := Vector2.from_angle(base + rng.randf_range(-0.25, 0.25) + (PI * 0.5 if w == 1 else 0.0))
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
				next_gap += rng.randf_range(62.0, 96.0)
			var blocked := in_pass or point.length() < SPAWN_CLEAR + 8.0 \
				or layout.target_rect.grow(24.0).has_point(point) or absf(point.x) > reach or absf(point.y) > reach \
				or lakes.any(func(l: Dictionary) -> bool: return point.distance_to(l.at) < float(l.r) + 24.0)
			if not blocked and not open:
				out.append({"a": before, "b": point, "h": high})
			open = blocked
			before = point
			t += 7.0
	return out


# --- Fields ------------------------------------------------------------------------------------------------------

## Per terrain sample, 0 to 1: how much the ground there must stay as it is, round everything that stands on it.
static func _kept(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> PackedFloat32Array:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rects: Array = [[layout.spawn_rect, 6.0, 14.0], [layout.target_rect, 8.0, 12.0]]
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		var rect := Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size)
		if piece.is_structure() or piece.is_mega() or (piece.size.x > 1 and not piece.boxes.is_empty()):
			rects.append([rect, 2.0, 8.0])
		elif not piece.boxes.is_empty():
			rects.append([rect.grow(-3.0), 1.0, 3.0])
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


## How high each wall raises the ground: steep enough that nobody walks up it, with a narrow level crest (a sharp one
## shows the metres of the ground's grid as teeth).
static func _raise(layout: LevelGenerator.Layout, segments: Array, run_seed: int) -> PackedFloat32Array:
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
		var i0 := maxi(floori(minf(a.x, b.x) - FOOT + half), 0)
		var i1 := mini(ceili(maxf(a.x, b.x) + FOOT + half), n - 1)
		var j0 := maxi(floori(minf(a.y, b.y) - FOOT + half), 0)
		var j1 := mini(ceili(maxf(a.y, b.y) + FOOT + half), n - 1)
		for j in range(j0, j1 + 1):
			var z := -half + j
			for i in range(i0, i1 + 1):
				var x := -half + i
				var p := Vector2(x, z)
				var u := clampf((p - a).dot(way) / len2, 0.0, 1.0)
				var d := p.distance_to(a + way * u)
				if d >= FOOT:
					continue
				var k := j * n + i
				if not jag.has(k):
					jag[k] = 1.0 + (LevelNoise.fbm(x, z, 13.0, 2, run_seed + 61) - 0.5) * 2.0 * HEIGHT_JAG
				out[k] = maxf(out[k], high * float(jag[k]) * minf((1.0 - d / FOOT) / CREST, 1.0))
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
			var wave := LevelNoise.smooth(0.0, 0.76, t) if t < 0.76 else 1.0 - LevelNoise.smooth(0.76, 1.0, t)
			var strong := LevelNoise.smooth(0.32, 0.68, LevelNoise.fbm(x, z, 150.0, 2, run_seed + 73))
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


## Sinks every lake to its ice; what stands in it keeps its ground.
static func _flood(layout: LevelGenerator.Layout, lakes: Array, keep: PackedFloat32Array) -> void:
	for lake: Dictionary in lakes:
		var floor_y: float = lake.y
		_each_in_lake(layout, lake, func(k: int, w: float) -> void:
			layout.terrain[k] = lerpf(layout.terrain[k], floor_y, w * (1.0 - keep[k])))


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
