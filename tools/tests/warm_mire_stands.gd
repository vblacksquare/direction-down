extends Node
## The land of the Warm Mire over many seeds: no light flies inside the ground, nothing hangs over it (neither a solid
## box nor a part of a model that stands on the ground), the landing has its four landmarks, and no giant stands twice.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/warm_mire_stands.gd

const TIME_LIMIT := 900.0
const ID := "warm_mire"
const Land := preload("res://mods/core/warm_mire_land.gd")
const Lights := preload("res://mods/core/warm_mire_lights.gd")
const SEEDS := [0, 1, 2, 4, 5, 8, 11, 15, 18, 25, 29, 47, 88, 131, 256, 700, 1234, 4096, 9001, 31337, 314159, 1000000,
	123456789, 27]
## A light keeps at least this far above the ground and the water, metres.
const LIGHT_CLEAR := 0.5
## What stands on the ground may be this far over it or over the water, metres: the water lies 0.35 below the flat bog,
## and a footing may start a little above the piece's own zero.
const HANG := 0.8
## A box or a part of a model is meant to stand on the ground when it begins no higher than this in its piece.
const FOOT := 0.3
## A landmark of the landing stands within this far of it.
const LANDMARK_REACH := 80.0

var _frames := 0
var _failed := 0
## {piece id: the lowest point of every separate part of its model that stands on the ground}.
var _feet := {}


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var by_id := {}
	for piece in PlanetDef.pieces_of(Content.planets[ID]):
		by_id[piece.id] = piece
	for s: int in SEEDS:
		_check_seed(s, by_id)
	print("[test] warm_mire_stands: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_seed(s: int, by_id: Dictionary) -> void:
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var tag := "seed %d: " % s
	_check_lights(tag, level)
	_check_standing(tag, level, by_id)
	_check_landmarks(tag, level)
	_check_giants(tag, level)
	level.free()


func _check_lights(tag: String, level: Level) -> void:
	var worst := INF
	var at := Vector3.ZERO
	for trail: Dictionary in level.layout.get_meta("mire").trails:
		var path := Lights.way(level, trail.path)
		var d := 0.0
		var length := Lights.length_of(path)
		while d <= length:
			var p := Lights.along(path, d)
			var clear := p.y - maxf(level.layout.terrain_at(p.x, p.z), Land.LEVEL)
			if clear < worst:
				worst = clear
				at = p
			d += 0.5
	_check(tag + "the lights fly over the ground (lowest %.1f m at %s)" % [worst, at.snappedf(1.0)],
		worst >= LIGHT_CLEAR, true)


func _check_standing(tag: String, level: Level, by_id: Dictionary) -> void:
	var layout := level.layout
	var box_worst := [0.0, "", Vector3.ZERO]
	var model_worst := [0.0, "", Vector3.ZERO]
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not pl.props or not by_id.has(pl.id) \
				or maxf(absf(pl.center.x), absf(pl.center.z)) > level.map_half:
			continue
		var piece: LevelPieceDef = by_id[pl.id]
		var centre: Vector3 = pl.center + Vector3(0.0, pl.lift, 0.0)
		for b: Array in piece.rotated_boxes(pl.rot):
			var foot := float(b[1]) - float(b[4]) * 0.5
			if foot > FOOT:
				continue
			# Under the middle of the box and near its corners.
			var gap := -INF
			for o: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
				var x := centre.x + float(b[0]) + o.x * float(b[3]) * 0.4
				var z := centre.z + float(b[2]) + o.y * float(b[5]) * 0.4
				gap = maxf(gap, centre.y + foot - maxf(layout.terrain_at(x, z), Land.LEVEL))
			if gap > box_worst[0]:
				box_worst = [gap, pl.id, centre]
		var basis := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
		for v: Vector3 in _feet_of(piece):
			var w: Vector3 = basis * v + centre
			var gap := w.y - maxf(layout.terrain_at(w.x, w.z), Land.LEVEL)
			if gap > model_worst[0]:
				model_worst = [gap, pl.id, w]
	_check(tag + "no solid box hangs (worst %.1f m, %s at %s)" % [box_worst[0], box_worst[1],
		(box_worst[2] as Vector3).snappedf(1.0)], box_worst[0] <= HANG, true)
	_check(tag + "no part of a model hangs (worst %.1f m, %s at %s)" % [model_worst[0], model_worst[1],
		(model_worst[2] as Vector3).snappedf(1.0)], model_worst[0] <= HANG, true)


## Four great things round the landing, one on each side, no two alike.
func _check_landmarks(tag: String, level: Level) -> void:
	var sides := {}
	for pl: Dictionary in level.layout.placements:
		if pl.kind != "piece" or not str(pl.id) in Land.LANDMARKS:
			continue
		var c := Vector2(pl.center.x, pl.center.z)
		if c.length() > LANDMARK_REACH:
			continue
		var side := posmod(roundi(c.angle() / (PI * 0.5)), 4)
		sides[side] = pl.id
	var kinds := {}
	for side: int in sides:
		kinds[sides[side]] = true
	_check(tag + "a different landmark on each side of the landing %s" % [sides], [sides.size(), kinds.size()], [4, 4])


func _check_giants(tag: String, level: Level) -> void:
	var seen := {}
	var twice: Array[String] = []
	for pl: Dictionary in level.layout.placements:
		var id := str(pl.get("id", ""))
		if pl.kind != "piece" or not (id.begins_with("wm_giant_") or id.begins_with("wm_snag_great")):
			continue
		var family := "snag" if id.begins_with("wm_snag_great") else id
		if seen.has(family):
			twice.append(id)
		seen[family] = true
	_check(tag + "no giant stands twice", twice, [] as Array[String])


func _feet_of(piece: LevelPieceDef) -> PackedVector3Array:
	if _feet.has(piece.id):
		return _feet[piece.id]
	var out := PackedVector3Array()
	var probe := Level.new()
	var scene: PackedScene = probe._scene_of(piece)
	probe.free()
	if scene:
		var node := scene.instantiate() as Node3D
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if String(m.name) == "terrain":
				continue
			var t := m.transform
			var up := m.get_parent()
			while up != node and up != null:
				t = (up as Node3D).transform * t
				up = up.get_parent()
			for surface in m.mesh.get_surface_count():
				_add_feet(out, m.mesh.surface_get_arrays(surface), t)
		node.free()
	_feet[piece.id] = out
	return out


## The lowest point of each separate part of a mesh (vertices joined by triangles) that stands on the ground.
func _add_feet(out: PackedVector3Array, arrays: Array, t: Transform3D) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := index.size() if not index.is_empty() else vertices.size()
	var ids := {}
	var root := PackedInt32Array()
	var point := PackedVector3Array()
	var find := func(k: int) -> int:
		while root[k] != k:
			root[k] = root[root[k]]
			k = root[k]
		return k
	var corners := PackedInt32Array()
	for i in count:
		var v := vertices[index[i] if not index.is_empty() else i]
		var key := Vector3i((v * 100.0).round())
		if not ids.has(key):
			ids[key] = root.size()
			root.append(root.size())
			point.append(t * v)
		corners.append(ids[key])
		if i % 3 != 0:
			var a: int = find.call(corners[i - i % 3])
			var b: int = find.call(corners[i])
			if a != b:
				root[b] = a
	var low := {}
	for k in root.size():
		var r: int = find.call(k)
		if not low.has(r) or point[k].y < point[low[r]].y:
			low[r] = k
	for r: int in low:
		if point[low[r]].y < FOOT:
			out.append(point[low[r]])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok    ", what)
	else:
		_failed += 1
		print("  FAIL  %s: got %s, want %s" % [what, got, want])
