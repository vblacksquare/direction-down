extends Node
## Test: rocks and structures are solid as they are drawn: to their very top, and no farther than their stone.
## Rays at every model of the level, the hero running at a spire and a rock, and spears thrown high at a
## tower and under an arch. Usage:
## godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/solid_pieces.gd

const DT := 1.0 / 60.0
const ALONE := Vector3(0.0, 400.0, 0.0)  # high over the level: nothing else is in the way

var _world: World
var _failed := 0
var _body: Node3D


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)
	_run()


func _run() -> void:
	await _settle()
	var hollow: Array[String] = []
	var crooked: Array[String] = []
	var checked := 0
	for piece in Content.level_piece_list():
		if piece.boxes.is_empty() or piece.glb == "":
			continue
		checked += 1
		var solid := PieceSolid.of(piece, ModFiles.scene(piece.glb))
		if solid == null:
			hollow.append(piece.id)
			continue
		await _stand(solid)
		var faces := solid.shape.get_faces()
		var peak := faces[0]
		var low := faces[0]
		for v in faces:
			peak = v if v.y > peak.y else peak
			low = v if v.y < low.y else low
		# From above at the highest point: met there, not metres lower.
		var middle := Vector3(peak.x * 0.999, 0.0, peak.z * 0.999)
		var hit := _ray(ALONE + middle + Vector3(0.0, peak.y + 5.0, 0.0), ALONE + middle + Vector3(0.0, low.y - 1.0, 0.0))
		var met := false
		for d: Vector2 in [Vector2.ZERO, Vector2(0.03, 0.0), Vector2(-0.03, 0.0), Vector2(0.0, 0.03), Vector2(0.0, -0.03),
				Vector2(0.03, 0.03), Vector2(0.03, -0.03), Vector2(-0.03, 0.03), Vector2(-0.03, -0.03)]:
			var side := Vector3(d.x, 0.0, d.y)
			hit = _ray(ALONE + middle + side + Vector3(0.0, peak.y + 5.0, 0.0), ALONE + middle + side + Vector3(0.0, low.y - 1.0, 0.0))
			met = met or (not hit.is_empty() and hit.position.y - ALONE.y > peak.y - 1.0)
		if not met:
			hollow.append(piece.id)
		# What enemies walk on is what is seen: a ray from just above each cell's top meets it.
		for k in solid.tops.size():
			if solid.tops[k] == PieceSolid.NO_TOP:
				continue
			var c := solid.cell_middle(k % solid.columns, k / solid.columns)
			var at := ALONE + Vector3(c.x, solid.tops[k], c.y)
			# A ray right on an edge between two triangles may slip through: try beside it as well.
			var stone := false
			for d: float in [0.0, 0.004, -0.004]:
				var side := Vector3(d, 0.0, d * 0.7)
				stone = stone or not _ray(at + side + Vector3(0.0, 0.05, 0.0), at + side - Vector3(0.0, 0.05, 0.0)).is_empty()
			if not stone:
				crooked.append(piece.id)
				break
	_check("pieces with a model checked", checked > 40, true)
	_check("solid to the very top (not: %s)" % [hollow], hollow.size(), 0)
	_check("the enemies' map lies on the stone (not: %s)" % [crooked], crooked.size(), 0)
	if _body:
		_body.free()
	_check_softened()
	_check_level()
	await _check_spear()
	print("[test] solid_pieces: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A model with softened edges is as large as what it is solid as (its .sharp.res is not left from another model), and
## one that a mod has put in its place is solid as the mod drew it.
func _check_softened() -> void:
	var off: Array[String] = []
	var checked := 0
	var planets: Array = [null]
	planets.append_array(Content.planets.values())
	var seen: Dictionary = {}
	for planet in planets:
		for piece: LevelPieceDef in PlanetDef.pieces_of(planet):
			if piece.glb == "" or seen.has(piece.glb) or not ResourceLoader.exists(piece.glb.get_basename() + PieceSolid.SHARP):
				continue
			seen[piece.glb] = true
			checked += 1
			var scene := ModFiles.scene(piece.glb)
			var drawn := _box(PieceSolid._faces(scene))
			var solid := _box(PieceSolid.faces_of(piece.glb, scene))
			# A boulder's foot goes down into the ground (soft_edges.py), nothing comes out anywhere else.
			var room := solid.grow(0.2).expand(solid.position - Vector3(0.0, 0.45, 0.0))
			if not room.encloses(drawn) or not drawn.grow(0.6).encloses(solid):
				off.append(piece.id)
			if checked == 1:
				ModResourceLoader._packed[piece.glb] = true
				_check("a mod's own model is solid as it is drawn", PieceSolid.faces_of(piece.glb, scene) == PieceSolid._faces(scene), true)
				ModResourceLoader._packed.erase(piece.glb)
				_check("... and the game's as it was when sharp", PieceSolid.faces_of(piece.glb, scene) == PieceSolid._faces(scene), false)
	_check("softened models were looked at (%d)" % checked, checked > 300, true)
	_check("softened models fit what they are solid as (not: %s)" % [off], off.size(), 0)


static func _box(faces: PackedVector3Array) -> AABB:
	var out := AABB(faces[0], Vector3.ZERO)
	for v in faces:
		out = out.expand(v)
	return out


## In the level itself: where a turned piece's cell says stone, a ray down meets stone at that height.
func _check_level() -> void:
	var by_id := {}
	for p in Content.level_piece_list():
		by_id[p.id] = p
	var tested := 0
	var off := 0
	for pl: Dictionary in _world.level.layout.placements:
		# Bare ground is the generator's own piece where a planet has none.
		if pl.kind != "piece" or not pl.props or not by_id.has(pl.id) or by_id[pl.id].boxes.is_empty():
			continue
		for b: Array in by_id[pl.id].rotated_boxes(pl.rot):
			var x: float = (floorf((pl.center.x + b[0]) / Level.HCELL) + 0.5) * Level.HCELL
			var z: float = (floorf((pl.center.z + b[2]) / Level.HCELL) + 0.5) * Level.HCELL
			var h := _world.level.height_at(x, z)
			tested += 1
			if _ray(Vector3(x, h + 0.05, z), Vector3(x, h - 0.05, z)).is_empty():
				off += 1
	_check("props in the level lie where the height map has them (%d tested)" % tested, off, 0)


func _check_spear() -> void:
	var p := Player.new()
	p.setup(_world, 1, "P1", false, false)
	_world.add_child(p)
	_world.players[1] = p
	_world.set_character(p, "navij")
	var spire := _piece("mega_spire_3x3_a")
	await _stand(PieceSolid.of(spire, ModFiles.scene(spire.glb)))
	# At a height the boxes never reached.
	var stuck := _throw(p, ALONE + Vector3(0.0, 30.0, 20.0))
	_check("a spear thrown high at a spire sticks in it", stuck.y > ALONE.y + 25.0 and absf(stuck.z) < 8.0, true)
	p.teleport(ALONE + Vector3(0.0, 30.0, 20.0))
	p.motor = PlayerMotor.new_state()
	for i in 90:
		p.velocity = Vector3(0.0, 0.0, -14.0)
		p.move_and_slide()
	_check("... and the hero does not fly through it", p.position.z > 0.5, true)
	# Under an arch the height map is solid from its top down, the air is not.
	_body.free()
	var level := _world.level
	var heights := level.heights.duplicate()
	for k in range(-6, 7):
		for ahead in range(8, 14):
			var cell := Vector2i(floori((k * Level.HCELL + level.outer_half) / Level.HCELL),
					floori((level.outer_half - ahead * Level.HCELL) / Level.HCELL))
			level.heights[cell.y * level._hsize + cell.x] = 7.0
	stuck = _throw(p, Vector3(0.0, 0.05, 0.0))
	_check("a spear thrown under an arch flies on", stuck.z < -7.5, true)
	level.heights = heights


## Where the spear thrown from there comes to rest.
func _throw(p: Player, from: Vector3) -> Vector3:
	p.teleport(from)
	p.reset_status()
	p.recompute_stats()
	var at := from
	_world.thrown.launch(p, "spear_throw", "spear", func(_b: Dictionary, _d: Vector3) -> Dictionary: return {})
	var flight: ThrownWeapons.Flight = _world.thrown.flights[1][0]
	while _world.thrown.flights.has(1):
		_world.thrown.step(DT)
		at = flight.pos
	return at


func _piece(id: String) -> LevelPieceDef:
	for p in Content.level_piece_list():
		if p.id == id:
			return p
	return null


func _stand(solid: PieceSolid) -> void:
	if _body and is_instance_valid(_body):
		_body.free()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = solid.shape
	body.add_child(cs)
	body.position = ALONE
	_world.add_child(body)
	_body = body
	await _settle()


func _settle() -> void:
	for i in 2:
		await get_tree().physics_frame


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("  ok   " + what)
	else:
		_failed += 1
		print("  FAILED %s (got %s, want %s)" % [what, got, want])
