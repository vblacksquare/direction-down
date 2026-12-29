extends RefCounted
## The plan of the Salt Waste (PlanetDef.generator of planet_salt_waste.gd): the floor of a sea that is gone. It is
## flat and white, so it is framed and led through: a different giant in each of the four directions from the landing,
## the cliffs of the dried shore along one side, a dead river bed with a thread of brine across the whole of it, old
## roads to what matters, pressure ridges in polygons, and between them brine lakes, sunk basins, salt terraces, dunes
## and what lay on the bottom of the sea, never more than a short walk apart. A backbone as long as half the world
## lies across it, its skull at one end. Far apart are the two pressure plates and, away from both, the court with
## what they shut.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its
## `planets` takes its turn: salt_landing (3x3, flush, under the landing), salt_skull (3x3), salt_spine,
## salt_spine_low (1x2, along z), salt_spine_ribs (3x2); once in a world each the giants salt_colossus (4x4),
## salt_ring (5x5), salt_beacon, salt_stack, salt_bell, salt_mooring (3x3), salt_sluice (4x3); the works salt_head
## (3x3), salt_hand (2x2), salt_steps (3x3), salt_colonnade (2x2); salt_cliff (along x, its face towards +z); the
## land salt_lake, salt_basin, salt_terrace, salt_lane, salt_dune_long, salt_dune, salt_shelf, salt_pool; salt_scene
## and salt_mark (what is walked to), salt_press, salt_hummock, salt_pool_small, salt_ridge, salt_spires, salt_stand,
## salt_small, salt_needle, salt_ribs; salt_court (3x3, the sealed work stands in its middle) and salt_plate (1x1, a
## plate lies in its middle).
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order, and
## of arithmetic only + - * / sqrt, which every machine rounds the same).

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
## The seed of the plan, mixed with the run's.
const SALT := 0x53414C54
const DIR := "res://mods/core/level/salt_waste/props/"
## The boss's ground and the court of the sealed work, metres from the landing.
const TARGET_FAR := Vector2(135.0, 165.0)
const COURT_FAR := Vector2(90.0, 135.0)
## The plates: how far apart, from the court, from the landing and from the boss's ground, metres.
const PLATES_APART := Vector2(90.0, 130.0)
const PLATE_TO_COURT := Vector2(55.0, 110.0)
const PLATE_FROM_LANDING := 48.0
const PLATE_FROM_TARGET := 45.0
## The giants. Four of them stand one to each quarter of the sky as seen from the landing, the rest far apart.
const GIANTS: Array[String] = ["salt_colossus", "salt_ring", "salt_beacon", "salt_stack", "salt_sluice", "salt_bell",
	"salt_mooring"]
const GIANT_FAR := Vector2(72.0, 96.0)
## How far out the giant stands in the quarter the backbone lies in, so that it rises behind the bones.
const GIANT_BEHIND := Vector2(115.0, 138.0)
const WORKS: Array[String] = ["salt_head", "salt_hand", "salt_steps", "salt_colonnade", "salt_steps", "salt_colonnade",
	"salt_hand"]
## The large shapes of the land and how many of each.
const LANDS: Array = [["salt_lake", 1], ["salt_basin", 3], ["salt_terrace", 4], ["salt_lane", 2], ["salt_dune_long", 2],
	["salt_dune", 4], ["salt_shelf", 2], ["salt_pool", 4]]
## What fills the places left between them, drawn in turns after every composed scene has had one.
const FILL: Array[String] = ["salt_press", "salt_ridge", "salt_mark", "salt_dune", "salt_stand", "salt_press",
	"salt_hummock", "salt_mark", "salt_spires", "salt_pool_small"]
## Places for scenes are this many blocks apart.
const SPOT_STEP := 4
## The backbone from its head on: the tag, how many blocks across and along; "" is a break in it.
const BACKBONE: Array = [["salt_skull", 3, 3], ["salt_spine", 1, 2], ["salt_spine_ribs", 3, 2], ["salt_spine_ribs", 3, 2],
	["salt_spine", 1, 2], ["", 1, 2], ["salt_spine_low", 1, 2], ["salt_spine", 1, 2], ["salt_spine_ribs", 3, 2],
	["salt_spine", 1, 2], ["", 1, 2], ["salt_spine_low", 1, 2]]
## The dead river: the half width of its bed, the width of each bank and its depth; the brine lies under BRINE_Y.
const BED := 4.0
const BANK := 5.0
const BED_DEPTH := 1.3
const BRINE_Y := -1.05
## A drift is at its full height this far from the river's banks, and gone beside them.
const DRIFT_FADE := 7.5
const SHORE := 0.3
## The side of the square of open floor that has one large shape of its own, metres.
const FORM_EVERY := 21.0
## How high the low hills far off may stand, as a share of the other planets'.
const FAR_RISE := 0.12


class _Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var layout: LevelGenerator.Layout
	## _clear_map(), for the shaping of the floor.
	var clear := PackedFloat64Array()
	## Tag -> pieces with it, sorted by id.
	var by_tag: Dictionary = {}
	## Tag -> those of them not yet taken in turn.
	var decks: Dictionary = {}
	## Cells (Vector2i) something stands on.
	var taken: Dictionary = {}
	## Cells the river bed runs through: nothing is put on them.
	var bed: Dictionary = {}
	var target := Vector2.ZERO
	var court := Vector2.ZERO
	var plates: Array[Vector2] = []
	## The middles of what has been placed to be walked to, so that the next goes away from them.
	var held: Array[Vector2] = []
	var river := PackedVector2Array()
	var roads: Array[PackedVector2Array] = []
	## Towards the side of the map the backbone lies on, and the one the dried shore is on.
	var bones_way := Vector2.ZERO
	var shore_way := Vector2.ZERO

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
				var c := Vector2i(x, z)
				if taken.has(c):
					return false
				if bed.has(c) and x >= cell.x and x < cell.x + size.x and z >= cell.y and z < cell.y + size.y:
					return false
		return true

	func take(cell: Vector2i, size: Vector2i) -> void:
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true

	func pick(tag: String) -> LevelPieceDef:
		var list: Array = by_tag.get(tag, [])
		return null if list.is_empty() else list[rng.randi() % list.size()]

	## The pieces of a tag in turn: none twice before every one was had.
	func next_of(tag: String) -> LevelPieceDef:
		var deck: Array = decks.get(tag, [])
		if deck.is_empty():
			deck = by_tag.get(tag, []).duplicate()
			for k in range(deck.size() - 1, 0, -1):
				var o := rng.randi_range(0, k)
				var kept: Variant = deck[k]
				deck[k] = deck[o]
				deck[o] = kept
			decks[tag] = deck
		return null if deck.is_empty() else deck.pop_back()

	func turned(piece: LevelPieceDef, rot: int) -> Vector2i:
		return Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size

	func add(piece: LevelPieceDef, cell: Vector2i, rot: int) -> void:
		var size := turned(piece, rot)
		var mid := world_of(cell, size)
		layout.placements.append({"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3(mid.x, 0.0, mid.y), "kind": "piece", "lift": 0.0, "props": true})
		take(cell, size)

	## Puts `piece` on the free place nearest to `at`, up to `reach` blocks away. Returns where it stands, or null.
	## `fits`, where given, says of the middle of a free place whether it will do.
	func put(piece: LevelPieceDef, at: Vector2, rot: int, reach: int = 2, margin: int = 0,
			fits := Callable()) -> Variant:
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
					if in_map(cell, size) and open_at(cell, size, margin) \
							and (not fits.is_valid() or fits.call(world_of(cell, size))):
						add(piece, cell, rot)
						return world_of(cell, size)
		return null

	func put_near(tag: String, at: Vector2, rot: int, reach: int = 2, margin: int = 0) -> Variant:
		return put(pick(tag), at, rot, reach, margin)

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

	func shuffle(list: Array) -> void:
		for k in range(list.size() - 1, 0, -1):
			var o := rng.randi_range(0, k)
			var kept: Variant = list[k]
			list[k] = list[o]
			list[o] = kept

	# --- The fixed places -------------------------------------------------------------------------------------------

	func sites() -> void:
		var mid := layout.total / 2
		# The landing: nothing on it or right beside it but the round sunk flush under the party.
		for z in range(mid - 1, mid + 2):
			for x in range(mid - 1, mid + 2):
				layout.placements.append({"id": "flat", "cell": Vector2i(x, z), "rot": 0, "size": Vector2i.ONE,
					"center": Vector3((x - mid) * BLOCK, 0.0, (z - mid) * BLOCK), "kind": "spawn", "lift": 0.0, "props": true})
		var round_ := pick("salt_landing")
		if round_ != null:
			add(round_, Vector2i(mid - 1, mid - 1), 0)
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
		var put_at: Variant = put_near("salt_court", at, 0, 4, 1)
		court = put_at if put_at is Vector2 else at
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
		held.assign([Vector2.ZERO, target, court])
		held.append_array(plates)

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
			bones_way = Vector2(0.0, side) if along_x else Vector2(side, 0.0)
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

	# --- The giants -----------------------------------------------------------------------------------------------------

	## One to each quarter of the sky as seen from the landing. Returns those that are left.
	func landmarks() -> Array:
		var left: Array = GIANTS.duplicate()
		shuffle(left)
		for way: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
			var far := GIANT_BEHIND if way == bones_way else GIANT_FAR
			var side := Vector2(-way.y, way.x)
			var tag: String = left.pop_back()
			var piece := pick(tag)
			# The search round a taken spot may slide it far: it must stay in its quarter, and near enough to be seen.
			var in_sight := func(p: Vector2) -> bool: return p.dot(way) > absf(p.dot(side)) and p.length() < 168.0
			for i in 48:
				# Where the court or the boss's ground has its place, further out or in and more to one side.
				var wide := 0.0 if i < 16 else 24.0
				var out := rng.randf_range(far.x - wide, minf(far.y + wide, 142.0))
				var at := way * out + side * clampf(rng.randf_range(-28.0 - wide, 28.0 + wide), -0.75 * out, 0.75 * out)
				var stood: Variant = put(piece, at, facing(at, Vector2.ZERO), 2 if i < 16 else 4, 0, in_sight)
				if stood is Vector2:
					held.append(stood)
					break
		return left

	# --- The dried shore --------------------------------------------------------------------------------------------------

	## A line of cliffs along one side of the map, their faces to what was the water.
	func shore() -> void:
		var ways: Array = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
		shuffle(ways)
		shore_way = ways[0]
		for way: Vector2 in ways:
			if way.dot(target.normalized()) < 0.45 and way != bones_way:
				shore_way = way
				break
		var along := Vector2(-shore_way.y, shore_way.x)
		var rot := 0
		if shore_way.x < -0.5:
			rot = 1
		elif shore_way.y > 0.5:
			rot = 2
		elif shore_way.x > 0.5:
			rot = 3
		var half := MAP_BLOCKS * BLOCK * 0.5
		var at := -half + 12.0
		var out := rng.randf_range(166.0, 180.0)
		while at < half - 20.0:
			var piece := next_of("salt_cliff")
			if piece == null:
				return
			var long := piece.size.x * BLOCK
			out = clampf(out + rng.randf_range(-14.0, 14.0), 158.0, 190.0)
			var mid := shore_way * out + along * (at + long * 0.5)
			var size := turned(piece, rot)
			var cell := cell_at(mid, size)
			if in_map(cell, size) and open_at(cell, size):
				add(piece, cell, rot)
				held.append(world_of(cell, size))
			at += long + (0.0 if rng.randf() < 0.6 else rng.randf_range(8.0, 22.0))

	# --- The dead river and the old roads ----------------------------------------------------------------------------------

	## A way from `from` to `to` that wanders, as points a few metres apart (a smooth line through points drawn
	## round the straight one).
	func wander(knots: Array[Vector2], step: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for k in knots.size() - 1:
			var a := knots[maxi(k - 1, 0)]
			var b := knots[k]
			var c := knots[k + 1]
			var d := knots[mini(k + 2, knots.size() - 1)]
			var count := maxi(ceili(b.distance_to(c) / step), 1)
			for n in count:
				var t := float(n) / count
				out.append(0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
					+ (3.0 * b - a - 3.0 * c + d) * t * t * t))
		out.append(knots[knots.size() - 1])
		return out

	## Where the river ran: across the whole world, past the landing, on the other side of it from the backbone. It is
	## drawn before the giants and the shore, which then stand clear of its bed.
	func river_bed() -> void:
		var side := -bones_way
		var way := Vector2(-side.y, side.x)
		var off := rng.randf_range(40.0, 54.0)
		var knots: Array[Vector2] = []
		for k in range(-6, 7):
			knots.append(way * (k * 44.0) + side * (off + rng.randf_range(-20.0, 20.0)))
		# No two points of it further apart than a few metres, or something could be put into the gap.
		river = _filled(_bent(wander(knots, 3.0), way, side, off), 3.0)
		for p: Vector2 in river:
			var reach := BED + 3.0
			var from := cell_at(p - Vector2(reach, reach) + Vector2(BLOCK, BLOCK) * 0.5, Vector2i.ONE)
			var to := cell_at(p + Vector2(reach, reach) - Vector2(BLOCK, BLOCK) * 0.5, Vector2i.ONE)
			for z in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					bed[Vector2i(x, z)] = true

	## The line with points put in wherever two stand more than `step` apart.
	func _filled(line: PackedVector2Array, step: float) -> PackedVector2Array:
		var out := PackedVector2Array([line[0]])
		for k in range(1, line.size()):
			var a := line[k - 1]
			var count := maxi(ceili(a.distance_to(line[k]) / step), 1)
			for n in range(1, count + 1):
				out.append(a.lerp(line[k], float(n) / count))
		return out

	## The line bent round the landing, the boss's ground, the court and the plates: round each on one side of it.
	func _bent(line: PackedVector2Array, way: Vector2, side: Vector2, off: float) -> PackedVector2Array:
		# Where each stands and how near the middle of the bed may come to it. The boss's ground last: it has the last word.
		var round_: Array = [[Vector2.ZERO, 38.0], [court, 30.0]]
		for p: Vector2 in plates:
			round_.append([p, 20.0])
		round_.append([target, (layout.target_rect.size.x * 0.5 + BLOCK) * 1.3 + BED])
		for turn in 8:
			for k in line.size():
				for stone: Array in round_:
					var at: Vector2 = stone[0]
					var keep: float = stone[1]
					var u := absf((line[k] - at).dot(way))
					if u >= keep * 2.0:
						continue
					var go := 1.0 if at.dot(side) <= off else -1.0
					# A long gentle swell round it, never less than the circle itself; it dies out further along.
					var q := 1.0 - u * u / (4.0 * keep * keep)
					var short := keep * q * q - (line[k] - at).dot(side) * go
					if short > 0.0:
						line[k] += side * (go * short * clampf((keep * 2.0 - u) / keep, 0.0, 1.0))
			if turn < 7:
				for k in range(1, line.size() - 1):
					line[k] = (line[k - 1] + line[k] * 2.0 + line[k + 1]) * 0.25
		return line

	## Roads of the ancients from the landing to what is out there.
	func old_roads() -> void:
		var ends: Array[Vector2] = [court, target]
		ends.append_array(plates)
		for goal: Vector2 in ends:
			var from := court if goal in plates else goal.normalized() * 15.0
			var span := goal - from
			var side := Vector2(-span.y, span.x).normalized()
			var knots: Array[Vector2] = [from, from + span * 0.33 + side * rng.randf_range(-14.0, 14.0),
				from + span * 0.67 + side * rng.randf_range(-14.0, 14.0), goal - span.normalized() * 8.0]
			roads.append(wander(knots, 2.0))

	# --- Places between ---------------------------------------------------------------------------------------------------

	## Where something could be met: a loose grid over the map, away from the fixed places, in no order.
	func spots() -> Array[Vector2]:
		var out: Array[Vector2] = []
		var count := (MAP_BLOCKS - 2) / SPOT_STEP + 1
		for j in count:
			for i in count:
				var cell := Vector2i(layout.ring_blocks + 1 + i * SPOT_STEP + rng.randi_range(-1, 1),
					layout.ring_blocks + 1 + j * SPOT_STEP + rng.randi_range(-1, 1))
				var at := world_of(cell, Vector2i.ONE)
				if not in_map(cell, Vector2i.ONE) or at.length() < 40.0 or at.distance_to(target) < 34.0 \
						or at.distance_to(court) < 30.0 or plates.any(func(p: Vector2) -> bool: return at.distance_to(p) < 22.0):
					continue
				out.append(at)
		shuffle(out)
		return out

	## Puts a piece on the spot furthest from all that is held, and takes the spot.
	func put_apart(piece: LevelPieceDef, free: Array[Vector2], margin: int, attempts: int = 4) -> void:
		if piece == null:
			return
		for attempt in attempts:
			if free.is_empty():
				return
			var best := 0
			var best_score := -INF
			for k in free.size():
				var near := INF
				for other: Vector2 in held:
					near = minf(near, free[k].distance_squared_to(other))
				if near > best_score:
					best_score = near
					best = k
			var at := free[best]
			free.remove_at(best)
			var stood: Variant = put(piece, at, facing(at, Vector2.ZERO), 3, margin)
			if stood is Vector2:
				held.append(stood)
				return

	## The nearest layer round the landing: something small in each quarter, between the party and the giant.
	func foreground() -> void:
		for way: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
			var side := Vector2(-way.y, way.x)
			for turn: float in [-1.0, 1.0]:
				var tag := "salt_scene" if turn > 0.0 else "salt_mark"
				var piece := next_of(tag)
				for i in 8:
					var at := way * rng.randf_range(32.0, 46.0) + side * turn * rng.randf_range(10.0, 30.0)
					var stood: Variant = put(piece, at, facing(at, Vector2.ZERO), 1, 0)
					if stood is Vector2:
						held.append(stood)
						break

	## The boss's ground is open, and stood round: tall marks on every side of it, so the fight has a place.
	func arena() -> void:
		var reach := layout.target_rect.size.x * 0.5
		var tags: Array[String] = ["salt_needle", "salt_mark", "salt_spires", "salt_needle", "salt_mark", "salt_press",
			"salt_spires", "salt_scene"]
		var ways: Array[Vector2] = [Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0, 1), Vector2(-0.7, 0.7), Vector2(-1, 0),
			Vector2(-0.7, -0.7), Vector2(0, -1), Vector2(0.7, -0.7)]
		for i in ways.size():
			var at := target + ways[i] * (reach + rng.randf_range(16.0, 26.0))
			var stood: Variant = put(next_of(tags[i]), at, facing(at, target), 1, 0)
			if stood is Vector2:
				held.append(stood)

	func between() -> void:
		river_bed()
		var left := landmarks()
		shore()
		old_roads()
		foreground()
		arena()
		var free := spots()
		# The other giants first, while there is room to stand them far from the four.
		for tag: String in left:
			put_apart(pick(tag), free, 0, 24)
		for land: Array in LANDS:
			for i in int(land[1]):
				put_apart(next_of(land[0]), free, 0)
		for tag: String in WORKS:
			put_apart(next_of(tag), free, 1)
		# Every composed scene that has not stood yet, then the rest by turns.
		var scenes := (decks.get("salt_scene", []) as Array).size()
		var turn := 0
		for at: Vector2 in free:
			var piece: LevelPieceDef
			if scenes > 0 and turn % 2 == 0:
				piece = next_of("salt_scene")
				scenes -= 1
			else:
				piece = next_of(FILL[turn % FILL.size()])
			turn += 1
			# Fronts look back the way the party came.
			var stood: Variant = put(piece, at, facing(at, Vector2.ZERO), 1, 0)
			if stood is Vector2 and rng.randf() < 0.3:
				_beside("salt_small", stood)
		for i in 3:
			_alone("salt_needle", 2)
		for i in 6:
			_alone("salt_small", 1)
		_alone("salt_ribs", 1)
		_alone("salt_ribs", 1)

	## A smaller thing a few blocks from `at`.
	func _beside(tag: String, at: Vector2) -> void:
		put_near(tag, at + direction() * rng.randf_range(12.0, 22.0), rng.randi_range(0, 3), 1)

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
		var tags: Array[String] = ["salt_stand", "salt_ridge", "salt_spires", "salt_needle", "salt_cliff", "salt_spires",
			"salt_cliff", "salt_dune"]
		var outer := layout.outer_half() - 12.0
		var inner := layout.map_half() + 16.0
		for i in 90:
			var at := Vector2(rng.randf_range(-outer, outer), rng.randf_range(-outer, outer))
			var tag := tags[rng.randi() % tags.size()]
			var rot := facing(at, Vector2.ZERO)
			# The cliffs' face is on the other side from a piece's front.
			rot = (rot + 2) % 4 if tag == "salt_cliff" else rot
			if maxf(absf(at.x), absf(at.y)) < inner:
				continue
			var piece := pick(tag)
			if piece == null:
				continue
			var size := turned(piece, rot)
			var cell := cell_at(at, size)
			if open_at(cell, size, 1) and not in_map(cell, size):
				add(piece, cell, rot)

	# --- What is drawn into the ground ------------------------------------------------------------------------------------

	## How much of the ground's own shaping a sample keeps: none within a piece's block, all of it `fade` metres off.
	func _clear_of(x: float, z: float, fade: float) -> float:
		var bx := floori(x / BLOCK + layout.total * 0.5)
		var bz := floori(z / BLOCK + layout.total * 0.5)
		var best := fade
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var cell := Vector2i(bx + dx, bz + dz)
				if not taken.has(cell):
					continue
				var mid := world_of(cell, Vector2i.ONE)
				var ox := maxf(absf(x - mid.x) - BLOCK * 0.5, 0.0)
				var oz := maxf(absf(z - mid.y) - BLOCK * 0.5, 0.0)
				best = minf(best, sqrt(ox * ox + oz * oz))
		return best / fade

	## _clear_of(x, z, 3.0) for every sample, made once after the pieces are down: the shaping of the floor asks it
	## hundreds of thousands of times, and only the samples beside a taken block are under 1.
	func _clear_map() -> PackedFloat64Array:
		var n := layout.samples()
		var half := layout.outer_half()
		var out := PackedFloat64Array()
		out.resize(n * n)
		out.fill(1.0)
		for cell: Vector2i in taken:
			var mid := world_of(cell, Vector2i.ONE)
			var reach := BLOCK * 0.5 + 3.0
			for j in range(maxi(floori(mid.y - reach + half), 0), mini(ceili(mid.y + reach + half), n - 1) + 1):
				var oz := maxf(absf(j - half - mid.y) - BLOCK * 0.5, 0.0)
				for i in range(maxi(floori(mid.x - reach + half), 0), mini(ceili(mid.x + reach + half), n - 1) + 1):
					var ox := maxf(absf(i - half - mid.x) - BLOCK * 0.5, 0.0)
					var key := j * n + i
					out[key] = minf(out[key], sqrt(ox * ox + oz * oz) / 3.0)
		return out

	## Sample -> distance to a line, for those within `reach` of it.
	func _round_line(line: PackedVector2Array, reach: float) -> Dictionary:
		var out := {}
		var n := layout.samples()
		var half := layout.outer_half()
		for k in line.size() - 1:
			var a := line[k]
			var b := line[k + 1]
			var way := b - a
			var long := maxf(way.length_squared(), 0.0001)
			for j in range(maxi(floori(minf(a.y, b.y) - reach + half), 0), mini(ceili(maxf(a.y, b.y) + reach + half), n - 1) + 1):
				for i in range(maxi(floori(minf(a.x, b.x) - reach + half), 0), mini(ceili(maxf(a.x, b.x) + reach + half), n - 1) + 1):
					var p := Vector2(i - half, j - half)
					var d := p.distance_to(a + way * clampf((p - a).dot(way) / long, 0.0, 1.0))
					var key := j * n + i
					if d < reach and d < out.get(key, reach):
						out[key] = d
		return out

	func ground(run_seed: int) -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		layout.tones.resize(n * n)
		layout.tones.fill(0.0)
		_carve_river(run_seed)
		clear = _clear_map()
		_pressure_patches(run_seed)
		_crust_forms(run_seed)
		for road: PackedVector2Array in roads:
			var near := _round_line(road, 2.4)
			for key: int in near:
				var d: float = near[key]
				var x := key % n - half
				var z := key / n - half
				# Two ruts, packed dark, lost here and there under the salt.
				if d > 0.5 and d < 1.9 and LevelNoise.fbm(x, z, 9.0, 2, run_seed + 5) > 0.42:
					layout.tones[key] = minf(layout.tones[key], -0.42)
			var since := 0.0
			for k in road.size() - 1:
				since += road[k].distance_to(road[k + 1])
				if since > 9.0:
					since = 0.0
					var p := road[k]
					if rng.randf() < 0.7 and absf(layout.terrain_at(p.x, p.y)) < 0.03 and _clear_of(p.x, p.y, 3.0) >= 1.0:
						_model("track_a" if rng.randf() < 0.5 else "track_b", p, road[k + 1] - p, 0.0)

	## A flat thing without collision, turned along `way`.
	func _model(model_name: String, at: Vector2, way: Vector2, y: float) -> void:
		var d := way.normalized()
		var basis := Basis(Vector3(d.x, 0.0, d.y), Vector3.UP, Vector3(-d.y, 0.0, d.x))
		layout.models.append({"path": DIR + model_name + ".glb", "transform": Transform3D(basis, Vector3(at.x, y, at.y))})

	func _carve_river(run_seed: int) -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		var near := _round_line(river, BED + BANK + 3.0)
		for key: int in near:
			var d: float = near[key]
			var x := key % n - half
			var z := key / n - half
			var keep := _clear_of(x, z, 4.0)
			if keep <= 0.0:
				continue
			var t := clampf((d - BED) / BANK, 0.0, 1.0)
			var fall := 1.0 - t * t * (3.0 - 2.0 * t)
			# The old current cut deeper in some reaches than in others.
			var deep := LevelNoise.fbm(x, z, 46.0, 2, run_seed + 3)
			var cut := BED_DEPTH * fall * (0.75 + 0.5 * deep) * keep
			var lip := maxf(1.0 - absf(d - BED - BANK - 1.0) / 1.6, 0.0) * 0.22 * keep
			layout.terrain[key] += lip - cut
			if d < BED + 1.0:
				layout.tones[key] = -0.34 * keep
			elif lip > 0.06:
				layout.tones[key] = 0.3 * keep
			# A thread of brine lies in the deeper reaches still. Its sheet runs on into the banks until the ground comes
			# up through it, so that the shore is the line of the ground and not the steps of the samples.
			if layout.terrain[key] < BRINE_Y + SHORE:
				layout.water[key] = BRINE_Y

	## The crust has grown against itself: patches of polygons of many sizes, a low rim round each.
	func _pressure_patches(run_seed: int) -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		var reach := MAP_BLOCKS * BLOCK * 0.5 - 40.0
		var made := 0
		for attempt in 140:
			if made >= 16:
				return
			var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
			if at.length() < 46.0 or at.distance_to(target) < 45.0:
				continue
			made += 1
			var radius := rng.randf_range(28.0, 46.0)
			var cell := rng.randf_range(9.0, 17.0)
			var count := ceili(radius * 2.0 / cell) + 2
			var corner := at - Vector2.ONE * (count * cell * 0.5)
			var seeds := PackedVector2Array()
			for j in count:
				for i in count:
					seeds.append(corner + Vector2(i + rng.randf_range(0.1, 0.9), j + rng.randf_range(0.1, 0.9)) * cell)
			for gz in range(maxi(floori(at.y - radius + half), 0), mini(ceili(at.y + radius + half), n - 1) + 1):
				for gx in range(maxi(floori(at.x - radius + half), 0), mini(ceili(at.x + radius + half), n - 1) + 1):
					var p := Vector2(gx - half, gz - half)
					var edge := p.distance_to(at) / radius
					if edge >= 1.0:
						continue
					var key := gz * n + gx
					if layout.terrain[key] < -0.1 or layout.terrain[key] > 0.1:
						continue
					var keep := clear[key] * clampf((1.0 - edge) * 3.0, 0.0, 1.0)
					if keep <= 0.0:
						continue
					var ci := floori((p.x - corner.x) / cell)
					var cj := floori((p.y - corner.y) / cell)
					var first := INF
					var second := INF
					for dj in range(maxi(cj - 1, 0), mini(cj + 2, count)):
						for di in range(maxi(ci - 1, 0), mini(ci + 2, count)):
							var s := seeds[dj * count + di]
							var d := p.distance_squared_to(s)
							if d < first:
								second = first
								first = d
							elif d < second:
								second = d
					var gap := sqrt(second) - sqrt(first)
					if gap >= 2.6:
						continue
					var rim := (1.0 - gap / 2.6) * keep
					# Pushed up hard in places, hardly at all in others: a ridge that breaks and goes on.
					var push := clampf(LevelNoise.fbm(p.x, p.y, 11.0, 2, run_seed + 11) * 2.4 - 0.7, 0.15, 1.0)
					layout.terrain[key] += 0.72 * rim * push
					layout.tones[key] = maxf(layout.tones[key], 0.6 * rim * push)

	## The open floor has larger shapes than its cracks: in many a square of ground where nothing stands, a drift the
	## wind has drawn out or a pool left in a hollow.
	func _crust_forms(run_seed: int) -> void:
		var half := MAP_BLOCKS * BLOCK * 0.5 - 12.0
		var own := RandomNumberGenerator.new()
		own.seed = run_seed * 31 + 7
		# The one wind of this world: every drift lies across it.
		var wind := Vector2.from_angle(own.randf() * TAU)
		# Sample -> how high a drift stands there; and the pools, dug when every drift is down.
		var drifted := {}
		var pools: Array[Dictionary] = []
		var x := -half
		while x < half:
			var z := -half
			while z < half:
				var at := Vector2(x, z) + Vector2(own.randf_range(4.0, FORM_EVERY - 4.0), own.randf_range(4.0, FORM_EVERY - 4.0))
				z += FORM_EVERY
				var kind := own.randf()
				if at.length() < 30.0 or at.distance_to(target) < 34.0 or _clear_of(at.x, at.y, 6.0) < 0.6:
					continue
				if kind < 0.5:
					_drift(at, wind.orthogonal().rotated(own.randf_range(-0.25, 0.25)), wind, own, drifted)
				elif kind < 0.75:
					pools.append({"at": at, "radius": own.randf_range(4.0, 8.0), "stretch": own.randf_range(0.55, 1.0),
							"turn": own.randf() * TAU, "seed": own.randi() % 100000})
			x += FORM_EVERY
		for pool: Dictionary in pools:
			_pool(pool, drifted)

	## A long bank of salt, bowed, its lee side the steeper. It runs out before it reaches the river's bank.
	func _drift(at: Vector2, way: Vector2, wind: Vector2, own: RandomNumberGenerator, drifted: Dictionary) -> void:
		var long := own.randf_range(7.0, 12.0)
		var wide := own.randf_range(3.5, 5.0)
		var high := own.randf_range(0.9, 1.2)
		var bow := own.randf_range(1.5, 4.0)
		# The stretches of the river it could come near.
		var banks: Array[PackedVector2Array] = []
		for k in river.size() - 1:
			var close := Geometry2D.get_closest_point_to_segment(at, river[k], river[k + 1])
			if at.distance_to(close) < (long + wide + bow) * 1.5 + BED + BANK + DRIFT_FADE:
				banks.append(PackedVector2Array([river[k], river[k + 1]]))
		_shape(at, long + wide + bow, func(key: int, p: Vector2, keep: float) -> void:
			var t := (p - at).dot(way) / long
			if absf(t) >= 1.0:
				return
			var across := (p - at).dot(wind) + bow * t * t
			var d := absf(across) / (wide * (0.8 if across > 0.0 else 1.25))
			if d >= 1.0:
				return
			var h := high * (1.0 - t * t) * pow(1.0 - d * d, 2.0) * keep
			for bank in banks:
				var off := p.distance_to(Geometry2D.get_closest_point_to_segment(p, bank[0], bank[1]))
				h = minf(h, high * smoothstep(BED + BANK + 1.5, BED + BANK + DRIFT_FADE, off))
			drifted[key] = float(drifted.get(key, 0.0)) + h
			layout.terrain[key] += h
			layout.tones[key] = maxf(layout.tones[key], 0.8 * h / high))

	## A shallow pan with brine standing in it, its shore as ragged as the ground. It shallows out where a drift lies
	## over it: nothing of a drift is cut off at its edge.
	func _pool(pool: Dictionary, drifted: Dictionary) -> void:
		var at: Vector2 = pool.at
		var radius: float = pool.radius
		# Only where the ground is level and dry: a pool never climbs.
		if absf(layout.terrain_at(at.x, at.y)) > 0.08 or _clear_of(at.x, at.y, 9.0) < 1.0:
			return
		_shape(at, radius * 1.7, func(key: int, p: Vector2, keep: float) -> void:
			# Under -0.4 it is the river's bed.
			if keep < 1.0 or layout.water[key] != LevelGenerator.WATER_NONE or layout.terrain[key] < -0.4:
				return
			var q := (p - at).rotated(float(pool.turn))
			q.y /= float(pool.stretch)
			var d := q.length() / (radius * (0.7 + 0.6 * LevelNoise.fbm(p.x, p.y, 7.0, 2, int(pool.seed))))
			var open := clampf(1.0 - float(drifted.get(key, 0.0)) / 0.35, 0.0, 1.0)
			if d < 1.0:
				layout.terrain[key] -= 0.55 * (1.0 - d * d) * open
				layout.water[key] = -0.16
				if open > 0.5:
					layout.tones[key] = -0.3
			elif d < 1.35:
				layout.terrain[key] += 0.1 * (1.0 - (d - 1.0) / 0.35) * open
				layout.tones[key] = maxf(layout.tones[key], 0.4 * open))

	## Runs `change`(sample, its place, how clear of everything it is) over the samples within `reach` of `at`, clear
	## of pieces. No sample is left out for its height: much of the open ground lies a little under the zero, and a
	## cut-off there would chop a form wherever the ground dips.
	func _shape(at: Vector2, reach: float, change: Callable) -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		for j in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
			for i in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
				var p := Vector2(i - half, j - half)
				var key := j * n + i
				if clear[key] > 0.0:
					change.call(key, p, clear[key])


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
	plan.between()
	plan.beyond()
	var full := LevelGenerator.complete_rules(rules)
	var layout := plan.layout
	layout.macro_seed = (run_seed * 7 + 13) & 0x7FFFFFFF
	layout.macro_amplitude = float(full.macro_amplitude)
	layout.macro_wavelength = float(full.macro_wavelength)
	layout.far_rise = FAR_RISE
	LevelTerrain.compose(layout, by_id, full, run_seed)
	plan.ground(run_seed)
	layout.lowest = -2.0
	layout.highest = 5.0
	return layout
