extends RefCounted
## The land of the Warm Mire (planet_warm_mire.gd): a bog with a net of firm paths and islets laid over the
## generator's level by the planet's `shape`. Between the paths lies black water, shallow enough to wade and deep enough
## to hold back whoever stands in it (the planet's tide, which never moves). Stretches of some paths have sunk, and there
## the ancients' slabs lie flush with the water. Over all of it the land rises and falls: long banks and domes that
## stand dry out of the bog, never near the landing or the boss's site. The pieces that are land rise out of the water
## by themselves, small solid things sink into it, and the dead wood stands in groves with clearings between them.
## Off the net are hidden islets and the ways of the wandering lights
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
## The open water of an ambush reaches this far from where its light goes out, metres.
const AMBUSH_POOL := 7.0
## The dead wood the generator strews, what grows a grove thicker, and where the noise of the groves puts either.
const DEAD_WOOD: Array[String] = ["wm_snags_", "wm_drowned_", "wm_scene_snag_"]
const GROWN: Array[String] = ["wm_scene_snag_b", "wm_scene_snag_c", "wm_drowned_1x1_a", "wm_drowned_1x1_b",
	"wm_scene_fallen"]
const CLEARING := 0.47
const GROVE := 0.54
## The great rises round the landing (one in each quarter) stand this far from it, and those beyond them about this
## far apart. A rise is this many times wider on each side of its ridge than it is high.
const NEAR_RISE := Vector2(82.0, 122.0)
const RISE_STEP := 120.0
const RISE_FOOT := 4.4
## The four great things seen from the landing, one to each side.
const LANDMARKS: Array[String] = ["wm_vista_tower", "wm_vista_grove", "wm_vista_gate", "wm_vista_house"]
## The ground stays low this far round the landing, and reaches its whole height at the second distance.
const LOW_ROUND_LANDING := Vector2(30.0, 62.0)
## The ground climbs or falls no steeper than this away from what was levelled to stand on it, metres a metre.
const BANK := 0.6
## Round what stands low the land stays low this far before it climbs, metres: room for water.
const APRON := 5.0
## Where the land is held down round a standing thing, its edge wanders this much up and down and its brow is
## rounded over this much, metres: a bank, not a cut.
const RAGGED := 2.4
const BROW := 1.2
## What grows or lies needs no level ground: it is rooted at the lowest ground round its footing, half buried on the
## upper side of a bank.
const ROOTED: Array[String] = ["wm_snags_", "wm_drowned_", "wm_stumps_", "wm_stones_", "wm_posts_", "wm_scene_snag_",
	"wm_log_", "wm_roots_", "wm_land_bank_", "wm_snag_great_"]
## Of a rooted thing this much stands out of the ground at least, metres.
const SHOWS := 0.5
## A fallen trunk is this much wider than its boxes on either side: nothing of the run is put down that near to them.
const LOG_SIDE := 0.45
## Pieces farther apart than this cannot need levels in step: the highest rise is less than BANK times it.
const BANK_REACH := 40.0


## PlanetDef.shape.
static func shape(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], rules: Dictionary, run_seed: int) -> void:
	var by_id := {}
	for piece in pieces:
		by_id[piece.id] = piece
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "mire"])
	_arrange(layout, by_id, rules, run_seed)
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

	var trails := _trails(layout, field, cn, nodes, rng, by_id)
	_groves(layout, field, cn, by_id, rules, run_seed)
	var relief := _relief(layout, by_id, rules, trails, cn, run_seed)
	var added := _level_pieces(layout, by_id, rules, relief, trails, cn, run_seed)
	_carve(layout, field, flat, relief, added, cn, paths, trails, run_seed)
	_stand_pieces(layout, by_id, rules, relief, cn)
	# Only looks: the ground under them already holds (warm_mire_dress.gd draws them, all of a kind at once).
	var slabs := _slabs(layout, field, relief, cn, paths, rng)
	layout.set_meta("mire", {"seed": run_seed, "nodes": nodes, "paths": paths, "trails": trails, "slabs": slabs})


## Puts a landmark on each side of the landing, and takes away the second of a great thing that would stand twice.
static func _arrange(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary, run_seed: int) -> void:
	var turn := posmod(hash([run_seed, "landmarks"]), LANDMARKS.size())
	var chosen: Array = []
	for side in 4:
		var id := LANDMARKS[(side + turn) % LANDMARKS.size()]
		if by_id.has(id):
			_stand_landmark(layout, by_id, rules, side, id, chosen)
	# No second of any of them near by: the low ribs stand there instead.
	for pl: Dictionary in layout.placements:
		if str(pl.id) in LANDMARKS and (pl.center as Vector3).length() < 100.0 and not chosen.has(pl.cell):
			pl.id = "wm_vista_ribs"
	# Kept: the one nearest the landing.
	var great: Array = layout.placements.filter(func(pl: Dictionary) -> bool:
		return pl.kind == "piece" and rules.giant_prefixes.any(func(prefix: String) -> bool: return str(pl.id).begins_with(prefix)))
	great.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.center as Vector3).length_squared() < (b.center as Vector3).length_squared())
	var seen := {}
	for pl: Dictionary in great:
		var id: String = pl.id
		var family := "wm_snag_great" if id.begins_with("wm_snag_great") else id
		if seen.has(family):
			_replace(layout, [pl], Rect2i(), "", 0)
		seen[family] = true


## The landmark of a side (0 east, 1 south, 2 west, 3 north): in the place of the far-seen piece the generator set
## there, or else on two by two blocks of plain things that make way for it.
static func _stand_landmark(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary, side: int,
		id: String, chosen: Array) -> void:
	var ahead := Vector2.from_angle(PI * 0.5 * side)
	var across := Vector2(-ahead.y, ahead.x)
	var half := layout.total * 0.5
	var spots: Array[Vector2i] = []
	for pl: Dictionary in layout.placements:
		var c := Vector2(pl.center.x, pl.center.z)
		if pl.kind == "piece" and str(pl.id).begins_with("wm_vista_") and c.length() < 70.0:
			spots.append(pl.cell)
	for far: float in [40.0, 50.0, 60.0, 70.0]:
		for aside: float in [0.0, -10.0, 10.0, -20.0, 20.0, -30.0, 30.0]:
			var p := ahead * far + across * aside
			spots.append(Vector2i(roundi(p.x / LevelPieceDef.BLOCK + half - 1.0),
				roundi(p.y / LevelPieceDef.BLOCK + half - 1.0)))
	for spot in spots:
		var rect := Rect2i(spot, Vector2i(2, 2))
		var ground := Rect2(Vector2(spot) * LevelPieceDef.BLOCK - Vector2(half, half) * LevelPieceDef.BLOCK,
			Vector2(2, 2) * LevelPieceDef.BLOCK)
		var mid := ground.get_center()
		# Clearly on its own side, not on the corner between two.
		if mid.dot(ahead) <= absf(mid.dot(across)) + 4.0:
			continue
		if ground.intersects(layout.spawn_rect) or ground.intersects(layout.target_rect):
			continue
		var under: Array = layout.placements.filter(func(pl: Dictionary) -> bool:
			return Rect2i(pl.cell, pl.size).intersects(rect))
		if under.all(func(pl: Dictionary) -> bool:
				return pl.kind == "piece" and not _great(by_id.get(pl.id), rules) and not chosen.has(pl.cell)):
			_replace(layout, under, rect, id, (side + 1) % 4)
			chosen.append(rect.position)
			return


## Takes placements away, levels their ground, and puts `id` on `rect` (none when empty); plain ground takes the rest.
static func _replace(layout: LevelGenerator.Layout, gone: Array, rect: Rect2i, id: String, rot: int) -> void:
	var half := layout.total * 0.5
	var n := layout.samples()
	var spare: Array[Vector2i] = []
	for pl: Dictionary in gone:
		var was := Rect2i(pl.cell, pl.size)
		for z in range(was.position.y * LevelPieceDef.STEPS, was.end.y * LevelPieceDef.STEPS + 1):
			for x in range(was.position.x * LevelPieceDef.STEPS, was.end.x * LevelPieceDef.STEPS + 1):
				layout.terrain[z * n + x] = 0.0
		for z in range(was.position.y, was.end.y):
			for x in range(was.position.x, was.end.x):
				if not rect.has_point(Vector2i(x, z)):
					spare.append(Vector2i(x, z))
		layout.placements.erase(pl)
	var put := func(what: String, cell: Vector2i, size: Vector2i, turn: int) -> void:
		var c := (Vector2(cell) + Vector2(size) * 0.5 - Vector2(half, half)) * LevelPieceDef.BLOCK
		layout.placements.append({"id": what, "cell": cell, "rot": turn, "size": size, "center": Vector3(c.x, 0.0, c.y),
			"kind": "piece", "lift": 0.0, "props": true})
	if id != "":
		put.call(id, rect.position, rect.size, rot)
	for cell in spare:
		put.call("wm_flat_1x1_a", cell, Vector2i.ONE, 0)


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
	if piece.is_structure() or piece.has_tag("mega"):
		return true
	return rules.giant_prefixes.any(func(prefix: String) -> bool: return piece.id.begins_with(prefix))


## The ground a placement covers.
static func _footprint(pl: Dictionary) -> Rect2:
	var size := Vector2(pl.size) * LevelPieceDef.BLOCK
	return Rect2(Vector2(pl.center.x, pl.center.z) - size * 0.5, size)


## What stays firm and flat: the landing, the boss's site and the ground of every great thing.
static func _firm_rects(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = [layout.spawn_rect, layout.target_rect.grow(3.0)]
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and _great(by_id.get(pl.id), rules):
			out.append(_footprint(pl).grow(1.0))
	return out


## Firm ground under what was built to stand on it: land with things on it (tag "wm_land") and the composed scenes
## that are not made for water. Everything else solid sinks (see _stand_pieces).
static func _keep_boxes(field: PackedFloat32Array, cn: int, half: float, layout: LevelGenerator.Layout,
		by_id: Dictionary) -> void:
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not pl.props or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		var rect := _footprint(pl)
		var c := rect.get_center()
		if piece.has_tag("wm_land"):
			# Along the longer side, so that a causeway gets a bank and not a round island.
			var short := minf(rect.size.x, rect.size.y)
			var along := (Vector2(rect.size.x, rect.size.y) - Vector2(short, short)) * 0.5
			_stamp(field, cn, half, c - along, c + along, short * 0.5 - 1.0)
		elif piece.has_tag("scene") and not piece.has_tag("wm_wet") and not piece.boxes.is_empty():
			_stamp(field, cn, half, c, c, 3.5)


## The dead wood stands in groves with open water and bank between them: what the generator strewed evenly is taken
## out of the clearings, and more stands up and lies fallen where a grove is, off the paths.
static func _groves(layout: LevelGenerator.Layout, field: PackedFloat32Array, cn: int, by_id: Dictionary,
		rules: Dictionary, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "groves"])
	var half := layout.outer_half()
	var great: Array[Vector2] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and _great(by_id.get(pl.id), rules):
			great.append(Vector2(pl.center.x, pl.center.z))
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var c := Vector2(pl.center.x, pl.center.z)
		var grove := LevelNoise.fbm(c.x, c.y, 85.0, 2, run_seed + 111)
		var id: String = pl.id
		if DEAD_WOOD.any(func(prefix: String) -> bool: return id.begins_with(prefix)):
			if grove < CLEARING:
				pl.props = false
			continue
		# Every draw is made, so that one tree more or less changes no other.
		var which := rng.randi() % GROWN.size()
		var turn := rng.randi() % 4
		var thick := rng.randf()
		if not id.begins_with("wm_flat_1x1") or grove < GROVE or thick > 0.45 or not by_id.has(GROWN[which]):
			continue
		if field[roundi((c.y + half) / CELL) * cn + roundi((c.x + half) / CELL)] < 7.0:
			continue
		if great.any(func(g: Vector2) -> bool: return g.distance_to(c) < 26.0):
			continue
		pl.id = GROWN[which]
		pl.rot = turn


## The rises of the land on the coarse grid, metres: long banks and domes, one in each quarter round the landing and
## more beyond, with low swells between. None near the landing, the boss's site or a great thing.
static func _relief(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary, trails: Array[Dictionary],
		cn: int, run_seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "rises"])
	var half := layout.outer_half()
	var target := layout.target_rect.get_center()
	# [from, bend, to, height]
	var rises: Array = []
	var turned := rng.randf_range(-0.35, 0.35)
	for quarter in 4:
		var angle := PI * 0.5 * quarter + PI * 0.25 + turned + rng.randf_range(-0.25, 0.25)
		var c := Vector2.from_angle(angle) * rng.randf_range(NEAR_RISE.x, NEAR_RISE.y)
		rises.append(_rise(c, rng.randf_range(6.0, 9.5), rng.randf_range(15.0, 55.0), rng))
	var side := ceili(half * 2.0 / RISE_STEP)
	for j in side:
		for i in side:
			var c := Vector2((i + 0.5) * RISE_STEP - side * RISE_STEP * 0.5, (j + 0.5) * RISE_STEP - side * RISE_STEP * 0.5)
			c += Vector2(rng.randf_range(-36.0, 36.0), rng.randf_range(-36.0, 36.0))
			var rise := _rise(c, rng.randf_range(4.0, 10.5), rng.randf_range(0.0, 70.0), rng)
			if rng.randf() < 0.75 and c.length() > 165.0 and c.distance_to(target) > 75.0:
				rises.append(rise)

	# What ground each rise can reach at all.
	var reach: Array[Rect2] = []
	for rise: Array in rises:
		reach.append(Rect2(rise[0], Vector2.ZERO).expand(rise[1]).expand(rise[2]).grow(rise[3] * RISE_FOOT))

	var calm: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and _great(by_id.get(pl.id), rules):
			calm.append(_footprint(pl))
	var site := layout.target_rect
	# An ambush lies in open water, and stays there.
	var open := _ambushes(trails)
	# The rises are broad, so they are worked out at every other point of the grid and drawn out between.
	var step := CELL * 2
	var bn := (cn - 1) / 2 + 2
	var rows: Array = []
	rows.resize(bn)
	LevelTerrain.each(bn, func(j: int) -> void:
		var z := -half + j * step
		var row := PackedFloat32Array()
		row.resize(bn)
		for n in rises.size():
			var box := reach[n]
			if z < box.position.y or z > box.end.y:
				continue
			var rise: Array = rises[n]
			var top: float = rise[3]
			var foot := top * RISE_FOOT
			for i in range(maxi(floori((box.position.x + half) / step), 0), mini(ceili((box.end.x + half) / step), bn - 1) + 1):
				var p := Vector2(-half + i * step, z)
				var d := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, rise[0], rise[1])),
					p.distance_to(Geometry2D.get_closest_point_to_segment(p, rise[1], rise[2])))
				if d < foot:
					row[i] = maxf(row[i], top * LevelNoise.smooth(foot, 0.0, d))
		for i in bn:
			var x := -half + i * step
			var h := row[i] * (0.7 + 0.6 * LevelNoise.fbm(x, z, 38.0, 2, run_seed + 81))
			h += maxf(LevelNoise.fbm(x, z, 75.0, 2, run_seed + 83) - 0.62, 0.0) * 9.0
			if h > 0.0:
				var p := Vector2(x, z)
				h *= LevelNoise.smooth(LOW_ROUND_LANDING.x, LOW_ROUND_LANDING.y, p.length())
				h *= LevelNoise.smooth(3.0, 34.0, p.distance_to(p.clamp(site.position, site.end)))
				h *= LevelNoise.smooth(0.0, 24.0, half - maxf(absf(x), absf(z)))
				for rect in calm:
					h *= LevelNoise.smooth(1.0, 30.0, p.distance_to(p.clamp(rect.position, rect.end)))
				for end in open:
					h *= LevelNoise.smooth(9.0, 30.0, p.distance_to(end))
				# The foot of a rise hardly lifts anything, so the water lies right up to where the bank begins.
				h = h * h / (h + 3.0) * 1.28
			row[i] = h
		rows[j] = row, true)
	var fine: Array = []
	fine.resize(cn)
	LevelTerrain.each(cn, func(j: int) -> void:
		var low: PackedFloat32Array = rows[j >> 1]
		var high: PackedFloat32Array = rows[(j + 1) >> 1]
		var row := PackedFloat32Array()
		row.resize(cn)
		for i in cn:
			row[i] = (low[i >> 1] + low[(i + 1) >> 1] + high[i >> 1] + high[(i + 1) >> 1]) * 0.25
		fine[j] = row, true)
	var out := PackedFloat32Array()
	for row: PackedFloat32Array in fine:
		out.append_array(row)
	return out


## Where the false lights end.
static func _ambushes(trails: Array[Dictionary]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for trail: Dictionary in trails:
		if not trail.honest:
			out.append(trail.path[trail.path.size() - 1])
	return out


static func _rise(c: Vector2, height: float, length: float, rng: RandomNumberGenerator) -> Array:
	var along := Vector2.from_angle(rng.randf_range(0.0, TAU))
	var bend := c + Vector2(-along.y, along.x) * rng.randf_range(-0.25, 0.25) * length
	return [c - along * length * 0.5, bend, c + along * length * 0.5, height]


## The value of a coarse grid at a place.
static func _at(grid: PackedFloat32Array, cn: int, half: float, p: Vector2) -> float:
	var x := clampf((p.x + half) / CELL, 0.0, cn - 1.001)
	var z := clampf((p.y + half) / CELL, 0.0, cn - 1.001)
	var i := int(x)
	var j := int(z)
	var k := j * cn + i
	return lerpf(lerpf(grid[k], grid[k + 1], x - i), lerpf(grid[k + cn], grid[k + cn + 1], x - i), z - j)


## Makes the rises level under everything solid, and lets the ground run down or up to it in banks. Every standing
## thing takes one level, near enough to its neighbours' that no bank between two is steeper than BANK, so that no step
## or wall comes of it. Gives back where the rise is added to the ground's own shape (1) and where the higher of the
## two wins (0).
static func _level_pieces(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary,
		relief: PackedFloat32Array, trails: Array[Dictionary], cn: int, run_seed: int) -> PackedFloat32Array:
	var half := layout.outer_half()
	var rects: Array[Rect2] = []
	var levels := PackedFloat32Array()
	for pl: Dictionary in layout.placements:
		if not by_id.has(pl.id) or not pl.props:
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if (not piece.boxes.is_empty() or _great(piece, rules)) and not _rooted(piece):
			var rect := _footprint(pl)
			rects.append(rect)
			levels.append(_at(relief, cn, half, rect.get_center()))
	# The landing, the boss's site and the water of every ambush stay at the level of the bog.
	var pins: Array[Rect2] = [layout.spawn_rect, layout.target_rect]
	for end in _ambushes(trails):
		pins.append(Rect2(end, Vector2.ZERO).grow(AMBUSH_POOL))
	var standing := rects.size()
	for pin in pins:
		rects.append(pin)
		levels.append(0.0)
	_settle(rects, levels, pins.size())
	# How high the ground may be, how low (negated, so that the same sweep does), and how far the nearest thing is.
	var sweeps: Array = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	LevelTerrain.each(3, func(which: int) -> void:
		var grid := PackedFloat32Array()
		grid.resize(cn * cn)
		grid.fill(1.0e6)
		for n in rects.size():
			var value: float = levels[n] if which == 0 else (-levels[n] if which == 1 else 0.0)
			# The pins are for the levels alone.
			if which < 2 or n < standing:
				_fill(grid, cn, half, rects[n].grow(APRON) if which == 0 else rects[n], value)
		_spread(grid, cn, CELL * (BANK if which < 2 else 1.0))
		sweeps[which] = grid, true)
	var high: PackedFloat32Array = sweeps[0]
	var low: PackedFloat32Array = sweeps[1]
	var away: PackedFloat32Array = sweeps[2]
	var added := PackedFloat32Array()
	added.resize(cn * cn)
	var rows: Array = []
	rows.resize(cn)
	var plain := relief.duplicate()
	LevelTerrain.each(cn, func(j: int) -> void:
		var row := plain.slice(j * cn, (j + 1) * cn)
		var z := -half + j * CELL
		for i in cn:
			var k := j * cn + i
			var top := high[k]
			if top < row[i] + BROW:
				# Never on a footprint, and not down by the level of the bog.
				var off := LevelNoise.smooth(0.0, 5.0, away[k]) * LevelNoise.smooth(0.0, 1.5, top)
				top += (LevelNoise.fbm(-half + i * CELL, z, 9.0, 2, run_seed + 101) - 0.5) * RAGGED * off
				var near := maxf(BROW - absf(row[i] - top), 0.0)
				row[i] = minf(row[i], top) - near * near / (4.0 * BROW) * off
			row[i] = maxf(-low[k], row[i])
		rows[j] = row, true)
	for j in cn:
		for i in cn:
			var k := j * cn + i
			relief[k] = rows[j][i]
			added[k] = 1.0 - LevelNoise.smooth(1.0, 9.0, away[k])
	# Exactly level on the footprints themselves.
	for n in rects.size():
		_fill(relief, cn, half, rects[n], levels[n], true)
	return added


## Brings the levels of the things that stand into step: no two differ by more than BANK times the ground between them.
## A thing only ever sinks: to what its lower neighbours allow, and to the bog near a pin (the last `pins` of the rects,
## which are level with it). One that was raised to meet its neighbours would heap a plateau out of flat bog.
static func _settle(rects: Array[Rect2], levels: PackedFloat32Array, pins: int) -> void:
	var squares := {}
	for n in rects.size():
		var c := rects[n].get_center()
		(squares.get_or_add(Vector2i((c / BANK_REACH).floor()), []) as Array).append(n)
	var pairs := PackedInt32Array()
	var room := PackedFloat32Array()
	for n in rects.size():
		var a := rects[n]
		var at := Vector2i((a.get_center() / BANK_REACH).floor())
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				for m: int in squares.get(at + Vector2i(dx, dy), []):
					if m <= n:
						continue
					var d := _apart(a, rects[m])
					if d < BANK_REACH:
						pairs.append(n)
						pairs.append(m)
						room.append(maxf(d - APRON, 0.0) * BANK)
	for n in range(rects.size() - pins, rects.size()):
		levels[n] = 0.0
	_sink(levels, pairs, room)


## Pulls values down until none stands over another by more than their room.
static func _sink(values: PackedFloat32Array, pairs: PackedInt32Array, room: PackedFloat32Array) -> void:
	var changed := true
	while changed:
		changed = false
		for p in room.size():
			var a := pairs[p * 2]
			var b := pairs[p * 2 + 1]
			var over := values[a] - values[b]
			if over > room[p] + 0.001:
				values[a] = values[b] + room[p]
				changed = true
			elif -over > room[p] + 0.001:
				values[b] = values[a] + room[p]
				changed = true


## The ground between two rects, metres.
static func _apart(a: Rect2, b: Rect2) -> float:
	return Vector2(maxf(maxf(a.position.x - b.end.x, b.position.x - a.end.x), 0.0),
		maxf(maxf(a.position.y - b.end.y, b.position.y - a.end.y), 0.0)).length()


## Writes a value into every point of the coarse grid on the rect (its edges too): the least of them, or over what
## is there.
static func _fill(grid: PackedFloat32Array, cn: int, half: float, rect: Rect2, value: float, over: bool = false) -> void:
	for j in range(maxi(ceili((rect.position.y + half) / CELL), 0), mini(floori((rect.end.y + half) / CELL), cn - 1) + 1):
		for i in range(maxi(ceili((rect.position.x + half) / CELL), 0), mini(floori((rect.end.x + half) / CELL), cn - 1) + 1):
			var k := j * cn + i
			grid[k] = value if over else minf(grid[k], value)


## Lowers every point of the grid to what any other allows: its value and `step` for each point of the way between
## (straight and slanting steps, there and back over the grid).
static func _spread(grid: PackedFloat32Array, cn: int, step: float) -> void:
	var slant := step * 1.414
	for j in cn:
		for i in cn:
			var k := j * cn + i
			var v := grid[k]
			if i > 0:
				v = minf(v, grid[k - 1] + step)
			if j > 0:
				v = minf(v, grid[k - cn] + step)
				if i > 0:
					v = minf(v, grid[k - cn - 1] + slant)
				if i < cn - 1:
					v = minf(v, grid[k - cn + 1] + slant)
			grid[k] = v
	for j in range(cn - 1, -1, -1):
		for i in range(cn - 1, -1, -1):
			var k := j * cn + i
			var v := grid[k]
			if i < cn - 1:
				v = minf(v, grid[k + 1] + step)
			if j < cn - 1:
				v = minf(v, grid[k + cn] + step)
				if i < cn - 1:
					v = minf(v, grid[k + cn + 1] + slant)
				if i > 0:
					v = minf(v, grid[k + cn - 1] + slant)
			grid[k] = v


static func _rooted(piece: LevelPieceDef) -> bool:
	return ROOTED.any(func(prefix: String) -> bool: return piece.id.begins_with(prefix))


## The height an upright thing is rooted at: the lowest ground (or water) under its middle and every footing.
static func _root_at(layout: LevelGenerator.Layout, pl: Dictionary, turned: Array) -> float:
	# What its model strews round it (roots, broken ends) lies within this of the middle.
	var at: Array[Vector2] = []
	for x in [-3.5, 0.0, 3.5]:
		for z in [-3.5, 0.0, 3.5]:
			at.append(Vector2(x, z))
	for b: Array in turned:
		if float(b[1]) - float(b[4]) * 0.5 > 0.5:
			continue
		for o: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			at.append(Vector2(b[0], b[2]) + o * Vector2(b[3], b[5]) * 0.6)
	var low := INF
	for p in at:
		low = minf(low, layout.terrain_at(pl.center.x + p.x, pl.center.z + p.y))
	# Over water it keeps the water's own level, as it was made to.
	low = maxf(low, 0.0)
	# A hollow beside it must not take it wholly under the rise it stands on: up again until something of it shows, as
	# far as every footing still reaches down into the ground.
	# Not a fallen log: its ends reach far past its boxes and would be left in the air.
	if String(pl.id).begins_with("wm_log_"):
		return low
	var shows := INF
	var reaches := INF
	for b: Array in turned:
		var ground := layout.terrain_at(pl.center.x + float(b[0]), pl.center.z + float(b[2]))
		shows = minf(shows, ground + SHOWS - float(b[1]) - float(b[4]) * 0.5)
		if float(b[1]) - float(b[4]) * 0.5 <= 0.5:
			reaches = minf(reaches, ground - float(b[1]) + float(b[4]) * 0.5)
	# (Less a little: a model's parts are not all under its boxes.)
	return maxf(low, minf(shows, reaches - 0.4))


## Lifts every piece onto the rises, lets the small solid ones sink where water lies under them, and lists the props
## anew: a box goes where its model does.
static func _stand_pieces(layout: LevelGenerator.Layout, by_id: Dictionary, rules: Dictionary,
		relief: PackedFloat32Array, cn: int) -> void:
	var half := layout.outer_half()
	layout.boxes.clear()
	for pl: Dictionary in layout.placements:
		if not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		var rise := _at(relief, cn, half, Vector2(pl.center.x, pl.center.z))
		pl.lift = float(pl.lift) + rise
		if not pl.props or piece.boxes.is_empty():
			continue
		var turned := piece.rotated_boxes(pl.rot)
		if _rooted(piece):
			pl.lift = _root_at(layout, pl, turned)
		elif pl.kind == "piece" and not piece.has_tag("wm_wet") and not piece.has_tag("wm_land") \
				and not piece.has_tag("scene") and not _great(piece, rules):
			var low := INF
			var high := -INF
			for b: Array in turned:
				# Only what reaches down to the ground holds the piece up.
				if float(b[1]) - float(b[4]) * 0.5 > 0.5:
					continue
				var y := layout.terrain_at(pl.center.x + float(b[0]), pl.center.z + float(b[2]))
				low = minf(low, y)
				high = maxf(high, y)
			# As low as the lowest of its footings, but not so low that the one on the bank is buried to its head.
			if low < LEVEL:
				pl.lift = minf(maxf(low, high - 0.6), float(pl.lift) + LEVEL)
		if String(pl.id).begins_with("wm_log_"):
			_bar(layout, pl.center, turned, LOG_SIDE)
		for b: Array in turned:
			if b.size() < 7 or b[6]:
				layout.boxes.append([pl.center.x + float(b[0]), float(b[1]) + float(pl.lift), pl.center.z + float(b[2]),
					b[3], b[4], b[5]])


## Puts nothing of the run within `side` metres of the boxes of a piece at `center` (Layout.barred). Nothing is walled
## off: chests, structures and camps are only kept from there.
static func _bar(layout: LevelGenerator.Layout, center: Vector3, turned: Array, side: float) -> void:
	var n := layout.samples()
	if layout.barred.size() != n * n:
		layout.barred.resize(n * n)
	var half := layout.outer_half()
	for b: Array in turned:
		var x := center.x + float(b[0]) + half
		var z := center.z + float(b[2]) + half
		# A place belongs to the sample nearest to it, up to half a metre off.
		var w := float(b[3]) * 0.5 + side + 0.5
		var d := float(b[5]) * 0.5 + side + 0.5
		for j in range(maxi(ceili(z - d), 0), mini(floori(z + d), n - 1) + 1):
			for i in range(maxi(ceili(x - w), 0), mini(floori(x + w), n - 1) + 1):
				layout.barred[j * n + i] = 1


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
		rng: RandomNumberGenerator, by_id: Dictionary) -> Array[Dictionary]:
	var solid: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		if pl.props and by_id.has(pl.id) and not (by_id[pl.id] as LevelPieceDef).boxes.is_empty():
			solid.append(_footprint(pl).grow(1.0))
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
			if not honest and [Vector2.ZERO, Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)].any(
					func(o: Vector2) -> bool: return layout.terrain_at(p.x + o.x, p.y + o.y) > 0.05):
				continue
			if not honest and solid.any(func(r: Rect2) -> bool: return r.has_point(p)):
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


## Lowers the ground of every level sample into the bog by the field, raises it again under the crossings, lets the
## pieces that are land stand up out of the water, and lays the rises over all of it.
static func _carve(layout: LevelGenerator.Layout, field: PackedFloat32Array, flat: PackedFloat32Array,
		relief: PackedFloat32Array, added: PackedFloat32Array, cn: int, paths: Array[Dictionary],
		trails: Array[Dictionary], run_seed: int) -> void:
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

	var ambushes := _ambushes(trails)
	var n := layout.samples()
	var ground := layout.terrain
	var rows: Array = []
	rows.resize(n)
	LevelTerrain.each(n, func(j: int) -> void:
		var row := ground.slice(j * n, (j + 1) * n)
		var cj := mini(int(float(j) / CELL), cn - 2)
		var fj := float(j - cj * CELL) / CELL
		for i in n:
			var ci := mini(int(float(i) / CELL), cn - 2)
			var fi := float(i - ci * CELL) / CELL
			var a := cj * cn + ci
			var d := lerpf(lerpf(field[a], field[a + 1], fi), lerpf(field[a + cn], field[a + cn + 1], fi), fj)
			var shaped := row[i]
			var h := minf(shaped, 0.0)
			var deep := minf(h, lerpf(lerpf(bed[a], bed[a + 1], fi), lerpf(bed[a + cn], bed[a + cn + 1], fi), fj))
			if d < SHORE:
				var up := h + lerpf(lerpf(hump[a], hump[a + 1], fi), lerpf(hump[a + cn], hump[a + cn + 1], fi), fj)
				h = lerpf(up, deep, LevelNoise.smooth(0.0, SHORE, d))
			else:
				h = deep
			# What a piece raises stands up out of the water, wherever the paths run.
			if shaped > 0.0:
				h = maxf(h, lerpf(BED, shaped, LevelNoise.smooth(0.0, 1.2, shaped)))
			var c := lerpf(lerpf(cross[a], cross[a + 1], fi), lerpf(cross[a + cn], cross[a + cn + 1], fi), fj)
			if c < 2.0 and h < SUNK:
				h = lerpf(SUNK, h, LevelNoise.smooth(0.0, 2.0, c))
			var rise := lerpf(lerpf(relief[a], relief[a + 1], fi), lerpf(relief[a + cn], relief[a + cn + 1], fi), fj)
			if rise > 0.0:
				var dry := maxf(h, 0.0)
				var held := lerpf(lerpf(added[a], added[a + 1], fi), lerpf(added[a + cn], added[a + cn + 1], fi), fj)
				var both := lerpf(maxf(dry, rise) + 0.15 * minf(dry, rise), dry + rise, held)
				# The bog fills less the higher the land rises, and none of it is left under what was lifted to stand.
				h = both + minf(h, 0.0) * (1.0 - LevelNoise.smooth(0.3, 2.2, rise)) * (1.0 - LevelNoise.smooth(0.75, 0.95, held) * LevelNoise.smooth(0.0, 0.3, rise))
			# Whatever stands round it, an ambush lies in open water.
			for end in ambushes:
				var from := Vector2(i - half, j - half).distance_squared_to(end)
				if from < AMBUSH_POOL * AMBUSH_POOL:
					h = lerpf(minf(h, deep), h, LevelNoise.smooth(3.0, AMBUSH_POOL, sqrt(from)))
			row[i] = h
		rows[j] = row, true)
	var out := PackedFloat32Array()
	for row: PackedFloat32Array in rows:
		out.append_array(row)
	layout.terrain = out


## The ancients' slabs over the crossings (models alone: the ground under them carries whoever walks there).
static func _slabs(layout: LevelGenerator.Layout, field: PackedFloat32Array, relief: PackedFloat32Array, cn: int,
		paths: Array[Dictionary], rng: RandomNumberGenerator) -> Array:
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
					if field[roundi((p.y + half) / CELL) * cn + roundi((p.x + half) / CELL)] < 0.5 \
							or _at(relief, cn, half, p) > 0.1:
						continue
					var facing := Basis(Vector3.UP, atan2(along.x, along.y) + turn)
					out.append([which, Transform3D(facing, Vector3(p.x, SLAB_TOP - sink, p.y))])
				carried += 3.4
			carried -= length
	return out
