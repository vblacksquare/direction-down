class_name PieceSolid
extends RefCounted
## What of a level piece is solid, taken from its model: the props mesh as it is seen, up to the very top, for
## players, shots and the camera; and its tops on the enemies' height grid. Built once per model and shared by
## every place the piece stands in, the same on server and clients.
##
## The grid holds what stands on the piece's boxes (LevelPieceDef.boxes): the model within them and the rock or metal
## that goes on up from there, so that a climber can follow a player to the top of it. What only hangs over them
## (an arch, a lintel) is left out, and enemies walk under it. Nodes called `*_decor` (reeds), `*_leaves` (crowns of
## trees) and `terrain` are not solid.
##
## A model may be drawn one way and be solid another: `<model>.solid.res` next to it, an ArrayMesh in the piece's own
## space, is then what is solid, and the model is only drawn. It keeps how a piece plays (collision, the enemies'
## grid, the places of chests) when its looks are remade. The drawn model has to agree with it where a player meets
## it (tools/tests/tree_solid.gd).
## `<model>.sharp.res` is the same for a model whose edges were softened (tools/soften.sh): the model as it was before.
## Neither counts for a model a mod has put in the place of the game's, unless the mod brings its own.

const NO_TOP := -INF
## What a model's solid of its own is called, after the model's name without its extension.
const OWN := ".solid.res"
## What a softened model was before its edges were taken off.
const SHARP := ".sharp.res"
## The mesh may stick out of its boxes by this much (level_blocks.py, TRIM_REACH), with a margin.
const TRIM := 0.06
## Open air of this height over what the boxes hold, or more, ends it: what is above that hangs over it.
const GAP := 1.0

static var _made: Dictionary = {}  # path of the model -> PieceSolid, or null without a mesh

var shape: ConcavePolygonShape3D
## Highest solid point over each Level.HCELL cell of the unturned footprint (NO_TOP for none), row by row.
var tops := PackedFloat32Array()
## Cell of `tops` -> how high the model goes within the boxes alone, for the cells where it goes on above them.
var in_boxes := {}
var columns := 0
var rows := 0


## The solid of a piece's model; null when it has no model, or no props in it: its boxes are solid then.
static func of(piece: LevelPieceDef, scene: PackedScene) -> PieceSolid:
	if scene == null or piece.boxes.is_empty():
		return null
	if not _made.has(piece.glb):
		var faces := faces_of(piece.glb, scene)
		_made[piece.glb] = null if faces.is_empty() else PieceSolid.new(piece, faces)
	return _made[piece.glb]


## Another set of mods may bring other pieces under the same path.
static func forget() -> void:
	_made.clear()


func _init(piece: LevelPieceDef, faces: PackedVector3Array) -> void:
	shape = ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	columns = roundi(piece.size.x * LevelPieceDef.BLOCK / Level.HCELL)
	rows = roundi(piece.size.y * LevelPieceDef.BLOCK / Level.HCELL)
	_find_tops(piece.boxes, faces)


## Middle of a cell of `tops`, from the piece's origin.
func cell_middle(i: int, j: int) -> Vector2:
	return Vector2((i + 0.5 - columns * 0.5) * Level.HCELL, (j + 0.5 - rows * 0.5) * Level.HCELL)


## The faces that are solid of the model at `glb`: its own solid if it has one (OWN), else the model's.
static func faces_of(glb: String, scene: PackedScene) -> PackedVector3Array:
	for kept: String in [OWN, SHARP]:
		var own := glb.get_basename() + kept
		if ModResourceLoader.in_a_pack(glb) and not ModResourceLoader.in_a_pack(own):
			continue
		if ResourceLoader.exists(own):
			var mesh := load(own) as Mesh
			if mesh:
				return mesh.get_faces()
			push_warning("[level] not a mesh: %s" % own)
	return _faces(scene)


## The faces of the model as it is drawn, without what is never solid.
static func _faces(scene: PackedScene) -> PackedVector3Array:
	var out := PackedVector3Array()
	var root := scene.instantiate()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var node_name := String(mi.name)
		if mi.mesh == null or node_name.ends_with("_decor") or node_name.ends_with("_leaves") or node_name == "terrain":
			continue
		var place := mi.transform
		var up := mi.get_parent()
		while up != null and up != root:
			if up is Node3D:
				place = (up as Node3D).transform * place
			up = up.get_parent()
		out.append_array(place * mi.mesh.get_faces())
	root.free()
	return out


func _find_tops(boxes: Array, faces: PackedVector3Array) -> void:
	tops.resize(columns * rows)
	tops.fill(NO_TOP)
	var limit := tops.duplicate()
	for b: Array in boxes:
		if b.size() > 6 and not bool(b[6]):
			continue  # overhead: not the ground
		var r := _cells(b[0] - b[3] * 0.5, b[0] + b[3] * 0.5, b[2] - b[5] * 0.5, b[2] + b[5] * 0.5)
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				limit[j * columns + i] = maxf(limit[j * columns + i], b[1] + b[4] * 0.5 + TRIM)
	var above := {}  # cell -> the faces over its boxes: Vector2(height, 1 turned up, -1 turned down)
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 0.000001:
			continue  # upright: it has no top
		var r := _cells(minf(a.x, minf(b.x, c.x)), maxf(a.x, maxf(b.x, c.x)),
				minf(a.z, minf(b.z, c.z)), maxf(a.z, maxf(b.z, c.z)))
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				var p := cell_middle(i, j)
				var u := ((p.x - a.x) * (c.z - a.z) - (c.x - a.x) * (p.y - a.z)) / area
				var v := ((b.x - a.x) * (p.y - a.z) - (p.x - a.x) * (b.z - a.z)) / area
				if u < -0.0001 or v < -0.0001 or u + v > 1.0001:
					continue
				var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
				var k := j * columns + i
				if y <= limit[k]:
					tops[k] = maxf(tops[k], y)
				elif limit[k] != NO_TOP:
					if not above.has(k):
						above[k] = []
					above[k].append(Vector2(y, signf(area)))
	for k: int in above:
		if tops[k] != NO_TOP:
			_go_up(k, above[k])
	for k: int in above:
		if tops[k] != NO_TOP:
			_fill_crack(k, above[k])


## Raises a cell's top over what goes on up from it without a break: a face turned down more than GAP above the last
## solid point, with open air under it, hangs there.
func _go_up(k: int, hits: Array) -> void:
	hits.sort()
	var top := tops[k]
	var inside := 0
	for hit: Vector2 in hits:
		if hit.y > 0.0:
			top = hit.x
			inside = maxi(inside - 1, 0)
		else:
			if inside == 0 and hit.x - top > GAP:
				break
			inside += 1
	if top > tops[k]:
		in_boxes[k] = tops[k]
		tops[k] = top


## A slot one cell wide with rock over it, between cells raised higher, is no pit to fall into: the cell is raised to the
## surface of its own stone nearest under them, or the first above. `hits` are sorted (_go_up).
func _fill_crack(k: int, hits: Array) -> void:
	var i := k % columns
	var j := k / columns
	var sides := NO_TOP
	if i > 0 and i < columns - 1:
		sides = maxf(sides, minf(tops[k - 1], tops[k + 1]))
	if j > 0 and j < rows - 1:
		sides = maxf(sides, minf(tops[k - columns], tops[k + columns]))
	if sides <= tops[k] + GAP:
		return
	var filled := tops[k]
	for hit: Vector2 in hits:
		if hit.y > 0.0:
			if hit.x > sides and filled > tops[k] + GAP:
				break
			filled = hit.x
			if filled > sides:
				break
	if filled > tops[k]:
		if not in_boxes.has(k):
			in_boxes[k] = tops[k]
		tops[k] = filled


## The cells whose middles lie in a rectangle (metres from the piece's origin).
func _cells(x0: float, x1: float, z0: float, z1: float) -> Rect2i:
	var from := Vector2i(maxi(ceili(x0 / Level.HCELL + columns * 0.5 - 0.5), 0), maxi(ceili(z0 / Level.HCELL + rows * 0.5 - 0.5), 0))
	var to := Vector2i(mini(floori(x1 / Level.HCELL + columns * 0.5 - 0.5) + 1, columns), mini(floori(z1 / Level.HCELL + rows * 0.5 - 0.5) + 1, rows))
	return Rect2i(from, (to - from).max(Vector2i.ZERO))
