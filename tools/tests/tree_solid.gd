extends Node
## The pieces that are solid as they were before their trees were remade (<model>.solid.res): the wood that is drawn
## has to agree with that solid at every height, as it is climbed, flown by, shot at and seen past. No wall is seen far
## behind where it stops the hero, no wood stands far in front of it, and no chest or other object of the map lies in
## wood that is only drawn.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/tree_solid.gd

const TIME_LIMIT := 900.0
## How many pieces have a solid of their own. A piece whose model is made solid again comes off this number.
const OWN := 80
## From how high over a piece's ground its surfaces are compared (below it the ground hides them), and how far apart
## the samples of a surface are, metres.
const LOW := 0.5
const STEP := 0.3
## A hero cannot tell a smaller difference than this between what is seen and what stops them.
const APART := 0.75
## How much of a piece's samples at those heights may disagree: a share of them, and for a small piece this many.
const SHARE := 0.08
const FEW := 16
## Planets with such pieces and chests, and the seeds looked at.
const PLANETS: Array[String] = ["", "great_roots", "warm_mire", "barren_fields", "ashen_coast", "native_city"]
const SEEDS: Array[int] = [1, 2, 3, 4, 5, 7, 8, 11]
const CHESTS := 300
## A chest's middle over its foot, and how near drawn wood may come to it where no solid is as near.
const CHEST_MIDDLE := 0.55
const CHEST_ROOM := 0.3
## How much further off the solid has to be for a place to count as lying in drawn wood alone.
const CHEST_APART := 0.45
## A place is caged if so many of the ways out of it meet drawn wood within CAGE metres, and so many fewer the solid.
const CAGE := 2.2
const CAGE_RAYS := 16
const CAGE_CLOSED := 13
const CAGE_MORE := 5
## Places of the pieces (each counted once) that may lie in drawn wood.
const IN_WOOD := 2

const SOLID := 1 << 10
const DRAWN := 1 << 11

var _failed := 0
## Path of a model -> [where it stands, the body of its solid, that of what is drawn, their faces].
var _bodies := {}


func _ready() -> void:
	Mods.load_all("server")
	_run()


func _run() -> void:
	var pieces := {}
	var planets: Array = [null]
	planets.append_array(Content.planets.values())
	for planet in planets:
		for piece: LevelPieceDef in PlanetDef.pieces_of(planet):
			if piece.glb != "" and ResourceLoader.exists(piece.glb.get_basename() + PieceSolid.OWN):
				pieces[piece.glb] = piece
	_check("pieces with a solid of their own", pieces.size(), OWN)
	for glb: String in pieces:
		_bodies[glb] = _stand(pieces[glb], _bodies.size())
	await get_tree().physics_frame
	await get_tree().physics_frame
	var worst: Array[Array] = []
	for glb: String in pieces:
		var piece: LevelPieceDef = pieces[glb]
		var found := _compare(_bodies[glb], piece)
		for side: Array in [["through", "no wood stands far out of its solid"], ["wall", "no solid stands far out of its wood"]]:
			var apart: int = found[side[0]][0]
			var allowed := maxi(FEW, int(int(found[side[0]][1]) * SHARE))
			worst.append([float(apart) / allowed, "%s %s" % [piece.id, side[0]]])
			_check("%s: %s (%d of %d samples, %d allowed)" % [piece.id, side[1], apart, found[side[0]][1], allowed],
				apart <= allowed, true)
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("[test] tree_solid: nearest the limit %s" % [worst.slice(0, 6).map(func(w: Array) -> String: return "%s %.2f" % [w[1], w[0]])])
	await _check_places(pieces)
	print("[test] tree_solid: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _stand(piece: LevelPieceDef, n: int) -> Array:
	var scene: PackedScene = ModFiles.scene(piece.glb)
	var at := Vector3((n % 10) * 200.0, 1000.0, (n / 10) * 200.0)
	var out: Array = [at]
	var faces: Array[PackedVector3Array] = [PieceSolid.faces_of(piece.glb, scene), PieceSolid._faces(scene)]
	for layer: int in [SOLID, DRAWN]:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces[0 if layer == SOLID else 1])
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		body.position = at
		add_child(body)
		out.append(body)
	out.append_array(faces)
	return out


func _ground(piece: LevelPieceDef, x: float, z: float) -> float:
	var cols := piece.size.x * 10 + 1
	var i := clampi(roundi(x + piece.size.x * 5.0), 0, cols - 1)
	var j := clampi(roundi(z + piece.size.y * 5.0), 0, piece.size.y * 10)
	return piece.heights[j * cols + i]


## {metre column -> faces over it}.
func _columns(faces: PackedVector3Array) -> Dictionary:
	var cells := {}
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
			for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
				cells.get_or_add(Vector2i(x, z), PackedInt32Array()).append(f)
	return cells


## Whether `p` is within the closed parts of a model, by the faces over it: the ones it leaves by, less the ones it
## enters by (parts run into each other, so their count alone would not do).
func _inside(faces: PackedVector3Array, cells: Dictionary, p: Vector3) -> bool:
	var x := p.x + 0.00137
	var z := p.z + 0.00071
	var winding := 0
	for f: int in cells.get(Vector2i(floori(x), floori(z)), PackedInt32Array()):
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
			winding += 1 if area > 0.0 else -1
	return winding > 0


## Samples of the faces from LOW up, one to a cube of STEP metres.
func _samples(piece: LevelPieceDef, faces: PackedVector3Array) -> Array[Vector3]:
	var seen := {}
	var out: Array[Vector3] = []
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		var n := maxi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP), 1)
		for i in n + 1:
			for j in n + 1 - i:
				var p := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
				var over := p.y - _ground(piece, p.x, p.z)
				if over < LOW:
					continue
				var key := Vector3i((p / STEP).round())
				if not seen.has(key):
					seen[key] = true
					out.append(p)
	return out


## Where the drawn wood and the solid of a piece part: {samples of each, through, wall}.
func _compare(bodies: Array, piece: LevelPieceDef) -> Dictionary:
	var at: Vector3 = bodies[0]
	var solid: PackedVector3Array = bodies[3]
	var drawn: PackedVector3Array = bodies[4]
	var found := {}
	for side: Array in [["through", drawn, solid, SOLID], ["wall", solid, drawn, DRAWN]]:
		var other: PackedVector3Array = side[2]
		var cells := _columns(other)
		var samples := _samples(piece, side[1])
		var apart := 0
		for p in samples:
			if not _near(at + p, APART, side[3]) and not _inside(other, cells, p):
				apart += 1
		found[side[0]] = [apart, samples.size()]
	return found


func _near(at: Vector3, radius: float, layer: int) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = layer
	return not get_viewport().find_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Why a place lies in wood that is only drawn, "" if it does not: the wood is at it, over it, or all round it.
func _buried(at: Vector3, bodies: Array) -> String:
	if _near(at, CHEST_ROOM, DRAWN) and not _near(at, CHEST_ROOM + CHEST_APART, SOLID):
		return "wood at it"
	var drawn := 0
	var solid := 0
	for turn in CAGE_RAYS:
		var to := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / CAGE_RAYS) * CAGE
		drawn += int(_hit(at, to, DRAWN))
		solid += int(_hit(at, to, SOLID))
	if drawn >= CAGE_CLOSED and drawn - solid >= CAGE_MORE:
		return "wood all round it: %d of %d ways drawn, %d solid" % [drawn, CAGE_RAYS, solid]
	return ""


func _hit(from: Vector3, to: Vector3, layer: int) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, layer)
	return not get_viewport().find_world_3d().direct_space_state.intersect_ray(query).is_empty()


## The chest places and map objects of many levels against the drawn wood of the pieces they stand by.
func _check_places(pieces: Dictionary) -> void:
	var by_id := {}
	for glb: String in pieces:
		by_id[pieces[glb].id] = pieces[glb]
	var looked := 0
	var buried: Array[String] = []
	var said := {}
	for planet: String in PLANETS:
		for s: int in SEEDS:
			Net.args["start-planet"] = planet
			var world := World.new()
			add_child(world)
			world.setup_server(s)
			world.set_physics_process(false)
			world.set_process(false)
			var points: Array = world.objects.list.values().map(func(o: Dictionary) -> Vector3: return o.pos)
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			for i in CHESTS:
				points.append(world.level.chest_point(rng, 0.35 if i % 2 else 1.0))
			var stood: Array = []
			for pl: Dictionary in world.level.layout.placements:
				if pl.kind == "piece" and pl.props and by_id.has(pl.id):
					var piece: LevelPieceDef = by_id[pl.id]
					var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), pl.center + Vector3(0.0, pl.lift, 0.0))
					stood.append([place.affine_inverse(), piece, maxi(piece.size.x, piece.size.y) * LevelPieceDef.BLOCK * 0.5 + 6.0, place.origin])
			world.free()
			for p: Vector3 in points:
				for piece_at: Array in stood:
					if Vector2(p.x - piece_at[3].x, p.z - piece_at[3].z).length() > float(piece_at[2]) * 1.5:
						continue
					looked += 1
					var piece: LevelPieceDef = piece_at[1]
					var bodies: Array = _bodies[piece.glb]
					var local: Vector3 = (piece_at[0] as Transform3D) * p + Vector3(0.0, CHEST_MIDDLE, 0.0) + (bodies[0] as Vector3)
					var why := _buried(local, bodies)
					var spot := "%s %s" % [piece.id, ((piece_at[0] as Transform3D) * p).snappedf(0.5)]
					if why != "" and not said.has(spot):
						said[spot] = true
						buried.append("%s seed %d %s in %s %s (%s)" % [planet, s, p.snappedf(0.1), piece.id,
							((piece_at[0] as Transform3D) * p).snappedf(0.1), why])
	_check("places were looked at (%d)" % looked, looked > 500, true)
	print("[test] tree_solid: %d places of %d looked at in wood that is only drawn\n  %s" % [buried.size(), looked, "\n  ".join(buried.slice(0, 20))])
	_check("chests and objects in wood that is only drawn (%d)" % buried.size(), buried.size() <= IN_WOOD, true)


func _check(label: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("FAIL %s: got %s, want %s" % [label, got, want])
