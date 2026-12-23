class_name PieceSolid
extends RefCounted
## What of a level piece is solid, taken from its model: the props mesh as it is seen, up to the very top, for
## players, shots and the camera; and its tops on the enemies' height grid. Built once per model and shared by
## every place the piece stands in, the same on server and clients.
##
## The grid only holds what stands in the piece's boxes (LevelPieceDef.boxes): enemies walk under the
## parts higher up. Nodes called `*_decor` (reeds) and `terrain` are not solid.

const NO_TOP := -INF
## The mesh may stick out of its boxes by this much (level_blocks.py, TRIM_REACH), with a margin.
const TRIM := 0.06

static var _made: Dictionary = {}  # path of the model -> PieceSolid, or null without a mesh

var shape: ConcavePolygonShape3D
## Highest solid point over each Level.HCELL cell of the unturned footprint (NO_TOP for none), row by row.
var tops := PackedFloat32Array()
var columns := 0
var rows := 0


## The solid of a piece's model; null when it has no model, or no props in it: its boxes are solid then.
static func of(piece: LevelPieceDef, scene: PackedScene) -> PieceSolid:
	if scene == null or piece.boxes.is_empty():
		return null
	if not _made.has(piece.glb):
		var faces := _faces(scene)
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


static func _faces(scene: PackedScene) -> PackedVector3Array:
	var out := PackedVector3Array()
	var root := scene.instantiate()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or String(mi.name).ends_with("_decor") or String(mi.name) == "terrain":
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


## The cells whose middles lie in a rectangle (metres from the piece's origin).
func _cells(x0: float, x1: float, z0: float, z1: float) -> Rect2i:
	var from := Vector2i(maxi(ceili(x0 / Level.HCELL + columns * 0.5 - 0.5), 0), maxi(ceili(z0 / Level.HCELL + rows * 0.5 - 0.5), 0))
	var to := Vector2i(mini(floori(x1 / Level.HCELL + columns * 0.5 - 0.5) + 1, columns), mini(floori(z1 / Level.HCELL + rows * 0.5 - 0.5) + 1, rows))
	return Rect2i(from, (to - from).max(Vector2i.ZERO))
