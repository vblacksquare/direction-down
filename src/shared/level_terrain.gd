class_name LevelTerrain
## Turns the placed pieces of a LevelGenerator.Layout into one continuous height field, so that the 10 m
## block grid leaves no trace: the pieces' relief, plus a low-frequency macro relief that runs over the whole
## world, a smooth flat spawn and target site, a meandering river, and explosion craters. Pure data and
## deterministic (LevelNoise, + - * / sqrt only), the same on the server and every client.

## A piece with props or water keeps one relief offset over its footprint, so its props stand on the ground
## they were built for; that offset blends into the continuous relief over this many metres at the border.
const FLAT_BLEND := 3.0
## The same for pieces with only a few props (rocks, a hill with a boulder): a wider blend leaves no visible patch.
const SOFT_BLEND := 9.0
## Rocks sink at most this far (metres) to stand on ground that fell away under them.
const SETTLE_MAX := 0.7
## River: how far from the water's edge the channel shapes the ground, beyond its bank, metres.
const RIVER_FADE := 8.0
## River samples every this many metres.
const RIVER_STEP := 2.0
## Candidate river lines tried, and how far a river keeps from the spawn, the target and special pieces, metres.
const RIVER_TRIES := 1200
const RIVER_KEEP_OFF := 20.0
## Craters: tries per crater, the reach of a crater in radii, and the gap between two craters, metres.
const CRATER_TRIES := 40
const CRATER_REACH := 1.6
const CRATER_GAP := 3.0
const NO_RIVER := 1.0e9
## Cell of the coarse masks (metres) that keep rivers off things and off each other.
const MASK_CELL := 4.0


## Fills layout.terrain, water, boxes, craters and the river from layout.placements.
static func compose(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, rules: Dictionary, run_seed: int,
		parallel: bool = true) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var base := PackedFloat32Array()
	base.resize(n * n)
	var raw_boxes: Array = []
	var turned_cache: Dictionary = {}
	for k in layout.placements.size():
		var pl: Dictionary = layout.placements[k]
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		var key := "%s#%d" % [piece.id, pl.rot]
		if not turned_cache.has(key):
			turned_cache[key] = piece.rotated(pl.rot)
		var turned: Dictionary = turned_cache[key]
		var sz: Vector2i = turned.size
		var h: PackedFloat32Array = turned.heights
		var cols := sz.x * LevelPieceDef.STEPS + 1
		var rows := sz.y * LevelPieceDef.STEPS + 1
		var gx0: int = pl.cell.x * LevelPieceDef.STEPS
		var gz0: int = pl.cell.y * LevelPieceDef.STEPS
		for j in rows:
			var dst := (gz0 + j) * n + gx0
			for i in cols:
				base[dst + i] = h[j * cols + i]
		var c: Vector3 = pl.center
		for b: Array in turned.boxes:
			raw_boxes.append([c.x + b[0], b[1], c.z + b[2], b[3], b[4], b[5], k])

	# The noise of the relief is most of the work of a level: a row is arithmetic alone, so the rows can be shared out.
	var rows: Array = []
	rows.resize(n)
	each(n, func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(n)
		var z := -half + j
		for i in n:
			row[i] = layout.macro_offset(-half + i, z)
		rows[j] = row, parallel)
	var macro := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		macro.append_array(row)
	var pond_rects: Array[Rect2] = []
	var prop_rects: Array[Rect2] = []
	var big_rects: Array[Rect2] = []
	_flat_offsets(layout, pieces_by_id, macro, pond_rects, prop_rects, big_rects)

	var terrain := PackedFloat32Array()
	terrain.resize(n * n)
	for k in n * n:
		terrain[k] = base[k] + macro[k]
	var fade := float(rules.flatten_distance)
	_flatten(layout, terrain, layout.spawn_rect, fade)
	_flatten(layout, terrain, layout.target_rect, fade)

	var water := PackedFloat32Array()
	water.resize(n * n)
	water.fill(LevelGenerator.WATER_NONE)
	var rd := PackedFloat32Array()
	var rhw := PackedFloat32Array()
	var ry := PackedFloat32Array()
	rd.resize(n * n)
	rd.fill(NO_RIVER)
	rhw.resize(n * n)
	ry.resize(n * n)
	var keep_off: Array[Rect2] = []
	keep_off.append_array(pond_rects)
	keep_off.append_array(prop_rects)
	keep_off.append_array(big_rects)
	if bool(rules.river):
		_river(layout, rules, run_seed, terrain, macro, water, rd, rhw, ry, pond_rects, prop_rects, parallel)
	_craters(layout, rules, run_seed, terrain, rd, rhw, keep_off, float(rules.river_bank))
	_ponds(layout, pieces_by_id, water, terrain)
	_settle(layout, pieces_by_id, raw_boxes, base, terrain)
	_props(layout, raw_boxes, rd, rhw, float(rules.river_bank))
	layout.terrain = terrain
	layout.water = water


## Runs `fn(index)` for every index from 0 until `count`, on the worker threads when `parallel`, and returns when all are
## done. What it does must not depend on the order: each index writes its own place in a list made beforehand, so the
## result is the same bit for bit however many threads there are.
static func each(count: int, fn: Callable, parallel: bool) -> void:
	if parallel and OS.get_processor_count() > 1:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(fn, count, -1, true, "level"))
		return
	for i in count:
		fn.call(i)


## Lifts every placement's props by the macro relief at its centre, and keeps the relief offset flat under
## pieces with props or water. Collects the footprints (metres) of ponds and of structures.
static func _flat_offsets(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, macro: PackedFloat32Array,
		pond_rects: Array[Rect2], prop_rects: Array[Rect2], big_rects: Array[Rect2]) -> void:
	var n := layout.samples()
	for pl: Dictionary in layout.placements:
		var c: Vector3 = pl.center
		pl["lift"] = layout.macro_offset(c.x, c.z)
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		if not piece.needs_flat_offset():
			continue
		var sz: Vector2i = pl.size
		var blend := SOFT_BLEND
		if piece.has_water():
			blend = FLAT_BLEND
		elif piece.is_structure():
			blend = minf(FLAT_BLEND + 1.5 * (maxi(sz.x, sz.y) - 1), 12.0)
		var gx0: int = pl.cell.x * LevelPieceDef.STEPS
		var gz0: int = pl.cell.y * LevelPieceDef.STEPS
		var gx1 := gx0 + sz.x * LevelPieceDef.STEPS
		var gz1 := gz0 + sz.y * LevelPieceDef.STEPS
		for j in range(gz0, gz1 + 1):
			for i in range(gx0, gx1 + 1):
				var edge := mini(mini(i - gx0, gx1 - i), mini(j - gz0, gz1 - j))
				var w := LevelNoise.smooth(0.0, blend, float(edge))
				var k := j * n + i
				macro[k] = macro[k] + (float(pl.lift) - macro[k]) * w
		var rect := Rect2(c.x - sz.x * 5.0, c.z - sz.y * 5.0, sz.x * 10.0, sz.y * 10.0)
		if piece.has_water():
			pond_rects.append(rect)
		elif piece.is_structure():
			prop_rects.append(rect)
		elif sz.x * sz.y >= 4:
			# A big piece with props (a monolith, ribs): craters keep off it, so it keeps its props.
			big_rects.append(rect)


## Blends the ground into flat (y = 0) over `fade` metres round a rectangle.
static func _flatten(layout: LevelGenerator.Layout, terrain: PackedFloat32Array, rect: Rect2, fade: float) -> void:
	if rect.size == Vector2.ZERO:
		return
	var n := layout.samples()
	var half := layout.outer_half()
	var i0 := maxi(floori(rect.position.x - fade + half), 0)
	var i1 := mini(ceili(rect.end.x + fade + half), n - 1)
	var j0 := maxi(floori(rect.position.y - fade + half), 0)
	var j1 := mini(ceili(rect.end.y + fade + half), n - 1)
	for j in range(j0, j1 + 1):
		var z := -half + j
		var dz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
		for i in range(i0, i1 + 1):
			var x := -half + i
			var dx := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
			var w := 1.0 - LevelNoise.smooth(0.0, fade, sqrt(dx * dx + dz * dz))
			var k := j * n + i
			terrain[k] = terrain[k] * (1.0 - w)


# --- River -------------------------------------------------------------------------------

## Meandering channels across the world from one side to the other (`river_count` of them, side by side), in the
## macro valleys, away from the spawn, the target, ponds and pieces with props. The ground in a corridor follows
## the macro relief only (no hills), dips into a wading bed, and rises in smooth banks.
static func _river(layout: LevelGenerator.Layout, rules: Dictionary, run_seed: int, terrain: PackedFloat32Array,
		macro: PackedFloat32Array, water: PackedFloat32Array, rd: PackedFloat32Array, rhw: PackedFloat32Array,
		ry: PackedFloat32Array, ponds: Array[Rect2], structures: Array[Rect2], parallel: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x52495645
	var half := layout.outer_half()
	var count := int(2.0 * half / RIVER_STEP) + 1
	var bank := float(rules.river_bank)
	var taken := PackedByteArray()
	taken.resize(_mask_side(half) * _mask_side(half))
	taken.fill(0)
	for river_no in maxi(int(rules.river_count), 1):
		var best := _river_candidates(layout, rng, count, half, ponds, structures, taken, river_no, parallel)
		if best.is_empty():
			break
		var width_seed := rng.randi() & 0xFFFF
		var hw := PackedFloat32Array()
		hw.resize(count)
		var low := PackedFloat32Array()
		low.resize(count)
		for k in count:
			hw[k] = float(rules.river_half_width) * (0.8 + 0.6 * LevelNoise.fbm(k * RIVER_STEP, 5.0, 70.0, 2, width_seed))
			low[k] = layout.macro_offset(best[k].x, best[k].y)
		# The surface sits a bit under the lowest ground near each point, smoothed so it flows.
		var surface := _smooth(_window_min(low, 6), 6)
		for k in count:
			surface[k] -= 0.5
		layout.rivers.append({"points": best, "half": hw, "y": surface})
		if river_no == 0:
			layout.river_points = best
			layout.river_half = hw
			layout.river_y = surface
		_rasterize_river(layout, best, hw, surface, rd, rhw, ry, bank)
		_mark_taken(taken, best, half, float(rules.river_spacing))
	if layout.rivers.is_empty():
		return
	var n := layout.samples()
	var depth := float(rules.river_depth)
	for k in n * n:
		var d := rd[k]
		var w_edge := rhw[k] + bank
		if d >= w_edge + RIVER_FADE:
			continue
		var h := rhw[k]
		var yw := ry[k]
		var target: float
		if d <= h:
			var q := d / h
			target = yw - depth * (1.0 - q * q)
		else:
			var t := LevelNoise.smooth(h, w_edge, d)
			target = maxf(yw + 0.05 + (macro[k] - yw - 0.05) * t, yw + 0.05)
		var wc := 1.0 - LevelNoise.smooth(w_edge, w_edge + RIVER_FADE, d)
		terrain[k] = terrain[k] + (target - terrain[k]) * wc
		if d <= h + 1.5:
			water[k] = yw


## Distance to the river's centre line, half width and surface height at every sample near it.
static func _rasterize_river(layout: LevelGenerator.Layout, pts: PackedVector2Array, halves: PackedFloat32Array,
		surface: PackedFloat32Array, rd: PackedFloat32Array, rhw: PackedFloat32Array, ry: PackedFloat32Array,
		bank: float) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for k in pts.size() - 1:
		var ax := pts[k].x
		var az := pts[k].y
		var abx := pts[k + 1].x - ax
		var abz := pts[k + 1].y - az
		var len2 := abx * abx + abz * abz
		var hw0 := halves[k]
		var hw1 := halves[k + 1]
		var reach := maxf(hw0, hw1) + bank + RIVER_FADE + 1.0
		var i0 := maxi(floori(minf(ax, ax + abx) - reach + half), 0)
		var i1 := mini(ceili(maxf(ax, ax + abx) + reach + half), n - 1)
		var j0 := maxi(floori(minf(az, az + abz) - reach + half), 0)
		var j1 := mini(ceili(maxf(az, az + abz) + reach + half), n - 1)
		for j in range(j0, j1 + 1):
			var pz := -half + j - az
			for i in range(i0, i1 + 1):
				var px := -half + i - ax
				var t := clampf((px * abx + pz * abz) / len2, 0.0, 1.0)
				var dx := px - abx * t
				var dz := pz - abz * t
				var d := sqrt(dx * dx + dz * dz)
				var idx := j * n + i
				if d < rd[idx]:
					rd[idx] = d
					rhw[idx] = hw0 + (hw1 - hw0) * t
					ry[idx] = surface[k] + (surface[k + 1] - surface[k]) * t


## Side (cells) of the coarse masks used to keep rivers off things and off each other.
static func _mask_side(half: float) -> int:
	return int(ceil(2.0 * half / MASK_CELL)) + 1


## Marks the mask cells within `spacing` metres of a river line.
static func _mark_taken(taken: PackedByteArray, pts: PackedVector2Array, half: float, spacing: float) -> void:
	var side := _mask_side(half)
	var r := int(ceil(spacing / MASK_CELL))
	for k in range(0, pts.size(), 2):
		var ci := roundi((pts[k].x + half) / MASK_CELL)
		var cj := roundi((pts[k].y + half) / MASK_CELL)
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				if di * di + dj * dj > r * r:
					continue
				var i := ci + di
				var j := cj + dj
				if i >= 0 and j >= 0 and i < side and j < side:
					taken[j * side + i] = 1


## Marks the mask cells a rectangle covers.
static func _mark_rect(mask: PackedByteArray, rect: Rect2, half: float) -> void:
	var side := _mask_side(half)
	var i0 := maxi(floori((rect.position.x + half) / MASK_CELL), 0)
	var i1 := mini(ceili((rect.end.x + half) / MASK_CELL), side - 1)
	var j0 := maxi(floori((rect.position.y + half) / MASK_CELL), 0)
	var j1 := mini(ceili((rect.end.y + half) / MASK_CELL), side - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			mask[j * side + i] = 1


## The best of RIVER_TRIES random meandering lines from one side of the world to the other: the lowest ground
## (the macro valleys) among those that keep off the spawn, the target, ponds and structures (and `taken`, the
## neighbourhood of the rivers already laid, which also fixes the direction of the next ones). Without such a
## line it may come close to the ponds (a pond is never crossed), the structures and the spawn never.
static func _river_candidates(layout: LevelGenerator.Layout, rng: RandomNumberGenerator, count: int, half: float,
		ponds: Array[Rect2], structures: Array[Rect2], taken: PackedByteArray, river_no: int,
		parallel: bool) -> PackedVector2Array:
	var side := _mask_side(half)
	var scale := maxf(layout.map_half() / 105.0, 1.0)
	var axis := -1
	if river_no > 0 and not layout.river_points.is_empty():
		var first := layout.river_points
		axis = 0 if absf(first[first.size() - 1].y - first[0].y) > absf(first[first.size() - 1].x - first[0].x) else 1
	for pass_no in 2:
		var forbidden := taken.duplicate()
		for r in [layout.spawn_rect.grow(RIVER_KEEP_OFF), layout.target_rect.grow(RIVER_KEEP_OFF)]:
			_mark_rect(forbidden, r, half)
		for r in structures:
			_mark_rect(forbidden, r.grow(RIVER_KEEP_OFF * 0.4), half)
		for r in ponds:
			_mark_rect(forbidden, r.grow(RIVER_KEEP_OFF * 0.4 if pass_no == 0 else 1.0), half)
		# Drawn one after another, so that the generator's numbers are used as ever; walked in any order.
		var tries: Array = []
		tries.resize(RIVER_TRIES)
		for attempt in RIVER_TRIES:
			var along_z := rng.randi() % 2 == 0
			if axis >= 0:
				along_z = axis == 0
			tries[attempt] = [along_z, rng.randf_range(-0.8, 0.8) * layout.map_half(), rng.randf_range(20.0, 40.0) * scale,
				rng.randf_range(-30.0, 30.0) * scale, rng.randi() & 0xFFFF]
		var lines: Array = []
		var scores: Array = []
		lines.resize(RIVER_TRIES)
		scores.resize(RIVER_TRIES)
		each(RIVER_TRIES, func(attempt: int) -> void:
			var drawn: Array = tries[attempt]
			var along_z: bool = drawn[0]
			var p0: float = drawn[1]
			var amp: float = drawn[2]
			var slant: float = drawn[3]
			var s: int = drawn[4]
			var pts := PackedVector2Array()
			pts.resize(count)
			var score := 0.0
			for k in count:
				var t := -half + k * RIVER_STEP
				var off := clampf(p0 + (LevelNoise.fbm(t, 0.0, 130.0 * sqrt(scale), 2, s) - 0.5) * 3.0 * amp + t / half * slant,
					-half * 0.85, half * 0.85)
				var p := Vector2(off, t) if along_z else Vector2(t, off)
				pts[k] = p
				var ci := roundi((p.x + half) / MASK_CELL)
				var cj := roundi((p.y + half) / MASK_CELL)
				if forbidden[clampi(cj, 0, side - 1) * side + clampi(ci, 0, side - 1)] != 0:
					return
				score += layout.macro_offset(p.x, p.y)
			lines[attempt] = pts
			scores[attempt] = score, parallel)
		var best := PackedVector2Array()
		var best_score := INF
		for attempt in RIVER_TRIES:
			if lines[attempt] != null and float(scores[attempt]) < best_score:
				best_score = scores[attempt]
				best = lines[attempt]
		if not best.is_empty():
			return best
	return PackedVector2Array()


static func _window_min(a: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := a.duplicate()
	for k in a.size():
		var m := a[k]
		for o in range(maxi(k - radius, 0), mini(k + radius + 1, a.size())):
			m = minf(m, a[o])
		out[k] = m
	return out


static func _smooth(a: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var cur := a
	for pass_no in 2:
		var out := cur.duplicate()
		for k in cur.size():
			var sum := 0.0
			var cnt := 0
			for o in range(maxi(k - radius, 0), mini(k + radius + 1, cur.size())):
				sum += cur[o]
				cnt += 1
			out[k] = sum / cnt
		cur = out
	return cur


# --- Craters -----------------------------------------------------------------------------

## Explosion craters at random continuous positions: a bowl, a raised rim, a smooth join. Never on the spawn,
## the target, the river, ponds or pieces with props.
static func _craters(layout: LevelGenerator.Layout, rules: Dictionary, run_seed: int, terrain: PackedFloat32Array,
		rd: PackedFloat32Array, rhw: PackedFloat32Array, keep_off: Array[Rect2], bank: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x43524154
	var n := layout.samples()
	var half := layout.outer_half()
	var in_map := rng.randi_range(int(rules.crater_min), maxi(int(rules.crater_min), int(rules.crater_max)))
	var in_ring := (in_map * 3 + 4) / 5
	var rmin := float(rules.crater_radius_min)
	var rmax := float(rules.crater_radius_max)
	var fade := float(rules.flatten_distance)
	for zone in 2:
		var want := in_map if zone == 0 else in_ring
		var placed := 0
		var tries := 0
		while placed < want and tries < CRATER_TRIES * maxi(want, 1):
			tries += 1
			var u := rng.randf()
			var r := rmin + (rmax - rmin) * u * u
			var reach := r * CRATER_REACH
			var lim := (layout.map_half() if zone == 0 else half) - reach * 0.5
			var c := Vector2(rng.randf_range(-lim, lim), rng.randf_range(-lim, lim))
			var inside_map := absf(c.x) < layout.map_half() and absf(c.y) < layout.map_half()
			if inside_map != (zone == 0):
				continue
			if not _crater_fits(layout, c, r, reach, rd, rhw, keep_off, bank, fade):
				continue
			var depth := clampf(0.28 * r, 0.9, 3.2)
			layout.craters.append(Vector4(c.x, c.y, r, depth))
			_stamp_crater(terrain, n, half, c, r, depth)
			placed += 1


static func _crater_fits(layout: LevelGenerator.Layout, c: Vector2, r: float, reach: float, rd: PackedFloat32Array,
		rhw: PackedFloat32Array, keep_off: Array[Rect2], bank: float, fade: float) -> bool:
	if layout.spawn_rect.grow(reach + fade * 0.5).has_point(c) or layout.target_rect.grow(reach + fade * 0.5).has_point(c):
		return false
	for rect in keep_off:
		if rect.grow(reach + 1.0).has_point(c):
			return false
	for o in layout.craters:
		if Vector2(o.x, o.y).distance_to(c) < (o.z + r) * 1.3 + CRATER_GAP:
			return false
	var n := layout.samples()
	var half := layout.outer_half()
	var i := clampi(roundi(c.x + half), 0, n - 1)
	var j := clampi(roundi(c.y + half), 0, n - 1)
	var d := rd[j * n + i]
	return d >= NO_RIVER or d - rhw[j * n + i] - bank - RIVER_FADE > reach


## Adds the crater profile to the terrain: bowl (zero slope at the lip), raised rim, smooth to nothing.
static func _stamp_crater(terrain: PackedFloat32Array, n: int, half: float, c: Vector2, r: float, depth: float) -> void:
	var reach := r * CRATER_REACH
	var rim := depth * 0.4
	var i0 := maxi(floori(c.x - reach + half), 0)
	var i1 := mini(ceili(c.x + reach + half), n - 1)
	var j0 := maxi(floori(c.y - reach + half), 0)
	var j1 := mini(ceili(c.y + reach + half), n - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var t := Vector2(-half + i - c.x, -half + j - c.y).length() / r
			if t >= CRATER_REACH:
				continue
			var dh := 0.0
			if t < 1.0:
				var q := 1.0 - t * t
				dh = -depth * q * q
			var b := 1.0 - (t - 1.15) * (t - 1.15) / 0.2025
			if b > 0.0:
				dh += rim * b * b
			terrain[j * n + i] += dh


## A pond's water: the surface level over the core of its footprint, where its relief offset is flat.
static func _ponds(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, water: PackedFloat32Array,
		terrain: PackedFloat32Array) -> void:
	var n := layout.samples()
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		if not piece.has_water():
			continue
		var sz: Vector2i = pl.size
		var gx0: int = pl.cell.x * LevelPieceDef.STEPS
		var gz0: int = pl.cell.y * LevelPieceDef.STEPS
		var gx1 := gx0 + sz.x * LevelPieceDef.STEPS
		var gz1 := gz0 + sz.y * LevelPieceDef.STEPS
		var y := float(pl.lift) + piece.water_level
		for j in range(gz0 + int(FLAT_BLEND), gz1 - int(FLAT_BLEND) + 1):
			for i in range(gx0 + int(FLAT_BLEND), gx1 - int(FLAT_BLEND) + 1):
				water[j * n + i] = y
				# However the relief bends at the rim, the bed is never deeper than a wade.
				terrain[j * n + i] = maxf(terrain[j * n + i], y - LevelPieceDef.MAX_WADE + 0.05)


## Where the relief, a river bank or a crater took the ground from under the rocks of a piece, they sink until they stand
## on it again; when that would bury them (more than SETTLE_MAX) they go altogether. Structures and ponds stand on
## ground that is kept flat for them.
static func _settle(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, raw_boxes: Array, base: PackedFloat32Array,
		terrain: PackedFloat32Array) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var sink := {}
	for b: Array in raw_boxes:
		var pl: Dictionary = layout.placements[b[6]]
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		if piece.is_structure() or piece.has_water():
			continue
		var i0 := clampi(floori(b[0] - b[3] * 0.5 + half), 0, n - 1)
		var i1 := clampi(ceili(b[0] + b[3] * 0.5 + half), 0, n - 1)
		var j0 := clampi(floori(b[2] - b[5] * 0.5 + half), 0, n - 1)
		var j1 := clampi(ceili(b[2] + b[5] * 0.5 + half), 0, n - 1)
		var was := -INF
		var low := INF
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				was = maxf(was, base[j * n + i])
				low = minf(low, terrain[j * n + i])
		var bottom := float(b[1]) - float(b[4]) * 0.5
		# A box that lies on another one does not count.
		if bottom <= was + 0.05:
			sink[b[6]] = maxf(sink.get(b[6], 0.0), bottom + float(pl.lift) - low + 0.04)
	for k: int in sink:
		if sink[k] > SETTLE_MAX:
			layout.placements[k]["props"] = false
		elif sink[k] > 0.0:
			layout.placements[k]["lift"] = float(layout.placements[k].lift) - sink[k]


## The props, lifted onto the relief. A piece's props are one model, so they go all together: when the river
## or a crater covers any box of a piece, none of its boxes stay and its placement is marked `props = false`
## (the client then leaves its props model out).
static func _props(layout: LevelGenerator.Layout, raw_boxes: Array, rd: PackedFloat32Array, rhw: PackedFloat32Array,
		bank: float) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var lost := {}
	for b: Array in raw_boxes:
		var cx: float = b[0]
		var cz: float = b[2]
		var size := maxf(float(b[3]), float(b[5])) * 0.5
		var i := clampi(roundi(cx + half), 0, n - 1)
		var j := clampi(roundi(cz + half), 0, n - 1)
		var hit := rd[j * n + i] < rhw[j * n + i] + bank + size
		if not hit:
			for o in layout.craters:
				if Vector2(o.x, o.y).distance_to(Vector2(cx, cz)) < o.z * CRATER_REACH + size:
					hit = true
					break
		if hit:
			lost[b[6]] = true
	for k: int in lost:
		layout.placements[k]["props"] = false
	for b: Array in raw_boxes:
		if not layout.placements[b[6]].props:
			continue
		var lift: float = layout.placements[b[6]].lift
		layout.boxes.append([b[0], float(b[1]) + lift, b[2], b[3], b[4], b[5]])
