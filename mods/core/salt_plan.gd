extends RefCounted
## The plan of the Salt Waste (PlanetDef.generator of planet_salt_waste.gd): a flat white floor on which everything is
## seen from far off. Cover stands in islands with bare ground between them: ridges and needles of old salt, and the
## ancients' works sunk to the waist, each of the great ones once. A backbone as long as half the world lies across it,
## its skull at one end. Far apart are the two pressure plates and, away from both, the court with what they shut.
## Low terraces of salt give the only height besides the rocks.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its
## `planets` takes its turn: salt_skull (3x3), salt_spine, salt_spine_low (1x2, along z), salt_spine_ribs (3x2),
## salt_colossus, salt_ring (3x3), salt_head, salt_hand (2x2), salt_steps (3x3), salt_colonnade (2x2), salt_needle,
## salt_ridge, salt_spires, salt_stand (spires of 2x2), salt_small, salt_ribs, salt_court (3x3, the sealed work
## stands in its middle) and salt_plate (1x1, a plate lies in its middle).
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order, and
## of arithmetic only + - * / sqrt, which every machine rounds the same).

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
## The seed of the plan, mixed with the run's.
const SALT := 0x53414C54
## The boss's ground and the court of the sealed work, metres from the landing.
const TARGET_FAR := Vector2(135.0, 165.0)
const COURT_FAR := Vector2(90.0, 135.0)
## The plates: how far apart, from the court, from the landing and from the boss's ground, metres.
const PLATES_APART := Vector2(90.0, 130.0)
const PLATE_TO_COURT := Vector2(55.0, 110.0)
const PLATE_FROM_LANDING := 48.0
const PLATE_FROM_TARGET := 45.0
## Islands of cover stand about this many blocks apart, this share of the places stays bare.
const ISLAND_STEP := 7
const BARE := 0.22
## The great works, one island each, in the order they get the places furthest from one another.
const WORKS: Array[String] = ["salt_colossus", "salt_head", "salt_ring", "salt_hand", "salt_steps", "salt_colonnade",
	"salt_steps", "salt_colonnade"]
## The backbone from its head on: the tag, how many blocks across and along; "" is a break in it.
const BACKBONE: Array = [["salt_skull", 3, 3], ["salt_spine", 1, 2], ["salt_spine_ribs", 3, 2], ["salt_spine_ribs", 3, 2],
	["salt_spine", 1, 2], ["", 1, 2], ["salt_spine_low", 1, 2], ["salt_spine", 1, 2], ["salt_spine_ribs", 3, 2],
	["salt_spine", 1, 2], ["", 1, 2], ["salt_spine_low", 1, 2]]
## Low terraces: how many, the height of one tier and the metres over which it is climbed.
const TERRACES := 7
const TIER := 1.5
const RUN := 3.0
## How high the low hills far off may stand, as a share of the other planets'.
const FAR_RISE := 0.12


class _Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var layout: LevelGenerator.Layout
	## Tag -> pieces with it, sorted by id.
	var by_tag: Dictionary = {}
	## Cells (Vector2i) something stands on.
	var taken: Dictionary = {}
	var target := Vector2.ZERO
	var court := Vector2.ZERO
	var plates: Array[Vector2] = []

	## The middle, in metres, of `size` blocks from `cell` on.
	func world_of(cell: Vector2i, size: Vector2i) -> Vector2:
		return Vector2(cell.x + size.x * 0.5 - layout.total * 0.5, cell.y + size.y * 0.5 - layout.total * 0.5) * BLOCK

	## The first cell of `size` blocks whose middle is nearest to `at`.
	func cell_at(at: Vector2, size: Vector2i) -> Vector2i:
		return Vector2i(floori(at.x / BLOCK + layout.total * 0.5 - size.x * 0.5 + 0.5),
			floori(at.y / BLOCK + layout.total * 0.5 - size.y * 0.5 + 0.5))

	func in_map(cell: Vector2i, size: Vector2i) -> bool:
		var r := layout.ring_blocks
		var end := layout.total - r
		return cell.x >= r and cell.y >= r and cell.x + size.x <= end and cell.y + size.y <= end

	func open_at(cell: Vector2i, size: Vector2i, margin: int = 0) -> bool:
		if cell.x < 0 or cell.y < 0 or cell.x + size.x > layout.total or cell.y + size.y > layout.total:
			return false
		for z in range(cell.y - margin, cell.y + size.y + margin):
			for x in range(cell.x - margin, cell.x + size.x + margin):
				if taken.has(Vector2i(x, z)):
					return false
		return true

	func take(cell: Vector2i, size: Vector2i) -> void:
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true

	func pick(tag: String) -> LevelPieceDef:
		var list: Array = by_tag.get(tag, [])
		return null if list.is_empty() else list[rng.randi() % list.size()]

	func turned(piece: LevelPieceDef, rot: int) -> Vector2i:
		return Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size

	func add(piece: LevelPieceDef, cell: Vector2i, rot: int) -> void:
		var size := turned(piece, rot)
		var mid := world_of(cell, size)
		layout.placements.append({"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3(mid.x, 0.0, mid.y), "kind": "piece", "lift": 0.0, "props": true})
		take(cell, size)

	## Puts a piece of `tag` on the free place nearest to `at`, up to `reach` blocks away. Returns where it stands, or
	## null.
	func put_near(tag: String, at: Vector2, rot: int, reach: int = 2, margin: int = 0) -> Variant:
		var piece := pick(tag)
		if piece == null:
			return null
		var size := turned(piece, rot)
		var first := cell_at(at, size)
		for r in reach + 1:
			for z in range(-r, r + 1):
				for x in range(-r, r + 1):
					if maxi(absi(x), absi(z)) != r:
						continue
					var cell := first + Vector2i(x, z)
					if in_map(cell, size) and open_at(cell, size, margin):
						add(piece, cell, rot)
						return world_of(cell, size)
		return null

	## A direction, any of them alike.
	func direction() -> Vector2:
		for i in 32:
			var v := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			var d := v.length_squared()
			if d > 0.05 and d <= 1.0:
				return v / sqrt(d)
		return Vector2(1.0, 0.0)

	## The quarter turn with which a piece that faces -z looks from `from` towards `to`.
	static func facing(from: Vector2, to: Vector2) -> int:
		var d := to - from
		if absf(d.x) > absf(d.y):
			return 3 if d.x > 0.0 else 1
		return 2 if d.y > 0.0 else 0

	# --- The fixed places -------------------------------------------------------------------------------------------

	func sites() -> void:
		var mid := layout.total / 2
		# The landing: nothing on it or right beside it.
		for z in range(mid - 1, mid + 2):
			for x in range(mid - 1, mid + 2):
				layout.placements.append({"id": "flat", "cell": Vector2i(x, z), "rot": 0, "size": Vector2i.ONE,
					"center": Vector3((x - mid) * BLOCK, 0.0, (z - mid) * BLOCK), "kind": "spawn", "lift": 0.0, "props": true})
		take(Vector2i(mid - 2, mid - 2), Vector2i(5, 5))
		var side := LevelGenerator.TARGET_BLOCKS
		var size := Vector2i(side, side)
		var way := direction()
		var corner := cell_at(way * rng.randf_range(TARGET_FAR.x, TARGET_FAR.y), size)
		var low := layout.ring_blocks + 1
		var high := layout.total - layout.ring_blocks - side - 1
		corner = corner.clamp(Vector2i(low, low), Vector2i(high, high))
		target = world_of(corner, size)
		var half := Vector2.ONE * side * BLOCK * 0.5
		layout.target_rect = Rect2(target - half, half * 2.0)
		layout.target_cell = corner
		layout.placements.append({"id": "flat", "cell": corner, "rot": 0, "size": size,
			"center": Vector3(target.x, 0.0, target.y), "kind": "target", "lift": 0.0, "props": true})
		take(corner - Vector2i.ONE, size + Vector2i(2, 2))

	func court_and_plates() -> void:
		var at := Vector2.ZERO
		for i in 60:
			var way := direction()
			at = way * rng.randf_range(COURT_FAR.x, COURT_FAR.y)
			# Well away from the boss's ground: not in the same third of the sky.
			if way.dot(target.normalized()) < 0.2:
				break
		var put: Variant = put_near("salt_court", at, 0, 4, 1)
		court = put if put is Vector2 else at
		var half := MAP_BLOCKS * BLOCK * 0.5 - 15.0
		var best: Array[Vector2] = []
		var best_off := INF
		for i in 400:
			var a := court + direction() * rng.randf_range(PLATE_TO_COURT.x, PLATE_TO_COURT.y)
			var b := court + direction() * rng.randf_range(PLATE_TO_COURT.x, PLATE_TO_COURT.y)
			# How far the pair is from what is asked of it, in metres; 0 is all of it.
			var apart := a.distance_to(b)
			var off := maxf(PLATES_APART.x - apart, 0.0) + maxf(apart - PLATES_APART.y, 0.0)
			for p: Vector2 in [a, b]:
				off += maxf(PLATE_FROM_LANDING - p.length(), 0.0) + maxf(PLATE_FROM_TARGET - p.distance_to(target), 0.0)
				off += maxf(absf(p.x) - half, 0.0) + maxf(absf(p.y) - half, 0.0)
				if not open_at(cell_at(p, Vector2i.ONE), Vector2i.ONE, 1):
					off += 20.0
			if off < best_off:
				best_off = off
				best = [a, b]
			if off <= 0.0:
				break
		for p: Vector2 in best:
			var stood: Variant = put_near("salt_plate", p.clamp(Vector2(-half, -half), Vector2(half, half)), 0, 6, 1)
			if stood is Vector2:
				plates.append(stood)

	# --- The backbone ------------------------------------------------------------------------------------------------

	func backbone() -> void:
		var mid := layout.total / 2
		var length := 0
		for part: Array in BACKBONE:
			length += int(part[2])
		var along_x := false
		var head_high := false
		var across := mid
		var along := mid
		var rot := 0
		# Where it lies is drawn again until its skull has room: the head is never missing.
		for attempt in 24:
			along_x = rng.randf() < 0.5
			head_high = rng.randf() < 0.5
			var side := 1 if rng.randf() < 0.5 else -1
			across = mid + side * rng.randi_range(5, 8)
			along = mid - length / 2 + rng.randi_range(-2, 2)
			rot = (1 if along_x else 0) + (2 if head_high else 0)
			var head := _bone_cell(BACKBONE[0], along, across, along_x, head_high)
			if in_map(head, Vector2i(3, 3)) and open_at(head, Vector2i(3, 3)):
				break
		for part: Array in BACKBONE:
			var tag: String = part[0]
			var at := along
			along += int(part[2])
			if tag == "" or tag == "salt_spine_low":
				across += rng.randi_range(-1, 1)
			if tag == "":
				continue
			var piece := pick(tag)
			if piece == null:
				continue
			var cell := _bone_cell(part, at, across, along_x, head_high)
			var size := turned(piece, rot)
			if in_map(cell, size) and open_at(cell, size):
				add(piece, cell, rot)

	## The first cell of a part of the backbone that begins `along` it, its head at the far end with `head_high`.
	func _bone_cell(part: Array, along: int, across: int, along_x: bool, head_high: bool) -> Vector2i:
		var wide := int(part[1])
		var long := int(part[2])
		var a := along if not head_high else (layout.total / 2) * 2 - along - long + 1
		return Vector2i(a, across - wide / 2) if along_x else Vector2i(across - wide / 2, a)

	# --- Islands of cover ---------------------------------------------------------------------------------------------

	func islands() -> void:
		var spots: Array[Vector2] = []
		var count := (MAP_BLOCKS - 2) / ISLAND_STEP + 1
		for j in count:
			for i in count:
				var cell := Vector2i(layout.ring_blocks + 3 + i * ISLAND_STEP + rng.randi_range(-2, 2),
					layout.ring_blocks + 3 + j * ISLAND_STEP + rng.randi_range(-2, 2))
				var at := world_of(cell, Vector2i.ONE)
				if not in_map(cell, Vector2i.ONE) or at.length() < 42.0 or at.distance_to(target) < 36.0 \
						or at.distance_to(court) < 40.0 or plates.any(func(p: Vector2) -> bool: return at.distance_to(p) < 30.0):
					continue
				spots.append(at)
		for k in range(spots.size() - 1, 0, -1):
			var o := rng.randi_range(0, k)
			var held := spots[k]
			spots[k] = spots[o]
			spots[o] = held
		_great_works(spots)
		for at: Vector2 in spots:
			if rng.randf() >= BARE:
				_island(at)
		for i in 3:
			_alone("salt_needle", 2)
		for i in 8:
			_alone("salt_small", 1)
		_alone("salt_ribs", 1)
		_alone("salt_ribs", 1)

	## The great works take the places furthest from one another, so no two are seen side by side; the first stands
	## where it is met early. Takes what it used out of `spots`.
	func _great_works(spots: Array[Vector2]) -> void:
		var held: Array[Vector2] = [Vector2.ZERO, target]
		for n in WORKS.size():
			if spots.is_empty():
				return
			var best := 0
			var best_score := -INF
			for k in spots.size():
				var at := spots[k]
				var score := INF
				for other: Vector2 in held:
					score = minf(score, at.distance_to(other))
				if n == 0:
					score = -absf(at.length() - 75.0)
				if score > best_score:
					best_score = score
					best = k
			var at := spots[best]
			spots.remove_at(best)
			held.append(at)
			# Faces turn towards the landing.
			var stood: Variant = put_near(WORKS[n], at, facing(at, Vector2.ZERO), 3, 1)
			if stood is Vector2:
				for i in rng.randi_range(1, 2):
					_beside("salt_small" if i == 0 else "salt_spires", stood)

	func _island(at: Vector2) -> void:
		var roll := rng.randf()
		var rot := rng.randi_range(0, 3)
		var tags: Array[String] = []
		var first := "salt_small"
		if roll < 0.44:
			first = "salt_ridge"
			tags = ["salt_spires", "salt_small"]
		elif roll < 0.62:
			first = "salt_stand"
			tags = ["salt_small"]
		elif roll < 0.84:
			first = "salt_spires"
			tags = ["salt_spires", "salt_small"]
		else:
			tags = ["salt_small"]
		var stood: Variant = put_near(first, at, rot, 2, 1)
		if stood is Vector2:
			for tag in tags:
				if rng.randf() < 0.75:
					_beside(tag, stood)

	## A smaller thing a few blocks from `at`.
	func _beside(tag: String, at: Vector2) -> void:
		put_near(tag, at + direction() * rng.randf_range(14.0, 26.0), rng.randi_range(0, 3), 1)

	## One on its own, anywhere far from the rest.
	func _alone(tag: String, margin: int) -> void:
		var half := MAP_BLOCKS * BLOCK * 0.5 - 12.0
		for i in 30:
			var at := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
			var cell := cell_at(at, Vector2i.ONE)
			if open_at(cell, Vector2i.ONE, margin + 1) and put_near(tag, at, rng.randi_range(0, 3), 1, margin) != null:
				return

	## Beyond the border: what the eye finds behind the last of what can be walked to.
	func beyond() -> void:
		var tags: Array[String] = ["salt_stand", "salt_ridge", "salt_spires", "salt_needle", "salt_ribs", "salt_spires"]
		var outer := layout.outer_half() - 12.0
		var inner := layout.map_half() + 16.0
		for i in 70:
			var at := Vector2(rng.randf_range(-outer, outer), rng.randf_range(-outer, outer))
			var tag := tags[rng.randi() % tags.size()]
			var rot := rng.randi_range(0, 3)
			if maxf(absf(at.x), absf(at.y)) < inner:
				continue
			var piece := pick(tag)
			if piece == null:
				continue
			var size := turned(piece, rot)
			var cell := cell_at(at, size)
			if open_at(cell, size, 1) and not in_map(cell, size):
				add(piece, cell, rot)

	# --- Terraces ------------------------------------------------------------------------------------------------------

	## Low flat-topped steps of salt, laid into the ground after everything that stands on it has its place.
	func terraces() -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		var reach := MAP_BLOCKS * BLOCK * 0.5 - 30.0
		var made := 0
		for attempt in 120:
			if made >= TERRACES:
				return
			var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
			var long := rng.randf_range(11.0, 19.0)
			var wide := rng.randf_range(8.0, 13.0)
			var way := direction()
			var tiers := 2 if rng.randf() < 0.4 else 1
			var wobble := rng.randi()
			var r := long + RUN + 4.0
			var first := Vector2i(floori((at.x - r) / BLOCK + layout.total * 0.5), floori((at.y - r) / BLOCK + layout.total * 0.5))
			var last := Vector2i(floori((at.x + r) / BLOCK + layout.total * 0.5), floori((at.y + r) / BLOCK + layout.total * 0.5))
			var span := last - first + Vector2i.ONE
			if not open_at(first, span):
				continue
			made += 1
			take(first, span)
			for j in range(maxi(floori(at.y - r + half), 0), mini(ceili(at.y + r + half), n - 1) + 1):
				for i in range(maxi(floori(at.x - r + half), 0), mini(ceili(at.x + r + half), n - 1) + 1):
					var x := -half + i
					var z := -half + j
					var u := (x - at.x) * way.x + (z - at.y) * way.y
					var v := (z - at.y) * way.x - (x - at.x) * way.y
					var edge := (LevelNoise.fbm(x, z, 17.0, 2, wobble) - 0.5) * 0.34
					var rise := 0.0
					for t in tiers:
						var k := 1.0 - 0.45 * t
						var d := sqrt(u * u / (long * long * k * k) + v * v / (wide * wide * k * k)) + edge
						rise += TIER * clampf(1.0 - (d - 1.0) * wide * k / RUN, 0.0, 1.0)
					layout.terrain[j * n + i] += rise


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.rng.seed = run_seed ^ SALT
	plan.layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	plan.layout.placements.clear()
	var sorted := pieces.duplicate()
	sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
	var by_id := {}
	for p: LevelPieceDef in sorted:
		by_id[p.id] = p
		if p.weight <= 0.0:
			continue
		for tag: String in p.tags:
			if not plan.by_tag.has(tag):
				plan.by_tag[tag] = []
			plan.by_tag[tag].append(p)
	plan.sites()
	plan.backbone()
	plan.court_and_plates()
	plan.islands()
	plan.beyond()
	var full := LevelGenerator.complete_rules(rules)
	var layout := plan.layout
	layout.macro_seed = (run_seed * 7 + 13) & 0x7FFFFFFF
	layout.macro_amplitude = float(full.macro_amplitude)
	layout.macro_wavelength = float(full.macro_wavelength)
	layout.far_rise = FAR_RISE
	LevelTerrain.compose(layout, by_id, full, run_seed)
	plan.terraces()
	layout.lowest = -2.0
	layout.highest = TIER * 2.0 + 2.0
	return layout
