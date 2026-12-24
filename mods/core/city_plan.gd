extends RefCounted
## The plan of the last city of the natives (PlanetDef.generator of planet_native_city.gd): streets on every fourth
## block, the 3x3 blocks between them filled with houses round their yards, some of those blocks raised on terraces
## with retaining walls and stairs, two dry canals with bridges, a great square for the boss, and watchtowers at
## street corners.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its
## `planets` takes its turn: city_house (1x1, 1x2, 2x2), city_hall (3x3), city_yard, city_watch (the tower in the
## -x,-z corner of its block), city_pylon, city_lamp, city_wall_1 / _2 and city_stair_1 / _2 (on the -z edge of
## their block, 2 and 4 m high), city_canal, city_canal_stair, city_bridge, city_crossing (the canal along z),
## city_far (3x3, beyond the border).
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order).

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
## Streets run on every STREET-th block; the blocks between two streets, both ways, are an insula.
const STREET := 4
const SIDE := STREET - 1
## The same numbers as tools/blender/city_blocks.py: the height of one terrace step and the depth of a canal.
const TIER := 2.0
const CANAL := 2.0
## Half the width of a canal's bed, metres.
const BED := 3
## The head of a stair on a terrace of this tier, metres from the middle of its block: the ground is lowered up to here.
const STAIR_HEAD := {1: -3.0, 2: 0.0}
## Watchtowers inside the map, the least distance between two, from the spawn, and from the middle of the square.
const TOWERS := 8
const TOWER_APART := 68.0
const TOWER_FROM_SPAWN := 48.0
const TOWER_FROM_SQUARE := 46.0
## The seed of the plan, mixed with the run's.
const SALT := 0x43495459


class _Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var layout: LevelGenerator.Layout
	## Tag -> pieces with it, sorted by id.
	var by_tag: Dictionary = {}
	var pieces_by_id: Dictionary = {}
	## Cells (Vector2i) something stands on.
	var taken: Dictionary = {}
	## Insula (Vector2i) -> its terrace, 0 to 2.
	var tiers: Dictionary = {}
	## Insula -> "spawn", "square", "far", or "".
	var kinds: Dictionary = {}
	## Insula -> the corner (0..3, a quarter turn) its watchtower stands in.
	var watched: Dictionary = {}
	## The streets that are canals: a column and a row, in cells.
	var canal_x := 0
	var canal_z := 0
	## The first insula of the square, and its middle in cells.
	var square := Vector2i.ZERO
	var square_mid := Vector2i.ZERO
	var halls := 0

	func half() -> int:
		return layout.total / 2

	## World x or z of the middle of the block `c`.
	func at(c: int) -> float:
		return (c - half()) * float(BLOCK)

	## The first block of the insula with the index `i`.
	func first(i: int) -> int:
		return i * STREET + 1

	func pick(tag: String, size: Vector2i = Vector2i.ONE) -> LevelPieceDef:
		var found: Array = by_tag.get(tag, []).filter(func(p: LevelPieceDef) -> bool: return p.size == size)
		if found.is_empty():
			return null
		var sum := 0.0
		for p: LevelPieceDef in found:
			sum += p.weight
		var roll := rng.randf() * sum
		for p: LevelPieceDef in found:
			roll -= p.weight
			if roll <= 0.0:
				return p
		return found.back()

	func put(piece: LevelPieceDef, cell: Vector2i, rot: int, lift: float = 0.0) -> bool:
		if piece == null:
			return false
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		var mid := layout.total * 0.5
		layout.placements.append({"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3((cell.x + size.x * 0.5 - mid) * BLOCK, 0.0, (cell.y + size.y * 0.5 - mid) * BLOCK),
			"kind": "piece", "lift": lift, "props": true})
		return true

	func reserve(piece: LevelPieceDef, cell: Vector2i, rot: int, lift: float = 0.0) -> bool:
		if piece == null:
			return false
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				if taken.has(Vector2i(x, z)):
					return false
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true
		return put(piece, cell, rot, lift)

	func is_open(cell: Vector2i) -> bool:
		return not taken.has(cell)

	# --- The plan ------------------------------------------------------------------------------------------------

	func run() -> void:
		_choose_square()
		_choose_canals()
		_spawn_and_target()
		_choose_towers()
		for j in range(0, layout.total / STREET):
			for i in range(0, layout.total / STREET):
				_insula(Vector2i(i, j))
		_square_pieces()
		_canals()
		_street_lamps()
		_ground()

	func _choose_square() -> void:
		var places: Array[Vector2i] = []
		var lo := (RING_BLOCKS + STREET - 1) / STREET
		var hi := (RING_BLOCKS + MAP_BLOCKS - 2 * STREET) / STREET
		for j in range(lo, hi + 1):
			for i in range(lo, hi + 1):
				var mid := Vector2i(first(i) + SIDE, first(j) + SIDE)
				if Vector2(at(mid.x), at(mid.y)).length() >= 140.0:
					places.append(Vector2i(i, j))
		square = places[rng.randi() % places.size()]
		square_mid = Vector2i(first(square.x) + SIDE, first(square.y) + SIDE)

	func _choose_canals() -> void:
		canal_x = _canal_street(square.x)
		canal_z = _canal_street(square.y)

	## A street far from the spawn that does not touch the square, which starts with the insula `taken_from`.
	func _canal_street(taken_from: int) -> int:
		var streets: Array[int] = []
		for c in range(RING_BLOCKS + 2, RING_BLOCKS + MAP_BLOCKS - 2):
			if c % STREET == 0 and absi(c - half()) >= 6 and (c < taken_from * STREET or c > (taken_from + 2) * STREET):
				streets.append(c)
		return streets[rng.randi() % streets.size()]

	func _spawn_and_target() -> void:
		var mid := half()
		for z in range(mid - 1, mid + 2):
			for x in range(mid - 1, mid + 2):
				var cell := Vector2i(x, z)
				layout.placements.append({"id": "flat", "cell": cell, "rot": 0, "size": Vector2i.ONE,
					"center": Vector3(at(x), 0.0, at(z)), "kind": "spawn", "lift": 0.0, "props": true})
		var side := LevelGenerator.TARGET_BLOCKS
		var corner := square_mid - Vector2i.ONE
		var lo := Vector2((corner.x - layout.total * 0.5) * BLOCK, (corner.y - layout.total * 0.5) * BLOCK)
		layout.target_rect = Rect2(lo, Vector2.ONE * side * BLOCK)
		layout.target_cell = corner
		layout.placements.append({"id": "flat", "cell": corner, "rot": 0, "size": Vector2i(side, side),
			"center": Vector3(at(square_mid.x), 0.0, at(square_mid.y)), "kind": "target", "lift": 0.0, "props": true})
		for z in range(corner.y, corner.y + side):
			for x in range(corner.x, corner.x + side):
				taken[Vector2i(x, z)] = true

		# What each insula is, and how high it stands.
		var home := Vector2i((mid - 1) / STREET, (mid - 1) / STREET)
		var from := (RING_BLOCKS - 2) / STREET
		var to := (RING_BLOCKS + MAP_BLOCKS) / STREET
		for j in range(0, layout.total / STREET):
			for i in range(0, layout.total / STREET):
				var key := Vector2i(i, j)
				var kind := ""
				if key == home:
					kind = "spawn"
				elif i >= square.x and i <= square.x + 1 and j >= square.y and j <= square.y + 1:
					kind = "square"
				elif i < from or j < from or i > to or j > to:
					kind = "none"
				elif i == from or j == from or i == to or j == to:
					kind = "far"
				kinds[key] = kind
				var roll := rng.randf()
				var tier := 2 if roll > 0.86 else (1 if roll > 0.52 else 0)
				if kind != "" or _by_canal(key):
					tier = 0
				elif (key - home).length_squared() <= 2:
					tier = mini(tier, 1)
				tiers[key] = tier

	func _by_canal(key: Vector2i) -> bool:
		for c: int in [first(key.x) - 1, first(key.x) + SIDE]:
			if c == canal_x:
				return true
		for c: int in [first(key.y) - 1, first(key.y) + SIDE]:
			if c == canal_z:
				return true
		return false

	# --- Watchtowers ----------------------------------------------------------------------------------------------

	## Corner of a tower's block -> the way from the block to the street corner it watches, in blocks.
	const CORNERS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1)]

	func _choose_towers() -> void:
		var spots: Array = []
		var lo := (RING_BLOCKS + STREET - 1) / STREET
		var hi := (RING_BLOCKS + MAP_BLOCKS) / STREET - 1
		for j in range(lo, hi + 1):
			for i in range(lo, hi + 1):
				var key := Vector2i(i, j)
				if kinds[key] != "":
					continue
				for rot in 4:
					var dir := CORNERS[rot]
					var cell := Vector2i(first(i) + (0 if dir.x < 0 else SIDE - 1), first(j) + (0 if dir.y < 0 else SIDE - 1))
					var corner := cell + dir
					var spot := Vector2(at(corner.x), at(corner.y))
					var square_at := Vector2(at(square_mid.x), at(square_mid.y))
					if spot.length() >= TOWER_FROM_SPAWN and spot.distance_to(square_at) >= TOWER_FROM_SQUARE:
						spots.append([key, rot, spot])
		for k in range(spots.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held: Array = spots[k]
			spots[k] = spots[o]
			spots[o] = held
		# The first stands within sight of the landing, so that the rule is learnt early.
		var near: Array = spots.filter(func(s: Array) -> bool: return s[2].length() < 90.0)
		var chosen: Array[Vector2] = []
		for s: Array in near.slice(0, 1) + spots:
			if chosen.size() >= TOWERS:
				break
			if watched.has(s[0]) or chosen.any(func(c: Vector2) -> bool: return c.distance_to(s[2]) < TOWER_APART):
				continue
			chosen.append(s[2])
			watched[s[0]] = s[1]

	# --- Insulae --------------------------------------------------------------------------------------------------

	func _insula(key: Vector2i) -> void:
		var x0 := first(key.x)
		var z0 := first(key.y)
		if x0 + SIDE > layout.total or z0 + SIDE > layout.total:
			return
		var kind: String = kinds.get(key, "none")
		if kind == "none" or kind == "square":
			return
		if kind == "far":
			reserve(pick("city_far", Vector2i(3, 3)), Vector2i(x0, z0), rng.randi() % 4)
			return
		if kind == "spawn":
			# An empty court where the ship's people come down: a lamp in each corner.
			for rot in 4:
				var dir := CORNERS[rot]
				reserve(pick("city_lamp"), Vector2i(x0 + (0 if dir.x < 0 else SIDE - 1), z0 + (0 if dir.y < 0 else SIDE - 1)), rot)
			return
		var tier: int = tiers[key]
		var lift := tier * TIER
		if tier > 0:
			_terrace(key, tier)
		if watched.has(key):
			var rot: int = watched[key]
			var dir := CORNERS[rot]
			reserve(pick("city_watch"), Vector2i(x0 + (0 if dir.x < 0 else SIDE - 1), z0 + (0 if dir.y < 0 else SIDE - 1)), rot, lift)
		elif tier == 0:
			var roll := rng.randf()
			var away := Vector2(at(x0 + 1), at(z0 + 1)).length() > 60.0
			if roll < 0.09 and away and halls < 4:
				if reserve(pick("city_hall", Vector2i(3, 3)), Vector2i(x0, z0), rng.randi() % 4):
					halls += 1
					return
			elif roll < 0.36:
				var corner := Vector2i(rng.randi() % 2, rng.randi() % 2)
				reserve(pick("city_house", Vector2i(2, 2)), Vector2i(x0, z0) + corner, rng.randi() % 4, lift)
		_fill(Vector2i(x0, z0), lift)

	## Houses and yards on whatever of an insula is still free. The middle stays open more often: a courtyard.
	func _fill(origin: Vector2i, lift: float) -> void:
		var cells: Array[Vector2i] = []
		for b in SIDE:
			for a in SIDE:
				cells.append(origin + Vector2i(a, b))
		for k in range(cells.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held := cells[k]
			cells[k] = cells[o]
			cells[o] = held
		for cell: Vector2i in cells:
			if not is_open(cell):
				continue
			var roll := rng.randf()
			if cell == origin + Vector2i.ONE:
				if roll < 0.7:
					reserve(pick("city_yard"), cell, rng.randi() % 4, lift)
				continue
			if roll < 0.34:
				var rot := rng.randi() % 4
				var wide := rot % 2 == 1
				var next := cell + (Vector2i.RIGHT if wide else Vector2i.DOWN)
				var inside := next.x < origin.x + SIDE and next.y < origin.y + SIDE
				if inside and reserve(pick("city_house", Vector2i(1, 2)), cell, rot, lift):
					continue
			if roll < 0.84:
				reserve(pick("city_house"), cell, rng.randi() % 4, lift)
			elif roll < 0.95:
				reserve(pick("city_yard"), cell, rng.randi() % 4, lift)

	## The retaining walls round a raised insula, and the stairs on two opposite sides of it.
	func _terrace(key: Vector2i, tier: int) -> void:
		var origin := Vector2i(first(key.x), first(key.y))
		var open := rng.randi() % 2
		# The sides in quarter turns: -z, -x, +z, +x, as a piece's -z edge turns.
		for rot in 4:
			for k in SIDE:
				var edge: Array[Vector2i] = [Vector2i(k, 0), Vector2i(0, k), Vector2i(k, SIDE - 1), Vector2i(SIDE - 1, k)]
				var cell := origin + edge[rot]
				if k == 1 and rot % 2 == open:
					reserve(pick("city_stair_%d" % tier), cell, rot)
				else:
					put(pick("city_wall_%d" % tier), cell, rot)

	# --- The square, the canals, the streets -----------------------------------------------------------------------

	func _square_pieces() -> void:
		var mid := square_mid
		for off: Vector2i in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:
			reserve(pick("city_pylon"), mid + off, 0)
		for off: Vector2i in [Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3), Vector2i(0, 3)]:
			reserve(pick("city_lamp"), mid + off, rng.randi() % 4)
		for off: Vector2i in [Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3), Vector2i(3, 3)]:
			reserve(pick("city_yard"), mid + off, rng.randi() % 4)

	func _canals() -> void:
		var from := RING_BLOCKS - 4
		var to := RING_BLOCKS + MAP_BLOCKS + 3
		reserve(pick("city_crossing"), Vector2i(canal_x, canal_z), 0)
		for c in range(from, to + 1):
			for along in 2:
				var cell := Vector2i(canal_x, c) if along == 0 else Vector2i(c, canal_z)
				if not is_open(cell):
					continue
				var rot := along + 2 * (rng.randi() % 2)
				var tag := "city_canal"
				if c % STREET == 0:
					tag = "city_bridge"
				elif c % STREET == 2:
					tag = "city_canal_stair"
				reserve(pick(tag), cell, rot)

	func _street_lamps() -> void:
		for z in range(RING_BLOCKS, RING_BLOCKS + MAP_BLOCKS, STREET):
			for x in range(RING_BLOCKS, RING_BLOCKS + MAP_BLOCKS, STREET):
				var cell := Vector2i((x / STREET) * STREET, (z / STREET) * STREET)
				var on_square := absi(cell.x - square_mid.x) <= 3 and absi(cell.y - square_mid.y) <= 3
				if rng.randf() < 0.5 and not on_square:
					reserve(pick("city_lamp"), cell, rng.randi() % 4)

	# --- The ground -----------------------------------------------------------------------------------------------

	## The terraces, the cuts of their stairs and the canals into the height grid, and the boxes of the pieces into the
	## level.
	func _ground() -> void:
		var outer := int(layout.outer_half())
		for key: Vector2i in tiers:
			var tier: int = tiers[key]
			if tier == 0 or kinds[key] != "":
				continue
			var x0 := int(at(first(key.x))) - BLOCK / 2
			var z0 := int(at(first(key.y))) - BLOCK / 2
			_level_rect(x0 + 1, z0 + 1, x0 + SIDE * BLOCK - 1, z0 + SIDE * BLOCK - 1, tier * TIER)
		for pl: Dictionary in layout.placements:
			if pl.kind != "piece":
				continue
			var piece: LevelPieceDef = pieces_by_id[pl.id]
			for tier: int in STAIR_HEAD:
				if piece.has_tag("city_stair_%d" % tier):
					_cut(pl, STAIR_HEAD[tier])
		var cx := int(at(canal_x))
		var cz := int(at(canal_z))
		_level_rect(cx - BED, -outer, cx + BED, outer, -CANAL)
		_level_rect(-outer, cz - BED, outer, cz + BED, -CANAL)
		for pl: Dictionary in layout.placements:
			if pl.kind != "piece":
				continue
			var piece: LevelPieceDef = pieces_by_id[pl.id]
			var c: Vector3 = pl.center
			for b: Array in piece.rotated_boxes(pl.rot):
				if b.size() < 7 or bool(b[6]):
					layout.boxes.append([c.x + b[0], float(b[1]) + float(pl.lift), c.z + b[2], b[3], b[4], b[5]])

	## Sets the samples from (x0, z0) to (x1, z1), whole metres, to `height`.
	func _level_rect(x0: int, z0: int, x1: int, z1: int, height: float) -> void:
		var n := layout.samples()
		var outer := int(layout.outer_half())
		for j in range(maxi(z0 + outer, 0), mini(z1 + outer, n - 1) + 1):
			for i in range(maxi(x0 + outer, 0), mini(x1 + outer, n - 1) + 1):
				layout.terrain[j * n + i] = height

	## Lowers to the street the ground under a flight of stairs: a strip 4 m wide from the -z edge of its block, turned
	## as the piece is, up to `head` metres from the middle.
	func _cut(pl: Dictionary, head: float) -> void:
		var turn := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
		var a: Vector3 = pl.center + turn * Vector3(-2.0, 0.0, -BLOCK * 0.5)
		var b: Vector3 = pl.center + turn * Vector3(2.0, 0.0, head)
		_level_rect(roundi(minf(a.x, b.x)), roundi(minf(a.z, b.z)), roundi(maxf(a.x, b.x)), roundi(maxf(a.z, b.z)), 0.0)


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.rng.seed = run_seed ^ SALT
	plan.layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	plan.layout.placements.clear()
	plan.layout.lowest = -CANAL - 2.0
	plan.layout.highest = TIER * 2.0 + 2.0
	var sorted := pieces.duplicate()
	sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
	for p: LevelPieceDef in sorted:
		plan.pieces_by_id[p.id] = p
		if p.weight <= 0.0:
			continue
		for tag: String in p.tags:
			if not plan.by_tag.has(tag):
				plan.by_tag[tag] = []
			plan.by_tag[tag].append(p)
	plan.run()
	return plan.layout
