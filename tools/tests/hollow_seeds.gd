extends Node
## What stands in the Hollow, on many seeds, measured on the models themselves: no standing piece has a foot over the
## ground, every column reaches the vault, every hung cluster and great tooth starts in the rock, the far things touch
## it, the four things seen from the landing stand in sight, every hall is walked to, no gallery is shut to less
## than 8 m and the landing and the boss's site stay flat. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hollow_seeds.gd

const Plan := preload("res://mods/core/hollow_plan.gd")
const Hollow := preload("res://tools/tests/hollow.gd")

const SEEDS := 48
## Metres a foot may hang over the ground, and a root may stop short of the vault.
const AIR := 1.0
const SHORT := 0.3
const ROOT_AIR := 1.2
## The cells a model is measured by, metres.
const CELL := 0.5
## Square metres a level of floor that enemies walk and a model stands over, at most.
const UNSEEN := 8.0

var _frames := 0
var _failed := 0
var _shapes := {}
## Piece id -> for every cell of its footprint that the model stands over, [middle, [[height, up or down], ...]].
var _columns := {}
var _unseen := 0.0
var _fans := 0
## Check -> [times it failed, the worst, its seed].
var _faults := {}


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	var walker := Hollow.new()
	for s in SEEDS:
		_check_seed(s, walker)
	walker.free()
	for what: String in ["a foot over the ground", "a column short of the vault", "a hung cluster clear of the vault",
			"a great tooth clear of the vault", "a far thing in mid-air", "a landmark out of sight",
			"a giant missing or twice", "a hall or the boss's site shut off", "a gallery under 8 m", "the landing or the boss's site not flat",
			"a loose thing under the ground",
			"a root fan hidden in the rock"]:
		var fault: Array = _faults.get(what, [0, 0.0, 0])
		if fault[0] == 0:
			print("[test] ok: not %s on %d seeds" % [what, SEEDS])
		else:
			_failed += 1
			print("[test] FAILED: %s, %d times, worst %.2f on seed %d" % [what, fault[0], fault[1], fault[2]])
	print("[test] %.1f root fans on the walls of a level" % (float(_fans) / SEEDS))
	var unseen := _unseen / SEEDS
	if unseen <= UNSEEN:
		print("[test] ok: %.1f m2 of a level's floor under models the enemies do not know of" % unseen)
	else:
		_failed += 1
		print("[test] FAILED: %.1f m2 of a level's floor under models the enemies do not know of" % unseen)
	print("[test] hollow_seeds: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _fault(what: String, value: float, seed_of: int) -> void:
	var fault: Array = _faults.get(what, [0, -INF, 0])
	fault[0] += 1
	if value > fault[1]:
		fault[1] = value
		fault[2] = seed_of
	_faults[what] = fault


## Every point of the model at `path`.
func _points(path: String) -> PackedVector3Array:
	if _shapes.has(path):
		return _shapes[path]
	var out := PackedVector3Array()
	var root: Node = (load(path) as PackedScene).instantiate()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var at: Transform3D = item[1]
		if node is Node3D:
			at = at * (node as Node3D).transform
		if node is MeshInstance3D:
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				for v: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					out.append(at * v)
		for child in node.get_children():
			stack.append([child, at])
	root.free()
	_shapes[path] = out
	return out


## The lowest (`side` -1) or highest (1) point of the model in every cell of its footprint.
func _ends(path: String, side: float) -> Array:
	var key := "%s %d" % [path, int(side)]
	if not _shapes.has(key):
		var ends := {}
		for v in _points(path):
			var k := Vector2i(floori(v.x / CELL), floori(v.z / CELL))
			if not ends.has(k) or (v.y - (ends[k] as Vector3).y) * side > 0.0:
				ends[k] = v
		_shapes[key] = ends.values()
	return _shapes[key]


func _check_seed(s: int, walker: Node) -> void:
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": "hollow"})
	var layout := level.layout
	var plan := Plan.draw(s)
	var models := {}
	for piece: LevelPieceDef in Content.level_pieces.values():
		models[piece.id] = piece.glb
	var giants := {}
	var mouth: Vector2 = level.spawn_rect.get_center()
	var eye := Vector3(mouth.x, level.height_at(mouth.x, mouth.y) + 4.0, mouth.y)
	for pl: Dictionary in layout.placements:
		var id := String(pl.id)
		if not id.begins_with("hw_") or pl.kind != "piece":
			continue
		var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * PI * 0.5), Vector3(pl.center.x, pl.lift, pl.center.z))
		if id.begins_with("hw_g_"):
			giants[id] = int(giants.get(id, 0)) + 1
		if id.begins_with("hw_hang") or id == "hw_g_crown":
			var clear := 0.0
			for v: Vector3 in _ends(models[id], 1.0):
				if v.y >= 1.0:
					var p := place * v
					clear = maxf(clear, layout.vault_at(p.x, p.z) - p.y)
			if clear > ROOT_AIR:
				_fault("a hung cluster clear of the vault", clear, s)
			continue
		var piece: LevelPieceDef = Content.level_pieces[pl.id]
		if piece.boxes.is_empty() and s % 6 == 0:
			_check_loose(layout, piece, pl, place, s)
		if piece.has_tag(LevelPieceDef.TAG_DRAPE):
			continue
		var top := 0.0
		var air := 0.0
		for v: Vector3 in _ends(models[id], -1.0):
			if v.y <= 0.1:
				var p := place * v
				air = maxf(air, p.y - layout.terrain_at(p.x, p.z))
		if air > AIR:
			_fault("a foot over the ground", air, s)
		if id.begins_with("hw_pillar"):
			for v: Vector3 in _ends(models[id], 1.0):
				top = maxf(top, v.y)
			var short: float = layout.vault_at(pl.center.x, pl.center.z) - (float(pl.lift) + top)
			if short > SHORT:
				_fault("a column short of the vault", short, s)
		if id in ["hw_g_root", "hw_g_descent", "hw_g_colossus", "hw_g_keystone"]:
			for v: Vector3 in _ends(models[id], 1.0):
				top = maxf(top, v.y)
			if not _in_sight(layout, eye, pl.center, float(pl.lift), top):
				_fault("a landmark out of sight", eye.distance_to(pl.center), s)
	if giants.size() != 9 or not giants.values().all(func(n: int) -> bool: return n == 1):
		_fault("a giant missing or twice", giants.size(), s)
	for model: Dictionary in layout.models:
		if String(model.path).ends_with("chains.glb"):
			continue
		var place: Transform3D = model.transform
		var verts := _points(model.path)
		var nearest := INF
		for i in range(0, verts.size(), 3):
			var p := place * verts[i]
			nearest = minf(nearest, minf(p.y - layout.terrain_at(p.x, p.z), layout.vault_at(p.x, p.z) - p.y))
		if nearest > SHORT:
			_fault("a far thing in mid-air", nearest, s)
		if String(model.path).ends_with("rootfan.glb"):
			var shown := 0
			for v: Vector3 in verts:
				var p := place * v
				shown += int(p.y > layout.terrain_at(p.x, p.z) and p.y < layout.vault_at(p.x, p.z))
			_fans += 1
			if shown < verts.size() * 0.25:
				_fault("a root fan hidden in the rock", float(shown) / verts.size(), s)
	_check_teeth(level, s)
	var walked: PackedByteArray = walker._walk(level, mouth)
	var shut := 0
	for id: String in plan.halls:
		shut += int(not walker._reached(level, walked, (plan.halls[id] as Plan.Hall).at, 8))
	shut += int(not walker._reached(level, walked, level.target_rect.get_center(), 1))
	if shut > 0:
		_fault("a hall or the boss's site shut off", shut, s)
	_check_galleries(level, plan, s)
	for spot: Vector2 in [mouth, level.target_rect.get_center()]:
		var low := INF
		var high := -INF
		for dz in range(-14, 15):
			for dx in range(-14, 15):
				if dx * dx + dz * dz <= 196:
					var h := level.height_at(spot.x + dx, spot.y + dz)
					low = minf(low, h)
					high = maxf(high, h)
		if high - low >= 0.3:
			_fault("the landing or the boss's site not flat", high - low, s)
	_check_grid(level)
	level.free()


## A thing that stops nobody is seen: some of it stands clear of the ground, as the level lays it.
func _check_loose(layout: LevelGenerator.Layout, piece: LevelPieceDef, pl: Dictionary, place: Transform3D,
		s: int) -> void:
	var node := (load(piece.glb) as PackedScene).instantiate() as Node3D
	node.transform = place
	if piece.has_tag(LevelPieceDef.TAG_DRAPE):
		LevelDrape.drape(node, layout)
	var high := -INF
	for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
		var at := (mi as Node3D).transform
		var up := mi.get_parent() as Node3D
		while up != null:
			at = up.transform * at
			if up == node:
				break
			up = up.get_parent() as Node3D
		for v: Vector3 in (mi as MeshInstance3D).mesh.get_faces():
			var p := at * v
			high = maxf(high, p.y - layout.terrain_at(p.x, p.z))
	node.free()
	if high < 0.05:
		_fault("a loose thing under the ground", -high, s)


## Where a body of an enemy is, a metre over the floor, no model of a solid piece stands that the grid does not
## hold: they would walk into what a player cannot.
func _check_grid(level: Level) -> void:
	var layout := level.layout
	var cells := {}
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece" or not pl.props:
			continue
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if piece == null or piece.boxes.is_empty():
			continue
		var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * PI * 0.5), Vector3(pl.center.x, pl.lift, pl.center.z))
		for column: Array in _columns_of(level, piece):
			var at := place * Vector3((column[0] as Vector2).x, 0.0, (column[0] as Vector2).y)
			var floor_y := layout.terrain_at(at.x, at.z)
			if level.height_at(at.x, at.z) - floor_y >= 0.5 or layout.vault_at(at.x, at.z) - floor_y <= 2.0:
				continue
			var turns := 0
			for hit: Vector2 in column[1]:
				if hit.x > floor_y + 1.0 - float(pl.lift):
					turns += int(hit.y)
			if turns != 0:
				cells[Vector2i(floori(at.x / CELL), floori(at.z / CELL))] = true
	_unseen += cells.size() * CELL * CELL


func _columns_of(level: Level, piece: LevelPieceDef) -> Array:
	if not _columns.has(piece.id):
		var faces := PieceSolid._faces(level._scene_of(piece))
		var solid := PieceSolid.of(piece, level._scene_of(piece))
		var hits := {}
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var b := faces[f + 1]
			var c := faces[f + 2]
			var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
			if absf(area) < 0.000001:
				continue
			for j in range(maxi(ceili(minf(a.z, minf(b.z, c.z)) / CELL + solid.rows * 0.5 - 0.5), 0),
					mini(floori(maxf(a.z, maxf(b.z, c.z)) / CELL + solid.rows * 0.5 - 0.5) + 1, solid.rows)):
				for i in range(maxi(ceili(minf(a.x, minf(b.x, c.x)) / CELL + solid.columns * 0.5 - 0.5), 0),
						mini(floori(maxf(a.x, maxf(b.x, c.x)) / CELL + solid.columns * 0.5 - 0.5) + 1, solid.columns)):
					var p := solid.cell_middle(i, j)
					var u := ((p.x - a.x) * (c.z - a.z) - (c.x - a.x) * (p.y - a.z)) / area
					var v := ((b.x - a.x) * (p.y - a.z) - (p.x - a.x) * (b.z - a.z)) / area
					if u >= -0.0001 and v >= -0.0001 and u + v <= 1.0001:
						hits.get_or_add(p, []).append(Vector2(a.y + u * (b.y - a.y) + v * (c.y - a.y), signf(area)))
		var out: Array = []
		for p: Vector2 in hits:
			out.append([p, hits[p]])
		_columns[piece.id] = out
	return _columns[piece.id]


func _in_sight(layout: LevelGenerator.Layout, eye: Vector3, center: Vector3, lift: float, high: float) -> bool:
	for share: float in [0.3, 0.55, 0.8, 0.95]:
		var goal := Vector3(center.x, lift + high * share, center.z)
		var length := eye.distance_to(goal)
		var clear := true
		var step := 1.0
		while step < length - 5.0 and clear:
			var p := eye.lerp(goal, step / length)
			clear = p.y >= layout.terrain_at(p.x, p.z) and p.y <= layout.vault_at(p.x, p.z)
			step += 1.0
		if clear:
			return true
	return false


func _check_teeth(level: Level, s: int) -> void:
	var fang: MapObjectDef = Content.map_objects["hw_fang"]
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 7 + 1
	var roots := _ends("res://mods/core/level/hollow/hw_fang.glb", 1.0)
	for i in 30:
		var spot: Variant = fang.placement.call(level, rng)
		if spot == null:
			continue
		var clear := 0.0
		for v: Vector3 in roots:
			if v.y >= 1.0:
				# Its model hangs from 6 m over the spot.
				var p: Vector3 = spot + Vector3(v.x, 6.0 + v.y, v.z)
				clear = maxf(clear, level.layout.vault_at(p.x, p.z) - p.y)
		if clear > ROOT_AIR:
			_fault("a great tooth clear of the vault", clear, s)


## Across every gallery, every 4 m of it outside the halls: what stands there leaves 8 m clear side by side, where the
## ground itself does.
func _check_galleries(level: Level, plan: RefCounted, s: int) -> void:
	var layout := level.layout
	for c: RefCounted in plan.ways:
		var span: Vector2 = c.b - c.a
		var way := span.normalized()
		var side := way.orthogonal()
		var run := 2.0
		while run < span.length():
			var mid: Vector2 = c.a + way * run
			run += 4.0
			if plan.halls.values().any(func(h: RefCounted) -> bool: return mid.distance_to(h.at) < h.r):
				continue
			var best := [0.0, 0.0]
			for pieces in 2:
				var clear := 0.0
				var off := -float(c.r) - 3.0
				while off <= float(c.r) + 3.0:
					var p := mid + side * off
					var floor_here := layout.terrain_at(p.x, p.y)
					var walk := layout.vault_at(p.x, p.y) - floor_here >= 3.0 \
						and absf(floor_here - layout.terrain_at(mid.x, mid.y)) < 2.5
					if walk and pieces == 1:
						walk = not layout.boxes.any(func(b: Array) -> bool:
							return absf(p.x - b[0]) < b[3] * 0.5 and absf(p.y - b[2]) < b[5] * 0.5 \
								and b[1] + b[4] * 0.5 > floor_here + 0.6 and b[1] - b[4] * 0.5 < floor_here + 3.0)
					clear = clear + 0.5 if walk else 0.0
					best[pieces] = maxf(best[pieces], clear)
					off += 0.5
			if best[1] < 8.0 and best[1] < best[0] - 0.9:
				_fault("a gallery under 8 m", 8.0 - float(best[1]), s)
