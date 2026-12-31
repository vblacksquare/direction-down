extends RefCounted
## What stands on the decks of the Threshold (threshold_plan.gd): the pieces that stop somebody, set by hand deck by
## deck, the same on the server and every client. What is only seen (under the decks, inlays, far giants) is the
## client's (threshold_land_decor.gd).
##
## Places are written in the plan's own frame, as threshold_plan.gd writes its decks; `put` mirrors them. A piece's
## `face` is where its front (+z) looks, so a wall along the west edge of a hall faces east, into it.

const Site := preload("threshold_site.gd")

const NORTH := Vector2(0.0, -1.0)
const SOUTH := Vector2(0.0, 1.0)
const EAST := Vector2(1.0, 0.0)
const WEST := Vector2(-1.0, 0.0)


static func dress(plan: RefCounted, pieces: Array[LevelPieceDef]) -> void:
	var made := Made.new()
	made.plan = plan
	made.layout = plan.layout
	for p in pieces:
		made.by_id[p.id] = p
	made.dock()
	made.fork()
	made.ring()
	made.halls()
	made.yard()
	made.sides()
	made.anchor()


class Made:
	extends RefCounted

	var plan: RefCounted
	var layout: LevelGenerator.Layout
	var by_id := {}

	## A piece at (x, z) of the plan's frame, on the deck there. One that the plan's variations left without firm ground
	## under all of it (a bite out of an edge, a narrower deck) is not set.
	func put(id: String, x: float, z: float, face: Vector2 = SOUTH) -> bool:
		return put_at(id, plan.point(x, z), Vector2(face.x * plan.mirror, face.y))

	## The same at a place of the level itself.
	func put_at(id: String, at: Vector2, face: Vector2) -> bool:
		var piece: LevelPieceDef = by_id.get("th_" + id)
		if piece == null:
			return false
		var rot := turn_to(face)
		# On the lattice of the enemies' grid, so that a cell of the model is a cell of the world's.
		at = at.snappedf(Level.HCELL)
		var ground := layout.terrain_at(at.x, at.y)
		var boxes := piece.rotated_boxes(rot)
		for b: Array in boxes:
			if not _stands(at + Vector2(b[0], b[2]), Vector2(b[3], b[5]), ground):
				return false
		var half := layout.outer_half()
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		layout.placements.append({"id": piece.id, "cell": Vector2i(((at + Vector2.ONE * half) / LevelPieceDef.BLOCK).floor()),
			"rot": rot, "size": size, "center": Vector3(at.x, 0.0, at.y), "kind": "piece", "lift": ground, "props": true})
		for b: Array in boxes:
			if b.size() < 7 or bool(b[6]):
				layout.boxes.append([at.x + float(b[0]), float(b[1]) + ground, at.y + float(b[2]), b[3], b[4], b[5]])
		return true

	## Whether every corner and the middle of a box's foot is on the deck, none of them hanging over lower ground (on a
	## slope a thing may sink into the higher side, never stand with air under the lower).
	func _stands(mid: Vector2, size: Vector2, ground: float) -> bool:
		var half := size * 0.5 - Vector2.ONE * 0.1
		for off: Vector2 in [Vector2.ZERO, half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
			var p := mid + off
			if not layout.is_firm(p.x, p.y):
				return false
			var rise := layout.terrain_at(p.x, p.y) - ground
			if rise < -0.3 or rise > 1.2:
				return false
		return true

	static func turn_to(face: Vector2) -> int:
		if absf(face.x) > absf(face.y):
			return 1 if face.x > 0.0 else 3
		return 0 if face.y > 0.0 else 2

	func deck(p_name: String) -> Dictionary:
		for d in plan.decks:
			if d.name == p_name:
				return d
		return {}

	## The pier: parapets along its sides, two guards who watch who comes down, lamps where the way leaves it.
	func dock() -> void:
		for z in [141.0, 152.0, 163.0]:
			put("parapet_a" if z != 152.0 else "parapet_b", -24.5, z, EAST)
			put("parapet_a" if z != 163.0 else "parapet_b", 24.5, z, WEST)
		for x in [-13.5, 13.5]:
			put("parapet_a", x, 172.0, NORTH)
		put("pier_mast", 0.0, 180.0)
		for side in [-1.0, 1.0]:
			put("guard_stand", side * 17.5, 134.5, SOUTH)
			put("brazier", side * 8.0, 132.5)
			put("post", side * 7.0, 181.0)
		put("blocks_heap", 19.0, 165.0, WEST)
		put("column_stump", -20.0, 163.0)
		for side in [-1.0, 1.0]:
			put("lamp_pillar", side * 7.5, 126.0)
			put("parapet_a", side * 8.6, 117.0, Vector2(-side, 0.0))
		put("gate_arch", 0.0, 106.5)

	## Where the ways part: a wall between them, a marker stone, a lamp at each mouth.
	func fork() -> void:
		put("wall_broken", 0.0, 76.0, SOUTH)
		put("obelisk", 0.0, 90.0)
		put("lamp_pillar", -16.0, 82.0)
		put("lamp_pillar", 14.0, 80.0)
		put("guard_kneel", 17.0, 106.0, WEST)
		put("blocks_heap", 16.0, 90.0)
		put("column_stump", -13.0, 111.0)

	## The open way: posts along its outer edge, things fallen on it that break the line of sight, two gates.
	func ring() -> void:
		var centre: Vector2 = plan.ring_centre
		var radius: float = plan.ring_radius
		var angle := 122.0
		var k := 0
		while angle < 238.0:
			var out := Vector2(cos(deg_to_rad(angle)), sin(deg_to_rad(angle)))
			var at := centre + out * (radius + 8.0)
			put("post" if k % 3 != 2 else "chain_fence", at.x, at.y, -out)
			angle += 4.5
			k += 1
		var spots := [[128.0, 4.0, "column_stump"], [141.0, -3.5, "blocks_heap"], [150.0, 4.0, "column_fallen"],
			[171.0, -3.0, "ring_chunk"], [193.0, 3.0, "blocks_heap"], [204.0, -3.5, "slab_tilted"],
			[219.0, 2.5, "column_stump"]]
		for spot: Array in spots:
			var a := deg_to_rad(float(spot[0]))
			var out := Vector2(cos(a), sin(a))
			var at := centre + out * (radius + float(spot[1]))
			put(str(spot[2]), at.x, at.y, -out)
		var gate := centre + Vector2(-radius, 0.0)
		put("gate_arch", gate.x, gate.y, SOUTH)
		for side: Array in [["ring_bay_a", "chain_anchor", "obelisk"], ["ring_bay_b", "guard_broken", "sarcophagus"]]:
			var bay := deck(str(side[0]))
			var at := Vector2(bay.at.x * plan.mirror, bay.at.y)
			var out := (at - centre).normalized()
			put(str(side[1]), at.x + out.x * 6.0, at.y + out.y * 6.0, -out)
			var by := Vector2(-out.y, out.x)
			put(str(side[2]), at.x + by.x * 7.0, at.y + by.y * 7.0, -out)

	## The inner way: walls and colonnades, a sealed door, a court with the guards' things.
	func halls() -> void:
		put("wall_arches", 33.0, 60.0, EAST)
		put("wall_arches", 52.0, 73.5, NORTH)
		put("column", 36.0, 50.0)
		put("column", 60.5, 50.5)
		put("guard_stand", 61.5, 68.0, WEST)
		put("column_stump", 47.0, 63.0)
		put("brazier", 44.0, 70.0)
		put("gate_arch", 52.0, 33.5)
		put("wall_arches", 66.5, 22.0, WEST)
		for z in [13.0, 30.0]:
			put("column", 43.0, z)
			put("column", 61.0, z)
		put("sarcophagus", 58.0, 21.0, WEST)
		put("brazier", 43.0, 16.5)
		put("gate_arch", 44.0, -7.5)
		put("door_sealed", 50.0, -30.0, SOUTH)
		put("wall_slit", 27.0, -18.0, EAST)
		put("guard_kneel", 54.0, -12.0, WEST)
		put("blocks_heap", 38.0, -16.0)
		put("column_stump", 46.0, -22.0)
		put("guard_head", 82.0, 18.0, SOUTH)
		put("chain_link", 90.0, 33.0)
		put("winch", 100.0, 31.0, WEST)
		put("slab_tilted", 83.0, 29.0, EAST)

	## The yard before the gate, and the gate of the anchor.
	func yard() -> void:
		put("gatehouse", 0.0, -84.0, SOUTH)
		for side in [-1.0, 1.0]:
			put("column", side * 18.0, -60.0)
			put("brazier", side * 8.5, -76.0)
			put("lamp_pillar", side * 27.0, -68.0)
		put("sarcophagus", -13.0, -71.0, EAST)
		put("column_stump", 14.0, -70.0)
		put("guard_stand", -17.0, -79.0, SOUTH)
		put("guard_broken", 17.0, -79.0, SOUTH)

	## The side decks, each with something of its own by its cache; posts along the narrow ways to them.
	func sides() -> void:
		put("bell_pillar", -128.0, 37.0, EAST)
		put("guard_head", -116.0, 55.0, NORTH)
		put("parapet_b", -136.0, 44.0, EAST)
		put("guard_stand", 126.0, 2.0, WEST)
		put("wall_broken", 116.0, -13.0, SOUTH)
		put("sarcophagus", -40.0, 153.0, NORTH)
		put("chain_link", -46.0, 167.0, EAST)
		put("blocks_heap", 68.0, -99.0, NORTH)
		put("conduit", 74.0, -83.5, SOUTH)
		put("winch", 83.0, -90.0, WEST)
		put("dais", -73.0, -96.0, EAST)
		put("guard_kneel", -71.0, -109.0, NORTH)
		for d in plan.decks:
			if d.shape != "way" or d.name in ["ring", "stair_in", "stair_mid", "gallery", "stair_out"]:
				continue
			_posts(d.points, float(d.half) - 0.8)

	## Posts along both edges of a narrow way, every 16 m: where it ends is seen from far off.
	func _posts(points: PackedVector3Array, out: float) -> void:
		var walked := 8.0
		for i in points.size() - 1:
			var a := Vector2(points[i].x, points[i].z)
			var b := Vector2(points[i + 1].x, points[i + 1].z)
			var length := a.distance_to(b)
			var dir := (b - a).normalized()
			while walked < length:
				var side := Vector2(-dir.y, dir.x)
				for s in [-1.0, 1.0]:
					var at: Vector2 = a + dir * walked + side * out * s
					put_at("post", at, -side * s)
				walked += 16.0
			walked -= length

	## The stumps on the deck of the anchor, and nothing else on it.
	func anchor() -> void:
		var count: int = plan.rng.randi_range(5, 7)
		var turn: float = plan.rng.randf_range(0.0, TAU)
		for i in count:
			var angle: float = turn + TAU * i / count + plan.rng.randf_range(-0.22, 0.22)
			var far: float = plan.rng.randf_range(17.0, 31.0)
			var at := Site.ANCHOR + Vector2(cos(angle), sin(angle)) * far
			put_at("anchor_stump_a" if i % 2 == 0 else "anchor_stump_b", at, -Vector2(cos(angle), sin(angle)))
