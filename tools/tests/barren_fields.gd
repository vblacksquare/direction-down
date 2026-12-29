extends Node
## A planet of the base game, the Barren Fields: the planet is registered whole; levels of many seeds hold the yard, the
## mast, the farmsteads and the sown fields, can be walked on (the boss's site, every store and every spot a chest may
## take are reached from the spawn with the default jump), the landing and the boss's site are level and dry, and the
## server and a client build the same ground, no part of any model hangs over the land or is buried in it, and no step
## is cut into it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/barren_fields.gd

const Sowing := preload("res://mods/core/barren_fields_sowing.gd")
const Plan := preload("res://mods/core/barren_fields_plan.gd")
const Wires := preload("res://mods/core/barren_fields_wires.gd")
const ID := "barren_fields"
const DT := 1.0 / 30.0
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 5000, 90210, 7, 4096]
const SPOTS := 200
## The sharpest the land may climb, metres a metre: the gully's and the canal's sides come to 2.1.
const STEEPEST := 2.5
## What stands once in a world, one of each, seen from everywhere.
const GIANTS := ["bf_mast_3x3", "bf_ancients_5x5", "bf_elevator_3x3", "bf_harvester_3x3", "bf_great_tree_3x3"]

## Of each of the four far things this share of its view is seen from the landing, at the least, and what is seen of
## it takes this much of the eye, degrees from foot to top.
const SEEN_SHARE := 0.5
const SEEN_ANGLE := 7.5
const PATCH := 0.6
## No large or ragged piece has more than this much of its model, square metres, at the height of a body and further
## than a metre from any box: there one would walk through it.
const BARE := 1.0
## A thin box a body cannot pass is a wall: at most this thick, at least this long, up to the chest or higher.
const WALL_THICK := 0.8
const WALL_LONG := 0.6
const WALL_HIGH := 0.9
## The heights at which a wall stands in a walker's way, over what it steps on (EnemyWorld.STEP_UP).
const WALL_BAND := Vector2(0.75, 1.6)
## A hero is this wide: where a wall's model leaves no gap this wide along it, a hero does not cross.
const HERO := 0.8
## The middle of a chest keeps this far from the side of a wall's box: half its depth, and a little.
const CHEST_CLEAR := 0.55
## A spot indoors of each piece with a door (and of the mast's hut): a walker comes to it from the piece's edge.
const INDOORS := {"bf_house_plank_1x1": Vector2(0.5, 0.5), "bf_house_sheet_1x1": Vector2(0.5, -1.5),
	"bf_house_long_2x2": Vector2(-4.5, -2.5), "bf_barn_2x2": Vector2(0.5, 0.5), "bf_shed_1x1": Vector2(0.5, 0.5),
	"bf_mast_3x3": Vector2(0.5, 0.5)}
const COVERED := ["bf_harvester_3x3", "bf_great_tree_3x3", "bf_elevator_3x3", "bf_water_tower_2x2", "bf_ancients_5x5",
	"bf_house_fallen_1x1", "bf_barn_2x2", "bf_house_long_2x2", "bf_mast_3x3", "bf_windbreak_1x1_a", "bf_windbreak_1x1_b",
	"bf_hearth_1x1", "bf_hives_1x1", "bf_cart_1x1", "bf_half_wall_1x1"]

var _world: World
var _frames := 0
var _failed := 0
var _planet: PlanetDef
var _parts := {}  # piece id -> its model as loose parts, see _model
var _surface := {}  # piece id -> points all over its model


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEEDS[0])
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEEDS[0])
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	_check_boxes()
	_check_old_tags()
	_check_walls()
	var built := 0
	for s: int in SEEDS:
		built += _check_seed(s)
	print("  build: %d ms a level" % (built / SEEDS.size()))
	_check_placements()
	_check_sowing()
	_check_client()
	print("[test] barren_fields: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Голая Пашня", true])
	_check("it is on the journey", Journey.route().has(_planet.id), true)
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("bf_")), true)
	_check("... enough of them", own.size() >= 50, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("bf_")), false)
	PlanetDef.current = _planet
	_check("its own scatter and horizon", [str(PlanetDef.dress("scatter").bush[0]).contains("barren_fields"),
		str(PlanetDef.dress("vista")[0].path).contains("barren_fields")], [true, true])


## One seed: what stands there, and that everything that matters can be walked to. Returns the milliseconds its build took.
func _check_seed(s: int) -> int:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	var from := Time.get_ticks_msec()
	level.build(s, false, {"planet": ID})
	var took := Time.get_ticks_msec() - from
	var layout := level.layout
	var by_id_all := {}
	for piece in PlanetDef.pieces_of(_planet):
		by_id_all[piece.id] = piece
	var count := {}
	for pl: Dictionary in layout.placements:
		count[pl.id] = int(count.get(pl.id, 0)) + 1
	_check(tag + "one of each giant: mast, ancients, grain tower, harvester, great tree",
		GIANTS.map(func(id: String) -> int: return count.get(id, 0)), [1, 1, 1, 1, 1])
	_check(tag + "... each on a side of the landing of its own", _sides(layout), [0, 1, 2, 3])
	_check(tag + "... each well seen from the landing", _unseen(layout, by_id_all), [])
	var scenes := 0
	var shapes := {}
	var by_id := {}
	for piece in PlanetDef.pieces_of(_planet):
		by_id[piece.id] = piece
	for id: String in count:
		var piece: LevelPieceDef = by_id.get(id)
		if piece != null and piece.has_tag("bf_scene"):
			scenes += int(count[id])
		if piece != null and (piece.has_tag("bf_land") or piece.has_tag("bf_outcrop") or piece.has_tag("bf_heap")):
			shapes[id] = true
	_check(tag + "scenes of people who left stand about", scenes >= 16, true)
	_check(tag + "... and shapes of land, many kinds", shapes.size() >= 9, true)
	_check(tag + "weeds and stones lie in drifts, and wires hang from the poles",
		[layout.notes.get("bf_drifts", []).size() >= 500, layout.notes.get("bf_wires", []).size() >= 16], [true, true])
	var big := 0
	for id: String in ["bf_barn_2x2", "bf_house_long_2x2", "bf_silo_2x2"]:
		big += int(count.get(id, 0))
	_check(tag + "farmsteads stand (barns, long houses, silos)", big >= 5, true)
	var sown: Array = layout.notes.get("bf_sown", [])
	_check(tag + "four sown fields", sown.size(), 4)
	var half := level.map_half
	var apart := sown.all(func(f: Dictionary) -> bool:
		var at: Vector2 = f.store
		return at.length() >= 60.0 and absf(at.x) < half - 20.0 and absf(at.y) < half - 20.0)
	_check(tag + "... away from the landing and inside the map", apart, true)

	var flat: Array[float] = []
	for rect: Rect2 in [layout.spawn_rect, layout.target_rect]:
		var lo := INF
		var hi := -INF
		var x := rect.position.x
		while x <= rect.end.x:
			var z := rect.position.y
			while z <= rect.end.y:
				var y := layout.terrain_at(x, z)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				z += 1.0
			x += 1.0
		flat.append(snappedf(hi - lo, 0.01))
	_check(tag + "the landing and the boss's site are level", flat, [0.0, 0.0] as Array[float])
	_check(tag + "the boss's site is far from the landing", layout.target_rect.get_center().length() >= 130.0, true)

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	_check(tag + "every store is walked to", sown.all(func(f: Dictionary) -> bool:
		var at: Vector2 = f.store
		return _reached(level, seen, Vector3(at.x, level.height_at(at.x, at.y), at.y))), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	var walled := 0
	var walls := layout.boxes.filter(_is_wall)
	for i in SPOTS:
		var spot := level.chest_point(rng)
		if not _reached(level, seen, spot):
			lost += 1
		walled += int(walls.any(func(b: Array) -> bool:
			return b[1] - b[4] * 0.5 < spot.y + 0.5 and b[1] + b[4] * 0.5 > spot.y + 0.3 \
				and Vector2(maxf(absf(spot.x - b[0]) - b[3] * 0.5, 0.0), maxf(absf(spot.z - b[2]) - b[5] * 0.5, 0.0)).length() \
					< CHEST_CLEAR))
	_check(tag + "no chest stands in a wall", walled, 0)
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost <= SPOTS / 100, true)

	_check(tag + "no part of anything hangs over the land or is buried in it", _adrift(layout, by_id), [])
	_check(tag + "no step is cut into the land", _steepest(layout) <= STEEPEST, true)
	_check(tag + "no wire runs into the land or through a wall", _wires_wrong(layout), 0)

	var again := Level.new()
	add_child(again)
	again.build(s, false, {"planet": ID})
	_check(tag + "the same seed, the same level", [again.heights == level.heights, again.layout.boxes == layout.boxes,
		again.layout.terrain == layout.terrain, again.layout.notes == layout.notes], [true, true, true, true])
	again.free()
	level.free()
	return took


## The far things that cannot be told from the landing. From a hero's eye behind the landing the model is cut into
## patches of the view, PATCH degrees a side; a patch is seen if a ray to some point of it passes every other box and
## the land. Then: the share of the patches seen, and how high what is seen stands in the eye.
func _unseen(layout: LevelGenerator.Layout, by_id: Dictionary) -> Array:
	var wrong := []
	for pl: Dictionary in layout.placements:
		if not pl.id in GIANTS.slice(1):
			continue
		var centre := Vector2(pl.center.x, pl.center.z)
		var u := centre.normalized()
		var eye := Vector3(-u.x * 4.0, layout.terrain_at(-u.x * 4.0, -u.y * 4.0) + 3.0, -u.y * 4.0)
		var own := Vector2(pl.size) * LevelPieceDef.BLOCK * 0.5
		var others: Array[AABB] = []
		for b: Array in layout.boxes:
			var q := Vector2(b[0], b[2])
			if (absf(q.x - centre.x) > own.x or absf(q.y - centre.y) > own.y) and q.dot(u) > 0.0 \
					and q.dot(u) < centre.length() + 20.0 and absf(q.dot(u.orthogonal())) < 40.0:
				others.append(AABB(Vector3(b[0], b[1], b[2]) - Vector3(b[3], b[4], b[5]) * 0.5, Vector3(b[3], b[4], b[5])))
		var basis := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
		var at: Vector3 = pl.center + Vector3(0.0, pl.lift, 0.0)
		var patches := {}  # patch -> [a point of it]
		for p: Vector3 in _points(by_id[pl.id]):
			var w := at + basis * p
			if w.y < layout.terrain_at(w.x, w.z):
				continue
			var up := rad_to_deg(atan2(w.y - eye.y, Vector2(w.x - eye.x, w.z - eye.z).length()))
			var aside := rad_to_deg(Vector2(w.x - eye.x, w.z - eye.z).angle_to(u))
			(patches.get_or_add(Vector2i(floori(aside / PATCH), floori(up / PATCH)), []) as Array).append(w)
		var seen := 0
		var low := INF
		var high := -INF
		for key: Vector2i in patches:
			for w: Vector3 in (patches[key] as Array).slice(0, 3):
				if _clear(layout, others, eye, w):
					seen += 1
					low = minf(low, key.y * PATCH)
					high = maxf(high, (key.y + 1) * PATCH)
					break
		var share := float(seen) / maxi(patches.size(), 1)
		if share < SEEN_SHARE or high - low < SEEN_ANGLE:
			wrong.append("%s at %s: %d%% seen, %.1f degrees" % [pl.id, centre, roundi(share * 100.0), maxf(high - low, 0.0)])
	return wrong


func _clear(layout: LevelGenerator.Layout, boxes: Array[AABB], eye: Vector3, to: Vector3) -> bool:
	var far := eye.distance_to(to)
	var along := 8.0
	while along < far - 1.0:
		var p := eye.lerp(to, along / far)
		if layout.terrain_at(p.x, p.z) > p.y:
			return false
		along += 2.0
	for box in boxes:
		if box.intersects_segment(eye, to) != null:
			return false
	return true


## Points all over the model of a piece, about a metre apart.
func _points(piece: LevelPieceDef) -> PackedVector3Array:
	if _surface.has(piece.id):
		return _surface[piece.id]
	var faces := _faces(piece)
	var kept := {}
	for t in faces.size() / 3:
		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]
		var steps := clampi(ceili(maxf(a.distance_to(b), a.distance_to(c)) / 0.9), 1, 60)
		for i in steps + 1:
			for j in steps + 1 - i:
				var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
				kept[Vector3i((p / 0.8).floor())] = p
	_surface[piece.id] = PackedVector3Array(kept.values())
	return _surface[piece.id]


## The spans whose drawn wires go under the land or through a box, away from their poles.
func _wires_wrong(layout: LevelGenerator.Layout) -> int:
	var wrong := 0
	for wire: Array in layout.notes.get("bf_wires", []):
		var from: Vector3 = wire[0]
		var to: Vector3 = wire[1]
		var bad := false
		for points in Wires.strands(layout, wire):
			for k in points.size() - 1:
				for u in 5:
					var p := points[k].lerp(points[k + 1], u / 5.0)
					bad = bad or p.y < layout.terrain_at(p.x, p.z) - 0.25
					if Vector2(p.x - from.x, p.z - from.z).length() > 3.0 and Vector2(p.x - to.x, p.z - to.z).length() > 3.0:
						bad = bad or layout.boxes.any(func(b: Array) -> bool:
							return absf(p.x - b[0]) < b[3] * 0.5 and absf(p.y - b[1]) < b[4] * 0.5 and absf(p.z - b[2]) < b[5] * 0.5)
		wrong += int(bad)
	return wrong


## A mod's piece with one of the tags the planet had before (bf_ruin, bf_tree) is still placed.
func _check_old_tags() -> void:
	var pieces := PlanetDef.pieces_of(_planet).duplicate()
	pieces.append(LevelPieceDef.new({"id": "mod_ruin", "size": [3, 3], "tags": ["bf_ruin"]}))
	pieces.append(LevelPieceDef.new({"id": "mod_tree", "size": [2, 2], "tags": ["bf_tree"]}))
	var missed := 0
	for s: int in SEEDS:
		var ids := Plan.generate(s, pieces, {}).placements.map(func(pl: Dictionary) -> String: return pl.id)
		missed += int(not ids.has("mod_ruin")) + int(not ids.has("mod_tree"))
	_check("a mod's piece tagged bf_ruin or bf_tree still finds a place", missed, 0)


## The models against their boxes.
func _check_boxes() -> void:
	var wrong := []
	for piece in PlanetDef.pieces_of(_planet):
		if piece.id in COVERED:
			var bare := _bare(piece)
			if bare > BARE:
				wrong.append("%s: %.1f m2" % [piece.id, bare])
	_check("the large pieces are as solid as they are drawn", wrong, [])
	# The game lays chests on the tops of boxes this wide: in a mast's leg or in the reel one would stand in the lattice.
	var tops: Array[String] = []
	for piece in PlanetDef.pieces_of(_planet):
		for box: Array in piece.boxes:
			var low: bool = float(box[1]) + float(box[4]) * 0.5 < 2.6
			if low and minf(box[3], box[5]) >= Level.HIGH_SIZE and (piece.id == "bf_mast_3x3"
					or (piece.id == "bf_harvester_3x3" and float(box[0]) > 6.0)):
				tops.append("%s: %s" % [piece.id, box])
	_check("no chest is laid in the mast or the reel", tops, [])


func _is_wall(b: Array) -> bool:
	return (b.size() < 7 or bool(b[6])) and minf(b[3], b[5]) <= WALL_THICK and maxf(b[3], b[5]) >= WALL_LONG \
		and maxf(b[3], b[5]) >= minf(b[3], b[5]) * 1.2 and b[1] - b[4] * 0.5 <= 0.1 and b[1] + b[4] * 0.5 >= WALL_HIGH


## Walls thinner than the enemies' height grid: where one stands in a hero's way it is on the grid, so that a walker does
## not go through it, and what has a door is still walked into.
func _check_walls() -> void:
	var through := []
	var shut := []
	for piece in PlanetDef.pieces_of(_planet):
		if piece.glb == "" or piece.boxes.is_empty():
			continue
		var solid := PieceSolid.of(piece, _scene(piece))
		if solid == null:
			continue
		var faces := solid.shape.get_faces()
		var open := 0
		for b: Array in piece.boxes.filter(_is_wall):
			open += _leaks(solid, faces, b)
		if open > 0:
			through.append("%s: %d" % [piece.id, open])
		if INDOORS.has(piece.id) and not _walked_into(solid, INDOORS[piece.id]):
			shut.append(piece.id)
	_check("no walker goes through a wall", through, [])
	_check("... and every door lets one in", shut, [])


## The half metres along a wall's box where the model keeps a hero from crossing and no cell of the grid stops a walker.
func _leaks(solid: PieceSolid, faces: PackedVector3Array, b: Array) -> int:
	var along := 0 if float(b[3]) >= float(b[5]) else 2
	var across := 2 - along
	var long := float(b[3 + along])
	var thick := float(b[3 + across])
	var near: Array[Vector3] = []  # points of the model in the box, at the height of a body
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var e := faces[f + 1]
		var c := faces[f + 2]
		if minf(a.y, minf(e.y, c.y)) > WALL_BAND.y or maxf(a.y, maxf(e.y, c.y)) < WALL_BAND.x \
				or minf(a[across], minf(e[across], c[across])) > b[across] + thick * 0.5 \
				or maxf(a[across], maxf(e[across], c[across])) < b[across] - thick * 0.5:
			continue
		var steps := clampi(ceili(maxf(a.distance_to(e), a.distance_to(c)) / 0.1), 1, 120)
		for i in steps + 1:
			for j in steps + 1 - i:
				var p := a + (e - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
				if p.y >= WALL_BAND.x and p.y <= WALL_BAND.y and absf(p[across] - b[across]) <= thick * 0.5 + 0.01:
					near.append(p)
	var spots := PackedFloat32Array(near.map(func(p: Vector3) -> float: return p[along]))
	spots.sort()
	var count := solid.columns if along == 0 else solid.rows
	var other := solid.rows if along == 0 else solid.columns
	var open := 0
	for i in count:
		var u := (i + 0.5 - count * 0.5) * Level.HCELL
		var next := spots.bsearch(u)
		if absf(u - b[along]) > long * 0.5 or next == 0 or next == spots.size() or spots[next] - spots[next - 1] >= HERO:
			continue
		var stopped := false
		for j in other:
			var v := (j + 0.5 - other * 0.5) * Level.HCELL
			if absf(v - b[across]) <= thick * 0.5 + 0.001:
				var k := j * solid.columns + i if along == 0 else i * solid.columns + j
				stopped = stopped or solid.tops[k] > EnemyWorld.STEP_UP
		open += int(not stopped)
	return open


## Whether a walker comes from the piece's edge to `to` over the field its path is found on: one metre cells, each as high
## as the highest of its four of the height grid (SwarmNav).
func _walked_into(solid: PieceSolid, to: Vector2) -> bool:
	var wide := solid.columns / 2
	var high := func(c: Vector2i) -> bool:
		for k: int in [0, 1, solid.columns, solid.columns + 1]:
			if solid.tops[c.y * 2 * solid.columns + c.x * 2 + k] > EnemyWorld.STEP_UP:
				return true
		return false
	var goal := Vector2i(floori(to.x + wide * 0.5), floori(to.y + wide * 0.5))
	var seen := {Vector2i.ZERO: true}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		if at == goal:
			return true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + step
			if next.x >= 0 and next.y >= 0 and next.x < wide and next.y < solid.rows / 2 and not seen.has(next) \
					and not high.call(next):
				seen[next] = true
				queue.append(next)
	return false


func _scene(piece: LevelPieceDef) -> PackedScene:
	return load(piece.glb if piece.glb.begins_with("res://") else "res://mods/core/level/barren_fields/" + piece.glb)


## How much of the model of a flat piece is at the height of a body with no box within a metre, square metres.
func _bare(piece: LevelPieceDef) -> float:
	var faces := _faces(piece)
	var solid := piece.boxes.filter(func(b: Array) -> bool: return (b.size() < 7 or bool(b[6])) \
		and b[1] + b[4] * 0.5 > 0.3 and b[1] - b[4] * 0.5 < 1.7)
	var bare := {}
	for t in faces.size() / 3:
		var a := faces[t * 3]
		var b := faces[t * 3 + 1]
		var c := faces[t * 3 + 2]
		if maxf(a.y, maxf(b.y, c.y)) < 0.6 or minf(a.y, minf(b.y, c.y)) > 1.7:
			continue
		var steps := clampi(ceili(maxf(a.distance_to(b), a.distance_to(c)) / 0.25), 1, 100)
		for i in steps + 1:
			for j in steps + 1 - i:
				var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
				var cell := Vector2i(floori(p.x * 4.0), floori(p.z * 4.0))
				if p.y < 0.6 or p.y > 1.7 or bare.has(cell):
					continue
				if not solid.any(func(box: Array) -> bool:
						return Vector2(maxf(absf(p.x - box[0]) - box[3] * 0.5, 0.0),
							maxf(absf(p.z - box[2]) - box[5] * 0.5, 0.0)).length() <= 1.0):
					bare[cell] = true
	return bare.size() / 16.0


## The triangles of a piece's model, in the piece's own space.
func _faces(piece: LevelPieceDef) -> PackedVector3Array:
	var faces := PackedVector3Array()
	if piece.glb != "":
		var root := _scene(piece).instantiate()
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or String(mi.name) == "terrain":
				continue
			var place := mi.transform
			var up := mi.get_parent()
			while up != null and up != root:
				if up is Node3D:
					place = (up as Node3D).transform * place
				up = up.get_parent()
			faces.append_array(place * mi.mesh.get_faces())
		root.free()
	return faces


## What stands wrong on the land: a part of a model with air under its sole, or with its top under the ground.
func _adrift(layout: LevelGenerator.Layout, by_id: Dictionary) -> Array:
	var wrong := []
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var basis := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
		var at: Vector3 = pl.center + Vector3(0.0, pl.lift, 0.0)
		for part: Array in _model(by_id[pl.id]):
			var box: AABB = part[0]
			var air := -INF
			for p: Vector3 in part[1]:
				var w := at + basis * p
				air = maxf(air, w.y - layout.terrain_at(w.x, w.z))
			var over := -INF
			for p: Vector3 in part[2]:
				var w := at + basis * p
				over = maxf(over, w.y - layout.terrain_at(w.x, w.z))
			if air > 0.25 and box.size.y >= 0.25:
				wrong.append("%s at %s: %.2f m of air under it" % [pl.id, Vector2(pl.center.x, pl.center.z), air])
			elif over < 0.02 and box.size.x * box.size.z > 0.2 and box.size.y >= 0.25:
				wrong.append("%s at %s: buried" % [pl.id, Vector2(pl.center.x, pl.center.z)])
	return wrong


## The most the land climbs from one metre to the next, anywhere.
func _steepest(layout: LevelGenerator.Layout) -> float:
	var side := layout.samples()
	var top := 0.0
	for j in side - 1:
		for i in side - 1:
			var y := layout.terrain[j * side + i]
			top = maxf(top, maxf(absf(layout.terrain[j * side + i + 1] - y), absf(layout.terrain[(j + 1) * side + i] - y)))
	return top


## The model of a piece as loose parts (triangles that share corners, and parts whose boxes touch, taken as one), each
## as [its box, points all over its sole, all its corners], in the piece's own space.
func _model(piece: LevelPieceDef) -> Array:
	if _parts.has(piece.id):
		return _parts[piece.id]
	var faces := _faces(piece)
	var key := {}
	var parent: Array[int] = []
	var find := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var ids: Array[int] = []
	for v in faces:
		var k := Vector3i((v * 100.0).round())
		if not key.has(k):
			key[k] = parent.size()
			parent.append(parent.size())
		ids.append(key[k])
	for t in faces.size() / 3:
		var a: int = find.call(ids[t * 3])
		for c in [1, 2]:
			var b: int = find.call(ids[t * 3 + c])
			if a != b:
				parent[b] = a
	var groups := {}  # root -> [box, triangle numbers]
	for t in faces.size() / 3:
		var of: int = find.call(ids[t * 3])
		if not groups.has(of):
			groups[of] = [AABB(faces[t * 3], Vector3.ZERO), [] as Array[int]]
		var g: Array = groups[of]
		for c in 3:
			g[0] = (g[0] as AABB).expand(faces[t * 3 + c])
		(g[1] as Array[int]).append(t)
	var list: Array = groups.values()
	var merged := true
	while merged:
		merged = false
		for i in range(list.size() - 1, -1, -1):
			for j in i:
				if (list[j][0] as AABB).grow(0.08).intersects(list[i][0]):
					list[j][0] = (list[j][0] as AABB).merge(list[i][0])
					(list[j][1] as Array[int]).append_array(list[i][1])
					list.remove_at(i)
					merged = true
					break
	var out := []
	for g: Array in list:
		var low: float = (g[0] as AABB).position.y
		var sole := PackedVector3Array()
		var corners := {}
		for t: int in g[1]:
			var a := faces[t * 3]
			var b := faces[t * 3 + 1]
			var c := faces[t * 3 + 2]
			for v in [a, b, c]:
				corners[Vector3i((v * 100.0).round())] = v
			if maxf(a.y, maxf(b.y, c.y)) <= low + 0.06:
				var steps := clampi(ceili(maxf(a.distance_to(b), a.distance_to(c)) / 0.5), 1, 12)
				for i in steps + 1:
					for j in steps + 1 - i:
						sole.append(a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps))
		if sole.is_empty():
			for v: Vector3 in corners.values():
				if v.y <= low + 0.06:
					sole.append(v)
		out.append([g[0], sole, PackedVector3Array(corners.values())])
	_parts[piece.id] = out
	return out


## The sides of the landing (north, east, south, west) the four far giants stand on, in order.
func _sides(layout: LevelGenerator.Layout) -> Array:
	var sides := []
	for pl: Dictionary in layout.placements:
		if pl.id in GIANTS.slice(1):
			var c: Vector3 = pl.center
			sides.append((1 if c.x > 0.0 else 3) if absf(c.x) > absf(c.z) else (2 if c.z > 0.0 else 0))
	sides.sort()
	return sides


## Chests, terminals, the exchanger, altars, nests and outposts find room among the fields.
func _check_placements() -> void:
	var server := _world.level
	var kinds := {}
	var camps := 0
	for s: int in SEEDS.slice(0, 4):
		var level := Level.new()
		_world.add_child(level)
		level.build(s, false, {"planet": ID})
		_world.level = level
		_world.rng.seed = s
		_world.stages.info.seed = s
		_world.objects.spawn()
		_world.camps.plan()
		for o: Dictionary in _world.objects.list.values():
			kinds[o.kind] = int(kinds.get(o.kind, 0)) + 1
		camps += _world.camps.list.size()
		_world.objects.spawn()
		_world.camps.clear()
		_world.level = server
		level.free()
	_world.stages.info.seed = SEEDS[0]
	_world.objects.spawn()
	_world.camps.plan()
	_check("the terminals, the exchanger, chests and altars were placed",
		["terminal", "exchanger", "chest_small", "altar_blood", "altar_chance", "altar_challenge"].filter(
			func(k: String) -> bool: return not kinds.has(k)), [])
	_check("... and nests and outposts", camps > 0, true)


## The device, on the server: the rows and stores are put down; going slowly, the plough's furrow and cutting from it
## are let be; rushing, shooting into the rows or striking among them wakes a field, and a pack rises.
func _check_sowing() -> void:
	_world.objects.spawn()
	_world.entities.clear(false)
	Hooks.emit("run.started", {"world": _world, "seed": _world.run_seed, "resumed": false})
	var rows := _entities(Sowing.FIELD)
	var stores := _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == Sowing.STORE)
	_check("four sown fields stand, each with its store", [rows.size(), stores.size()], [4, 4])
	var sown: Array = _world.level.layout.notes.bf_sown
	var lying := 0
	for o: Dictionary in stores:
		if Content.map_objects[o.kind].cost == 0.0 and absf(o.pos.y - _world.level.layout.terrain_at(o.pos.x, o.pos.z)) < 0.05:
			lying += 1
	_check("a store is free and lies on the ground", lying, 4)
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	_world.enemies_frozen = true
	var attack := ""
	for id: String in Content.abilities:
		if (Content.abilities[id] as AbilityDef).attack:
			attack = id
			break
	_check("there is an attack to try", attack != "", true)

	var field: Dictionary = sown[0]
	var axis: int = field.axis
	var across := Vector2.ZERO
	across[1 - axis] = 1.0
	var among: Vector2 = field.store + across * 9.0
	var furrow: Vector2 = field.store
	furrow[axis] = lerpf(field.store[axis], field.mouth, 0.5)
	_check("the plough's furrow is bare, the rows beside it are not",
		[Sowing.in_furrow(field, furrow), Sowing.among(field, [], among), Sowing.among(field, [], furrow)], [true, true, false])
	_stay(p, among, 2.5, true, 3.0)
	_check("crawling through the rows wakes nothing", _woke(rows[0]), false)
	_stay(p, furrow, 5.0, false, 3.0)
	_check("running up the furrow wakes nothing", _woke(rows[0]), false)
	_stay(p, among, 5.0, false, 0.3)
	_check("a few quick steps are let pass", _woke(rows[0]), false)
	_stay(p, among, 0.0, false, 2.0)
	var before := _world.enemies.hostile_count()
	_stay(p, among, 5.0, false, 1.0)
	_check("running among the rows wakes them", _woke(rows[0]), true)
	_stay(p, among, 0.0, false, 1.5)
	_check("... and a pack rises out of the furrows", _world.enemies.hostile_count() - before >= 5, true)
	_stay(p, among, 5.0, false, 2.0)
	_check("... once", _world.enemies.hostile_count() - before <= 9, true)

	field = sown[1]
	axis = field.axis
	across = Vector2.ZERO
	across[1 - axis] = 1.0
	furrow = field.store
	furrow[axis] = lerpf(field.store[axis], field.mouth, 0.5)
	_stand(p, furrow, 0.0, false)
	_strike(p, attack, across, -0.1)
	_check("a blow from the furrow cuts the stalks and wakes nothing",
		[_woke(rows[1]), (_world.entities.list[rows[1].id].state.cut as Array).size()], [false, 1])
	var cuts: Array = _world.entities.list[rows[1].id].state.cut
	var cut: Vector3 = cuts[0]
	_check("... where it was struck, the rows are stubble", Sowing.among(field, cuts, Vector2(cut.x, cut.y)), false)

	field = sown[2]
	axis = field.axis
	across = Vector2.ZERO
	across[1 - axis] = 1.0
	var outside: Vector2 = field.store + across * (float(field.half[1 - axis]) + 5.0)
	_stand(p, outside, 0.0, false)
	_strike(p, attack, -across, 0.15)
	_check("a shot over the rows wakes nothing", _woke(rows[2]), false)
	_strike(p, attack, -across, -0.12)
	_check("a shot into them wakes the field", _woke(rows[2]), true)

	field = sown[3]
	axis = field.axis
	across = Vector2.ZERO
	across[1 - axis] = 1.0
	_stand(p, field.store + across * 9.0, 0.0, false)
	_strike(p, attack, across, 0.0)
	_check("a blow among them wakes the field", _woke(rows[3]), true)
	_check("what is sent of a field stays small",
		_entities(Sowing.FIELD).all(func(e: Dictionary) -> bool: return var_to_bytes(e.state).size() < 2000), true)
	_world.enemies_frozen = false


func _entities(def: String) -> Array:
	var out: Array = _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == def)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.state.i) < int(b.state.i))
	return out


func _woke(e: Dictionary) -> bool:
	return float(_world.entities.list[e.id].state.woke) >= 0.0


func _stand(p: Player, at: Vector2, speed: float, crouched: bool) -> void:
	p.position = Vector3(at.x, _world.level.layout.terrain_at(at.x, at.y), at.y)
	p.velocity = Vector3(speed, 0.0, 0.0)
	p.motor.crouching = crouched


## The hero goes on at that spot for `seconds`, as far as the fields can tell.
func _stay(p: Player, at: Vector2, speed: float, crouched: bool, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_stand(p, at, speed, crouched)
		_world.run_time += DT
		_world.entities.step(DT)


func _strike(p: Player, ability: String, toward: Vector2, pitch: float) -> void:
	p.yaw = atan2(-toward.x, -toward.y)
	p.pitch = pitch
	Hooks.emit("ability.used", {"world": _world, "caster": {"kind": "player", "id": p.peer_id}, "ability": ability, "stacks": 1})


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


## Cells (1 m) walked to from the spawn: up by no more than a jump, down by anything.
func _walk(level: Level) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-half + i + 0.5, -half + j + 0.5)
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var up := heights[k] + Reachability.STEP
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1 or heights[n] > up:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector3) -> bool:
	var side := int(level.map_half * 2.0)
	var i := clampi(floori(p.x + level.map_half), 0, side - 1)
	var j := clampi(floori(p.z + level.map_half), 0, side - 1)
	for dj in [0, -1, 1]:
		for di in [0, -1, 1]:
			if seen[clampi(j + dj, 0, side - 1) * side + clampi(i + di, 0, side - 1)] == 1:
				return true
	return false


func _check_client() -> void:
	_world.objects._clear()
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes],
		[true, true])
	_check("its air is the planet's", level.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
	var dressed := 0
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i)
			if material is ShaderMaterial and (material as ShaderMaterial).shader.resource_path.ends_with("barren_fields_thing.gdshader"):
				dressed += 1
	_check("what the settlers made is painted", dressed > 0, true)
	level.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
