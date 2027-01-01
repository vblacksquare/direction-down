extends Node
## The boxes of the Warm Mire's giants, vista pieces and new scenes against their models, and the chest points of many
## seeds against the real meshes. Collision is the model (or the solid it keeps, <model>.solid.res; what is drawn
## against that is tree_solid.gd's), but the enemies' height grid and the chest places know only
## what stands on the boxes: a part that sticks out of them is walked into, and a chest can land inside it.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warm_mire_boxes.gd

const TIME_LIMIT := 900.0
const ID := "warm_mire"
const SEEDS := [0, 1, 2, 3, 4, 5, 8, 11, 15, 18, 25, 29, 47, 88, 131, 256, 700, 1234, 4096, 9001, 31337, 314159, 1000000,
	123456789, 27]
## Scenes that came with the giants and the vista pieces.
const NEW_SCENES := ["fallen", "jetty", "court", "hand", "cairn", "shrine", "boat", "stilts", "column"]
## The heights of a model over its own ground that a walker runs into.
const KNEE := 0.6
const HEAD := 1.7
## At those heights a model may stick this far out of its boxes, metres.
const REACH := 0.6
const CHESTS := 400
## A fallen trunk is wider than its boxes: nothing is to be put down inside it either.
const LOG := "wm_log_"
## Chest points inside any model at all, over all seeds: the older pieces had about one in eighty before.
const INSIDE_SHARE := 0.015

var _frames := 0
var _failed := 0
## {piece id: [faces of its model, {metre cell: faces over it}]}.
var _grids := {}


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var by_id := {}
	for piece in PlanetDef.pieces_of(Content.planets[ID]):
		by_id[piece.id] = piece
	_check_pieces(by_id)
	var total := 0
	var inside := 0
	var new_inside := {}
	for s: int in SEEDS:
		var got := _check_chests(s, by_id, new_inside)
		total += got.x
		inside += got.y
	_check("no chest point lies inside a giant, a vista piece, a new scene or a fallen log (%s)" % [new_inside], new_inside.is_empty(), true)
	_check("chest points inside any model (%d of %d)" % [inside, total], inside <= total * INSIDE_SHARE, true)
	print("[test] warm_mire_boxes: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _new(id: String) -> bool:
	return id.begins_with("wm_giant_") or id.begins_with("wm_vista_") or id.trim_prefix("wm_scene_") in NEW_SCENES


func _check_pieces(by_id: Dictionary) -> void:
	var level := Level.new()
	add_child(level)
	var ids := by_id.keys().filter(_new)
	ids.sort()
	_check("the new pieces are there", ids.size() >= 15, true)
	for id: String in ids:
		var piece: LevelPieceDef = by_id[id]
		var faces: PackedVector3Array = _grid(piece, level)[0]
		var cols := piece.size.x * 10 + 1
		var far := 0.0
		var at := Vector3.ZERO
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var b := faces[f + 1]
			var c := faces[f + 2]
			var n := maxi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.25), 1)
			for i in n + 1:
				for j in n + 1 - i:
					var q := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
					var gi := clampi(roundi(q.x + piece.size.x * 5.0), 0, cols - 1)
					var gj := clampi(roundi(q.z + piece.size.y * 5.0), 0, piece.size.y * 10)
					var over := q.y - piece.heights[gj * cols + gi]
					if over < KNEE or over > HEAD:
						continue
					var best := INF
					for box: Array in piece.boxes:
						best = minf(best, Vector2(maxf(absf(q.x - box[0]) - box[3] * 0.5, 0.0),
							maxf(absf(q.z - box[2]) - box[5] * 0.5, 0.0)).length())
					if best > far:
						far = best
						at = q
		_check("%s stays within its boxes (%.1f m out at %s)" % [id, far, at.snappedf(0.1)], far <= REACH, true)
	level.free()


## The chest points of a seed: [how many, how many of them inside a model].
func _check_chests(s: int, by_id: Dictionary, new_inside: Dictionary) -> Vector2i:
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var solids := {} # 20 m cell -> [[into the piece's own space, its grid, id]]
	for pl: Dictionary in level.layout.placements:
		if pl.kind != "piece" or not pl.props or not by_id.has(pl.id):
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		if piece.boxes.is_empty():
			continue
		var at: Vector3 = pl.center + Vector3(0.0, pl.lift, 0.0)
		var into := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), at).affine_inverse()
		var solid := [into, _grid(piece, level), pl.id]
		var half := _span(piece)
		for x in range(floori((at.x - half) / 20.0), floori((at.x + half) / 20.0) + 1):
			for z in range(floori((at.z - half) / 20.0), floori((at.z + half) / 20.0) + 1):
				solids.get_or_add(Vector2i(x, z), []).append(solid)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var found := 0
	for i in CHESTS:
		var p := level.chest_point(rng)
		var middle := Vector3(p.x, maxf(p.y, level.layout.terrain_at(p.x, p.z)) + 0.5, p.z)
		for solid: Array in solids.get(Vector2i(floori(p.x / 20.0), floori(p.z / 20.0)), []):
			if _inside(solid[1], (solid[0] as Transform3D) * middle):
				found += 1
				if _new(solid[2]) or String(solid[2]).begins_with(LOG):
					new_inside[solid[2]] = int(new_inside.get(solid[2], 0)) + 1
				break
	level.free()
	return Vector2i(CHESTS, found)


## How far from its middle a piece's model may reach: branches stick out over the footprint.
func _span(piece: LevelPieceDef) -> float:
	return maxi(piece.size.x, piece.size.y) * LevelPieceDef.BLOCK * 0.5 + 6.0


func _grid(piece: LevelPieceDef, level: Level) -> Array:
	if not _grids.has(piece.id):
		var scene: PackedScene = level._scene_of(piece)
		var faces := PackedVector3Array() if scene == null else PieceSolid.faces_of(piece.glb, scene)
		var cells := {}
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var b := faces[f + 1]
			var c := faces[f + 2]
			for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
				for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
					cells.get_or_add(Vector2i(x, z), []).append(f)
		_grids[piece.id] = [faces, cells]
	return _grids[piece.id]


## Whether a point of the piece's own space is inside its model: an odd number of its faces over it.
func _inside(grid: Array, p: Vector3) -> bool:
	var faces: PackedVector3Array = grid[0]
	var x := p.x + 0.00137
	var z := p.z + 0.00071
	var over := 0
	for f: int in (grid[1] as Dictionary).get(Vector2i(floori(x), floori(z)), []):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 0.000001:
			continue
		var u := ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area
		var v := ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area
		if u < 0.0 or v < 0.0 or u + v > 1.0:
			continue
		if a.y + u * (b.y - a.y) + v * (c.y - a.y) > p.y:
			over += 1
	return over % 2 == 1


func _check(label: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("FAIL %s: got %s, want %s" % [label, got, want])
