extends RefCounted
## The land of the Warm Mire (planet_warm_mire.gd): a bog with a net of firm paths and islets laid over the
## generator's level by the planet's `shape`. Between the paths lies black water, shallow enough to wade and deep enough
## to hold back whoever stands in it (the planet's tide, which never moves). Stretches of some paths have sunk, and there
## the ancients' slabs lie flush with the water. Off the net are hidden islets and the ways of the wandering lights
## (warm_mire_lights.gd), left for them in the layout's meta "mire".
##
## Pure: the server and every client, also one that joins late, make the same land of the same seed.

## The water, and the bed of the bog under it, metres.
const LEVEL := -0.35
const BED := -0.95
## How far the ground takes to go down from the edge of a path to the bed, metres.
const SHORE := 3.5
## The ground over a crossing of slabs: just under the water.
const SUNK := -0.38
const SLAB_TOP := -0.30
const SLABS: Array[String] = ["slab_a", "slab_b", "slab_c"]
const SLAB_DIR := "res://mods/core/level/warm_mire/slabs/"

## Spacing of the grid the distances to firm ground are worked out on, metres, and "none near".
const CELL := 2
const FAR := 26.0
## The islets of the net stand about this far apart, and a path joins two no farther than this.
const STEP := 60.0
const LONGEST := 115.0
## Radius of an islet of the net, the half width of a path (the shore adds some 1.4 m of dry ground on each side).
const ISLET := Vector2(8.0, 14.0)
const HALF := Vector2(3.8, 5.2)
## Lights that lead to a cache, and lights that lead to an ambush.
const TRUE_TRAILS := 3
const FALSE_TRAILS := 3
## A hidden islet of a cache, and how far from any firm ground it and an ambush lie at least.
const HIDDEN := 7.5
const HIDDEN_GAP := 17.0
const AMBUSH_GAP := 11.0


## PlanetDef.shape.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], rules: Dictionary, run_seed: int) -> void:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "mire"])
	var half := layout.outer_half()
	var cn := int(half * 2.0) / CELL + 1
	var field := PackedFloat32Array()
	field.resize(cn * cn)
	field.fill(FAR)

	var nodes := _nodes(layout, by_id, rules, rng)
	var paths := _paths(nodes, rng)
	for n in nodes:
		_stamp(field, cn, half, Vector2(n.x, n.y), Vector2(n.x, n.y), n.z)
	for path: Dictionary in paths:
		if path.slabs:
			continue
		var pts: PackedVector2Array = path.points
		for i in pts.size() - 1:
			_stamp(field, cn, half, pts[i], pts[i + 1], path.half)

	# Organic shores: the distances are shaken before what has to stay square is added.
	var wobble_seed := run_seed + 61
	var shaken: Array = []
	shaken.resize(cn)
	var plain := field
	LevelTerrain.each(cn, func(j: int) -> void:
		var z := -half + j * CELL
		var row := plain.slice(j * cn, (j + 1) * cn)
		for i in cn:
			if row[i] < FAR:
				row[i] += (LevelNoise.fbm(-half + i * CELL, z, 13.0, 2, wobble_seed) - 0.5) * 5.0
		shaken[j] = row, true)
	field = PackedFloat32Array()
	for row: PackedFloat32Array in shaken:
		field.append_array(row)

	var flat := PackedFloat32Array()
	flat.resize(cn * cn)
	for rect in _firm_rects(layout, by_id, rules):
		_stamp_rect(field, flat, cn, half, rect)
	_keep_boxes(field, cn, half, layout, by_id)

	var trails := _trails(layout, field, cn, nodes, rng)
	_carve(layout, field, flat, cn, paths, run_seed)
	# Only looks: the ground under them already holds (warm_mire_dress.gd draws them, all of a kind at once).
	var slabs := _slabs(layout, field, cn, paths, rng)
	layout.set_meta("mire", {"seed": run_seed, "nodes": nodes, "paths": paths, "trails": trails, "slabs": slabs})


## Where the net has its islets: the landing, the boss's site, every great thing of the level, and a shaken grid between
## them. Vector3(x, z, radius).
static func _nodes(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary, rng: RandomNumberGenerator) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(0.0, 0.0, 19.0)]
	var target := layout.target_rect.get_center()
	out.append(Vector3(target.x, target.y, 23.0))
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and _great(by_id.get(pl.id), rules):
			out.append(Vector3(pl.center.x, pl.center.z, maxi(pl.size.x, pl.size.y) * LevelPieceDef.BLOCK * 0.55 + 2.0))
	var half := layout.outer_half()
	var side := ceili(half * 2.0 / STEP)
	for j in side:
		for i in side:
			var p := Vector2((i + 0.5) * STEP - side * STEP * 0.5, (j + 0.5) * STEP - side * STEP * 0.5)
			p += Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0))
			var r := rng.randf_range(ISLET.x, ISLET.y)
			if maxf(absf(p.x), absf(p.y)) > half - 12.0:
				continue
			if out.any(func(n: Vector3) -> bool: return Vector2(n.x, n.y).distance_to(p) < n.z + r + 18.0):
				continue
			out.append(Vector3(p.x, p.y, r))
	return out


## The paths of the net: neighbours are joined, every islet can be walked to, and there are ways round.
static func _paths(nodes: Array[Vector3], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var at: Array[Vector2] = []
	for n in nodes:
		at.append(Vector2(n.x, n.y))
	# Neighbours: no third islet lies in the circle between the two (the Gabriel graph).
	var near: Array = []
	for a in at.size():
		for b in range(a + 1, at.size()):
			var length := at[a].distance_to(at[b])
			if length > LONGEST:
				continue
			var middle := (at[a] + at[b]) * 0.5
			var clear := true
			for c in at.size():
				if c != a and c != b and at[c].distance_squared_to(middle) < length * length * 0.24:
					clear = false
					break
			if clear:
				near.append([length, a, b])
	near.sort()
	var group: Array[int] = []
	for i in at.size():
		group.append(i)
	var joined: Array = []
	for edge: Array in near:
		var tree := _root(group, edge[1]) != _root(group, edge[2])
		if tree:
			group[_root(group, edge[1])] = _root(group, edge[2])
		# Every draw is made, so that one path more or less changes nothing else.
		if rng.randf() < 0.55 or tree:
			joined.append(edge)
	# Whatever is still on its own is joined by the shortest way to the rest.
	while true:
		var best: Array = []
		for a in at.size():
			if _root(group, a) != _root(group, 0):
				continue
			for b in at.size():
				if _root(group, b) == _root(group, 0):
					continue
				var length := at[a].distance_to(at[b])
				if best.is_empty() or length < best[0]:
					best = [length, a, b]
		if best.is_empty():
			break
		group[_root(group, best[2])] = _root(group, 0)
		joined.append(best)

	var out: Array[Dictionary] = []
	for edge: Array in joined:
		var from := at[edge[1]]
		var to := at[edge[2]]
		var along := (to - from) / maxf(edge[0], 0.001)
		var across := Vector2(-along.y, along.x)
		var bend := minf(edge[0] * 0.16, 12.0)
		var points := PackedVector2Array([from,
			from.lerp(to, 0.33) + across * rng.randf_range(-bend, bend),
			from.lerp(to, 0.67) + across * rng.randf_range(-bend, bend), to])
		var width := rng.randf_range(HALF.x, HALF.y)
		var sunk: bool = rng.randf() < 0.3 and edge[0] > 38.0 and edge[1] > 1
		out.append({"points": points, "half": width + (0.6 if sunk else 0.0), "slabs": sunk})
	return out


static func _root(group: Array[int], i: int) -> int:
	while group[i] != i:
		group[i] = group[group[i]]
		i = group[i]
	return i


## Whether a piece is one the net goes to and stands on firm ground whole: a structure, a megastructure, a giant.
static func _great(piece: LevelPieceDef, rules: Dictionary) -> bool:
	if piece == null:
		return false
	if piece.is_structure():
		return true
	return rules.giant_prefixes.any(func(prefix: String) -> bool: return piece.id.begins_with(prefix))


## What stays firm and flat: the landing, the boss's site and the ground of every great thing.
static func _firm_rects(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = [layout.spawn_rect, layout.target_rect.grow(3.0)]
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and _great(by_id.get(pl.id), rules):
			var size := Vector2(pl.size) * LevelPieceDef.BLOCK
			out.append(Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size).grow(1.0))
	return out


## A hummock under everything solid that was not made to stand in the water (tag "wm_wet").
static func _keep_boxes(field: PackedFloat32Array, cn: int, half: float, layout: LevelGenerator.Layout,
		by_id: Dictionary) -> void:
	var wet: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and by_id.has(pl.id) and (by_id[pl.id] as LevelPieceDef).has_tag("wm_wet"):
			var size := Vector2(pl.size) * LevelPieceDef.BLOCK
			wet.append(Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size))
	for b: Array in layout.boxes:
		var at := Vector2(b[0], b[2])
		if wet.any(func(r: Rect2) -> bool: return r.has_point(at)):
			continue
		var r := Vector2(b[3], b[5]).length() * 0.5 + 0.8
		_stamp(field, cn, half, at, at, r)


## Lowers the field to the distance from the edge of a capsule from a to b (a disc when they are one point).
static func _stamp(field: PackedFloat32Array, cn: int, half: float, a: Vector2, b: Vector2, r: float) -> void:
	var box := Rect2(a, Vector2.ZERO).expand(b).grow(r + SHORE + 5.0)
	var i0 := maxi(floori((box.position.x + half) / CELL), 0)
	var i1 := mini(ceili((box.end.x + half) / CELL), cn - 1)
	var j0 := maxi(floori((box.position.y + half) / CELL), 0)
	var j1 := mini(ceili((box.end.y + half) / CELL), cn - 1)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	for j in range(j0, j1 + 1):
		var z := -half + j * CELL
		for i in range(i0, i1 + 1):
			var p := Vector2(-half + i * CELL, z)
			var d := p.distance_to(a + ab * clampf((p - a).dot(ab) / len2, 0.0, 1.0)) - r
			var k := j * cn + i
			if d < field[k]:
				field[k] = d


static func _stamp_rect(field: PackedFloat32Array, flat: PackedFloat32Array, cn: int, half: float, rect: Rect2) -> void:
	var box := rect.grow(SHORE + 5.0)
	var i0 := maxi(floori((box.position.x + half) / CELL), 0)
	var i1 := mini(ceili((box.end.x + half) / CELL), cn - 1)
	var j0 := maxi(floori((box.position.y + half) / CELL), 0)
	var j1 := mini(ceili((box.end.y + half) / CELL), cn - 1)
	for j in range(j0, j1 + 1):
		var z := -half + j * CELL
		var dz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
		for i in range(i0, i1 + 1):
			var x := -half + i * CELL
			var dx := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
			var d := sqrt(dx * dx + dz * dz) - 1.0
			var k := j * cn + i
			field[k] = minf(field[k], d)
			flat[k] = maxf(flat[k], 1.0 - LevelNoise.smooth(0.0, 4.0, d))


## The ways of the wandering lights: {"honest", "path": PackedVector2Array, "phase"}. A true one ends on a hidden islet
## (stamped here), a false one over open bog.
static func _trails(layout: LevelGenerator.Layout, field: PackedFloat32Array, cn: int, nodes: Array[Vector3],
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ends: Array[Vector2] = []
	var half := layout.outer_half()
	var reach := layout.map_half() - 30.0
	var target := layout.target_rect.get_center()
	for n in TRUE_TRAILS + FALSE_TRAILS:
		var honest := n < TRUE_TRAILS
		var gap := HIDDEN_GAP if honest else AMBUSH_GAP
		var end := Vector2.INF
		for attempt in 900:
			var p := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
			# A crowded map takes less room round them rather than losing a light.
			var need := gap * (1.0 - 0.6 * floorf(attempt / 300.0) * 0.5)
			if p.length() < 70.0 or p.distance_to(target) < 45.0 or ends.any(func(e: Vector2) -> bool: return e.distance_to(p) < 60.0):
				continue
			if field[roundi((p.y + half) / CELL) * cn + roundi((p.x + half) / CELL)] < need:
				continue
			end = p
			break
		if end == Vector2.INF:
			continue
		ends.append(end)
		if honest:
			_stamp(field, cn, half, end, end, HIDDEN)
		# It sets out from the edge of an islet of the net, not too near and not too far.
		var from: Array[Vector3] = []
		var nearest := nodes[0]
		for node in nodes:
			var d := Vector2(node.x, node.y).distance_to(end)
			if d > 45.0 and d < 115.0 and maxf(absf(node.x), absf(node.y)) < layout.map_half():
				from.append(node)
			if d < Vector2(nearest.x, nearest.y).distance_to(end):
				nearest = node
		var home := from[rng.randi() % from.size()] if not from.is_empty() else nearest
		var centre := Vector2(home.x, home.y)
		var start := centre + (end - centre).normalized() * home.z * 0.85
		var along := (end - start).normalized()
		var across := Vector2(-along.y, along.x)
		var path := PackedVector2Array([start])
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		for k in range(1, 4):
			path.append(start.lerp(end, k / 4.0) + across * side * rng.randf_range(4.0, 15.0))
			side = -side
		path.append(end)
		out.append({"honest": honest, "path": path, "phase": rng.randf_range(0.0, 60.0)})
	return out


## Lowers the ground of every level sample into the bog by the field, and raises it again under the crossings.
static func _carve(layout: LevelGenerator.Layout, field: PackedFloat32Array, flat: PackedFloat32Array, cn: int,
		paths: Array[Dictionary], run_seed: int) -> void:
	var half := layout.outer_half()
	var cross := PackedFloat32Array()
	cross.resize(cn * cn)
	cross.fill(FAR)
	for path: Dictionary in paths:
		if path.slabs:
			var pts: PackedVector2Array = path.points
			for i in pts.size() - 1:
				_stamp(cross, cn, half, pts[i], pts[i + 1], path.half)
	# The bed and the humps of the firm ground, on the coarse grid too.
	var bed_rows: Array = []
	var hump_rows: Array = []
	bed_rows.resize(cn)
	hump_rows.resize(cn)
	LevelTerrain.each(cn, func(j: int) -> void:
		var z := -half + j * CELL
		var bed := PackedFloat32Array()
		var hump := PackedFloat32Array()
		bed.resize(cn)
		hump.resize(cn)
		for i in cn:
			var x := -half + i * CELL
			bed[i] = BED + (LevelNoise.fbm(x, z, 27.0, 2, run_seed + 71) - 0.5) * 0.45
			if field[j * cn + i] < SHORE:
				hump[i] = maxf(LevelNoise.fbm(x, z, 11.0, 2, run_seed + 73) - 0.45, 0.0) * 0.8 * (1.0 - flat[j * cn + i])
		bed_rows[j] = bed
		hump_rows[j] = hump, true)
	var bed := PackedFloat32Array()
	var hump := PackedFloat32Array()
	for j in cn:
		bed.append_array(bed_rows[j])
		hump.append_array(hump_rows[j])

	var n := layout.samples()
	var ground := layout.terrain
	var rows: Array = []
	rows.resize(n)
	LevelTerrain.each(n, func(j: int) -> void:
		var row := ground.slice(j * n, (j + 1) * n)
		var cj := mini(j / CELL, cn - 2)
		var fj := float(j - cj * CELL) / CELL
		for i in n:
			var ci := mini(i / CELL, cn - 2)
			var fi := float(i - ci * CELL) / CELL
			var a := cj * cn + ci
			var d := lerpf(lerpf(field[a], field[a + 1], fi), lerpf(field[a + cn], field[a + cn + 1], fi), fj)
			var h := row[i]
			var deep := minf(h, lerpf(lerpf(bed[a], bed[a + 1], fi), lerpf(bed[a + cn], bed[a + cn + 1], fi), fj))
			if d < SHORE:
				var up := h + lerpf(lerpf(hump[a], hump[a + 1], fi), lerpf(hump[a + cn], hump[a + cn + 1], fi), fj)
				h = lerpf(up, deep, LevelNoise.smooth(0.0, SHORE, d))
			else:
				h = deep
			var c := lerpf(lerpf(cross[a], cross[a + 1], fi), lerpf(cross[a + cn], cross[a + cn + 1], fi), fj)
			if c < 2.0 and h < SUNK:
				h = lerpf(SUNK, h, LevelNoise.smooth(0.0, 2.0, c))
			row[i] = h
		rows[j] = row, true)
	var out := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		out.append_array(row)
	layout.terrain = out


## The ancients' slabs over the crossings (models alone: the ground under them carries whoever walks there).
static func _slabs(layout: LevelGenerator.Layout, field: PackedFloat32Array, cn: int, paths: Array[Dictionary],
		rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var half := layout.outer_half()
	for path: Dictionary in paths:
		if not path.slabs:
			continue
		var pts: PackedVector2Array = path.points
		var carried := 0.0
		for s in pts.size() - 1:
			var length := pts[s].distance_to(pts[s + 1])
			var along := (pts[s + 1] - pts[s]) / maxf(length, 0.001)
			var across := Vector2(-along.y, along.x)
			while carried < length:
				for lane: float in [-0.66, 0.0, 0.66]:
					var p: Vector2 = pts[s] + along * (carried + rng.randf_range(-0.5, 0.5)) \
						+ across * (lane * path.half + rng.randf_range(-0.4, 0.4))
					var which := rng.randi() % SLABS.size()
					var turn := rng.randf_range(-0.22, 0.22)
					var sink := rng.randf_range(0.0, 0.05)
					var gone := rng.randf() < 0.1
					if gone or maxf(absf(p.x), absf(p.y)) > half - 4.0:
						continue
					# None on the dry ground at the two ends.
					if field[roundi((p.y + half) / CELL) * cn + roundi((p.x + half) / CELL)] < 0.5:
						continue
					var facing := Basis(Vector3.UP, atan2(along.x, along.y) + turn)
					out.append([which, Transform3D(facing, Vector3(p.x, SLAB_TOP - sink, p.y))])
				carried += 3.4
			carried -= length
	return out
