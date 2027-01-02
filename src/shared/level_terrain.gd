class_name LevelTerrain
## Turns the placed pieces of a LevelGenerator.Layout into one continuous height field, so that the 10 m
## block grid leaves no trace: the pieces' relief, plus a low-frequency macro relief that runs over the whole
## world, a smooth flat spawn and target site, a meandering river, and explosion craters. Pure data and
## deterministic (LevelNoise, + - * / sqrt only), the same on the server and every client.
##
## On a run with raised land (LevelRelief, part of the macro relief then) what has to stand level is not blended into
## a patch of its own: the relief round it is bent so that it climbs or falls away from it no faster than
## `relief_pad_slope` (_plan_pads).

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
## On raised land a crater keeps to ground that climbs or falls by no more than this per metre across it.
const CRATER_SLOPE := 0.2
const NO_RIVER := 1.0e9
## Cell of the coarse masks (metres) that keep rivers off things and off each other.
const MASK_CELL := 4.0
## Raised land: structures, ponds and giants stand on ground that is level all over their footprint. Other pieces with
## props (rocks, a hill with a boulder) only round their props, PAD_AROUND metres and blending over PAD_BLEND; where
## the ground falls or climbs by more than PAD_DROP metres across them, their props are left out.
const PAD_DROP := 2.5
const PAD_AROUND := 1.0
const PAD_BLEND := 7.0
## The most the clamp round what stands level is rounded off, metres.
const PAD_ROUND := 2.0
## A river takes a line along which the raised land changes by at most this share of its height, read this far to
## either side of it as well: it runs along the low land (or the high), never up or down a hillside.
const RIVER_CLIMB := 0.25
const RIVER_SIDE := 16.0
const RIVER_PAST := 50.0
const RIVER_SLANT := 7.0


## Metres of height across a square from which saws() may cut it the other way.
const SAW_STEEP := 1.1

## Fills layout.terrain, water, boxes, craters and the river from layout.placements.
static func compose(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, rules: Dictionary, run_seed: int,
		parallel: bool = true) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	# Twice the swell can put a river twice as far under the ground beside it: its banks are as much wider.
	if layout.relief:
		rules = rules.duplicate()
		rules.river_bank = float(rules.river_bank) * float(rules.relief_scale)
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
			# Then the placement it came from, and whether it is ground (LevelPieceDef.boxes).
			raw_boxes.append([c.x + b[0], b[1], c.z + b[2], b[3], b[4], b[5], k, b.size() < 7 or bool(b[6])])

	# The noise of the relief is most of the work of a level: a row is arithmetic alone, so the rows can be shared out.
	# Raised land: how high and low the ground may be round what has to stand level.
	var pads: _Pads = _plan_pads(layout, pieces_by_id, rules) if layout.relief else null
	var rows: Array = []
	rows.resize(n)
	# The pieces' own relief, row by row as the hillsides leave it.
	var own_rows: Array = []
	own_rows.resize(n)
	each(n, func(j: int) -> void:
		var row := PackedFloat32Array()
		row.resize(n)
		var z := -half + j
		if not is_instance_valid(pads):
			for i in n:
				row[i] = layout.macro_offset(-half + i, z)
		else:
			for i in n:
				row[i] = layout.macro_amplitude * (LevelNoise.fbm(-half + i, z, layout.macro_wavelength, 2, layout.macro_seed) - 0.5) * 4.0
			var own := base.slice(j * n, (j + 1) * n)
			layout.relief.add_row(row, z, own)
			own_rows[j] = own
			pads.clamp_row(row, j)
		rows[j] = row, parallel)
	var macro := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		macro.append_array(row)
	var pond_rects: Array[Rect2] = []
	var prop_rects: Array[Rect2] = []
	var big_rects: Array[Rect2] = []
	if pads:
		_lift_pads(layout, pieces_by_id, macro, pads, turned_cache)
	_flat_offsets(layout, pieces_by_id, macro, pond_rects, prop_rects, big_rects)

	# The pieces' own mounds give way on a hillside (_settle still compares with the pieces as they are).
	var ground := base
	if pads:
		ground = PackedFloat32Array()
		for row: PackedFloat32Array in own_rows:
			ground.append_array(row)
	var terrain := PackedFloat32Array()
	terrain.resize(n * n)
	for k in n * n:
		terrain[k] = ground[k] + macro[k]
	var fade := float(rules.flatten_distance)
	_flatten(layout, terrain, layout.spawn_rect, fade, 0.0)
	_flatten(layout, terrain, layout.target_rect, fade, pads.site if pads else 0.0)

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
	if layout.relief:
		# Every third sample both ways, with a margin, is close enough for what reads it (Level).
		for j in range(0, n, 3):
			for i in range(0, n, 3):
				layout.lowest = minf(layout.lowest, terrain[j * n + i] - 2.0)
				layout.highest = maxf(layout.highest, terrain[j * n + i] + 2.0)
	layout.terrain = terrain
	layout.water = water


## Whether the ground triangle of the samples a, b, c (terrain `t`, vault `v`) lies wholly inside the rock of the
## vault: never seen nor touched.
static func buried(t: PackedFloat32Array, v: PackedFloat32Array, a: int, b: int, c: int) -> bool:
	return v[a] < t[a] - Level.BURIED and v[b] < t[b] - Level.BURIED and v[c] < t[c] - Level.BURIED


## Whether the square of heights at `k` (of `n` samples a side) is cut along its other diagonal under a vault: it is
## steep, and that one runs far nearer the level, where the usual cut leaves a tooth on the wall. The drawing and the
## collision both; what is that steep is not walked on, so the height map keeps the usual cut.
static func saws(h: PackedFloat32Array, k: int, n: int) -> bool:
	var a := h[k]
	var b := h[k + 1]
	var c := h[k + n]
	var e := h[k + n + 1]
	if maxf(maxf(a, b), maxf(c, e)) - minf(minf(a, b), minf(c, e)) < SAW_STEEP:
		return false
	return absf(b - c) < absf(a - e)


## The height over (x, z) of the mesh a vault level draws and collides with, `h` being its ground or its vault and
## `half` layout.outer_half(): the squares saws() takes are cut the other way, so Layout.terrain_at and vault_at are metres
## off there. INF beside open sky.
static func drawn_height(h: PackedFloat32Array, n: int, half: float, x: float, z: float) -> float:
	var gx := clampf(x + half, 0.0, n - 1.001)
	var gz := clampf(z + half, 0.0, n - 1.001)
	var k := int(gz) * n + int(gx)
	var a := h[k]
	var b := h[k + 1]
	var c := h[k + n]
	var e := h[k + n + 1]
	if a + b + c + e == INF:
		return INF
	var fx := gx - int(gx)
	var fz := gz - int(gz)
	if not saws(h, k, n):
		return LevelGenerator.triangle_height(a, b, c, e, fx, fz)
	if fx + fz <= 1.0:
		return a + fx * (b - a) + fz * (c - a)
	return e + (1.0 - fx) * (c - e) + (1.0 - fz) * (b - e)


## Runs `fn(index)` for every index from 0 until `count`, on the worker threads when `parallel`, and returns when all are
## done. What it does must not depend on the order: each index writes its own place in a list made beforehand, so the
## result is the same bit for bit however many threads there are.
## Nor may `fn`, or anything it calls, have an operator on a value of no known type (a `match` on a Variant or against
## enum values has them), or `%` or `/` on ints or integer vectors: Godot 4.8 crashes now and then on those
## (godotengine/godot#124010; docs/modding.md has what to write).
static func each(count: int, fn: Callable, parallel: bool) -> void:
	if parallel and OS.get_processor_count() > 1:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(fn, count, LoadBudget.workers(), true, "level"))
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
		# Raised land: _lift_pads has already lifted it and levelled the ground.
		if not layout.relief:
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
		if not layout.relief:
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


## Raised land: what has to stand level, and the least and most the ground round it may be.
class _Pads:
	extends RefCounted
	var rects: Array[Rect2] = []
	## Height of the ground under each rect, and the placement it is of (-1: the spawn, -2: the boss's site).
	var values: Array[float] = []
	var owners: Array[int] = []
	var small: Array[int] = []
	var site := 0.0
	var side := 0
	## The bounds on a grid of LevelRelief.CELL metres (the block grid lies on it).
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()

	## Keeps a row of the relief within the bounds.
	func clamp_row(row: PackedFloat32Array, j: int) -> void:
		var last := side - 1.001
		var gz := minf(j / LevelRelief.CELL, last)
		var cj := int(gz)
		var fz := gz - cj
		var least_row := PackedFloat32Array()
		var most_row := PackedFloat32Array()
		least_row.resize(side)
		most_row.resize(side)
		for i in side:
			var k := cj * side + i
			least_row[i] = lo[k] + (lo[k + side] - lo[k]) * fz
			most_row[i] = hi[k] + (hi[k + side] - hi[k]) * fz
		for n in row.size():
			var gx := minf(n / LevelRelief.CELL, last)
			var i := int(gx)
			var fx := gx - i
			var least := least_row[i] + (least_row[i + 1] - least_row[i]) * fx
			var most := maxf(most_row[i] + (most_row[i + 1] - most_row[i]) * fx, least)
			var v := row[n]
			# Eased where it meets them, and exactly them where they are one.
			var soft := minf(LevelTerrain.PAD_ROUND, (most - least) * 0.5)
			if soft <= 0.0:
				row[n] = least
			elif v > most - soft or v < least + soft:
				var over := maxf(soft - absf(v - most), 0.0)
				v = minf(v, most) - over * over / (4.0 * soft)
				var under := maxf(soft - absf(v - least), 0.0)
				row[n] = maxf(v, least) + under * under / (4.0 * soft)


## Raised land: the spawn stays at 0; the boss's site, structures, ponds and big prop pieces take the height of the
## relief at their middle, but no further from those placed before than `relief_pad_slope` allows. The bounds keep
## the ground within that slope of all of them, so it is level under each and never steps. Small prop pieces level
## only the ground round their props (_lift_pads).
static func _plan_pads(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, rules: Dictionary) -> _Pads:
	var out := _Pads.new()
	var half := layout.outer_half()
	var slope := maxf(float(rules.relief_pad_slope), 0.05)
	var cell := LevelRelief.CELL
	var side := int(2.0 * half / cell) + 1
	out.side = side
	# What the relief spans, near enough.
	var low := 0.0
	var high := 0.0
	for j in range(0, side, 4):
		for i in range(0, side, 4):
			var h := layout.macro_offset(-half + i * cell, -half + j * cell)
			low = minf(low, h)
			high = maxf(high, h)
	low -= 4.0
	high += 4.0
	out.lo.resize(side * side)
	out.hi.resize(side * side)
	out.lo.fill(low)
	out.hi.fill(high)

	var big: Array[int] = []
	for k in layout.placements.size():
		var pl: Dictionary = layout.placements[k]
		if pl.kind != "piece":
			continue
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		# A vista is too wide to find level ground by itself and would lose its models on any slope.
		if piece.is_structure() or piece.has_water() or piece.has_tag(LevelPieceDef.TAG_VISTA) \
				or (piece.needs_flat_offset() and _is_giant(piece, rules)):
			big.append(k)
		elif piece.needs_flat_offset():
			out.small.append(k)
	big.sort_custom(func(a: int, b: int) -> bool:
		var area_a: int = layout.placements[a].size.x * layout.placements[a].size.y
		var area_b: int = layout.placements[b].size.x * layout.placements[b].size.y
		# Vistas come last: each pad yields to those before it, and nothing else may move because a vista stands.
		var late_a: bool = pieces_by_id[layout.placements[a].id].has_tag(LevelPieceDef.TAG_VISTA)
		var late_b: bool = pieces_by_id[layout.placements[b].id].has_tag(LevelPieceDef.TAG_VISTA)
		if late_a != late_b:
			return late_b
		return area_a > area_b if area_a != area_b else a < b)

	out.rects.append(layout.spawn_rect)
	out.owners.append(-1)
	if layout.target_rect.size != Vector2.ZERO:
		out.rects.append(layout.target_rect)
		out.owners.append(-2)
	for k in big:
		var pl: Dictionary = layout.placements[k]
		var size := Vector2(pl.size) * LevelPieceDef.BLOCK
		out.rects.append(Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size))
		out.owners.append(k)
	for p in out.rects.size():
		var rect := out.rects[p]
		var value := 0.0
		if p > 0:
			var middle := rect.get_center()
			var least := -INF
			var most := INF
			for q in p:
				var room := slope * _rect_gap(rect, out.rects[q])
				least = maxf(least, out.values[q] - room)
				most = minf(most, out.values[q] + room)
			value = clampf(layout.macro_offset(middle.x, middle.y), least, most)
		out.values.append(value)
		if out.owners[p] == -2:
			out.site = value
		var reach := maxf(value - low, high - value) / slope
		var i0 := maxi(floori((rect.position.x - reach + half) / cell), 0)
		var i1 := mini(ceili((rect.end.x + reach + half) / cell), side - 1)
		var j0 := maxi(floori((rect.position.y - reach + half) / cell), 0)
		var j1 := mini(ceili((rect.end.y + reach + half) / cell), side - 1)
		for j in range(j0, j1 + 1):
			var z := -half + j * cell
			var dz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
			for i in range(i0, i1 + 1):
				var x := -half + i * cell
				var dx := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
				var room := slope * sqrt(dx * dx + dz * dz)
				var k := j * side + i
				out.lo[k] = maxf(out.lo[k], value - room)
				out.hi[k] = minf(out.hi[k], value + room)
	return out


## Levels the ground round the props of the small pieces, and lifts every placement onto the relief.
static func _lift_pads(layout: LevelGenerator.Layout, pieces_by_id: Dictionary, macro: PackedFloat32Array, pads: _Pads,
		turned_cache: Dictionary) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var taken := PackedByteArray()
	taken.resize(n * n)
	for rect in pads.rects:
		for j in range(maxi(roundi(rect.position.y + half), 0), mini(roundi(rect.end.y + half) + 1, n)):
			for i in range(maxi(roundi(rect.position.x + half), 0), mini(roundi(rect.end.x + half) + 1, n)):
				taken[j * n + i] = 1
	var levels := {}
	for k in pads.small:
		var pl: Dictionary = layout.placements[k]
		var piece: LevelPieceDef = pieces_by_id[pl.id]
		var turned: Dictionary = turned_cache["%s#%d" % [piece.id, pl.rot]]
		var around := Rect2()
		var first := true
		for b: Array in turned.boxes:
			var foot := Rect2(pl.center.x + b[0] - b[3] * 0.5, pl.center.z + b[2] - b[5] * 0.5, b[3], b[5])
			around = foot if first else around.merge(foot)
			first = false
		around = around.grow(PAD_AROUND)
		var middle := around.get_center()
		var value := _sample(macro, n, half, middle.x, middle.y)
		var across := 0.0
		for corner: Vector2 in [around.position, around.end, Vector2(around.position.x, around.end.y),
				Vector2(around.end.x, around.position.y)]:
			across = maxf(across, absf(_sample(macro, n, half, corner.x, corner.y) - value))
		if across * 2.0 > PAD_DROP:
			pl["props"] = false
			continue
		levels[k] = value
		# What stands level near by keeps its own ground: this levelling fades out towards it, or there would be a step.
		var near: Array[Rect2] = pads.rects.filter(func(r: Rect2) -> bool: return r.grow(PAD_BLEND).intersects(around.grow(PAD_BLEND)))
		var j1 := mini(ceili(around.end.y + PAD_BLEND + half) + 1, n)
		var i1 := mini(ceili(around.end.x + PAD_BLEND + half) + 1, n)
		for j in range(maxi(floori(around.position.y - PAD_BLEND + half), 0), j1):
			var z := -half + j
			var dz := maxf(maxf(around.position.y - z, z - around.end.y), 0.0)
			for i in range(maxi(floori(around.position.x - PAD_BLEND + half), 0), i1):
				var at := j * n + i
				if taken[at] != 0:
					continue
				var x := -half + i
				var dx := maxf(maxf(around.position.x - x, x - around.end.x), 0.0)
				var w := 1.0 - LevelNoise.smooth(0.0, PAD_BLEND, sqrt(dx * dx + dz * dz))
				for r in near:
					var rx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
					var rz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
					w *= LevelNoise.smooth(0.0, PAD_BLEND, sqrt(rx * rx + rz * rz))
				macro[at] = macro[at] + (value - macro[at]) * w

	for k in layout.placements.size():
		var c: Vector3 = layout.placements[k].center
		layout.placements[k]["lift"] = levels.get(k, _sample(macro, n, half, c.x, c.z))
	for p in pads.owners.size():
		if pads.owners[p] >= 0:
			layout.placements[pads.owners[p]]["lift"] = pads.values[p]


## One of the giant forms of the rules (LevelGenerator.DEFAULT_RULES "giant_prefixes").
static func _is_giant(piece: LevelPieceDef, rules: Dictionary) -> bool:
	for prefix: String in rules.giant_prefixes:
		if piece.id.begins_with(prefix):
			return true
	return false


## Metres between two rectangles, 0 where they meet.
static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(maxf(b.position.x - a.end.x, a.position.x - b.end.x), 0.0)
	var dz := maxf(maxf(b.position.y - a.end.y, a.position.y - b.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## The value of a grid of the level's samples at the sample nearest to (x, z).
static func _sample(grid: PackedFloat32Array, n: int, half: float, x: float, z: float) -> float:
	return grid[clampi(roundi(z + half), 0, n - 1) * n + clampi(roundi(x + half), 0, n - 1)]


## Blends the ground into flat (y = `level`) over `fade` metres round a rectangle.
static func _flatten(layout: LevelGenerator.Layout, terrain: PackedFloat32Array, rect: Rect2, fade: float,
		level: float) -> void:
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
			terrain[k] = terrain[k] * (1.0 - w) + level * w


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
		var best := _river_candidates(layout, rng, count, half, macro, ponds, structures, taken, river_no, parallel)
		if best.is_empty():
			break
		var width_seed := rng.randi() & 0xFFFF
		var hw := PackedFloat32Array()
		hw.resize(count)
		var low := PackedFloat32Array()
		low.resize(count)
		for k in count:
			hw[k] = float(rules.river_half_width) * (0.8 + 0.6 * LevelNoise.fbm(k * RIVER_STEP, 5.0, 70.0, 2, width_seed))
			low[k] = _sample(macro, layout.samples(), half, best[k].x, best[k].y) if layout.relief \
				else layout.macro_offset(best[k].x, best[k].y)
		# The surface sits a bit under the lowest ground near each point, smoothed so it flows.
		var surface := _smooth(_window_min(low, 6), 6)
		for k in count:
			surface[k] -= 0.5
		layout.rivers.append({"points": best, "half": hw, "y": surface})
		if river_no == 0:
			layout.river_points = best
			layout.river_half = hw
			layout.river_y = surface
		_rasterize_river(layout, best, hw, surface, rd, rhw, ry, bank, parallel)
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


## Distance to the river's centre line, half width and surface height at every sample near it. Row by row: each row
## takes the segments that reach it in their order along the line, so the rows can be shared out.
static func _rasterize_river(layout: LevelGenerator.Layout, pts: PackedVector2Array, halves: PackedFloat32Array,
		surface: PackedFloat32Array, rd: PackedFloat32Array, rhw: PackedFloat32Array, ry: PackedFloat32Array,
		bank: float, parallel: bool) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	# The segments that reach each row, and the columns each of them covers.
	var reaching: Array = []
	reaching.resize(n)
	var first := PackedInt32Array()
	var last := PackedInt32Array()
	first.resize(pts.size())
	last.resize(pts.size())
	for k in pts.size() - 1:
		var ax := pts[k].x
		var az := pts[k].y
		var abx := pts[k + 1].x - ax
		var abz := pts[k + 1].y - az
		var reach := maxf(halves[k], halves[k + 1]) + bank + RIVER_FADE + 1.0
		first[k] = maxi(floori(minf(ax, ax + abx) - reach + half), 0)
		last[k] = mini(ceili(maxf(ax, ax + abx) + reach + half), n - 1)
		var j0 := maxi(floori(minf(az, az + abz) - reach + half), 0)
		var j1 := mini(ceili(maxf(az, az + abz) + reach + half), n - 1)
		for j in range(j0, j1 + 1):
			if reaching[j] == null:
				reaching[j] = PackedInt32Array()
			reaching[j].append(k)
	var rows: Array = []
	rows.resize(n)
	each(n, func(j: int) -> void:
		if typeof(reaching[j]) == TYPE_NIL:
			return
		var near := rd.slice(j * n, (j + 1) * n)
		var wide := rhw.slice(j * n, (j + 1) * n)
		var level := ry.slice(j * n, (j + 1) * n)
		for k: int in reaching[j]:
			var ax := pts[k].x
			var az := pts[k].y
			var abx := pts[k + 1].x - ax
			var abz := pts[k + 1].y - az
			var len2 := abx * abx + abz * abz
			var hw0 := halves[k]
			var hw1 := halves[k + 1]
			var pz := -half + j - az
			for i in range(first[k], last[k] + 1):
				var px := -half + i - ax
				var t := clampf((px * abx + pz * abz) / len2, 0.0, 1.0)
				var dx := px - abx * t
				var dz := pz - abz * t
				var d := sqrt(dx * dx + dz * dz)
				if d < near[i]:
					near[i] = d
					wide[i] = hw0 + (hw1 - hw0) * t
					level[i] = surface[k] + (surface[k + 1] - surface[k]) * t
		rows[j] = [near, wide, level], parallel)
	for j in n:
		if rows[j] == null:
			continue
		var near: PackedFloat32Array = rows[j][0]
		var wide: PackedFloat32Array = rows[j][1]
		var level: PackedFloat32Array = rows[j][2]
		var at := j * n
		for i in n:
			rd[at + i] = near[i]
			rhw[at + i] = wide[i]
			ry[at + i] = level[i]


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
		macro: PackedFloat32Array, ponds: Array[Rect2], structures: Array[Rect2], taken: PackedByteArray, river_no: int,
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
			# Raised land: every other line may run across the world at a slant, along a border that does.
			if layout.relief and (attempt & 1) == 1:
				slant *= RIVER_SLANT
			var pts := PackedVector2Array()
			pts.resize(count)
			var score := 0.0
			var relief := layout.relief
			var climb_low := INF
			var climb_high := -INF
			var n := layout.samples()
			# As far out as a player comes: into the ring, short of where the fog holds him.
			var walked := layout.map_half() + RIVER_PAST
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
				if not is_instance_valid(relief):
					score += layout.macro_offset(p.x, p.y)
					continue
				score += _sample(macro, n, half, p.x, p.y)
				# Where players come; further out the river may take what it finds.
				if (k & 3) != 0 or absf(p.x) > walked or absf(p.y) > walked:
					continue
				var aside := Vector2(RIVER_SIDE, 0.0) if along_z else Vector2(0.0, RIVER_SIDE)
				for q: Vector2 in [p - aside, p, p + aside]:
					var h := relief.at(q.x, q.y)
					climb_low = minf(climb_low, h)
					climb_high = maxf(climb_high, h)
				if climb_high - climb_low > RIVER_CLIMB * relief.height:
					return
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
			if not _crater_fits(layout, c, r, reach, terrain, rd, rhw, keep_off, bank, fade):
				continue
			var depth := clampf(0.28 * r, 0.9, 3.2)
			layout.craters.append(Vector4(c.x, c.y, r, depth))
			_stamp_crater(terrain, n, half, c, r, depth)
			placed += 1


static func _crater_fits(layout: LevelGenerator.Layout, c: Vector2, r: float, reach: float, terrain: PackedFloat32Array,
		rd: PackedFloat32Array, rhw: PackedFloat32Array, keep_off: Array[Rect2], bank: float, fade: float) -> bool:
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
	# Not on a hillside, where the bowl would be a notch and its rim a step.
	if layout.relief:
		var mid := terrain[j * n + i]
		for q: Vector2 in [Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
			if absf(_sample(terrain, n, half, c.x + q.x, c.y + q.y) - mid) > r * CRATER_SLOPE:
				return false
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
		if piece.is_structure() or piece.has_water() or not pl.props:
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
		if not layout.placements[b[6]].props:
			continue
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
		if not layout.placements[b[6]].props or not b[7]:
			continue
		var lift: float = layout.placements[b[6]].lift
		layout.boxes.append([b[0], float(b[1]) + lift, b[2], b[3], b[4], b[5]])
