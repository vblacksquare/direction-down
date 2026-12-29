extends RefCounted
## The land of the Great Roots (roots_plan.gd): where the giants stand, the composed scenes, the pools and the shapes
## of land, and the floor they make together with the swells and the sunken way. A giant or a scene and the ground of a
## shape of land are pieces (level/great_roots), set on a floor levelled under them, so a piece and the ground it is
## drawn on agree.
##
## Pure: the same from the same seed and pieces on the server and on every client.

const BLOCK := LevelPieceDef.BLOCK
## How far round a footprint the floor gives way to it, metres.
const MARGIN := 10.0
## The sunken way: how deep it lies, and how high its banks stand.
const TRENCH_DEPTH := 2.4
const TRENCH_BANK := 0.8


## The pieces by tag, in a fixed order.
static func by_tag(pieces: Array) -> Dictionary:
	var out := {}
	var sorted := pieces.duplicate()
	sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
	for piece: LevelPieceDef in sorted:
		if piece.weight <= 0.0:
			continue
		for tag: String in piece.tags:
			out.get_or_add(tag, []).append(piece)
	return out


## Nothing solid of a piece stands nearer the middle of a way than this.
const WAY_CLEAR := 4.6
const WAY_CELL := 16.0

## Everything of the land that is set down as a piece: [{"piece", "at", "rot", "half" (of its footprint, turned),
## "base" (the floor under it), "kind": "giant", "scene", "pool" or "land"}]. `out` is the plan so far (target, heart,
## knots, lanes), `open` the distance to open ground.
static func choose(out: Dictionary, open: Object, pieces: Array, run_seed: int) -> Array:
	var tags := by_tag(pieces)
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x4C414E44
	var made: Array = []
	_giants(out, open, tags, rng, made)
	_scenes(out, open, tags, rng, made)
	_pools(out, open, tags, rng, made)
	_land(out, open, tags, rng, made)
	return made


## The way from `point` to the footprint of `f`: 0 inside it.
static func to_rect(point: Vector2, f: Dictionary) -> float:
	var d: Vector2 = (point - (f.at as Vector2)).abs() - (f.half as Vector2)
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()


static func _half(piece: LevelPieceDef, rot: int) -> Vector2:
	var s := Vector2(piece.size) * BLOCK * 0.5
	return Vector2(s.y, s.x) if rot % 2 == 1 else s


## Sets `piece` at `at` if it has room there: clear of the landing, the boss's site, the mother root and her door, the
## knots and whatever is set already, `gap` metres between footprints. `near` is how close to the landing it may come.
static func _try(out: Dictionary, made: Array, piece: LevelPieceDef, at: Vector2, rot: int, kind: String,
		gap: float = 6.0, near: float = 30.0, reach: float = 202.0) -> bool:
	at = at.round()
	var f := {"piece": piece, "at": at, "rot": rot, "half": _half(piece, rot), "kind": kind, "base": 0.0}
	var half: Vector2 = f.half
	if maxf(absf(at.x) + half.x, absf(at.y) + half.y) > reach:
		return false
	if to_rect(Vector2.ZERO, f) < near or to_rect(out.target, f) < 34.0 or to_rect(out.heart, f) < 29.0 \
			or to_rect(out.door, f) < 16.0:
		return false
	for knot: Vector2 in out.knots:
		if to_rect(knot, f) < 14.0:
			return false
	for other: Dictionary in made:
		var apart: Vector2 = (at - (other.at as Vector2)).abs() - half - (other.half as Vector2)
		if maxf(apart.x, apart.y) < gap:
			return false
	if not _keeps_ways(out, piece, at, rot):
		return false
	made.append(f)
	return true


## Whether every way stays wide beside what of `piece` stands solid: a leg, a trunk, a wall.
static func _keeps_ways(out: Dictionary, piece: LevelPieceDef, at: Vector2, rot: int) -> bool:
	if not out.has("way_cells"):
		out["way_cells"] = _way_cells(out.lanes)
	var cells: Dictionary = out.way_cells
	for b: Array in piece.rotated_boxes(rot):
		if (b.size() > 6 and not b[6]) or float(b[1]) - float(b[4]) * 0.5 > 3.0:
			continue
		var half := Vector2(float(b[3]), float(b[5])) * 0.5
		var middle := at + Vector2(float(b[0]), float(b[2]))
		var from := Vector2i(((middle - half - Vector2.ONE * WAY_CLEAR) / WAY_CELL).floor())
		var to := Vector2i(((middle + half + Vector2.ONE * WAY_CLEAR) / WAY_CELL).floor())
		for cy in range(from.y, to.y + 1):
			for cx in range(from.x, to.x + 1):
				for p: Vector2 in cells.get(Vector2i(cx, cy), []):
					var d: Vector2 = (p - middle).abs() - half
					if Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() < WAY_CLEAR:
						return false
	return true


## The middles of the ways, a point every metre or two, by the square they lie in.
static func _way_cells(lanes: Array) -> Dictionary:
	var cells := {}
	for lane: PackedVector2Array in lanes:
		for i in lane.size() - 1:
			var parts := ceili(lane[i].distance_to(lane[i + 1]) / 1.5)
			for k in parts:
				var p := lane[i].lerp(lane[i + 1], float(k) / parts)
				(cells.get_or_add(Vector2i((p / WAY_CELL).floor()), []) as Array).append(p)
	return cells


## The five that stand once: three of them answer the mother root from the landing, a quarter turn apart.
static func _giants(out: Dictionary, open: Object, tags: Dictionary, rng: RandomNumberGenerator, made: Array) -> void:
	var toward := (out.heart as Vector2).angle()
	var marks := ["gr_giant_hollow", "gr_giant_ring", "gr_giant_fallen"]
	if rng.randf() < 0.5:
		marks = ["gr_giant_fallen", "gr_giant_ring", "gr_giant_hollow"]
	for k in 3:
		for piece: LevelPieceDef in tags.get(marks[k], []):
			for attempt in 120:
				var wide := 0.25 + attempt * 0.006
				var at := Vector2.from_angle(toward + PI * 0.5 * (k + 1) + rng.randf_range(-wide, wide)) \
					* rng.randf_range(58.0, 76.0 + attempt * 0.4)
				# Side on from the landing; the hollow one any way.
				var rot := (1 if absf(at.x) > absf(at.y) else 0) + 2 * (rng.randi() % 2)
				# (the ring is walked under: a way may run through it)
				if marks[k] != "gr_giant_ring" and float(open.at(at)) < 6.0:
					continue
				if _try(out, made, piece, at, rot % 4, "giant", 8.0, 34.0):
					break
			break
	# The weeping one stands over a way, its legs on either side of it.
	for piece: LevelPieceDef in tags.get("gr_giant_weeping", []):
		var spots: Array = []
		for lane: PackedVector2Array in out.lanes:
			for i in range(2, lane.size() - 2, 2):
				spots.append([lane[i], (lane[i + 2] - lane[i - 2]).normalized()])
		for attempt in 200:
			if spots.is_empty():
				break
			var spot: Array = spots[rng.randi() % spots.size()]
			var at: Vector2 = spot[0]
			var along: Vector2 = spot[1]
			if at.length() < 70.0 or maxf(absf(along.x), absf(along.y)) < 0.9:
				continue
			if _try(out, made, piece, at, 0 if absf(along.y) > absf(along.x) else 1, "giant", 6.0, 40.0):
				break
		break
	for piece: LevelPieceDef in tags.get("gr_giant_tower", []):
		for attempt in 300:
			var at := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(92.0, 178.0)
			if float(open.at(at)) < 8.0:
				continue
			if _try(out, made, piece, at, rng.randi() % 4, "giant", 14.0, 60.0):
				break
		break


## The composed scenes: four that are seen from the landing, between the giants, and the rest by the ways and at the
## edges of the clearings.
static func _scenes(out: Dictionary, open: Object, tags: Dictionary, rng: RandomNumberGenerator, made: Array) -> void:
	var list: Array = (tags.get("gr_scene", []) as Array).duplicate()
	if list.is_empty():
		return
	_shuffle(list, rng)
	# Some stand twice, far from one another.
	var deck: Array = list + list.slice(0, mini(8, list.size()))
	var toward := (out.heart as Vector2).angle()
	var next := 0
	for k in 4:
		for attempt in 90 if next < deck.size() else 0:
			var at := Vector2.from_angle(toward + PI * (0.25 + 0.5 * k) + rng.randf_range(-0.5, 0.5)) \
				* rng.randf_range(46.0, 58.0 + attempt * 0.3)
			if float(open.at(at)) < 7.0:
				continue
			if _try(out, made, deck[next], at, rng.randi() % 4, "scene", 6.0, 32.0):
				next += 1
				break
	# Those four stand on the edges between the quarters seen from the landing: a quarter that is left without a
	# landmark of its own gets one in its middle. (Quarter 0 is the mother root's.)
	for k in range(1, 4):
		var way := toward + PI * 0.5 * k
		var marked := made.any(func(f: Dictionary) -> bool:
			return (f.kind == "giant" or f.kind == "scene") and (f.at as Vector2).length() < 105.0 \
				and absf(angle_difference((f.at as Vector2).angle(), way)) < PI * 0.23)
		for attempt in 0 if marked or next >= deck.size() else 240:
			var at := Vector2.from_angle(way + rng.randf_range(-0.6, 0.6)) * rng.randf_range(46.0, 100.0)
			if float(open.at(at)) < 7.0:
				continue
			if _try(out, made, deck[next], at, rng.randi() % 4, "scene", 6.0, 32.0):
				next += 1
				break
	for attempt in 2600:
		if next >= deck.size():
			break
		var at := Vector2(rng.randf_range(-190.0, 190.0), rng.randf_range(-190.0, 190.0))
		var d := float(open.at(at))
		if d < 8.0 or d > 20.0:
			continue
		var piece: LevelPieceDef = deck[next]
		if made.any(func(f: Dictionary) -> bool: return f.piece == piece and (f.at as Vector2).distance_to(at) < 150.0):
			continue
		if _try(out, made, piece, at, rng.randi() % 4, "scene", 12.0, 40.0):
			next += 1


## Still water: one near the landing, the rest over the map, off the ways.
static func _pools(out: Dictionary, open: Object, tags: Dictionary, rng: RandomNumberGenerator, made: Array) -> void:
	var list: Array = (tags.get("gr_wet", []) as Array).duplicate()
	if list.is_empty():
		return
	var deck: Array = []
	var toward := (out.heart as Vector2).angle()
	var count := 0
	for attempt in 2400:
		if count >= 11:
			break
		if deck.is_empty():
			deck = list.duplicate()
			_shuffle(deck, rng)
		var at := Vector2(rng.randf_range(-190.0, 190.0), rng.randf_range(-190.0, 190.0))
		if count == 0 and attempt < 800:
			# Ahead and a little to the side of the way to the mother root.
			at = Vector2.from_angle(toward + rng.randf_range(0.35, 0.8) * (1.0 if attempt % 2 == 0 else -1.0)) \
				* rng.randf_range(42.0, 78.0)
		# Another shape may fit where this one does not.
		if attempt % 5 == 4:
			deck.push_front(deck.pop_back())
		var piece: LevelPieceDef = deck.back()
		var rot := rng.randi() % 4
		var half := _half(piece, rot)
		if float(open.at(at)) < minf(half.x, half.y):
			continue
		if _try(out, made, piece, at, rot, "pool", 8.0, 30.0):
			deck.pop_back()
			count += 1


## The shapes of land: one or two in every square of 46 m, so there is never far to walk over a plain floor, and more
## beyond the border so the horizon is not a flat line. Low ones may lie across a way.
static func _land(out: Dictionary, open: Object, tags: Dictionary, rng: RandomNumberGenerator, made: Array) -> void:
	var all: Array = (tags.get("gr_land", []) as Array).filter(func(p: LevelPieceDef) -> bool: return not p.has_water())
	if all.is_empty():
		return
	var deck: Array = []
	var cells: Array = []
	var side := 46.0
	for j in range(-4, 4):
		for i in range(-4, 4):
			cells.append(Vector2(i, j) * side + Vector2.ONE * side * 0.5)
	_shuffle(cells, rng)
	for pass_i in 2:
		for cell: Vector2 in cells:
			if pass_i == 1 and rng.randf() < 0.45:
				continue
			for attempt in 14:
				if deck.is_empty():
					deck = all.duplicate()
					_shuffle(deck, rng)
				var piece: LevelPieceDef = deck.back()
				var rot := rng.randi() % 4
				var at := cell + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * side
				var half := _half(piece, rot)
				if not piece.tags.has("gr_low") and float(open.at(at)) < minf(half.x, half.y) * 0.7:
					# Another shape may fit where this one does not.
					if attempt % 3 == 2:
						deck.push_front(deck.pop_back())
					continue
				if _try(out, made, piece, at, rot, "land", 4.0, 26.0):
					deck.pop_back()
					break
				if attempt % 3 == 2:
					deck.push_front(deck.pop_back())
	var beyond := 0
	for attempt in 900:
		if beyond >= 44:
			break
		if deck.is_empty():
			deck = all.duplicate()
			_shuffle(deck, rng)
		var at := Vector2(rng.randf_range(-288.0, 288.0), rng.randf_range(-288.0, 288.0))
		if maxf(absf(at.x), absf(at.y)) < 214.0:
			continue
		if _try(out, made, deck.back(), at, rng.randi() % 4, "land", 3.0, 30.0, 300.0):
			deck.pop_back()
			beyond += 1


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var o := rng.randi() % (i + 1)
		var held: Variant = list[i]
		list[i] = list[o]
		list[o] = held


## A stretch of one way to sink between banks: the longest run of a lane that keeps off the landing, the boss's site,
## the mother root, the knots and every piece; empty if there is none worth it.
static func trench(out: Dictionary, features: Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	for lane: PackedVector2Array in out.lanes:
		var run := PackedVector2Array()
		for p: Vector2 in lane:
			var free: bool = p.length() > 56.0 and p.distance_to(out.target) > 50.0 and p.distance_to(out.heart) > 52.0 \
				and maxf(absf(p.x), absf(p.y)) < 186.0 \
				and out.knots.all(func(k: Vector2) -> bool: return p.distance_to(k) > 24.0) \
				and features.all(func(f: Dictionary) -> bool: return to_rect(p, f) > 13.0)
			if free:
				run.append(p)
				continue
			if run.size() > best.size():
				best = run
			run = PackedVector2Array()
		if run.size() > best.size():
			best = run
	return best.slice(0, 26) if best.size() >= 10 else PackedVector2Array()


## The floor on the whole grid of the level, one value a metre: `swells` (the floor without anything), the sunken way
## cut into it, then every piece: the floor levelled to its base under its footprint and about it, and its own ground on
## top. Also writes each feature's base.
static func floor_grid(samples: int, swells: PackedFloat32Array, way: PackedVector2Array,
		features: Array) -> PackedFloat32Array:
	var n := samples
	var half := (n - 1) * 0.5
	var out := swells.duplicate()
	_sink(out, n, way)
	for f: Dictionary in features:
		var at: Vector2 = f.at
		f.base = swells[clampi(roundi(at.y + half), 0, n - 1) * n + clampi(roundi(at.x + half), 0, n - 1)]
	# The margins first, then the footprints exactly, so no neighbour's margin tilts the ground under a piece.
	for f: Dictionary in features:
		var at: Vector2 = f.at
		var size: Vector2 = f.half
		var base: float = f.base
		var x0 := maxi(floori(at.x - size.x - MARGIN + half), 0)
		var x1 := mini(ceili(at.x + size.x + MARGIN + half), n - 1)
		var z0 := maxi(floori(at.y - size.y - MARGIN + half), 0)
		var z1 := mini(ceili(at.y + size.y + MARGIN + half), n - 1)
		for j in range(z0, z1 + 1):
			var dz := maxf(absf(j - half - at.y) - size.y, 0.0)
			for i in range(x0, x1 + 1):
				var dx := maxf(absf(i - half - at.x) - size.x, 0.0)
				var far := sqrt(dx * dx + dz * dz)
				if far < MARGIN:
					var k := j * n + i
					out[k] = lerpf(base, out[k], LevelNoise.smooth(0.0, MARGIN, far))
	for f: Dictionary in features:
		var piece: LevelPieceDef = f.piece
		var turned: Dictionary = piece.rotated(f.rot)
		var size: Vector2i = turned.size
		var heights: PackedFloat32Array = turned.heights
		var wide := size.x * BLOCK + 1
		var x0 := roundi((f.at as Vector2).x + half) - size.x * BLOCK / 2
		var z0 := roundi((f.at as Vector2).y + half) - size.y * BLOCK / 2
		var base: float = f.base
		for j in size.y * BLOCK + 1:
			for i in wide:
				var x := x0 + i
				var z := z0 + j
				if x >= 0 and x < n and z >= 0 and z < n:
					out[z * n + x] = base + heights[j * wide + i]
	return out


## The sunken way and its banks.
static func _sink(floor_h: PackedFloat32Array, n: int, way: PackedVector2Array) -> void:
	if way.size() < 2:
		return
	var half := (n - 1) * 0.5
	var long := 0.0
	var gone := PackedFloat32Array([0.0])
	for s in way.size() - 1:
		long += way[s].distance_to(way[s + 1])
		gone.append(long)
	var reach := 19.0
	var box := Rect2(way[0], Vector2.ZERO)
	for p: Vector2 in way:
		box = box.expand(p)
	box = box.grow(reach)
	for j in range(maxi(floori(box.position.y + half), 0), mini(ceili(box.end.y + half), n - 1) + 1):
		for i in range(maxi(floori(box.position.x + half), 0), mini(ceili(box.end.x + half), n - 1) + 1):
			var at := Vector2(i - half, j - half)
			var near := INF
			var along := 0.0
			for s in way.size() - 1:
				var p := Geometry2D.get_closest_point_to_segment(at, way[s], way[s + 1])
				var d := at.distance_squared_to(p)
				if d < near:
					near = d
					along = gone[s] + way[s].distance_to(p)
			near = sqrt(near)
			if near >= reach:
				continue
			var ends := LevelNoise.smooth(0.0, 18.0, along) * LevelNoise.smooth(0.0, 18.0, long - along)
			var down := -TRENCH_DEPTH * (1.0 - LevelNoise.smooth(3.5, 11.0, near))
			var bank := TRENCH_BANK * LevelNoise.smooth(6.0, 11.0, near) * (1.0 - LevelNoise.smooth(11.5, reach, near))
			floor_h[j * n + i] += (down + bank) * ends
