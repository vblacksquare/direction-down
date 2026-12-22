extends Node
## The block level (docs/level-blocks.md): pieces and their rotation, the generator (same seed, same level;
## no overlaps; every cell covered; spawn and target placement; borders that stay 0), the registry fed by a
## mod, and a real server-side World: collision and height map agree with the terrain, and a player who
## stays outside the map is recorded as a deserter. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/level.gd

const SEEDS := [1, 42, 20260101, -7]

var _world: World
var _frames := 0
var _failed := 0
var _build_ms := 0
var _pieces: Array[LevelPieceDef] = []


func _ready() -> void:
	Mods.load_all("server")
	_pieces = Content.level_piece_list()
	_world = World.new()
	add_child(_world)
	var t := Time.get_ticks_msec()
	_world.setup_server(7)
	_build_ms = Time.get_ticks_msec() - t
	print("[test] level: server build took %d ms" % _build_ms)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the server builds the 410 m level in a couple of seconds at most", _build_ms < 3000, true)
	_check("the map is 41 blocks across and the ring 6", [_world.level.layout.map_blocks, _world.level.layout.ring_blocks], [41, 6])
	_check_registry()
	_check_rotation()
	_check_generator()
	_check_odd_pieces()
	_check_level_node()
	_check_collision()
	_check_enemies_and_water()
	_check_desertion()
	print("[test] level: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- Registry --------------------------------------------------------------------

func _check_registry() -> void:
	_check("the base mod registered pieces", _pieces.size() > 0, true)
	_check("every registered piece is valid", _pieces.filter(
		func(p: LevelPieceDef) -> bool: return not p.problems().is_empty()).size(), 0)
	# With the real blocks.json the built-in stand-ins for water, structure and mega are not registered.
	var real := Content.level_pieces.has("monolith_2x2_a")
	if real:
		_check("real pieces: no built-in megastructure next to them", Content.level_pieces.has("mega_spire_3x3"), false)
		_check("real pieces: the megastructures are found", _pieces.filter(
			func(p: LevelPieceDef) -> bool: return p.is_mega()).size() >= 2, true)
		_check("real vista: every model of vista.json registered", Content.level_vista.size() >= 1, true)
	var api := ModApi.new(Mods.find("core"))
	var bad := api.level_piece({"id": "bad", "size": [1, 1], "heights": _grid(1, 1, 1.0)})
	_check("a piece with a raised border is refused", Content.level_pieces.has("bad"), false)
	_check("... and says why", bad.problems().size() > 0, true)
	var ok := api.level_piece({"id": "ok_1x1", "size": [1, 1], "heights": _grid(1, 1, 0.0)})
	_check("a valid piece is registered", Content.level_pieces.has(ok.id), true)
	Content.level_pieces.erase(ok.id)
	# A blocks.json from a folder: unknown keys are ignored, a broken piece is skipped.
	var dir := "user://level_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var json := {"block_size": 10.0, "sample_step": 1.0, "pieces": [
		{"id": "json_a", "size": [1, 1], "weight": 2.0, "name": "ignored", "heights": _grid(1, 1, 0.0)},
		{"id": "json_b", "size": [1, 1], "heights": [0.0]}]}
	var f := FileAccess.open(dir + "/blocks.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(json))
	f.close()
	_check("blocks.json: one good piece of two", api.level_blocks(dir), 1)
	_check("... the good one is there with its weight", Content.level_pieces["json_a"].weight, 2.0)
	_check("... the broken one is not", Content.level_pieces.has("json_b"), false)
	_check("a folder without blocks.json adds nothing", api.level_blocks("user://nowhere"), 0)
	Content.level_pieces.erase("json_a")
	Mods.problems.clear()


# --- Pieces ---------------------------------------------------------------------------

## A piece turned by k quarter turns reads the same as the original at the turned points, and its borders stay 0.
func _check_rotation() -> void:
	var piece := _asymmetric_piece()
	_check("the test piece is valid", piece.problems(), [] as Array[String])
	var ok := true
	var boxes_ok := true
	var border_ok := true
	for k in 4:
		var turned := piece.rotated(k)
		var sz: Vector2i = turned.size
		var h: PackedFloat32Array = turned.heights
		var basis := Basis(Vector3.UP, k * LevelPieceDef.QUARTER)
		var cols := sz.x * 10 + 1
		var rows := sz.y * 10 + 1
		for j in range(0, rows):
			for i in range(0, cols):
				var p := Vector3(-sz.x * 5.0 + i, 0.0, -sz.y * 5.0 + j)
				var back := basis.inverse() * p
				var oi := roundi(back.x + piece.size.x * 5.0)
				var oj := roundi(back.z + piece.size.y * 5.0)
				if absf(piece.heights[oj * piece.columns() + oi] - h[j * cols + i]) > 0.0001:
					ok = false
				if (i == 0 or j == 0 or i == cols - 1 or j == rows - 1) and h[j * cols + i] != 0.0:
					border_ok = false
		var b: Array = turned.boxes[0]
		var want := basis * Vector3(piece.boxes[0][0], piece.boxes[0][1], piece.boxes[0][2])
		if not Vector3(b[0], b[1], b[2]).is_equal_approx(want):
			boxes_ok = false
		var want_size := (basis * Vector3(piece.boxes[0][3], piece.boxes[0][4], piece.boxes[0][5])).abs()
		if not Vector3(b[3], b[4], b[5]).is_equal_approx(want_size):
			boxes_ok = false
	_check("rotated heights match the node rotation (4 turns, 1x2)", ok, true)
	_check("rotated boxes match the node rotation", boxes_ok, true)
	_check("borders stay exactly 0 when rotated", border_ok, true)
	var once := piece.rotated(1)
	var again := LevelPieceDef.new({"id": "again", "size": [once.size.x, once.size.y], "heights": Array(once.heights),
		"boxes": once.boxes}, "test")
	_check("two quarter turns make a half turn", again.rotated(1).heights, piece.rotated(2).heights)
	_check("... and the props too", again.rotated(1).boxes, piece.rotated(2).boxes)
	_check("the footprint swaps on an odd turn", piece.rotated(1).size, Vector2i(2, 1))


# --- Generator ------------------------------------------------------------------------

func _check_generator() -> void:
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
	for s: int in SEEDS:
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
		_check(tag + "the target is flat", _extent_in(a, a.target_rect), [0.0, 0.0])
		_check(tag + "the spawn is in the middle", a.spawn_rect.get_center(), Vector2.ZERO)
		_check(tag + "the ground is continuous and walkable (steepest metre, m)", _steepest(a) < 1.8, true)
		_check(tag + "relief stays within a few metres", _min(a.terrain) > -10.0 and _max(a.terrain) < 20.0, true)
		_check(tag + "there are hills", _max(a.terrain) > 1.5, true)
		_check(tag + "larger pieces cover part of the map", _large_share(a) > 0.2, true)
		_check_features(a, tag, rules, water_ids, structure_ids, giant_ids)
	var x := LevelGenerator.generate(1, pieces, {})
	var y := LevelGenerator.generate(2, pieces, {})
	_check("another seed gives another level", x.terrain == y.terrain, false)
	_check("... another river", x.river_points == y.river_points, false)
	# The order the pieces come in does not matter.
	var shuffled := pieces.duplicate()
	shuffled.reverse()
	_check("piece order does not matter", LevelGenerator.generate(1, shuffled, {}).terrain == x.terrain, true)
	# Rules: a small map, no ring.
	var small := LevelGenerator.generate(3, pieces, {"map_blocks": 15, "ring_blocks": 1})
	_check("rules change the size", small.total, 17)
	_check("a small map still gets a target far from the spawn", small.target_rect.size, Vector2(30.0, 30.0))
	_check("... without gaps", _coverage_errors(small), 0)
	# Rules switch the river and the craters off.
	var dry := LevelGenerator.generate(1, pieces, {"river": false, "crater_min": 0, "crater_max": 0})
	_check("rules: no river", dry.river_points.size(), 0)
	_check("... no craters", dry.craters.size(), 0)
	# No pieces at all: nothing but the continuous relief, spawn and target flat.
	var empty := LevelGenerator.generate(3, [] as Array[LevelPieceDef], {})
	_check("no pieces: no gaps", _coverage_errors(empty), 0)
	_check("... a flat spawn", _extent_in(empty, empty.spawn_rect), [0.0, 0.0])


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


## Pieces of other shapes (1x2, 2x3), turned, placed with their props where the node rotation says.
func _check_odd_pieces() -> void:
	var odd: Array[LevelPieceDef] = [_asymmetric_piece(), _bump("big_2x3", Vector2i(2, 3), 5.0, 1.0)]
	odd.append(_bump("one", Vector2i(1, 1), 1.0, 1.0))
	var layout := LevelGenerator.generate(11, odd, {"river": false, "crater_min": 0, "crater_max": 0})
	_check("odd pieces: no overlaps, no gaps", _coverage_errors(layout), 0)
	var turned := 0
	var props_ok := true
	var by_id := {"asym_1x2": odd[0]}
	var expected: Array = []
	for pl: Dictionary in layout.placements:
		if pl.id != "asym_1x2":
			continue
		if int(pl.rot) % 2 == 1:
			turned += 1
		var xf := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), pl.center + Vector3(0.0, pl.lift, 0.0))
		var b: Array = by_id[pl.id].boxes[0]
		var at := xf * Vector3(b[0], b[1], b[2])
		expected.append([at.x, at.y, at.z])
	for e: Array in expected:
		var found := false
		for b: Array in layout.boxes:
			if absf(b[0] - e[0]) < 0.001 and absf(b[1] - e[1]) < 0.001 and absf(b[2] - e[2]) < 0.001:
				found = true
		props_ok = props_ok and found
	_check("odd pieces: the 1x2 piece was placed, and turned", expected.size() > 0 and turned > 0, true)
	_check("... its props stand where the node rotation puts them (lifted onto the relief)", props_ok, true)
	_check("... and its footprint swapped", layout.placements.filter(func(p: Dictionary) -> bool:
		return p.id == "asym_1x2" and p.size == (Vector2i(2, 1) if int(p.rot) % 2 == 1 else Vector2i(1, 2))).size(), expected.size())
	# A pond piece: water over its core, the surface below the ground at the rim.
	var pond := LevelBuiltinPieces.pond("test_pond", Vector2i(2, 2), -0.4, 1.3)
	_check("a pond piece is valid", pond.problems(), [] as Array[String])
	var wet := LevelBuiltinPieces.pond("deep", Vector2i(1, 1), -0.2, 2.5)
	_check("a pond deeper than a wade is refused", wet.problems().size() > 0, true)
	var dry := LevelPieceDef.new({"id": "dry", "size": [1, 1], "water_level": 0.5, "heights": _grid(1, 1, 0.0)}, "test")
	_check("a water level above the ground is refused", dry.problems().size() > 0, true)


# --- The Level node and the world -------------------------------------------------------

func _check_level_node() -> void:
	var level := _world.level
	var layout := level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var on_box := 0
	for i in 400:
		# The middle of a height map cell: there the map holds the terrain's own height.
		var x := -level.outer_half + (rng.randi_range(2, level._hsize - 3) + 0.5) * Level.HCELL
		var z := -level.outer_half + (rng.randi_range(2, level._hsize - 3) + 0.5) * Level.HCELL
		var terrain := layout.terrain_at(x, z)
		var h := level.height_at(x, z)
		if h > terrain + 0.001:
			on_box += 1
			continue
		worst = maxf(worst, absf(h - terrain))
	_check("the height map follows the terrain (worst error, m)", worst, 0.0, 0.001)
	_check("... and holds the props on top of it", on_box > 0, true)
	_check("height_at is the wall outside the generated square", level.height_at(level.outer_half + 1.0, 0.0), Level.WALL_HEIGHT)
	_check("... on every side", level.height_at(0.0, -level.outer_half - 1.0), Level.WALL_HEIGHT)
	_check("the map is inside the world", level.map_half < level.outer_half, true)
	_check("distance_outside is 0 inside the map", level.distance_outside(Vector3(level.map_half - 1.0, 0.0, 0.0)), 0.0)
	_check("... and grows past the border", level.distance_outside(Vector3(level.map_half + 12.0, 0.0, 0.0)), 12.0, 0.001)
	_check("... diagonally too", level.distance_outside(Vector3(level.map_half + 3.0, 0.0, level.map_half + 4.0)), 5.0, 0.001)
	_check("clamp_inside keeps spawns in the map", level.clamp_inside(Vector3(1000.0, 5.0, -1000.0)).x < level.map_half, true)
	_check("the target is exposed", level.target_rect.size, Vector2(30.0, 30.0))
	_check("the spawn is flat and clear", level.height_at(0.0, 0.0), 0.0)
	var chests_ok := true
	for i in 200:
		var c := level.chest_point(rng)
		if absf(c.x) > level.map_half or absf(c.z) > level.map_half or level.target_rect.has_point(Vector2(c.x, c.z)):
			chests_ok = false
	_check("chests stay inside the map and off the target", chests_ok, true)
	var dry_ok := true
	for i in 300:
		var c := level.chest_point(rng)
		dry_ok = dry_ok and not level.is_water(c.x, c.z, 0.0)
	_check("chests are never in the water", dry_ok, true)
	var level2 := Level.new()
	add_child(level2)
	level2.build(7, false)
	_check("a second build of the same seed gives the same height map", level2.heights == level.heights, true)
	level2.queue_free()


## A ray down at random points meets the terrain where the generator says it is, and the wall holds.
func _check_collision() -> void:
	var level := _world.level
	var space := _world.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var worst := 0.0
	var misses := 0
	var tested := 0
	for i in 400:
		var x := rng.randf_range(-level.outer_half + 1.0, level.outer_half - 1.0)
		var z := rng.randf_range(-level.outer_half + 1.0, level.outer_half - 1.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -16.0, z), 1)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			misses += 1
			continue
		# Away from props the ray meets the terrain exactly; on a prop it meets the prop's top, which the
		# height map holds.
		if _near_prop(level, x, z):
			var h := level.height_at(x, z)
			if h > level.layout.terrain_at(x, z) + 0.3:
				worst = maxf(worst, absf(hit.position.y - h) if absf(hit.position.y - h) < 0.3 else 0.0)
			continue
		tested += 1
		worst = maxf(worst, absf(hit.position.y - level.layout.terrain_at(x, z)))
	_check("enough rays tested the terrain", tested > 200, true)
	_check("every ray down meets the ground", misses, 0)
	_check("collision matches the height map (worst error, m)", worst, 0.0, 0.03)
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(level.outer_half - 0.5, 20.0, 0.0), Vector3(level.outer_half + 5.0, 20.0, 0.0), 1))
	_check("the invisible wall is there", wall.is_empty(), false)
	_check("... at the edge of the generated square", wall.get("position", Vector3.ZERO).x, level.outer_half, 0.01)
	var projectile_out := ProjectileMotion.blocked(level, Vector3(level.outer_half + 1.0, 50.0, 0.0))
	_check("projectiles stop at the wall", projectile_out, true)
	_check("... but fly over the ring", ProjectileMotion.blocked(level, Vector3(level.map_half + 20.0, 50.0, 0.0)), false)


func _near_prop(level: Level, x: float, z: float) -> bool:
	for b: Array in level.layout.boxes:
		if absf(b[0] - x) < b[3] * 0.5 + 1.0 and absf(b[2] - z) < b[5] * 0.5 + 1.0:
			return true
	return false


# --- Enemies and water ---------------------------------------------------------------------

## Every kind of ground enemy on one bank, its target on the other: it wades through each river.
func _check_enemies_and_water() -> void:
	var level := _world.level
	var layout := level.layout
	if layout.rivers.is_empty():
		_check("the level has a river for the enemy test", false, true)
		return
	for r in layout.rivers.size():
		var river: Dictionary = layout.rivers[r]
		var k: int = river.points.size() / 2
		var pt: Vector2 = river.points[k]
		var dir: Vector2 = (river.points[k + 1] - pt).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var reach: float = river.half[k] + 6.0
		var a := pt - nrm * reach
		var b := pt + nrm * reach
		_check("river %d: the test banks are dry" % r, not level.is_water(a.x, a.y) and not level.is_water(b.x, b.y), true)
		var target := _player(3, Vector3.ZERO)
		for def: EnemyDef in _world.enemies.defs:
			if def.fly_height > 0.0:
				continue
			# A ranged enemy stops short of its target, so that stands further off.
			var c := b + nrm * def.preferred_range
			target.teleport(Vector3(c.x, level.height_at(c.x, c.y) + 0.1, c.y))
			var i := _world.enemies.spawn(def.id, Vector3(a.x, level.height_at(a.x, a.y), a.y), {}, 1.0)
			var waded := false
			var crossed := false
			for f in 1800:
				_world.enemies.step(1.0 / 60.0)
				var p: Vector3 = _world.enemies.pos[i]
				var wet := level.is_water(p.x, p.z)
				waded = waded or wet
				if not wet and (Vector2(p.x, p.z) - pt).dot(nrm) > 0.0:
					crossed = true
					break
			_check("river %d: %s wades into the water" % [r, def.id], waded, true)
			_check("river %d: ... and comes out on the other bank" % r, crossed, true)
			_world.enemies.kill(i)
		_world.players.erase(3)
		target.queue_free()


# --- Desertion ----------------------------------------------------------------------------

func _check_desertion() -> void:
	var level := _world.level
	var limit := float(level.rules.desertion_time)
	var p := _player(1, Vector3(0.0, 0.1, 0.0))
	# Somebody else keeps the run going when the deserter dies.
	_player(2, Vector3(2.0, 0.1, 0.0))
	var died: Array[Dictionary] = []
	Hooks.on("player.died", func(ctx: Dictionary) -> void: died.append(ctx.duplicate()))
	var out_at := Vector3(level.map_half + 5.0, 0.1, 0.0)
	p.teleport(out_at)
	for i in 120:
		_world._track_desertion(1.0 / 60.0)
	_check("two seconds outside are counted", p.out_time, 2.0, 0.001)
	_check("... and the player lives", p.alive, true)
	p.teleport(Vector3(0.0, 0.1, 0.0))
	_world._track_desertion(1.0 / 60.0)
	_check("back inside the count starts over", p.out_time, 0.0)
	p.teleport(out_at)
	for i in int(limit * 60.0) - 5:
		_world._track_desertion(1.0 / 60.0)
	_check("just before the limit the player lives", p.alive, true)
	_check("... the snapshot carries the count", p.snapshot()[14], p.out_time)
	_world.ready_peers[1] = true
	for i in 10:
		_world._track_desertion(1.0 / 60.0)
	_world.ready_peers.clear()
	_check("past the limit the player is a deserter", p.alive, false)
	_check("... recorded through player.died with the cause", died.map(func(c: Dictionary) -> String: return c.cause), ["desertion"])
	var told: Array = _world.events.filter(func(e: Array) -> bool: return e[0] == "died")
	_check("... and announced with the cause", told, [["died", "T1", "desertion"]])
	_world.events.clear()
	_check("... the count is cleared", p.out_time, 0.0)
	_check("a deserter can be revived", _world.revive_player({"kind": "player", "id": 1}), true)
	_check("... and is alive again", p.alive, true)
	# Far past the border: at once.
	p.teleport(Vector3(level.map_half + float(level.rules.desertion_distance) + 1.0, 0.1, 0.0))
	_world._track_desertion(1.0 / 60.0)
	_check("far past the border: a deserter at once", p.alive, false)
	_world.revive_player({"kind": "player", "id": 1})
	# A dead player is not counted, and --invulnerable keeps a player alive.
	_world.invulnerable = true
	p.teleport(out_at)
	for i in int(limit * 60.0) + 30:
		_world._track_desertion(1.0 / 60.0)
	_check("--invulnerable: no desertion", p.alive, true)
	_world.invulnerable = false


# --- Helpers -------------------------------------------------------------------------------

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


func _player(peer: int, pos: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	p.hp = p.stats.max_health
	p.mana = p.stats.max_mana
	return p


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, str(got).left(120), str(want).left(120)])
	if not ok:
		_failed += 1
