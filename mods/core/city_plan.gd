extends RefCounted
## The plan of the last city of the natives (PlanetDef.generator of planet_native_city.gd): streets on every fourth
## block, the 3x3 blocks between them filled with houses round their yards, some of those blocks raised on terraces
## with retaining walls and stairs, two dry canals with bridges, a great square for the boss, and watchtowers at
## street corners. Over the roofs, one in each quarter round the landing, stand the landmarks (a bell tower, a stepped
## temple, a granary, a long stair up to a gate) and an aqueduct that crosses a part of the city. Over the streets lie
## the pieces without collision: the worn stones, what people left, the washing, and the carved lines that lead from
## the landing to the great square.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its
## `planets` takes its turn: city_house (1x1, 1x2, 2x2), city_hall (3x3), city_yard, city_watch (the tower in the
## -x,-z corner of its block), city_pylon, city_lamp, city_wall_1 / _2 and city_stair_1 / _2 (on the -z edge of
## their block, 2 and 4 m high), city_canal, city_canal_stair, city_bridge, city_crossing (the canal along z),
## city_far (3x3, beyond the border); the landmarks city_belfry, city_temple, city_granary, city_gate (3x3),
## city_aqueduct and city_aqueduct_end (a span along x); and without collision city_paving (a street along x),
## city_paving_cross, city_court, city_landing (3x3, where the ship comes down), city_line (washing across a street along z), city_kerb (against the houses at its
## -z edge), city_way (carved lines that point to +x) and city_way_turn (from -x round to +z).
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
## The landmarks, one to each quarter round the landing, how far from it they stand and from each other, metres.
const LANDMARKS: Array[String] = ["city_belfry", "city_temple", "city_granary", "city_gate"]
const LANDMARK_NEAR := 60.0
const LANDMARK_FAR := 175.0
const LANDMARK_BEST := 105.0
const LANDMARK_APART := 100.0
## Cells the aqueduct runs along.
const AQUEDUCT := 18
## How high each quarter round the landing mostly stands, in terraces: the upper town, the middle, two low.
const QUARTERS: Array[int] = [2, 1, 0, 0]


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
	## Insula -> the tag of the landmark that fills it.
	var marks: Dictionary = {}
	## Cells a house, a hall or a yard stands on.
	var lived: Dictionary = {}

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
		var pl := {"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3((cell.x + size.x * 0.5 - mid) * BLOCK, 0.0, (cell.y + size.y * 0.5 - mid) * BLOCK),
			"kind": "piece", "lift": lift, "props": true}
		if piece.boxes.is_empty():  # lies on the ground: the loading screen's plan does not show it
			pl["overlay"] = true
		layout.placements.append(pl)
		return true

	func reserve(piece: LevelPieceDef, cell: Vector2i, rot: int, lift: float = 0.0) -> bool:
		if piece == null:
			return false
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				if taken.has(Vector2i(x, z)):
					return false
		var home := piece.has_tag("city_house") or piece.has_tag("city_hall") or piece.has_tag("city_yard")
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true
				if home:
					lived[Vector2i(x, z)] = true
		return put(piece, cell, rot, lift)

	func is_open(cell: Vector2i) -> bool:
		return not taken.has(cell)

	# --- The plan ------------------------------------------------------------------------------------------------

	func run() -> void:
		_choose_square()
		_choose_canals()
		_spawn_and_target()
		_choose_landmarks()
		_choose_towers()
		for j in range(0, layout.total / STREET):
			for i in range(0, layout.total / STREET):
				_insula(Vector2i(i, j))
		_square_pieces()
		_aqueduct()
		_canals()
		_street_lamps()
		_street_life()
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
		var quarters := QUARTERS.duplicate()
		for k in range(quarters.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held: int = quarters[k]
			quarters[k] = quarters[o]
			quarters[o] = held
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
				# A quarter stands mostly at one height, so that the city has its upper town.
				var roll := rng.randf()
				var tier: int = quarters[_quarter(key)]
				if roll > 0.82:
					tier = mini(tier + 1, 2)
				elif roll < 0.18:
					tier = maxi(tier - 1, 0)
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

	## The quarter round the landing an insula is in, 0 to 3.
	func _quarter(key: Vector2i) -> int:
		var x := at(first(key.x) + 1)
		var z := at(first(key.y) + 1)
		return (1 if x > 0.0 else 0) + (2 if z > 0.0 else 0)

	# --- Landmarks ------------------------------------------------------------------------------------------------

	func _choose_landmarks() -> void:
		var left := LANDMARKS.duplicate()
		for k in range(left.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held: String = left[k]
			left[k] = left[o]
			left[o] = held
		var square_at := Vector2(at(square_mid.x), at(square_mid.y))
		var stood: Array[Vector2] = []
		for quarter in LANDMARKS.size():
			var best := Vector2i(-1, -1)
			var score := INF
			for key: Vector2i in kinds:
				if kinds[key] != "" or _quarter(key) != quarter:
					continue
				var spot := Vector2(at(first(key.x) + 1), at(first(key.y) + 1))
				var away := spot.length()
				if away < LANDMARK_NEAR or away > LANDMARK_FAR or spot.distance_to(square_at) < 55.0:
					continue
				# Far from the others, or they would be one heap on the horizon.
				var mine := absf(away - LANDMARK_BEST) + rng.randf() * 60.0
				for other: Vector2 in stood:
					mine += maxf(LANDMARK_APART - spot.distance_to(other), 0.0) * 4.0
				if mine < score:
					score = mine
					best = key
			if best.x >= 0:
				marks[best] = left[quarter]
				kinds[best] = "mark"
				tiers[best] = 0
				stood.append(Vector2(at(first(best.x) + 1), at(first(best.y) + 1)))

	## A line of arches along one street, past the landing, broken at its far end.
	func _aqueduct() -> void:
		var along := rng.randi() % 2
		var streets: Array[int] = []
		for c in range(RING_BLOCKS, RING_BLOCKS + MAP_BLOCKS):
			var off := absi(c - half())
			if c % STREET == 0 and off >= 4 and off <= 11 and c != (canal_z if along == 0 else canal_x):
				streets.append(c)
		if streets.is_empty():
			return
		var street := streets[rng.randi() % streets.size()]
		var from := half() - AQUEDUCT / 2 + rng.randi_range(-6, 6)
		for k in AQUEDUCT:
			var cell := Vector2i(from + k, street) if along == 0 else Vector2i(street, from + k)
			if absi(cell.x - square_mid.x) <= 4 and absi(cell.y - square_mid.y) <= 4:
				continue
			var piece := pick("city_aqueduct_end" if k == AQUEDUCT - 1 else "city_aqueduct")
			# A span runs along x; three quarter turns lay it along z, its +x (the broken side) towards +z.
			var rot := 0 if along == 0 else 3
			if (cell.x == canal_x or cell.y == canal_z):
				put(piece, cell, rot)  # over a bridge or a canal: they are laid after
			else:
				reserve(piece, cell, rot)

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
		if kind == "mark":
			# Its face (the -z of the piece) towards the landing.
			var spot := Vector2(at(x0 + 1), at(z0 + 1))
			var rot := (0 if spot.y > 0.0 else 2) if absf(spot.y) >= absf(spot.x) else (1 if spot.x > 0.0 else 3)
			reserve(pick(marks[key], Vector2i(3, 3)), Vector2i(x0, z0), rot)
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
			if roll < 0.09 and away and halls < 2:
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

	# --- What lies over the streets --------------------------------------------------------------------------------

	func _street_life() -> void:
		var way := _way()
		put(pick("city_landing", Vector2i(3, 3)), Vector2i(half() - 1, half() - 1), rng.randi() % 4)
		for z in range(RING_BLOCKS, RING_BLOCKS + MAP_BLOCKS):
			for x in range(RING_BLOCKS, RING_BLOCKS + MAP_BLOCKS):
				var cell := Vector2i(x, z)
				var on_row := z % STREET == 0
				var on_column := x % STREET == 0
				# The canals keep their own stones, and the great square is its keeper's.
				if x == canal_x or z == canal_z or (absi(x - square_mid.x) <= 3 and absi(z - square_mid.y) <= 3):
					continue
				if absi(x - half()) <= 1 and absi(z - half()) <= 1:  # the landing has its own stones
					continue
				if on_row and on_column:
					put(pick("city_paving_cross"), cell, rng.randi() % 4)
				elif on_row or on_column:
					_street_cell(cell, 0 if on_row else 1)
				else:
					var tier: int = tiers.get(Vector2i((x - 1) / STREET, (z - 1) / STREET), 0)
					if rng.randf() < 0.55:
						put(pick("city_court"), cell, rng.randi() % 4, tier * TIER)
					continue
				if way.has(cell):
					put(pick(way[cell][0]), cell, way[cell][1])

	## A block of a street that runs along x (`along` 0) or along z (1).
	func _street_cell(cell: Vector2i, along: int) -> void:
		put(pick("city_paving"), cell, along + 2 * (rng.randi() % 2))
		if not is_open(cell):
			return
		var side := Vector2i(0, 1) if along == 0 else Vector2i(1, 0)
		var before := lived.has(cell - side)
		var after := lived.has(cell + side)
		if before and after and rng.randf() < 0.3:
			put(pick("city_line"), cell, 1 - along + 2 * (rng.randi() % 2))
		if (before or after) and rng.randf() < 0.45:
			# A kerb's houses are at its -z edge; a quarter turn brings it to -x.
			var near := before if not (before and after) else rng.randf() < 0.5
			reserve(pick("city_kerb"), cell, along if near else along + 2)

	## The carved lines from the landing to the great square: cell -> [tag, rot], along one row and one column.
	func _way() -> Dictionary:
		var out: Dictionary = {}
		var mid := half()
		var row := mid + (2 if square_mid.y > mid else -2)
		var beside := absi(square_mid.y - row) <= 3
		var column := square_mid.x
		var dx := 1 if column > mid else -1
		var dz := 1 if square_mid.y > row else -1
		# +x, -z, -x, +z in quarter turns.
		var east := 0 if dx > 0 else 2
		var last := column - dx * 4 if beside else column
		for x in range(mid, last + dx, dx):
			out[Vector2i(x, row)] = ["city_way", east]
		if beside:
			return out
		# The corner: in from -dx, out towards dz. A turn joins {-x,+z}, and turned: {+z,+x}, {+x,-z}, {-z,-x}.
		var corners: Dictionary = {Vector2i(1, 1): 0, Vector2i(-1, 1): 1, Vector2i(-1, -1): 2, Vector2i(1, -1): 3}
		out[Vector2i(column, row)] = ["city_way_turn", corners[Vector2i(dx, dz)]]
		var south := 3 if dz > 0 else 1
		for z in range(row + dz, square_mid.y - dz * 3, dz):
			out[Vector2i(column, z)] = ["city_way", south]
		return out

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
