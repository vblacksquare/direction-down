extends "res://tools/tests/lib/level_test.gd"
## The block level's pieces (docs/level-blocks.md): the registry fed by a mod, rotation, odd shapes, and the
## generator with other rules. Exits with code 1 if a check fails.


func _ready() -> void:
	_load_pieces()
	_check_registry()
	_check_rotation()
	_check_generator_rules()
	_check_odd_pieces()
	_finish("level_pieces")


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
	# Per process, so that parallel runs do not share it.
	var dir := "user://level_test_%d" % OS.get_process_id()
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
	DirAccess.remove_absolute(dir + "/blocks.json")
	DirAccess.remove_absolute(dir)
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

## Another seed, another piece order, other rules.
func _check_generator_rules() -> void:
	var pieces := _pieces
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
		# Props that lost the ground under them are gone (LevelTerrain._settle).
		if not pl.props:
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
		return p.id == "asym_1x2" and p.props and p.size == (Vector2i(2, 1) if int(p.rot) % 2 == 1 else Vector2i(1, 2))).size(), expected.size())
	# A pond piece: water over its core, the surface below the ground at the rim.
	var pond := LevelBuiltinPieces.pond("test_pond", Vector2i(2, 2), -0.4, 1.3)
	_check("a pond piece is valid", pond.problems(), [] as Array[String])
	var wet := LevelBuiltinPieces.pond("deep", Vector2i(1, 1), -0.2, 2.5)
	_check("a pond deeper than a wade is refused", wet.problems().size() > 0, true)
	var dry := LevelPieceDef.new({"id": "dry", "size": [1, 1], "water_level": 0.5, "heights": _grid(1, 1, 0.0)}, "test")
	_check("a water level above the ground is refused", dry.problems().size() > 0, true)
