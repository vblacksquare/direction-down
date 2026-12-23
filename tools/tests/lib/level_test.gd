extends Node
## Shared by the level tests (tools/tests/level*.gd), split so that they can run in parallel: the helpers,
## the checks of one seed and the end of a test.

var _failed := 0
var _pieces: Array[LevelPieceDef] = []


func _load_pieces() -> void:
	Mods.load_all("server")
	_pieces = PlanetDef.pieces_of(null)


func _finish(name: String) -> void:
	print("[test] %s: %s" % [name, "ok" if _failed == 0 else "%d failed" % _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## The same seed gives the same level, and every level obeys the rules.
func _check_seeds(seeds: Array) -> void:
	var pieces := _pieces
	var rules := LevelGenerator.complete_rules({})
	var map_blocks := int(rules.map_blocks)
	var ring := int(rules.ring_blocks)
	var water_ids := _ids(pieces, func(p: LevelPieceDef) -> bool: return p.has_water() or p.has_tag(LevelPieceDef.TAG_WATER))
	var is_giant := func(p: LevelPieceDef) -> bool:
		for prefix: String in rules.giant_prefixes:
			if p.id.begins_with(prefix):
				return true
		return false
	var structure_ids := _ids(pieces, func(p: LevelPieceDef) -> bool: return p.is_structure() and not is_giant.call(p))
	var giant_ids := _ids(pieces, func(p: LevelPieceDef) -> bool: return is_giant.call(p) and p.weight > 0.0)
	_check("the registry has water pieces and structures", water_ids.size() > 0 and structure_ids.size() > 0, true)
	for s: int in seeds:
		var a := LevelGenerator.generate(s, pieces, {})
		var b := LevelGenerator.generate(s, pieces, {})
		var tag := "seed %d: " % s
		_check(tag + "the same seed gives the same terrain", a.terrain == b.terrain, true)
		_check(tag + "... water", a.water == b.water, true)
		_check(tag + "... craters", a.craters == b.craters, true)
		_check(tag + "... river", a.river_points == b.river_points and a.river_y == b.river_y, true)
		_check(tag + "... placements", a.placements == b.placements, true)
		_check(tag + "... props", a.boxes == b.boxes, true)
		_check(tag + "... target", a.target_rect == b.target_rect, true)
		_check(tag + "the whole square is generated", a.total, map_blocks + 2 * ring)
		_check(tag + "no overlaps, no gaps", _coverage_errors(a), 0)
		_check(tag + "the target is 3x3 blocks", a.target_rect.size, Vector2(30.0, 30.0))
		var map := Rect2(-a.map_half(), -a.map_half(), a.map_half() * 2.0, a.map_half() * 2.0)
		_check(tag + "... inside the map", map.encloses(a.target_rect), true)
		_check(tag + "... not touching the border", map.grow(-LevelPieceDef.BLOCK + 0.01).encloses(a.target_rect), true)
		_check(tag + "... far from the spawn", a.target_rect.get_center().length() >= float(rules.target_min_distance), true)
		_check(tag + "the spawn area is flat", _extent_in(a, a.spawn_rect), [0.0, 0.0])
		var site := _extent_in(a, a.target_rect)
		_check(tag + "the target is flat, at the ground's height there", site[0], site[1])
		_check(tag + "the spawn is in the middle", a.spawn_rect.get_center(), Vector2.ZERO)
		_check(tag + "the ground is continuous and walkable (steepest metre, m)", _steepest(a) < 1.8, true)
		# A run with raised land (LevelRelief) may reach much further; a flat one is as it ever was.
		var raised := a.relief != null
		_check(tag + "relief stays within a few metres",
			_min(a.terrain) > (-45.0 if raised else -10.0) and _max(a.terrain) < (45.0 if raised else 20.0), true)
		_check(tag + "there are hills", _max(a.terrain) > 1.5, true)
		_check(tag + "larger pieces cover part of the map", _large_share(a) > 0.2, true)
		_check(tag + "no rock hangs over the ground", _hanging(a, pieces), [])
		_check_features(a, tag, rules, water_ids, structure_ids, giant_ids)


## Pieces of rock whose lowest box does not reach the ground somewhere under it.
func _hanging(a: LevelGenerator.Layout, pieces: Array[LevelPieceDef]) -> Array:
	var by_id := {}
	for p in pieces:
		by_id[p.id] = p
	var out := []
	for pl: Dictionary in a.placements:
		var piece: LevelPieceDef = by_id.get(pl.id)
		if pl.kind != "piece" or not pl.props or piece == null or piece.is_structure() or piece.has_water() or piece.boxes.is_empty():
			continue
		var low: Array = []
		for b: Array in piece.rotated_boxes(pl.rot):
			if low.is_empty() or b[1] - b[4] * 0.5 < low[1] - low[4] * 0.5:
				low = b
		var bottom: float = pl.center.y + pl.lift + low[1] - low[4] * 0.5
		for sx: float in [-0.5, 0.0, 0.5]:
			for sz: float in [-0.5, 0.0, 0.5]:
				if bottom > a.terrain_at(pl.center.x + low[0] + low[3] * sx, pl.center.z + low[2] + low[5] * sz) + 0.01 and not pl.id in out:
					out.append(pl.id)
	return out


## Families of landmarks (the id before its size) that stand in the world more than once.
func _repeated_families(a: LevelGenerator.Layout, ids: Array) -> Array:
	var size := RegEx.create_from_string("_\\d+x\\d+.*")
	var seen := {}
	var twice := []
	for pl: Dictionary in a.placements:
		if pl.id in ids:
			var family := size.sub(pl.id, "")
			if family.get_slice("_", 0) in LevelGenerator.ONE_FAMILY:
				family = family.get_slice("_", 0)
			if seen.has(family):
				twice.append(family)
			seen[family] = true
	return twice


## Water, structures, river, craters and neighbours obey the rules.
func _check_features(a: LevelGenerator.Layout, tag: String, rules: Dictionary, water_ids: Array, structure_ids: Array,
		giant_ids: Array) -> void:
	var water_n := 0
	var structure_n := 0
	var structure_centres: Array[Vector2] = []
	for pl: Dictionary in a.placements:
		if pl.id in water_ids:
			water_n += 1
		if pl.id in structure_ids:
			structure_n += 1
			if not _pieces.filter(func(p: LevelPieceDef) -> bool: return p.id == pl.id and p.is_mega()).size() > 0:
				structure_centres.append(Vector2(pl.center.x, pl.center.z))
	var want_water_max := int(rules.water_max) + (int(rules.water_max) + 1) / 2
	_check(tag + "water pieces: at least the minimum, at most the maximum", water_n >= int(rules.water_min) and water_n <= want_water_max, true)
	_check(tag + "structures: at least the minimum", structure_n >= int(rules.structure_min), true)
	var close := 0
	for i in structure_centres.size():
		for j in range(i + 1, structure_centres.size()):
			if structure_centres[i].distance_to(structure_centres[j]) < float(rules.structure_spacing) - 0.01:
				close += 1
	_check(tag + "... spaced apart", close, 0)
	_check(tag + "landmarks: no family twice", _repeated_families(a, structure_ids + giant_ids), [])
	_check(tag + "no piece next to one of its own kind", _same_neighbours(a), 0)
	var turns := {}
	for pl: Dictionary in a.placements:
		turns[pl.rot] = true
	_check(tag + "every rotation is used", turns.size(), 4)
	# Giant natural forms: a handful, spaced, never as filler.
	var giant_n := 0
	var giant_centres: Array[Vector2] = []
	for pl: Dictionary in a.placements:
		if pl.id in giant_ids:
			giant_n += 1
			giant_centres.append(Vector2(pl.center.x, pl.center.z))
	var giant_cap := int(rules.giant_max) + (int(rules.giant_max) + 1) / 2
	if not giant_ids.is_empty():
		_check(tag + "giants: a handful (min..max plus the ring's)", giant_n >= int(rules.giant_min) and giant_n <= giant_cap, true)
	var giant_close := 0
	for i in giant_centres.size():
		for j in range(i + 1, giant_centres.size()):
			if giant_centres[i].distance_to(giant_centres[j]) < float(rules.giant_spacing) - 0.01:
				giant_close += 1
	_check(tag + "... spaced apart", giant_close, 0)
	# Megastructures: at least one in the map, at most the rule, the biggest only once, off the spawn and target.
	var mega_ids := _ids(_pieces, func(p: LevelPieceDef) -> bool: return p.is_mega())
	_check(tag + "the registry has megastructures", mega_ids.size() > 0, true)
	var megas_map := 0
	var giants := 0
	var mega_ok := true
	var mega_centres: Array[Vector2] = []
	for pl: Dictionary in a.placements:
		if not pl.id in mega_ids:
			continue
		var centre := Vector2(pl.center.x, pl.center.z)
		mega_centres.append(centre)
		var foot := Rect2(centre - Vector2(pl.size) * 5.0, Vector2(pl.size) * 10.0)
		if Rect2(-a.map_half(), -a.map_half(), a.map_half() * 2.0, a.map_half() * 2.0).encloses(foot):
			megas_map += 1
		if pl.size.x * pl.size.y >= LevelGenerator.GIANT_AREA:
			giants += 1
		if foot.grow(20.0).intersects(a.spawn_rect) or foot.grow(20.0).intersects(a.target_rect):
			mega_ok = false
	_check(tag + "megastructures: in the map, within the rule", megas_map >= int(rules.mega_min) and megas_map <= int(rules.mega_max), true)
	_check(tag + "... the biggest at most `biggest_max` times", giants <= int(rules.biggest_max), true)
	_check(tag + "... off the spawn and the target", mega_ok, true)
	var mega_close := 0
	for i in mega_centres.size():
		for j in range(i + 1, mega_centres.size()):
			if mega_centres[i].distance_to(mega_centres[j]) < float(rules.mega_spacing) - 0.01:
				mega_close += 1
		for sc in structure_centres:
			if mega_centres[i].distance_to(sc) < float(rules.mega_spacing) - 0.01:
				mega_close += 1
	_check(tag + "... spaced apart", mega_close, 0)
	# A piece that lost its props to the river or a crater lost all its boxes.
	var orphans := 0
	for pl: Dictionary in a.placements:
		if pl.props:
			continue
		var foot := Rect2(Vector2(pl.center.x, pl.center.z) - Vector2(pl.size) * 5.0, Vector2(pl.size) * 10.0)
		for b: Array in a.boxes:
			if foot.has_point(Vector2(b[0], b[2])):
				orphans += 1
	_check(tag + "a piece without props has no boxes", orphans, 0)
	# The river.
	_check(tag + "there is a river", a.river_points.size() > 100, true)
	_check(tag + "the rivers: as many as the rules say (or one when there is no room)", a.rivers.size() >= 1 and a.rivers.size() <= int(rules.river_count), true)
	var near := INF
	for river: Dictionary in a.rivers:
		for p: Vector2 in river.points:
			near = minf(near, _rect_distance(a.spawn_rect, p))
			near = minf(near, _rect_distance(a.target_rect, p))
	_check(tag + "the rivers keep off the spawn and the target (m)", near >= 20.0, true)
	if a.rivers.size() > 1:
		var apart := INF
		for p: Vector2 in a.rivers[0].points:
			for q: Vector2 in a.rivers[1].points:
				apart = minf(apart, p.distance_to(q))
		_check(tag + "two rivers keep apart (m)", apart >= float(rules.river_spacing) - 8.0, true)
	var deepest := 0.0
	var wet := 0
	var n := a.samples()
	var half := a.outer_half()
	for j in n:
		for i in n:
			var w := a.water[j * n + i]
			if w > LevelGenerator.WATER_NONE:
				var depth := w - a.terrain[j * n + i]
				deepest = maxf(deepest, depth)
				if depth > 0.0:
					wet += 1
	_check(tag + "there is water to wade in", wet > 300, true)
	_check(tag + "... never deeper than a wade (m)", deepest <= LevelPieceDef.MAX_WADE, true)
	_check(tag + "no water at the spawn or the target", _water_in(a, a.spawn_rect) + _water_in(a, a.target_rect), 0)
	var boxes_wet := 0
	for b: Array in a.boxes:
		for river: Dictionary in a.rivers:
			for k in river.points.size():
				if river.points[k].distance_to(Vector2(b[0], b[2])) < river.half[k]:
					boxes_wet += 1
					break
	_check(tag + "no props in the river", boxes_wet, 0)
	# Craters.
	var map_craters := 0
	var craters_ok := true
	for c in a.craters:
		if absf(c.x) < a.map_half() and absf(c.y) < a.map_half():
			map_craters += 1
		if a.spawn_rect.grow(c.z).has_point(Vector2(c.x, c.y)) or a.target_rect.grow(c.z).has_point(Vector2(c.x, c.y)):
			craters_ok = false
		if c.z < float(rules.crater_radius_min) - 0.001 or c.z > float(rules.crater_radius_max) + 0.001:
			craters_ok = false
		if a.water_at(c.x, c.y) > LevelGenerator.WATER_NONE:
			craters_ok = false
	_check(tag + "craters in the map: the rules' count", map_craters >= int(rules.crater_min) - 3 and map_craters <= int(rules.crater_max), true)
	_check(tag + "... of the right size, off the spawn, the target and the water", craters_ok, true)
	var props_in_craters := 0
	for b: Array in a.boxes:
		for c in a.craters:
			if Vector2(c.x, c.y).distance_to(Vector2(b[0], b[2])) < c.z:
				props_in_craters += 1
	_check(tag + "no props in craters", props_in_craters, 0)
	if not a.craters.is_empty():
		var c := a.craters[0]
		var mid := a.terrain_at(c.x, c.y)
		var rim := a.terrain_at(c.x + c.z * 1.15, c.y)
		_check(tag + "a crater is a bowl with a raised rim", mid < rim - 0.5, true)


## A 1x2 piece with a lopsided bump and a prop, so every turn looks different.
func _asymmetric_piece() -> LevelPieceDef:
	var h := _grid(1, 2, 0.0)
	var w := 11
	for j in 21:
		for i in 11:
			var u := 1.0 - pow((i - 3.0) / 7.0, 2.0)
			var v := 1.0 - pow((j - 14.0) / 6.0, 2.0)
			h[j * w + i] = 3.0 * maxf(u, 0.0) * maxf(v, 0.0) * (1.0 if j > 0 and j < 20 and i > 0 and i < 10 else 0.0)
	return LevelPieceDef.new({"id": "asym_1x2", "size": [1, 2], "weight": 1.0, "heights": h,
		"boxes": [[2.0, 1.0, -6.0, 1.0, 2.0, 3.0]]}, "test")


## A piece with a hill of height `peak` over the whole footprint.
func _bump(id: String, size: Vector2i, peak: float, weight: float) -> LevelPieceDef:
	var half := Vector2(size) * 5.0
	var cols := size.x * 10 + 1
	var rows := size.y * 10 + 1
	var h: Array = []
	h.resize(cols * rows)
	for j in rows:
		for i in cols:
			var u := 1.0 - pow((i - half.x) / half.x, 2.0)
			var v := 1.0 - pow((j - half.y) / half.y, 2.0)
			h[j * cols + i] = peak * u * v
	return LevelPieceDef.new({"id": id, "size": [size.x, size.y], "weight": weight, "heights": h}, "test")


func _grid(w: int, d: int, value: float) -> Array:
	var out: Array = []
	out.resize((w * 10 + 1) * (d * 10 + 1))
	out.fill(value)
	return out


## Cells covered zero times or more than once.
func _coverage_errors(layout: LevelGenerator.Layout) -> int:
	var count := PackedInt32Array()
	count.resize(layout.total * layout.total)
	for pl: Dictionary in layout.placements:
		var c: Vector2i = pl.cell
		var sz: Vector2i = pl.size
		for z in range(c.y, c.y + sz.y):
			for x in range(c.x, c.x + sz.x):
				if x < 0 or z < 0 or x >= layout.total or z >= layout.total:
					return 1
				count[z * layout.total + x] += 1
	var bad := 0
	for n in count:
		if n != 1:
			bad += 1
	return bad


## [lowest, highest] terrain sample inside the rectangle (x, z in metres).
func _extent_in(layout: LevelGenerator.Layout, rect: Rect2) -> Array:
	var n := layout.samples()
	var lo := INF
	var hi := -INF
	var half := layout.outer_half()
	for j in range(maxi(floori(rect.position.y + half), 0), mini(ceili(rect.end.y + half), n - 1) + 1):
		for i in range(maxi(floori(rect.position.x + half), 0), mini(ceili(rect.end.x + half), n - 1) + 1):
			lo = minf(lo, layout.terrain[j * n + i])
			hi = maxf(hi, layout.terrain[j * n + i])
	return [lo, hi]


## Number of water samples inside the rectangle.
func _water_in(layout: LevelGenerator.Layout, rect: Rect2) -> int:
	var n := layout.samples()
	var half := layout.outer_half()
	var count := 0
	for j in range(maxi(floori(rect.position.y + half), 0), mini(ceili(rect.end.y + half), n - 1) + 1):
		for i in range(maxi(floori(rect.position.x + half), 0), mini(ceili(rect.end.x + half), n - 1) + 1):
			if layout.water[j * n + i] > LevelGenerator.WATER_NONE:
				count += 1
	return count


## Largest height difference between two neighbouring samples (along a metre).
func _steepest(layout: LevelGenerator.Layout) -> float:
	var n := layout.samples()
	var best := 0.0
	for j in n - 1:
		for i in n - 1:
			var h := layout.terrain[j * n + i]
			best = maxf(best, maxf(absf(layout.terrain[j * n + i + 1] - h), absf(layout.terrain[(j + 1) * n + i] - h)))
	return best


## Distance from a point to a rectangle, 0 inside.
func _rect_distance(rect: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(rect.position.x - p.x, p.x - rect.end.x), 0.0), maxf(maxf(rect.position.y - p.y, p.y - rect.end.y), 0.0)).length()


func _ids(pieces: Array[LevelPieceDef], pred: Callable) -> Array:
	var out: Array = []
	for p in pieces:
		if pred.call(p):
			out.append(p.id)
	return out


## Pairs of side-by-side placements of the same piece.
func _same_neighbours(layout: LevelGenerator.Layout) -> int:
	var total := layout.total
	var grid := PackedInt32Array()
	grid.resize(total * total)
	for k in layout.placements.size():
		var pl: Dictionary = layout.placements[k]
		for z in range(pl.cell.y, pl.cell.y + pl.size.y):
			for x in range(pl.cell.x, pl.cell.x + pl.size.x):
				grid[z * total + x] = k
	var pairs := {}
	for z in total:
		for x in total:
			var k := grid[z * total + x]
			for off in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nx: int = x + off.x
				var nz: int = z + off.y
				if nx >= total or nz >= total:
					continue
				var o := grid[nz * total + nx]
				if o != k and layout.placements[o].id == layout.placements[k].id and layout.placements[k].kind == "piece" \
						and layout.placements[k].id != "flat":
					pairs[Vector2i(mini(k, o), maxi(k, o))] = true
	return pairs.size()


## Share of the cells covered by pieces of more than one block.
func _large_share(layout: LevelGenerator.Layout) -> float:
	var cells := 0
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and pl.size.x * pl.size.y > 1:
			cells += pl.size.x * pl.size.y
	return float(cells) / (layout.total * layout.total)


func _max(a: PackedFloat32Array) -> float:
	var best := -INF
	for v in a:
		best = maxf(best, v)
	return best


func _min(a: PackedFloat32Array) -> float:
	var best := INF
	for v in a:
		best = minf(best, v)
	return best


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, str(got).left(120), str(want).left(120)])
	if not ok:
		_failed += 1
