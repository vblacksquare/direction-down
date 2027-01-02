extends RefCounted
## The plan of the Barren Fields (PlanetDef.generator of planet_barren_fields.gd): an open yellow land where wheat has
## gone wild. In the middle an old floor of stones, where the ship comes down. Over all of it the land rises in long low
## ridges; a dry canal with banks cuts one quarter, an eroded gully another, the south-west is stepped in terraces. On
## four sides stand the things seen from everywhere, a worn way to each: a stone mill on a knoll, the ancients' ring,
## their broken tower and a gate with no wall. Between them: the halls of the ancients, each with smaller ruins round it,
## the sown fields where what came up was not sown, heaps and mounds, rock ribs on the ridges, and the wheat.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its `planets`
## takes its turn: bf_mill, bf_tower, bf_gateway (3x3), bf_ancients (5x5), bf_floor (3x3, lies under the landing), bf_hall
## (2x2 or 3x3: the large ruins), bf_scene (any size: the smaller ones), bf_mark (1x1, a standing stone), bf_stones (1x1),
## bf_land (any size: a shape of land, its heights are stamped into the ground), bf_heap (earth beside the canal),
## bf_outcrop (rock on a ridge). bf_ruin (3x3) and bf_tree (2x2) place a mod's piece once; the game has none of its own.
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order,
## only + - * / and sqrt in the ground). What the planet's device and its client look need is left in Layout.notes:
## "bf_sown", "bf_drifts" (dry weeds, reeds, stones: [x, z, half along, half across, yaw, kind, count]), "bf_ways" and
## "bf_wheat" (how thick the wheat stands, a byte every GRAIN metres, row by row from the lowest corner).
##
## The middle distance before the far things is barren_fields_framing.gd's.

const Chests := preload("res://mods/core/barren_fields_chests.gd")
const Levelling := preload("res://mods/core/barren_fields_levelling.gd")
const Framing := preload("res://mods/core/barren_fields_framing.gd")
const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
const SALT := 0x42415252
## The open land round the landing, in four parts that turn about it, cells. They are divided into lots: each gets one
## of the things that need room.
const STRIPS: Array[Rect2i] = [Rect2i(10, 10, 25, 16), Rect2i(35, 10, 16, 25), Rect2i(26, 35, 25, 16), Rect2i(10, 26, 16, 25)]
## A lot is at least this many blocks on a side, and one larger than LOT_MAX is always divided.
const LOT_MIN := 6
const LOT_MAX := 10
const SOWN := 4
const HALLS := 6
## The swell of the land, metres either way.
const SWELL := 4.0
## Nothing in the swell, the ridges or the outline of the terraced hill is sharper than this many metres, so they are
## worked out on a grid this wide and laid in between straight: a sample a metre took three times as long to build.
const BROAD := 4
## The long low ridges: [points, height, half width]; every point is moved a little by the seed.
const RIDGES: Array = [
	[[Vector2(-250, -30), Vector2(-160, -104), Vector2(-92, -182), Vector2(-60, -262)], 8.0, 46.0],
	[[Vector2(72, 252), Vector2(96, 158), Vector2(168, 106), Vector2(262, 84)], 8.5, 48.0],
	[[Vector2(-252, 112), Vector2(-152, 134), Vector2(-98, 196), Vector2(-74, 268)], 8.0, 56.0],
	[[Vector2(82, -96), Vector2(166, -138), Vector2(236, -124)], 6.5, 38.0],
	[[Vector2(-92, -74), Vector2(-52, -92), Vector2(-28, -96)], 3.6, 22.0],
	[[Vector2(46, 86), Vector2(78, 102), Vector2(100, 96)], 3.8, 24.0],
]
## The terraced hill of the south-west: round this point, metres, this high before it is cut in steps.
const TERRACE_AT := Vector2(-146, 160)
const TERRACE_REACH := 96.0
const TERRACE_HEIGHT := 10.0
const TERRACE_STEP := 2.0
## The dry canal: its line, the half width of its floor, the run of its walls, its depth and its banks, metres. A
## causeway crosses it every CROSSING metres.
const CANAL: Array[Vector2] = [Vector2(36, -320), Vector2(52, -238), Vector2(80, -172), Vector2(88, -112), Vector2(80, -42),
	Vector2(86, 26), Vector2(128, 74), Vector2(200, 94), Vector2(320, 108)]
const CANAL_FLOOR := 4.5
const CANAL_RUN := 4.6
const CANAL_DEPTH := 2.1
const CANAL_BANK := 0.9
const CROSSING := 58.0
## The gully the rain has eaten, from the edge of the world up to where it starts, and a side arm of it.
const GULLY: Array = [
	[Vector2(-330, -28), Vector2(-232, -46), Vector2(-176, -40), Vector2(-134, -62), Vector2(-106, -74), Vector2(-82, -102)],
	[Vector2(-134, -62), Vector2(-150, -94), Vector2(-182, -110)],
]
const GULLY_FLOOR := 3.6
const GULLY_RUN := 4.4
const GULLY_DEPTH := 3.3
## A sown field lies in low ridges, and the rows of stalks stand on them.
const ROW := 3.0
const ROW_DEPTH := 0.24
## The things seen from everywhere, one of each in a world, and the sides they stand on (north, east, south, west);
## which stands on which side the seed turns.
const GIANTS: Array = [["bf_mill", 3], ["bf_ancients", 5], ["bf_tower", 3], ["bf_gateway", 3]]
const GIANT_SITES: Array[Vector2] = [Vector2(-5, -126), Vector2(138, -6), Vector2(12, 134), Vector2(-134, 8)]
## The mill stands on a knoll this high and wide.
const KNOLL := Vector2(3.5, 46.0)
## The ground a far thing stands on is at least about this high.
const STAND := 2.0
## In sight of a far thing nothing stands whose box reaches higher than this.
const LOW := 2.4
## The wheat is told every so many metres; it stands in patches about WHEAT_PATCH metres across.
const GRAIN := 3
const WHEAT_PATCH := 64.0
## The kinds of what lies in drifts (barren_fields_drifts.gd).
const WEEDS := 0
const REEDS := 1
const STONES := 2
const THISTLE := 3
const STRAW := 4
## The sides of a hall its smaller ruins stand on.
const AROUND: Array[Vector2] = [Vector2(1.0, 0.1), Vector2(0.45, 0.9), Vector2(-0.55, 0.85), Vector2(-1.0, -0.1), Vector2(-0.4, -0.9),
	Vector2(0.6, -0.8)]


class _Plan:
	extends RefCounted
	## The cells tried round a spot, nearest first.
	const NEAR: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1),
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2)]
	var rng := RandomNumberGenerator.new()
	var seed := 0
	var layout: LevelGenerator.Layout
	## Tag -> pieces with it, sorted by id.
	var by_tag: Dictionary = {}
	var pieces_by_id: Dictionary = {}
	## Cells (Vector2i) something stands on.
	var taken: Dictionary = {}
	## The lots: {"rect": Rect2i, "role"}.
	var fields: Array[Dictionary] = []
	## Level ground: {"rect": Rect2 (metres), "y" (NAN: what the land is in its middle), "blend", "tones": bool}.
	var pads: Array[Dictionary] = []
	var sown: Array[Dictionary] = []
	var drifts: Array = []
	## The ways worn from the landing to the far things, each a line of points.
	var ways: Array = []
	## The ancients' stones, metres.
	var ring := Vector2.ZERO
	## The far thing of each side (north, east, south, west), metres; zero where none stands.
	var aims: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var knoll := Vector2.ZERO
	var wheat := PackedByteArray()
	var decks: Dictionary = {}
	var ridges: Array = []
	var _swell := PackedFloat32Array()
	var _tones := PackedFloat32Array()
	## Distance of every sample from the line being worked on, and how far along it; INF where untouched.
	var _dist := PackedFloat32Array()
	var _along := PackedFloat32Array()

	## The lower edge of the block `c`, metres.
	func edge(c: int) -> float:
		return (c - layout.total * 0.5) * BLOCK

	## The middle of the block `c`.
	func at(c: int) -> float:
		return edge(c) + BLOCK * 0.5

	func cell_of(p: Vector2) -> Vector2i:
		return Vector2i(int(floorf(p.x / BLOCK + layout.total * 0.5)), int(floorf(p.y / BLOCK + layout.total * 0.5)))

	func rect_of(r: Rect2i) -> Rect2:
		return Rect2(edge(r.position.x), edge(r.position.y), r.size.x * BLOCK, r.size.y * BLOCK)

	func is_free(r: Rect2i) -> bool:
		if r.position.x < 0 or r.position.y < 0 or r.end.x > layout.total or r.end.y > layout.total:
			return false
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if taken.has(Vector2i(x, z)):
					return false
		return true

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

	## The next of the pieces with `tag`, of any size: each comes once before any comes again.
	func deal(tag: String) -> LevelPieceDef:
		var deck: Array = decks.get_or_add(tag, [])
		if deck.is_empty():
			deck.assign(by_tag.get(tag, []))
			shuffle(deck)
		return deck.pop_back() if not deck.is_empty() else null

	## Puts `piece` with its corner in `cell`, if nothing stands there yet; the placement, or an empty dictionary.
	func put(piece: LevelPieceDef, cell: Vector2i, rot: int) -> Dictionary:
		if piece == null:
			return {}
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		if not is_free(Rect2i(cell, size)):
			return {}
		if _hides(piece, cell, size):
			return {}
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				taken[Vector2i(x, z)] = true
		return lay(piece, cell, rot)

	## Would `piece` stand between the landing and a far thing, tall enough to hide it or wide enough to need ground
	## of its own there.
	func _hides(piece: LevelPieceDef, cell: Vector2i, size: Vector2i) -> bool:
		var tall := piece.has_tag("bf_scene") or piece.has_tag("bf_land") or piece.has_tag("bf_heap") \
			or piece.has_tag("bf_outcrop") or piece.boxes.any(func(b: Array) -> bool: return b[1] + b[4] * 0.5 > LOW)
		if not tall:
			return false
		for z in range(cell.y, cell.y + size.y):
			for x in range(cell.x, cell.x + size.x):
				if Framing.in_sight(Vector2(at(x), at(z)), aims):
					return true
		return false

	## The placement of `piece`, whatever stands there.
	func lay(piece: LevelPieceDef, cell: Vector2i, rot: int) -> Dictionary:
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		var mid := layout.total * 0.5
		var pl := {"id": piece.id, "cell": cell, "rot": rot, "size": size,
			"center": Vector3((cell.x + size.x * 0.5 - mid) * BLOCK, 0.0, (cell.y + size.y * 0.5 - mid) * BLOCK),
			"kind": "piece", "lift": 0.0, "props": true}
		if piece.boxes.is_empty():  # lies on the ground: the loading screen's plan does not show it
			pl["overlay"] = true
		layout.placements.append(pl)
		return pl

	func level_under(pl: Dictionary, shrink: float, blend: float, keep_tones: bool = true) -> void:
		var r := rect_of(Rect2i(pl.cell, pl.size))
		pads.append({"rect": r.grow(-shrink), "y": NAN, "blend": blend, "tones": keep_tones})

	func shuffle(list: Array) -> void:
		for k in range(list.size() - 1, 0, -1):
			var o := rng.randi() % (k + 1)
			var held: Variant = list[k]
			list[k] = list[o]
			list[o] = held

	func drift(x: float, z: float, along: float, across: float, yaw: float, kind: int, count: int) -> void:
		drifts.append([x, z, along, across, yaw, kind, count])

	# --- The plan ------------------------------------------------------------------------------------------------

	func run() -> void:
		_lines_of_land()
		_spawn()
		_giants()
		for strip in STRIPS:
			_divide(strip)
		_choose_roles()
		for f in fields:
			match f.role:
				"hall": _hall(f)
				"sown": _sown(f)
		_welcome()
		for f in fields:
			if f.role == "open" or f.role == "target":
				_lot_things(f)
		_scenes()
		_heaps_and_ribs()
		_land()
		_beyond()
		_ground()
		_drifts()

	## The ridges, moved by the seed, and the ground the canal and the gully need.
	func _lines_of_land() -> void:
		for r: Array in RIDGES:
			var points: Array[Vector2] = []
			for p: Vector2 in r[0]:
				points.append(p + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0)))
			ridges.append([points, float(r[1]) * rng.randf_range(0.85, 1.12), float(r[2])])
		_keep_clear(CANAL, CANAL_FLOOR + CANAL_RUN + 3.0)
		for arm: Array in GULLY:
			_keep_clear(arm, GULLY_FLOOR + GULLY_RUN + 2.0)

	## Nothing is built within `reach` metres of this line.
	func _keep_clear(line: Array, reach: float) -> void:
		for k in line.size() - 1:
			var a: Vector2 = line[k]
			var b: Vector2 = line[k + 1]
			var steps := ceili(a.distance_to(b) / 3.0)
			for i in steps + 1:
				var p := a.lerp(b, float(i) / steps)
				var lo := cell_of(p - Vector2.ONE * (reach + 3.0))
				var hi := cell_of(p + Vector2.ONE * (reach + 3.0))
				for z in range(lo.y, hi.y + 1):
					for x in range(lo.x, hi.x + 1):
						if Vector2(at(x), at(z)).distance_to(p) < reach + 3.0:
							taken[Vector2i(x, z)] = true

	func _spawn() -> void:
		var mid := layout.total / 2
		for z in range(mid - 1, mid + 2):
			for x in range(mid - 1, mid + 2):
				var cell := Vector2i(x, z)
				taken[cell] = true
				layout.placements.append({"id": "flat", "cell": cell, "rot": 0, "size": Vector2i.ONE,
					"center": Vector3(at(x), 0.0, at(z)), "kind": "spawn", "lift": 0.0, "props": true})
		var floor_piece := pick("bf_floor", Vector2i(3, 3))
		if floor_piece != null:
			lay(floor_piece, Vector2i(mid - 1, mid - 1), 0)
		# Level where the ship comes down; past that the land before the far things begins.
		pads.append({"rect": Rect2(-19.0, -19.0, 38.0, 38.0), "y": 0.0, "blend": 7.0, "tones": false})

	func _giants() -> void:
		var turn := (seed >> 3) & 3
		for i in GIANTS.size():
			var side := (i + turn) % 4
			var n: int = GIANTS[i][1]
			var spot := GIANT_SITES[side] + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
			var cell := cell_of(spot) - Vector2i.ONE * (n / 2)
			var piece := pick(GIANTS[i][0], Vector2i(n, n))
			if piece == null:
				continue
			# Its front (+z) looks back at the landing: north and south by half turns, east and west by quarters.
			var rot: int = [0, 3, 2, 1][side]
			var pl := lay(piece, cell, rot)
			for z in range(cell.y, cell.y + n):
				for x in range(cell.x, cell.x + n):
					taken[Vector2i(x, z)] = true
			level_under(pl, 2.0, 18.0, piece.id.begins_with("bf_ancients"))
			# A way worn to it from the landing, bending once, with stones along it.
			var to := Vector2(pl.center.x, pl.center.z)
			aims[side] = to
			if piece.has_tag("bf_mill"):
				knoll = to
			var dir := to.normalized()
			var bend := to * 0.52 + dir.orthogonal() * rng.randf_range(-14.0, 14.0)
			var way: Array = [dir * 17.0, bend, to - dir * (n * BLOCK * 0.5 + 3.0)]
			ways.append(way)
			for leg in way.size() - 1:
				var a: Vector2 = way[leg]
				var b: Vector2 = way[leg + 1]
				var along := (b - a).normalized()
				for k in range(1, int(a.distance_to(b) / 11.0) + 1):
					for side_of: float in [-3.6, 3.6]:
						var at := a + along * (k * 11.0) + along.orthogonal() * (side_of + rng.randf_range(-0.4, 0.4))
						drift(at.x, at.y, 0.7, 0.4, along.angle(), STONES, 3)
			if piece.has_tag("bf_ancients"):
				ring = Vector2(pl.center.x, pl.center.z)

	## Divides a strip of land into lots.
	func _divide(r: Rect2i) -> void:
		var can_x := r.size.x >= LOT_MIN * 2
		var can_z := r.size.y >= LOT_MIN * 2
		var big := r.size.x > LOT_MAX or r.size.y > LOT_MAX
		if not (can_x or can_z) or (not big and (r.get_area() <= 80 or rng.randf() < 0.5)):
			fields.append({"rect": r, "role": ""})
			return
		var along_x := can_x and (r.size.x >= r.size.y or not can_z)
		var side := r.size.x if along_x else r.size.y
		var cut := rng.randi_range(LOT_MIN, side - LOT_MIN)
		var a := r
		var b := r
		if along_x:
			a.size.x = cut
			b.position.x += cut
			b.size.x -= cut
		else:
			a.size.y = cut
			b.position.y += cut
			b.size.y -= cut
		_divide(a)
		_divide(b)

	func _middle(f: Dictionary) -> Vector2:
		return rect_of(f.rect).get_center()

	## The first of `order` that is free, at least `from` metres from the landing, `apart` from the given ones and with
	## its middle `room` blocks each way clear.
	func _take(order: Array, role: String, from: float, apart: float, others: Array[Vector2], room: int,
			clear := 30.0) -> Dictionary:
		for f: Dictionary in order:
			if f.role != "":
				continue
			var m := _middle(f)
			if Framing.off_sight(m, aims) < clear:
				continue
			if m.length() < from or others.any(func(o: Vector2) -> bool: return o.distance_to(m) < apart):
				continue
			var r: Rect2i = f.rect
			if not is_free(Rect2i(r.position + r.size / 2 - Vector2i.ONE * room, Vector2i.ONE * (room * 2))):
				continue
			f.role = role
			others.append(m)
			return f
		return {}

	func _choose_roles() -> void:
		var order := fields.duplicate()
		shuffle(order)
		# Nothing that needs wide level ground lies on the terraced hill: it would cut the steps away.
		for f: Dictionary in order.duplicate():
			if TERRACE_AT.distance_to(_middle(f)) < TERRACE_REACH * 0.55:
				f.role = "open"
				order.erase(f)
		_choose_target(order)
		var sown_at: Array[Vector2] = []
		for k in SOWN:
			if _take(order, "sown", 75.0, 110.0, sown_at, 3).is_empty() and _take(order, "sown", 60.0, 70.0, sown_at, 3).is_empty() \
					and _take(order, "sown", 55.0, 45.0, sown_at, 2).is_empty():
				_take(order, "sown", 55.0, 45.0, sown_at, 2, 0.0)
		var hall_at: Array[Vector2] = []
		for k in HALLS:
			if _take(order, "hall", 65.0, 95.0, hall_at, 3).is_empty() and _take(order, "hall", 60.0, 60.0, hall_at, 2).is_empty():
				_take(order, "hall", 55.0, 45.0, hall_at, 2, 0.0)
		for f: Dictionary in order:
			if f.role == "":
				f.role = "open"

	## The boss's site: three blocks by three in the middle of a field far from the landing, clear of everything.
	func _choose_target(order: Array) -> void:
		var side := LevelGenerator.TARGET_BLOCKS
		var best: Dictionary = {}
		var corner := Vector2i.ZERO
		for least: float in [140.0, 132.0]:
			for f: Dictionary in order:
				var r: Rect2i = f.rect
				var c := r.position + (r.size - Vector2i.ONE * side) / 2
				c = c.clamp(Vector2i.ONE * (RING_BLOCKS + 1), Vector2i.ONE * (RING_BLOCKS + MAP_BLOCKS - side - 1))
				if Vector2(at(c.x + 1), at(c.y + 1)).length() >= least and is_free(Rect2i(c - Vector2i.ONE, Vector2i.ONE * (side + 2))):
					best = f
					corner = c
					break
			if not best.is_empty():
				break
		if best.is_empty():  # Never on any seed tried; the far corner then.
			best = order[0]
			corner = Vector2i(RING_BLOCKS + MAP_BLOCKS - side - 1, RING_BLOCKS + MAP_BLOCKS - side - 1)
		best.role = "target"
		var lo := Vector2(edge(corner.x), edge(corner.y))
		layout.target_rect = Rect2(lo, Vector2.ONE * side * BLOCK)
		layout.target_cell = corner
		var middle := layout.target_rect.get_center()
		layout.placements.append({"id": "flat", "cell": corner, "rot": 0, "size": Vector2i(side, side),
			"center": Vector3(middle.x, 0.0, middle.y), "kind": "target", "lift": 0.0, "props": true})
		for z in range(corner.y, corner.y + side):
			for x in range(corner.x, corner.x + side):
				taken[Vector2i(x, z)] = true
		pads.append({"rect": layout.target_rect.grow(6.0), "y": NAN, "blend": 14.0, "tones": false})

	## A hall of the ancients in the middle of its lot, and smaller ruins on most sides of it.
	func _hall(f: Dictionary) -> void:
		var middle := _middle(f)
		var pl := deal_near("bf_hall", middle, rng.randi() % 4)
		if not pl.is_empty():
			level_under(pl, 1.0, 12.0)
		var first := rng.randi() % AROUND.size()
		for k in rng.randi_range(4, 6):
			var side := AROUND[(first + k) % AROUND.size()]
			_scene_at(middle + side * rng.randf_range(22.0, 33.0))
		for k in 5:
			drift(middle.x + rng.randf_range(-16.0, 16.0), middle.y + rng.randf_range(-16.0, 16.0), 2.6, 1.6, rng.randf() * TAU,
				STONES if k < 3 else THISTLE, 12)

	## A sown field: the patch of rows round its chest, and the one way through them from the side the landing is on, two
	## standing stones at its mouth.
	func _sown(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var cell := r.position + r.size / 2
		var store := Vector2(at(cell.x), at(cell.y))
		var field := rect_of(r)
		var half := Vector2(minf(minf(store.x - field.position.x, field.end.x - store.x) - 5.0, 29.0),
			minf(minf(store.y - field.position.y, field.end.y - store.y) - 5.0, 29.0))
		var axis := rng.randi() % 2
		var from_side := -1.0 if store[axis] > 0.0 else 1.0
		f.store = store
		f.axis = axis
		f.half = half
		var mouth := store[axis] + from_side * (half[axis] + 3.0)
		sown.append({"store": store, "half": half, "axis": axis, "mouth": mouth})
		var back := Vector2i.ZERO
		back[axis] = roundi(from_side)
		taken[cell] = true  # the store (barren_fields_sowing.gd) stands here
		# The stones at the mouth of the way through.
		var off := Vector2i.ZERO
		off[1 - axis] = 1
		var mouth_cell := cell
		mouth_cell[axis] = int(floorf(mouth / BLOCK + layout.total * 0.5))
		for spot: Vector2i in [mouth_cell + off, mouth_cell - off]:
			_small("bf_mark", spot)
		# The way is flat from its mouth to the chest: no shape of land lies across it.
		var step := back
		var along := cell
		while along != mouth_cell + step:
			taken[along] = true
			along += step
		# Level well past its edge: a shot from there, over the rows, goes over them.
		pads.append({"rect": Rect2(store - half - Vector2.ONE * 7.0, half * 2.0 + Vector2.ONE * 14.0), "y": NAN, "blend": 14.0,
			"tones": true})
		for z in range(-int(half.y / BLOCK), int(half.y / BLOCK) + 1):
			for x in range(-int(half.x / BLOCK), int(half.x / BLOCK) + 1):
				taken[cell + Vector2i(x, z)] = true

	## Puts `piece` at the free place nearest `p`; the placement, or an empty dictionary.
	func put_near(piece: LevelPieceDef, p: Vector2, rot: int) -> Dictionary:
		if piece == null:
			return {}
		var base := cell_of(p) - piece.size / 2
		for d: Vector2i in NEAR:
			var pl := put(piece, base + d, rot)
			if not pl.is_empty():
				return pl
		return {}

	## The next piece of `tag`, put at the free place nearest `p`; one that finds no room waits for the next spot.
	func deal_near(tag: String, p: Vector2, rot: int) -> Dictionary:
		var piece := deal(tag)
		var pl := put_near(piece, p, rot)
		if pl.is_empty() and piece != null:
			decks[tag].append(piece)
		return pl

	## Puts a small ruin near `p`, facing the landing.
	func _scene_at(p: Vector2) -> void:
		var rot := (3 if p.x > 0.0 else 1) if absf(p.x) > absf(p.y) else (2 if p.y > 0.0 else 0)
		var pl := deal_near("bf_scene", p, rot)
		if pl.is_empty():
			return
		level_under(pl, 1.0, 7.0)
		var c := Vector2(pl.center.x, pl.center.z)
		drift(c.x + rng.randf_range(-4.0, 4.0), c.y + rng.randf_range(-4.0, 4.0), 3.0, 1.4, rng.randf() * TAU,
			WEEDS if rng.randf() < 0.6 else STRAW, 16)

	## Round the landing: the nearest ruins.
	func _welcome() -> void:
		var turn := rng.randf_range(-0.2, 0.2)
		for spot: Vector2 in [Vector2(36, -58), Vector2(62, 30), Vector2(30, 66), Vector2(-40, 62), Vector2(-66, -26),
				Vector2(-32, -62)]:
			_scene_at(spot.rotated(turn * 0.3))
		# A mod's piece with one of the tags of 0.6 still finds a place: the first spot with room.
		for old: Array in [["bf_ruin", 3], ["bf_tree", 2]]:
			var piece := pick(old[0], Vector2i.ONE * int(old[1]))
			for spot: Vector2 in [Vector2(-70, 55), Vector2(70, -55), Vector2(75, 75), Vector2(-75, -75), Vector2(120, 60), Vector2(-60, 120)]:
				var pl := put_near(piece, spot, 0)
				if not pl.is_empty():
					level_under(pl, 1.0, 7.0)
					break
		# Standing stones and heaps at the corners of the landing's ground.
		for spot: Vector2 in [Vector2(34, 32), Vector2(-33, 35), Vector2(33, -35), Vector2(-35, -32)]:
			_small("bf_mark" if rng.randf() < 0.6 else "bf_stones", cell_of(spot))
		# Scrub and loose stones round the landing, between the four ways to look: something near before the
		# far things. Placed by the seed alone, so that nothing else moves for them.
		for k in 16:
			var way := TAU * (floorf(k / 4.0) * 0.25 + 0.055 + 0.047 * (k % 4) + 0.02 * LevelNoise.hash2(k, 1, seed + 61))
			var spot := Vector2.from_angle(way) * (17.0 + 12.0 * LevelNoise.hash2(k, 2, seed + 61))
			var kind: int = [STONES, WEEDS, THISTLE, WEEDS][int(LevelNoise.hash2(k, 3, seed + 61) * 4.0)]
			drift(spot.x, spot.y, 2.4, 1.1, way + PI * 0.5, kind, 14)

	## What lies in an open lot: stones at its corners, one of them standing now and then.
	func _lot_things(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var inner := r.grow(-1)
		var corners: Array[Vector2i] = [inner.position, Vector2i(inner.end.x - 1, inner.position.y),
			Vector2i(inner.position.x, inner.end.y - 1), inner.end - Vector2i.ONE]
		shuffle(corners)
		_small("bf_stones", corners[0])
		if rng.randf() < 0.6:
			_small("bf_mark", corners[1])
		if rng.randf() < 0.5:
			_small("bf_stones", corners[2])
		for c in corners:
			if rng.randf() < 0.5:
				drift(at(c.x) + rng.randf_range(-6.0, 6.0), at(c.y) + rng.randf_range(-6.0, 6.0), 3.5, 1.5, rng.randf() * TAU,
					THISTLE if rng.randf() < 0.5 else WEEDS, 18)

	func _small(tag: String, cell: Vector2i) -> void:
		var pl := put(pick(tag), cell, rng.randi() % 4)
		if not pl.is_empty():
			level_under(pl, 1.5, 4.0)

	## Ruins strewn over the map, about one to a square of sixty metres, so that there is always one to walk to.
	func _scenes() -> void:
		var spots: Array[Vector2] = []
		for z in range(-3, 4):
			for x in range(-3, 4):
				spots.append(Vector2(x * 56.0, z * 56.0))
		shuffle(spots)
		for s in spots:
			var p := s + Vector2(rng.randf_range(-17.0, 17.0), rng.randf_range(-17.0, 17.0))
			if p.length() < 82.0 or maxf(absf(p.x), absf(p.y)) > 196.0:
				continue
			_scene_at(p)

	## Earth beside the canal where it was dug out, and rock breaking through along the crests of the ridges.
	func _heaps_and_ribs() -> void:
		var done := 0.0
		for k in CANAL.size() - 1:
			var a := CANAL[k]
			var b := CANAL[k + 1]
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			var length := a.distance_to(b)
			while done < length:
				var p := a + dir * done + side * (19.0 if rng.randf() < 0.5 else -19.0)
				var piece := pick("bf_heap")
				var pl := put(piece, cell_of(p), rng.randi() % 4)
				if not pl.is_empty():
					level_under(pl, 1.0, 5.0)
				done += rng.randf_range(26.0, 44.0)
			done -= length
		for r: Array in ridges:
			var points: Array = r[0]
			for k in points.size() - 1:
				var a: Vector2 = points[k]
				var b: Vector2 = points[k + 1]
				var steps := int(a.distance_to(b) / 42.0) + 1
				for i in steps:
					var p := a.lerp(b, (i + rng.randf_range(0.2, 0.8)) / steps) + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0))
					if rng.randf() < 0.45 or p.length() < 80.0 or maxf(absf(p.x), absf(p.y)) > 290.0:
						continue
					var pl := deal_near("bf_outcrop", p, rng.randi() % 4)
					if not pl.is_empty():
						level_under(pl, 2.0, 8.0)

	## The other shapes of land, dealt in turn over the open ground.
	func _land() -> void:
		var spots: Array[Vector2] = []
		for z in range(-4, 5):
			for x in range(-4, 5):
				spots.append(Vector2(x * 46.0 + 23.0, z * 46.0 - 20.0))
		shuffle(spots)
		for s in spots:
			var p := s + Vector2(rng.randf_range(-15.0, 15.0), rng.randf_range(-15.0, 15.0))
			if p.length() < 70.0 or maxf(absf(p.x), absf(p.y)) > 200.0:
				continue
			var pl := deal_near("bf_land", p, rng.randi() % 4)
			if pl.is_empty():
				continue
			level_under(pl, 1.0, 8.0)
			var c := Vector2(pl.center.x, pl.center.z)
			for k in 3:
				drift(c.x + rng.randf_range(-6.0, 6.0) * pl.size.x, c.y + rng.randf_range(-6.0, 6.0) * pl.size.y, 3.0, 1.2,
					rng.randf() * TAU, WEEDS if rng.randf() < 0.55 else STONES, 14)

	## Past the edge of the world it goes on a little: heaps, stones, ruins no one can reach.
	func _beyond() -> void:
		var half := MAP_BLOCKS * BLOCK * 0.5
		for k in 70:
			var side := k % 4
			var u := rng.randf_range(-half - 40.0, half + 40.0)
			var out := half + rng.randf_range(12.0, 75.0)
			var p: Vector2 = [Vector2(u, -out), Vector2(out, u), Vector2(u, out), Vector2(-out, u)][side]
			var roll := rng.randf()
			var tag := "bf_scene" if roll < 0.3 else ("bf_heap" if roll < 0.5 else ("bf_stones" if roll < 0.75 else "bf_mark"))
			var pl := put(pick(tag), cell_of(p), rng.randi() % 4)
			if not pl.is_empty():
				level_under(pl, 1.5, 5.0)

	# --- The ground -----------------------------------------------------------------------------------------------

	## The swell of the land on a lattice ten metres apart: none round the landing and at the edge of the world.
	func _make_swell() -> void:
		var side := layout.total + 1
		var outer := layout.outer_half()
		_swell.resize(side * side)
		for j in side:
			var z := j * float(BLOCK) - outer
			for i in side:
				var x := i * float(BLOCK) - outer
				var far := sqrt(x * x + z * z)
				var rim := outer - maxf(absf(x), absf(z))
				var h := (LevelNoise.fbm(x, z, 165.0, 3, seed + 11) - 0.5) * 2.0 * SWELL * 1.7
				_swell[j * side + i] = clampf(h, -SWELL, SWELL) * LevelNoise.smooth(42.0, 95.0, far) * LevelNoise.smooth(0.0, 60.0, rim)

	func _swell_at(x: float, z: float) -> float:
		var side := layout.total + 1
		var outer := layout.outer_half()
		var gx := clampf((x + outer) / BLOCK, 0.0, layout.total - 0.001)
		var gz := clampf((z + outer) / BLOCK, 0.0, layout.total - 0.001)
		var i := int(gx)
		var j := int(gz)
		var fx := gx - i
		var fz := gz - j
		fx = fx * fx * (3.0 - 2.0 * fx)
		fz = fz * fz * (3.0 - 2.0 * fz)
		var a := lerpf(_swell[j * side + i], _swell[j * side + i + 1], fx)
		var b := lerpf(_swell[(j + 1) * side + i], _swell[(j + 1) * side + i + 1], fx)
		return lerpf(a, b, fz)

	## The samples from (x0, z0) to (x1, z1), metres: [first i, last i, first j, last j].
	func _span(r: Rect2, step := 1) -> Array[int]:
		var n := _across(step)
		var outer := layout.outer_half()
		return [maxi(int(ceilf((r.position.x + outer) / step)), 0), mini(int(floorf((r.end.x + outer) / step)), n - 1),
			maxi(int(ceilf((r.position.y + outer) / step)), 0), mini(int(floorf((r.end.y + outer) / step)), n - 1)]

	## Samples along a side of a grid `step` metres wide; a wider one than the layout's reaches past its far edge, so
	## that every sample of the layout lies between four of it.
	func _across(step: int) -> int:
		return layout.samples() if step == 1 else (layout.samples() - 1) / step + 2

	## Every sample within `reach` of the line: its distance into _dist and how far along the line into _along. Returns
	## the samples touched; _forget must be given them before the next line.
	func _measure(line: Array, reach: float, step := 1) -> PackedInt32Array:
		var n := _across(step)
		var outer := layout.outer_half()
		var touched := PackedInt32Array()
		var done := 0.0
		for p in line.size() - 1:
			var a: Vector2 = line[p]
			var b: Vector2 = line[p + 1]
			var ab := b - a
			var length := ab.length()
			var span := _span(Rect2(a, Vector2.ZERO).expand(b).grow(reach), step)
			for j in range(span[2], span[3] + 1):
				var z := j * step - outer
				for i in range(span[0], span[1] + 1):
					var x := i * step - outer
					var t := clampf(((x - a.x) * ab.x + (z - a.y) * ab.y) / (length * length), 0.0, 1.0)
					var dx := x - a.x - ab.x * t
					var dz := z - a.y - ab.y * t
					var d := sqrt(dx * dx + dz * dz)
					if d > reach:
						continue
					var k := j * n + i
					if _dist[k] == INF:
						touched.append(k)
					if d < _dist[k]:
						_dist[k] = d
						_along[k] = done + length * t
			done += length
		return touched

	func _forget(touched: PackedInt32Array) -> void:
		for k in touched:
			_dist[k] = INF

	static func _ease(t: float) -> float:
		var c := clampf(t, 0.0, 1.0)
		return c * c * (3.0 - 2.0 * c)

	func _ground() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		_tones.resize(layout.terrain.size())
		_tones.fill(0.0)
		_dist.resize(layout.terrain.size())
		_dist.fill(INF)
		_along.resize(layout.terrain.size())
		_broad_land()
		_terraces()
		# The land as it lies: what is dug is dug from this.
		var land := layout.terrain.duplicate()
		for f in fields:
			if f.role == "sown":
				_rows(f)
		_dig_canal(land)
		for arm in GULLY.size():
			_dig_gully(land, GULLY[arm], arm)
		_tones = Levelling.level(layout, pads, _tones)
		_stamp_land()
		Framing.banks(layout, _tones, aims)
		_sow_wheat()
		for s in sown:
			_way_in(s)
		_under_the_floor()
		# Trodden over whatever was levelled: the ways run right up to the landing.
		for way: Array in ways:
			_worn_way(way)
		layout.tones = _tones
		var low := 0.0
		var high := 0.0
		for h in layout.terrain:
			low = minf(low, h)
			high = maxf(high, h)
		layout.lowest = low
		layout.highest = high
		for pl: Dictionary in layout.placements:
			if pl.kind == "spawn":
				continue
			var c: Vector3 = pl.center
			# A shape of land has its own height in the ground: it stands on what was there before.
			var y: float = pl.get("base", layout.terrain[clampi(roundi(c.z + outer), 0, n - 1) * n
				+ clampi(roundi(c.x + outer), 0, n - 1)])
			pl.lift = y
			if pl.kind != "piece":
				continue
			var piece: LevelPieceDef = pieces_by_id[pl.id]
			for b: Array in piece.rotated_boxes(pl.rot):
				if b.size() < 7 or bool(b[6]):
					layout.boxes.append([c.x + b[0], float(b[1]) + y, c.z + b[2], b[3], b[4], b[5]])

	## The swell and the ridges, into the terrain and the tones.
	func _broad_land() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var m := _across(BROAD)
		var high := PackedFloat32Array()
		var tone := PackedFloat32Array()
		high.resize(m * m)
		tone.resize(m * m)
		# Further than this from both axes, no line to a far thing is near (they end a little off the axes).
		var aside := 34.0
		for aim in aims:
			aside = maxf(aside, 34.0 + minf(absf(aim.x), absf(aim.y)))
		for j in m:
			for i in m:
				var x := i * BROAD - outer
				var z := j * BROAD - outer
				# The land lies calmer where the way to a far thing runs.
				var calm := 1.0
				if minf(absf(x), absf(z)) < aside:
					calm = 0.4 + 0.6 * _ease((Framing.off_sight(Vector2(x, z), aims) - 10.0) / 24.0)
				high[j * m + i] = _swell_at(x, z) * calm
		_raise_ridges(high, tone)
		# No far thing stands in a hollow, and the mill stands on a knoll.
		for aim in aims:
			if aim == Vector2.ZERO:
				continue
			var lift := maxf(STAND - _swell_at(aim.x, aim.y) * 0.4, 0.0) + (KNOLL.x if aim == knoll else 0.0)
			var first := Vector2i(((aim + Vector2(outer - KNOLL.y, outer - KNOLL.y)) / BROAD).floor()).maxi(0)
			var last := Vector2i(((aim + Vector2(outer + KNOLL.y, outer + KNOLL.y)) / BROAD).ceil()).mini(m - 1)
			for j in range(first.y, last.y + 1):
				for i in range(first.x, last.x + 1):
					var off := Vector2(i * BROAD - outer, j * BROAD - outer).distance_to(aim)
					high[j * m + i] += lift * _ease(1.0 - off / KNOLL.y)
		Framing.raise(high, tone, m, BROAD, outer, aims, seed)
		var row_high := PackedFloat32Array()
		var row_tone := PackedFloat32Array()
		row_high.resize(m)
		row_tone.resize(m)
		for j in n:
			var under := j / BROAD * m
			var fz := float(j % BROAD) / BROAD
			for i in m:
				row_high[i] = lerpf(high[under + i], high[under + m + i], fz)
				row_tone[i] = lerpf(tone[under + i], tone[under + m + i], fz)
			for i in n:
				var c := i / BROAD
				var fx := float(i % BROAD) / BROAD
				layout.terrain[j * n + i] = lerpf(row_high[c], row_high[c + 1], fx)
				_tones[j * n + i] = lerpf(row_tone[c], row_tone[c + 1], fx)

	func _raise_ridges(high: PackedFloat32Array, tone: PackedFloat32Array) -> void:
		var outer := layout.outer_half()
		var m := _across(BROAD)
		for r: Array in ridges:
			var width: float = r[2]
			var height: float = r[1]
			var touched := _measure(r[0], width, BROAD)
			for k in touched:
				var x := (k % m) * BROAD - outer
				var z := (k / m) * BROAD - outer
				# Its crest rises and falls along it, and it dies away towards the landing.
				var wave := 0.72 + 0.56 * LevelNoise.value(_along[k] * 0.021, width, seed + 31)
				var calm := LevelNoise.smooth(48.0, 92.0, sqrt(x * x + z * z))
				# The ridges part where the way to a far thing runs.
				calm *= 0.2 + 0.8 * _ease((Framing.off_sight(Vector2(x, z), aims) - 10.0) / 24.0)
				high[k] += height * wave * calm * _ease(1.0 - _dist[k] / width)
				tone[k] += 0.22 * _ease(1.0 - _dist[k] / (width * 0.45))
			_forget(touched)

	## The terraced hill: level strips and short steep faces along its contours, a dry stone edge at every lip.
	func _terraces() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(Rect2(TERRACE_AT, Vector2.ZERO).grow(TERRACE_REACH + 12.0))
		var from := Vector2i(span[0], span[2])
		var m := (span[1] - from.x) / BROAD + 2
		var far := PackedFloat32Array()
		far.resize(m * ((span[3] - from.y) / BROAD + 2))
		for j in (span[3] - from.y) / BROAD + 2:
			for i in m:
				far[j * m + i] = _terrace_dist(from.x + i * BROAD - outer, from.y + j * BROAD - outer)
		for j in range(span[2], span[3] + 1):
			var under := (j - from.y) / BROAD * m
			var fz := float((j - from.y) % BROAD) / BROAD
			for i in range(span[0], span[1] + 1):
				var k := j * n + i
				var c := under + (i - from.x) / BROAD
				var fx := float((i - from.x) % BROAD) / BROAD
				var d := lerpf(lerpf(far[c], far[c + 1], fx), lerpf(far[c + m], far[c + m + 1], fx), fz)
				if d >= TERRACE_REACH:
					continue
				var h := _terrace_rise(d) / TERRACE_STEP
				var base := floorf(h)
				var face := _ease((h - base - 0.82) / 0.18)
				var keep := _ease((TERRACE_REACH - d) / 24.0)
				layout.terrain[k] = lerpf(layout.terrain[k], (base + face) * TERRACE_STEP, keep)
				# The face of a step is dark earth, the lip above it pale.
				_tones[k] += keep * (-0.6 * face * (1.0 - face) * 4.0 + (0.4 if h - base < 0.1 else 0.0))
		# Stones laid along the lips.
		for a in 56:
			var way := Vector2.from_angle(TAU * a / 56.0)
			var was := -1
			for step in range(int(TERRACE_REACH) - 16, 8, -1):
				var at := TERRACE_AT + way * float(step)
				var level := int(_terrace_rise(_terrace_dist(at.x, at.y)) / TERRACE_STEP)
				if was >= 0 and level > was:
					drift(at.x, at.y, step * 0.06, 0.35, way.angle() + PI * 0.5, STONES, int(step * 0.12))
				was = level

	## How far a spot is from the top of the terraced hill, the circle pushed out of true.
	func _terrace_dist(x: float, z: float) -> float:
		return Vector2(x, z).distance_to(TERRACE_AT) + 26.0 * (LevelNoise.fbm(x, z, 70.0, 2, seed + 47) - 0.5)

	func _terrace_rise(d: float) -> float:
		return TERRACE_HEIGHT * (1.0 - clampf((d - 14.0) / (TERRACE_REACH - 14.0), 0.0, 1.0))

	## The low ridges of a sown field, for the rows to stand on.
	func _rows(f: Dictionary) -> void:
		var store: Vector2 = f.store
		var half: Vector2 = f.half
		var r := Rect2(store - half, half * 2.0).grow(5.0)
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(r)
		var along_x: bool = f.axis == 0
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			var head_z := minf(z - r.position.y, r.end.y - z)
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var w := clampf((minf(minf(x - r.position.x, r.end.x - x), head_z) - 3.0) / 3.0, 0.0, 1.0)
				if w <= 0.0:
					continue
				var t := ((z - store.y) if along_x else (store.x - x)) / ROW + 0.5
				t -= floorf(t)
				var s := 1.0 - absf(2.0 * t - 1.0)
				s = s * s * (3.0 - 2.0 * s) - 0.5
				layout.terrain[j * n + i] += s * ROW_DEPTH * w
				_tones[j * n + i] += (s * 1.1 - 0.1) * w

	## A footway trodden pale, two metres and a half wide.
	func _worn_way(way: Array) -> void:
		var touched := _measure(way, 3.0)
		for k in touched:
			var d := _dist[k]
			_tones[k] = lerpf(0.7, _tones[k], _ease((d - 1.2) / 1.8))
		_forget(touched)

	func _dig_canal(land: PackedFloat32Array) -> void:
		var reach := CANAL_FLOOR + CANAL_RUN + 6.0
		var touched := _measure(CANAL, reach)
		for k in touched:
			var d := _dist[k]
			# Filled where one crosses.
			var t := _along[k] / CROSSING
			t -= floorf(t)
			var crossing := minf(t, 1.0 - t) * CROSSING
			var open := _ease((crossing - 4.5) / 4.0)
			var dug := 1.0 - _ease((d - CANAL_FLOOR) / CANAL_RUN)
			var bank := _ease(1.0 - absf(d - (CANAL_FLOOR + CANAL_RUN + 2.6)) / 3.0)
			var keep := _ease((reach - d) / 2.0)
			var y := lerpf(layout.terrain[k], land[k] - CANAL_DEPTH * dug * open + CANAL_BANK * bank * open, keep)
			layout.terrain[k] = y
			var tone := 0.3 if d < CANAL_FLOOR - 1.0 else (-0.75 * dug * (1.0 - dug) * 4.0 + 0.45 * bank)
			_tones[k] = lerpf(_tones[k], tone, keep * open)
		_forget(touched)

	## One arm of the gully: deeper the further down it, its edges eaten ragged.
	func _dig_gully(land: PackedFloat32Array, arm: Array, number: int) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var reach := GULLY_FLOOR + GULLY_RUN + 6.0
		var length := 0.0
		for p in arm.size() - 1:
			length += (arm[p] as Vector2).distance_to(arm[p + 1])
		var touched := _measure(arm, reach)
		for k in touched:
			var x := (k % n) - outer
			var z := (k / n) - outer
			# The main arm starts at its last point, the side arm runs out at its own.
			var down := _ease((length - _along[k]) / 36.0)
			var open := down
			var d := _dist[k] + (LevelNoise.value(x * 0.14, z * 0.14, seed + 41 + number) - 0.5) * 4.6
			var dug := 1.0 - _ease((d - GULLY_FLOOR) / GULLY_RUN)
			var keep := _ease((reach - _dist[k]) / 3.0)
			var y := land[k] - GULLY_DEPTH * dug * open * (1.0 if number == 0 else 0.75)
			layout.terrain[k] = minf(layout.terrain[k], lerpf(layout.terrain[k], y, keep)) if number > 0 \
				else lerpf(layout.terrain[k], y, keep)
			if dug > 0.02:
				var tone := 0.3 if d < GULLY_FLOOR - 1.2 else -0.85 * dug * (1.0 - dug) * 4.0
				_tones[k] = lerpf(_tones[k], tone, open)
			elif d < GULLY_FLOOR + GULLY_RUN + 2.5:
				_tones[k] = lerpf(_tones[k], 0.4, open)
		_forget(touched)

	## The shapes of land: their heights laid on the level ground made for them.
	func _stamp_land() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		for pl: Dictionary in layout.placements:
			if pl.kind != "piece":
				continue
			var piece: LevelPieceDef = pieces_by_id[pl.id]
			if not (piece.has_tag("bf_land") or piece.has_tag("bf_heap") or piece.has_tag("bf_outcrop")):
				continue
			var turned := piece.rotated(pl.rot)
			var size: Vector2i = turned.size
			var heights: PackedFloat32Array = turned.heights
			var w := size.x * BLOCK + 1
			var i0 := roundi(edge(pl.cell.x) + outer)
			var j0 := roundi(edge(pl.cell.y) + outer)
			var c: Vector3 = pl.center
			pl["base"] = layout.terrain[roundi(c.z + outer) * n + roundi(c.x + outer)]
			for j in size.y * BLOCK + 1:
				for i in int(w):
					var h := heights[j * int(w) + i]
					if h == 0.0 or i0 + i >= n or j0 + j >= n:
						continue
					var k := (j0 + j) * n + i0 + i
					layout.terrain[k] += h
					# A crest is pale dust, a hollow dark.
					_tones[k] = clampf(_tones[k] * 0.4 + h * 0.22, -1.0, 1.0)

	## Under the landing's stones the earth is dark, so that their joints read; no line rounds it.
	func _under_the_floor() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(Rect2(-15.0, -15.0, 30.0, 30.0))
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var d := sqrt(x * x + z * z) + (LevelNoise.value(x * 0.21, z * 0.21, seed + 83) - 0.5) * 6.0
				if d >= 14.0:
					continue
				var k := j * n + i
				var grain := LevelNoise.value(x * 0.5, z * 0.5, seed + 89) - 0.5
				_tones[k] = lerpf(-0.75 + 0.5 * grain, _tones[k], _ease((d - 9.0) / 5.0))

	## How thick the wheat stands over the whole map, and the land under it: pale where it stands, bare earth where not.
	## Single stones and the ways are cut out of it where it is drawn (barren_fields_wheat.gd).
	func _sow_wheat() -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var m := (n - 1) / GRAIN + 2
		var thick := PackedFloat32Array()
		var earth := PackedFloat32Array()
		thick.resize(m * m)
		earth.resize(m * m)
		var bare: Array[Rect2] = [layout.target_rect.grow(1.0)]
		for s in sown:
			bare.append(Rect2(s.store - s.half, s.half * 2.0).grow(4.0))
		for j in m:
			for i in m:
				var x := i * GRAIN - outer
				var z := j * GRAIN - outer
				var w := LevelNoise.smooth(0.34, 0.44, LevelNoise.fbm(x, z, WHEAT_PATCH, 3, seed + 91))
				var fine := LevelNoise.value(x * 0.09, z * 0.09, seed + 97)
				earth[j * m + i] = (fine - 0.5) * 0.5 - 0.4
				w *= LevelNoise.smooth(0.12, 0.3, fine) * LevelNoise.smooth(14.5, 25.0, sqrt(x * x + z * z))
				for r in bare:
					if w <= 0.0:
						break
					var off := Vector2(maxf(maxf(r.position.x - x, x - r.end.x), 0.0), maxf(maxf(r.position.y - z, z - r.end.y), 0.0))
					w *= _ease(off.length() / 6.0)
				if w > 0.0:
					# None on a steep face: there it is earth that shows.
					var a := clampi(i * GRAIN, 1, n - 2)
					var b := clampi(j * GRAIN, 1, n - 2)
					var across := layout.terrain[b * n + a + 1] - layout.terrain[b * n + a - 1]
					var along := layout.terrain[(b + 1) * n + a] - layout.terrain[(b - 1) * n + a]
					w *= 1.0 - _ease((sqrt(across * across + along * along) * 0.5 - 0.42) / 0.3)
				thick[j * m + i] = w
		_thin_along(thick, m, CANAL, CANAL_FLOOR + 1.0)
		for arm: Array in GULLY:
			_thin_along(thick, m, arm, GULLY_FLOOR + 1.5)
		wheat.resize(m * m)
		for k in thick.size():
			wheat[k] = roundi(thick[k] * 255.0)
		var row_thick := PackedFloat32Array()
		var row_earth := PackedFloat32Array()
		row_thick.resize(m)
		row_earth.resize(m)
		for j in n:
			var under := j / GRAIN * m
			var fz := float(j % GRAIN) / GRAIN
			for i in m:
				row_thick[i] = lerpf(thick[under + i], thick[under + m + i], fz)
				row_earth[i] = lerpf(earth[under + i], earth[under + m + i], fz)
			for i in n:
				var c := i / GRAIN
				var fx := float(i % GRAIN) / GRAIN
				var w := lerpf(row_thick[c], row_thick[c + 1], fx)
				var k := j * n + i
				var t := _tones[k]
				_tones[k] = clampf(lerpf(t + lerpf(row_earth[c], row_earth[c + 1], fx), 0.62 + 0.28 * t, w), -1.0, 1.0)

	## Takes the wheat away from a line, all of it within `reach` metres.
	func _thin_along(thick: PackedFloat32Array, m: int, line: Array, reach: float) -> void:
		var outer := layout.outer_half()
		for p in line.size() - 1:
			var a: Vector2 = line[p]
			var b: Vector2 = line[p + 1]
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(reach + 4.0)
			for j in range(maxi(int((box.position.y + outer) / GRAIN), 0), mini(int((box.end.y + outer) / GRAIN) + 2, m)):
				for i in range(maxi(int((box.position.x + outer) / GRAIN), 0), mini(int((box.end.x + outer) / GRAIN) + 2, m)):
					var q := Vector2(i * GRAIN - outer, j * GRAIN - outer)
					var t := clampf((q - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
					thick[j * m + i] *= _ease(((q - a - (b - a) * t).length() - reach) / 4.0)

	## The one bare way through a sown field: the way in that wakes nothing.
	func _way_in(s: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var axis: int = s.axis
		var store: Vector2 = s.store
		var mouth: float = s.mouth
		var lo := minf(mouth, store[axis])
		var hi := maxf(mouth, store[axis])
		var r := Rect2(lo, store.y - 2.0, hi - lo, 4.0) if axis == 0 else Rect2(store.x - 2.0, lo, 4.0, hi - lo)
		var span := _span(r)
		var level := layout.terrain[roundi(store.y + outer) * n + roundi(store.x + outer)]
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var off := absf(((j - outer) - store.y) if axis == 0 else ((i - outer) - store.x))
				var k := j * n + i
				layout.terrain[k] = level - (0.16 if off < 1.5 else 0.0)
				_tones[k] = 0.85 if off < 1.5 else -0.5

	# --- What only the look needs ------------------------------------------------------------------------------

	## What lies in drifts beyond what the pieces brought: along the canal and the gully, round the ancients' ring, and
	## strewn over the open ground.
	func _drifts() -> void:
		var done := 0.0
		for k in CANAL.size() - 1:
			var a := CANAL[k]
			var dir := (CANAL[k + 1] - a).normalized()
			var side := Vector2(-dir.y, dir.x)
			var length := a.distance_to(CANAL[k + 1])
			var yaw := atan2(dir.y, dir.x)
			while done < length:
				var p := a + dir * done
				var bed := p + side * rng.randf_range(-3.0, 3.0)
				drift(bed.x, bed.y, 4.0, 1.0, yaw, REEDS, 16)
				var bank := p + side * (10.4 if rng.randf() < 0.5 else -10.4)
				drift(bank.x, bank.y, 4.0, 1.4, yaw, STONES if rng.randf() < 0.5 else WEEDS, 14)
				done += 11.0
			done -= length
		for arm: Array in GULLY:
			for k in arm.size() - 1:
				var a: Vector2 = arm[k]
				var b: Vector2 = arm[k + 1]
				var dir := (b - a).normalized()
				var side := Vector2(-dir.y, dir.x)
				for i in int(a.distance_to(b) / 9.0):
					var p := a + dir * (i * 9.0 + 4.0) + side * rng.randf_range(-3.0, 3.0)
					drift(p.x, p.y, 3.0, 1.2, atan2(dir.y, dir.x), STONES, 12)
					var lip := a + dir * (i * 9.0) + side * (10.0 if i % 2 == 0 else -10.0)
					drift(lip.x, lip.y, 3.5, 0.9, atan2(dir.y, dir.x), WEEDS, 12)
		if ring != Vector2.ZERO:
			for k in 26:
				var a := rng.randf() * TAU
				var r := rng.randf_range(16.0, 25.0)
				drift(ring.x + cos(a) * r, ring.y + sin(a) * r, 3.0, 1.2, a + PI * 0.5, WEEDS if k % 3 else STONES, 14)
		var half := MAP_BLOCKS * BLOCK * 0.5 + 20.0
		for k in 520:
			var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
			if p.length() < 22.0:
				continue
			var roll := rng.randf()
			var kind := WEEDS if roll < 0.4 else (STRAW if roll < 0.62 else (THISTLE if roll < 0.78 else STONES))
			drift(p.x, p.y, rng.randf_range(1.4, 4.0), rng.randf_range(0.7, 1.8), rng.randf() * TAU, kind, rng.randi_range(7, 18))


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.seed = (run_seed ^ SALT) & 0x7fffffff
	plan.rng.seed = plan.seed
	plan.layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	plan.layout.placements.clear()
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
	plan._make_swell()
	plan.run()
	Chests.keep_off_walls(plan.layout, plan.pieces_by_id)
	plan.layout.notes["bf_sown"] = plan.sown
	plan.layout.notes["bf_drifts"] = plan.drifts
	plan.layout.notes["bf_ways"] = plan.ways
	plan.layout.notes["bf_wheat"] = plan.wheat
	return plan.layout
