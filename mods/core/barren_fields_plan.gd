extends RefCounted
## The plan of the Barren Fields (PlanetDef.generator of planet_barren_fields.gd): the Commission's first settlement on
## burnt land. In the middle its yard, where the ship comes down on the threshing floor under the mast; from the yard
## four dirt tracks run out, turning like a wheel, poles and fallen wires beside them, and between them lie the fields,
## divided by fences and ditches. Over all of it the land rises in long low ridges; a dry canal with banks cuts one
## quarter, an eroded gully another, two stretches of road lie sunk, the south-west is stepped in terraces. On four
## sides stand the things seen from everywhere: a grain tower, the ancients' great stones ploughed round, a harvester
## that stopped and a great dead tree. Between them: farmsteads, the sown fields where what came up was not sown,
## scenes of people who left, spoil and clearance heaps, rock ribs on the ridges.
##
## Pieces are chosen by tag (never by id), so a piece of a mod with one of these tags and this planet in its `planets`
## takes its turn: bf_house (1x1), bf_longhouse, bf_barn, bf_silo (2x2), bf_shed, bf_well, bf_windpump, bf_yard,
## bf_table, bf_tools, bf_plough, bf_stones, bf_stake, bf_pole, bf_pole_down, bf_fence, bf_fence_sheet,
## bf_fence_broken, bf_fence_stone, bf_fence_wattle, bf_gate (1x1, on the -z edge of their block), bf_mast, bf_elevator,
## bf_harvester, bf_great_tree (3x3), bf_ancients (5x5), bf_water_tower (2x2), bf_floor (3x3, lies under the landing),
## bf_scene (any size: a composed scene), bf_land (any size: a shape of land, its heights are stamped into the ground),
## bf_heap (spoil beside the canal), bf_outcrop (rock on a ridge).
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order,
## only + - * / and sqrt in the ground). What the planet's device and its client look need is left in Layout.notes:
## "bf_sown", "bf_drifts" (dry weeds, reeds, stones: [x, z, half along, half across, yaw, kind, count]) and
## "bf_wires" ([from, to, broken]; barren_fields_wires.gd makes their points).
##
## The middle distance before the far things, the windbreak (bf_windbreak, 1x1) among it, is barren_fields_framing.gd.
## bf_ruin (3x3) and bf_tree (2x2) place a mod's piece once; the game has none of its own.

const Chests := preload("res://mods/core/barren_fields_chests.gd")
const Levelling := preload("res://mods/core/barren_fields_levelling.gd")
const Framing := preload("res://mods/core/barren_fields_framing.gd")
const Wires := preload("res://mods/core/barren_fields_wires.gd")
const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
const SALT := 0x42415252
## The yard in the middle, cells.
const YARD := Rect2i(26, 26, 9, 9)
## The land between the tracks, turning round the yard, cells: every side of these that lies on the yard or on
## another of them is a track.
const STRIPS: Array[Rect2i] = [Rect2i(10, 10, 25, 16), Rect2i(35, 10, 16, 25), Rect2i(26, 35, 25, 16), Rect2i(10, 26, 16, 25)]
const RING: Array[Rect2i] = [Rect2i(0, 0, 61, 10), Rect2i(0, 51, 61, 10), Rect2i(0, 10, 10, 41), Rect2i(51, 10, 10, 41)]
## The tracks, metres: [along z, where, from, to].
const TRACKS: Array = [[false, -45.0, -305.0, 45.0], [true, 45.0, -305.0, 45.0], [false, 45.0, -45.0, 305.0], [true, -45.0, -45.0, 305.0]]
const TRACK_HALF := 3.5
## A field is at least this many blocks on a side, and one larger than FIELD_MAX is always divided.
const FIELD_MIN := 6
const FIELD_MAX := 10
const SOWN := 4
const FARMS := 5
## The swell of the land, metres either way.
const SWELL := 4.0
## Nothing in the swell, the ridges or the outline of the terraced hill is sharper than this many metres, so they are
## worked out on a grid this wide and laid in between straight: a sample a metre took three times as long to build.
const BROAD := 4
## The long low ridges the fields are laid over: [points, height, half width]; every point is moved a little by the seed.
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
## causeway crosses it every CROSSING metres and wherever a track meets it.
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
## The stretches of road that lie sunk between their banks: [from, to].
const ROADS: Array = [[Vector2(58, 45), Vector2(226, 45)], [Vector2(-45, 114), Vector2(-45, 248)]]
const ROAD_FLOOR := 4.6
const ROAD_RUN := 3.2
const ROAD_DEPTH := 1.8
const FURROW_PERIOD := 6.0
const FURROW_DEPTH := 0.45
## A sown field's ridges are closer, and the rows of stalks stand on them.
const ROW := 3.0
const ROW_DEPTH := 0.24
const DITCH_DEPTH := 0.7
## The ways the furrows of a field may run.
const WAYS: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(0.9659258, 0.258819), Vector2(0.258819, 0.9659258),
	Vector2(-0.258819, 0.9659258), Vector2(0.8660254, 0.5), Vector2(-0.7071068, 0.7071068), Vector2(0.5, 0.8660254)]
## The things seen from everywhere, one of each in a world, and the sides they stand on (north, east, south, west);
## which stands on which side the seed turns.
const GIANTS: Array = [["bf_elevator", 3], ["bf_ancients", 5], ["bf_harvester", 3], ["bf_great_tree", 3]]
const GIANT_SITES: Array[Vector2] = [Vector2(-5, -126), Vector2(138, -6), Vector2(12, 134), Vector2(-134, 8)]
const WATER_TOWER_AT := Vector2(-142, -140)
## The harvester is the lowest of them: it stands nearer than its side's site says, on a knoll this high and wide.
const HARVESTER_NEAR := 0.88
const KNOLL := Vector2(3.5, 46.0)
## The ground a far thing stands on is at least about this high.
const STAND := 2.0
## In sight of a far thing nothing stands whose box reaches higher than this.
const LOW := 2.4
## The furrows round the ancients' stones reach this far, metres.
const RING_FURROWS := 68.0
## The kinds of what lies in drifts (barren_fields_drifts.gd).
const WEEDS := 0
const REEDS := 1
const STONES := 2
const THISTLE := 3
const STRAW := 4
## The farmsteads, on six blocks by six: [tag, x, z, width, depth, quarter turns (a front faces +z, +x, -z, -x)].
const STEADS: Array = [
	[["bf_longhouse", 0, 0, 2, 2, 0], ["bf_house", 4, 0, 1, 1, 0], ["bf_silo", 4, 3, 2, 2, 0], ["bf_shed", 0, 3, 1, 1, 1],
		["bf_yard", 2, 3, 1, 1, 1], ["bf_well", 0, 5, 1, 1, 0], ["bf_table", 2, 2, 1, 1, 0], ["bf_tools", 3, 5, 1, 1, 2],
		["bf_gate", 3, 0, 1, 1, 0]],
	[["bf_barn", 0, 0, 2, 2, 0], ["bf_house", 5, 1, 1, 1, 3], ["bf_house", 5, 3, 1, 1, 3], ["bf_windpump", 0, 4, 1, 1, 0],
		["bf_yard", 2, 3, 1, 1, 0], ["bf_yard", 1, 2, 1, 1, 3], ["bf_table", 3, 2, 1, 1, 1], ["bf_shed", 3, 5, 1, 1, 2],
		["bf_tools", 5, 5, 1, 1, 0], ["bf_gate", 3, 0, 1, 1, 0]],
	[["bf_longhouse", 0, 0, 2, 2, 0], ["bf_longhouse", 4, 2, 2, 2, 3], ["bf_house", 0, 4, 1, 1, 1], ["bf_well", 2, 3, 1, 1, 0],
		["bf_shed", 3, 0, 1, 1, 0], ["bf_yard", 2, 5, 1, 1, 2], ["bf_table", 1, 2, 1, 1, 0], ["bf_gate", 4, 0, 1, 1, 0]],
	[["bf_barn", 3, 0, 2, 2, 0], ["bf_house", 0, 0, 1, 1, 0], ["bf_house", 0, 2, 1, 1, 1], ["bf_house", 0, 4, 1, 1, 1],
		["bf_well", 2, 2, 1, 1, 0], ["bf_windpump", 5, 3, 1, 1, 0], ["bf_yard", 3, 4, 1, 1, 1], ["bf_tools", 2, 5, 1, 1, 0],
		["bf_gate", 1, 0, 1, 1, 0]],
]
## What stands in the yard round the landing: [tag, x, z, width, depth, quarter turns] in the yard's blocks.
const HOME: Array = [
	["bf_mast", 0, 0, 3, 3, 0], ["bf_house", 0, 1, 1, 1, 1], ["bf_house", 0, 2, 1, 1, 1], ["bf_shed", 0, 6, 1, 1, 1],
	["bf_house", 1, 8, 1, 1, 2], ["bf_house", 7, 8, 1, 1, 2], ["bf_house", 8, 6, 1, 1, 3], ["bf_well", 7, 1, 1, 1, 0],
	["bf_table", 6, 4, 1, 1, 1], ["bf_yard", 1, 7, 1, 1, 0], ["bf_yard", 6, 7, 1, 1, 2], ["bf_tools", 2, 2, 1, 1, 1],
	["bf_tools", 6, 2, 1, 1, 3], ["bf_stake", 3, 8, 1, 1, 0], ["bf_stake", 8, 3, 1, 1, 1],
]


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
	## {"rect": Rect2i, "role", "way": Vector2, "tone": float}
	var fields: Array[Dictionary] = []
	## The lines between fields: {"z": along z or x, "at", "from", "to" (metres), "kind": "fence", "ditch" or ""}.
	var lines: Array[Dictionary] = []
	## Level ground: {"rect": Rect2 (metres), "y" (NAN: what the land is in its middle), "blend", "tones": bool}.
	var pads: Array[Dictionary] = []
	var sown: Array[Dictionary] = []
	var drifts: Array = []
	## Poles in the order of their lines: [placement, line number, stands].
	var poles: Array = []
	## The ways worn from the threshing floor to the far giants, each a line of points.
	var ways: Array = []
	## The ancients' stones, metres.
	var ring := Vector2.ZERO
	## The far thing of each side (north, east, south, west), metres; zero where none stands.
	var aims: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var knoll := Vector2.ZERO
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
		_windbreak()
		for strip in STRIPS:
			_divide(strip)
		_choose_roles()
		_home()
		for f in fields:
			match f.role:
				"farm": _farm(f)
				"sown": _sown(f)
		_pole_lines()
		_fences()
		_welcome()
		for f in fields:
			if f.role == "ploughed" or f.role == "fallow" or f.role == "burnt" or f.role == "target":
				_field_things(f)
		_scenes()
		_heaps_and_ribs()
		_land()
		_beyond()
		_ground()
		_burns()
		_drifts()
		_wires()

	## The ridges, moved by the seed, and the ground the canal, the gully and the sunk roads need.
	func _lines_of_land() -> void:
		for r: Array in RIDGES:
			var points: Array[Vector2] = []
			for p: Vector2 in r[0]:
				points.append(p + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0)))
			ridges.append([points, float(r[1]) * rng.randf_range(0.85, 1.12), float(r[2])])
		_keep_clear(CANAL, CANAL_FLOOR + CANAL_RUN + 3.0)
		for arm: Array in GULLY:
			_keep_clear(arm, GULLY_FLOOR + GULLY_RUN + 2.0)
		for road: Array in ROADS:
			_keep_clear(road, ROAD_FLOOR + ROAD_RUN)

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
			if GIANTS[i][0] == "bf_harvester":
				spot *= HARVESTER_NEAR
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
			# A way worn to it from the threshing floor, bending once, with stones heaped along it.
			var to := Vector2(pl.center.x, pl.center.z)
			aims[side] = to
			if piece.has_tag("bf_harvester"):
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
		var tower := put(pick("bf_water_tower", Vector2i(2, 2)), cell_of(WATER_TOWER_AT) - Vector2i.ONE, rng.randi() % 4)
		if not tower.is_empty():
			level_under(tower, 2.0, 10.0)

	## The dead windbreak on its bank to the south: the trees stand where the row runs, not on the grid.
	func _windbreak() -> void:
		var aim := aims[Framing.SOUTH]
		var u := aim.normalized()
		var spots := Framing.row(aim)
		for k in spots.size():
			var piece := pick("bf_windbreak")
			var cell := cell_of(spots[k])
			var pl := put(piece, cell, 0 if absf(u.x) > absf(u.y) else 1)
			if not pl.is_empty():
				pl.center = Vector3(spots[k].x, 0.0, spots[k].y)

	## Divides a strip of land into fields, and the lines between them into fences, ditches and open ways.
	func _divide(r: Rect2i) -> void:
		var can_x := r.size.x >= FIELD_MIN * 2
		var can_z := r.size.y >= FIELD_MIN * 2
		var big := r.size.x > FIELD_MAX or r.size.y > FIELD_MAX
		if not (can_x or can_z) or (not big and (r.get_area() <= 80 or rng.randf() < 0.5)):
			fields.append({"rect": r, "role": "", "way": WAYS[rng.randi() % WAYS.size()], "tone": 0.0})
			return
		var along_x := can_x and (r.size.x >= r.size.y or not can_z)
		var side := r.size.x if along_x else r.size.y
		var cut := rng.randi_range(FIELD_MIN, side - FIELD_MIN)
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
		var roll := rng.randf()
		var kind := "fence" if roll < 0.62 else ("ditch" if roll < 0.86 else "")
		var whole := rect_of(r)
		if along_x:
			lines.append({"z": true, "at": edge(b.position.x), "from": whole.position.y, "to": whole.end.y, "kind": kind})
		else:
			lines.append({"z": false, "at": edge(b.position.y), "from": whole.position.x, "to": whole.end.x, "kind": kind})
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
				f.role = "fallow"
				order.erase(f)
		_choose_target(order)
		var sown_at: Array[Vector2] = []
		for k in SOWN:
			if _take(order, "sown", 75.0, 110.0, sown_at, 3).is_empty() and _take(order, "sown", 60.0, 70.0, sown_at, 3).is_empty() \
					and _take(order, "sown", 55.0, 45.0, sown_at, 2).is_empty():
				_take(order, "sown", 55.0, 45.0, sown_at, 2, 0.0)
		var farm_at: Array[Vector2] = []
		for k in FARMS + 1:
			if k == FARMS and farm_at.size() >= FARMS:
				break
			if _take(order, "farm", 65.0, 100.0, farm_at, 3).is_empty() and _take(order, "farm", 60.0, 60.0, farm_at, 3).is_empty() \
					and _take(order, "farm", 55.0, 45.0, farm_at, 3).is_empty() \
					and _take(order, "farm", 55.0, 45.0, farm_at, 3, 0.0).is_empty():
				_take(order, "farm", 45.0, 30.0, farm_at, 2, 0.0)
		for f: Dictionary in order:
			if f.role == "":
				var roll := rng.randf()
				f.role = "ploughed" if roll < 0.5 else ("fallow" if roll < 0.78 else "burnt")
		# Every field has a tone of its own: the plan of the settlement is read from above.
		var tones := {"ploughed": -0.06, "fallow": 0.24, "burnt": -0.14, "sown": -0.05, "farm": 0.08, "target": 0.1}
		for f in fields:
			f.tone = float(tones[f.role]) + rng.randf_range(-0.1, 0.1)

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

	func _home() -> void:
		for e: Array in HOME:
			var cell := YARD.position + Vector2i(e[1], e[2])
			var pl := put(pick(e[0], Vector2i(e[3], e[4])), cell, e[5])
			if not pl.is_empty():
				# The mast stands on its feet at the corners: the land comes close to it.
				var mast: bool = e[0] == "bf_mast"
				level_under(pl, 3.0 if mast else 1.0, 3.0 if mast else 7.0)

	## A farmstead in the middle of its field, the whole of it turned a random number of quarter turns, on level ground.
	func _farm(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var origin := r.position + (r.size - Vector2i(6, 6)) / 2
		var q := rng.randi() % 4
		var made := int(f.get("stead", 0))
		for other in fields:
			if other.has("stead"):
				made += 1
		f.stead = made % STEADS.size()
		for e: Array in STEADS[f.stead]:
			var x: int = e[1]
			var z: int = e[2]
			var w: int = e[3]
			var d: int = e[4]
			var rot: int = e[5]
			for k in q:  # a quarter turn of the six by six, as the pieces turn
				var nx := z
				var nz := 6 - x - w
				x = nx
				z = nz
				var held := w
				w = d
				d = held
				rot = (rot + 1) % 4
			var piece_size := Vector2i(e[3], e[4])
			var piece := pick(e[0], piece_size)
			# A big building with no room, or in the way of a far thing, goes to the nearest place of its field.
			if put(piece, origin + Vector2i(x, z), rot).is_empty() and piece != null and piece_size != Vector2i.ONE:
				_put_within(piece, r, origin + Vector2i(x, z), rot)
		var ground := rect_of(Rect2i(origin, Vector2i(6, 6)))
		pads.append({"rect": ground.grow(1.0), "y": NAN, "blend": 14.0, "tones": true})
		for k in 5:
			drift(rng.randf_range(ground.position.x, ground.end.x), rng.randf_range(ground.position.y, ground.end.y), 2.6, 1.6,
				rng.randf() * TAU, THISTLE, 14)

	## Puts `piece` on the free cells of the field `r` nearest to `spot`, on level ground of its own.
	func _put_within(piece: LevelPieceDef, r: Rect2i, spot: Vector2i, rot: int) -> void:
		var cells: Array[Vector2i] = []
		for z in range(r.position.y, r.end.y - 1):
			for x in range(r.position.x, r.end.x - 1):
				cells.append(Vector2i(x, z))
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := (a - spot).length_squared()
			var db := (b - spot).length_squared()
			return da < db if da != db else (a.y < b.y if a.y != b.y else a.x < b.x))
		for cell in cells:
			var pl := put(piece, cell, rot)
			if not pl.is_empty():
				level_under(pl, 1.0, 8.0)
				return

	## A sown field: the patch of rows round its store, and the one furrow the plough cut through them from the side the
	## landing is on. The plough still lies at its end.
	func _sown(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var cell := r.position + r.size / 2
		var store := Vector2(at(cell.x), at(cell.y))
		var field := rect_of(r)
		var half := Vector2(minf(minf(store.x - field.position.x, field.end.x - store.x) - 5.0, 29.0),
			minf(minf(store.y - field.position.y, field.end.y - store.y) - 5.0, 29.0))
		var axis := rng.randi() % 2
		var from_side := -1.0 if store[axis] > 0.0 else 1.0
		f.way = WAYS[axis]
		f.store = store
		var mouth := store[axis] + from_side * (half[axis] + 3.0)
		sown.append({"store": store, "half": half, "axis": axis, "mouth": mouth})
		var back := Vector2i.ZERO
		back[axis] = roundi(from_side)
		put(pick("bf_plough"), cell + back, axis)
		taken[cell] = true  # the store (barren_fields_sowing.gd) stands here
		# Two marks at the mouth of the plough's furrow.
		var off := Vector2i.ZERO
		off[1 - axis] = 1
		var mouth_cell := cell
		mouth_cell[axis] = int(floorf(mouth / BLOCK + layout.total * 0.5))
		put(pick("bf_stake"), mouth_cell + off, rng.randi() % 4)
		# The plough's furrow is cut flat from the mouth to the store: no shape of land lies across it.
		var step := back
		var along := cell
		while along != mouth_cell + step:
			taken[along] = true
			along += step
		# The rows lie level: whatever the land does, the field was made even.
		# Level well past its edge: a shot from there, over the rows, goes over them.
		pads.append({"rect": Rect2(store - half - Vector2.ONE * 7.0, half * 2.0 + Vector2.ONE * 14.0), "y": NAN, "blend": 14.0,
			"tones": true})
		for z in range(-int(half.y / BLOCK), int(half.y / BLOCK) + 1):
			for x in range(-int(half.x / BLOCK), int(half.x / BLOCK) + 1):
				taken[cell + Vector2i(x, z)] = true

	## The poles that carried the word from the mast: beside every track and out to what stands east, some leaning,
	## some down, their wires fallen.
	func _pole_lines() -> void:
		var mid := layout.total / 2
		var number := 0
		# [first cell, step, poles, spare step when the cell is taken]
		var runs: Array = [
			[Vector2i(mid - 6, mid - 5), Vector2i(-2, 0), 10, Vector2i(0, -1)],
			[Vector2i(mid + 5, mid - 6), Vector2i(0, -2), 10, Vector2i(1, 0)],
			[Vector2i(mid + 6, mid + 5), Vector2i(2, 0), 10, Vector2i(0, 1)],
			[Vector2i(mid - 5, mid + 6), Vector2i(0, 2), 10, Vector2i(-1, 0)],
			[Vector2i(mid + 5, mid - 1), Vector2i(2, 0), 5, Vector2i(0, -1)],
		]
		for run: Array in runs:
			var cell: Vector2i = run[0]
			var step: Vector2i = run[1]
			var spare: Vector2i = run[3]
			# The cross bar stands across the wires: along z for a line running along x.
			var rot := 1 if step.x != 0 else 0
			for k: int in run[2]:
				var roll := rng.randf()
				var stands := roll < 0.82
				var piece := pick("bf_pole" if stands else "bf_pole_down")
				var spot := cell + step * k
				var pl := put(piece, spot, rot)
				if pl.is_empty():
					pl = put(piece, spot + spare, rot)
				if pl.is_empty():
					continue
				level_under(pl, 4.0, 3.0, true)
				poles.append([pl, number, stands])
				if rng.randf() < 0.5:
					drift(pl.center.x, pl.center.z, 1.6, 1.0, rng.randf() * TAU, WEEDS, 10)
			number += 1
		# Boundary posts lead to the other three sides.
		for lead: Array in [[Vector2i(mid - 1, mid + 6), Vector2i(0, 2), 3], [Vector2i(mid - 1, mid - 6), Vector2i(0, -2), 3],
				[Vector2i(mid - 6, mid + 1), Vector2i(-2, 0), 4]]:
			for k: int in lead[2]:
				var pl := put(pick("bf_stake"), lead[0] + lead[1] * k, rng.randi() % 4)
				if not pl.is_empty():
					level_under(pl, 4.0, 3.0, true)

	## The fences along the lines that have one: a piece to a block, with a gap every third or fourth.
	func _fences() -> void:
		var mid := layout.total * 0.5
		for line in lines:
			if line.kind != "fence":
				continue
			var roll := rng.randf()
			var tag := "bf_fence" if roll < 0.34 else ("bf_fence_stone" if roll < 0.56 else ("bf_fence_wattle" if roll < 0.74
				else ("bf_fence_sheet" if roll < 0.86 else "bf_fence_broken")))
			var across := int(floorf(float(line.at) / BLOCK + mid + 0.01))
			var first := int(floorf(float(line.from) / BLOCK + mid + 0.01))
			var last := int(floorf(float(line.to) / BLOCK + mid + 0.01))
			var gap := rng.randi() % 4
			for c in range(first, last):
				gap += 1
				if gap >= 3 and rng.randf() < 0.55:
					gap = 0
					continue
				var piece := tag if rng.randf() < 0.82 else "bf_fence_broken"
				# A fence lies on the -z edge of its block; a quarter turn brings it to -x.
				var cell := Vector2i(across, c) if line.z else Vector2i(c, across)
				var rot := 1 if line.z else 0
				var pl := put(pick(piece), cell, rot)
				if pl.is_empty():
					continue
				var spot := Vector2(pl.center.x - 3.8, pl.center.z) if line.z else Vector2(pl.center.x, pl.center.z - 3.8)
				pl["anchor"] = spot
				var half := Vector2(0.6, 4.2) if line.z else Vector2(4.2, 0.6)
				pads.append({"rect": Rect2(spot - half, half * 2.0), "y": NAN, "blend": 2.5, "tones": true})
				if rng.randf() < 0.3:  # stones ploughed up to the edge of the field
					drift(spot.x + (1.6 if line.z else 0.0), spot.y + (0.0 if line.z else 1.6), 4.0, 0.8, PI * 0.5 if line.z else 0.0, STONES, 9)
				if rng.randf() < 0.45:
					var side := Vector2(0.9, 0.0) if line.z else Vector2(0.0, 0.9)
					side *= 1.0 if rng.randf() < 0.5 else -1.0
					drift(spot.x + side.x, spot.y + side.y, 4.0, 0.7, PI * 0.5 if line.z else 0.0, WEEDS, 18)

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

	## Puts a scene near `p`, facing the landing.
	func _scene_at(p: Vector2) -> void:
		var rot := (3 if p.x > 0.0 else 1) if absf(p.x) > absf(p.y) else (2 if p.y > 0.0 else 0)
		var pl := deal_near("bf_scene", p, rot)
		if pl.is_empty():
			return
		level_under(pl, 1.0, 7.0)
		var c := Vector2(pl.center.x, pl.center.z)
		drift(c.x + rng.randf_range(-4.0, 4.0), c.y + rng.randf_range(-4.0, 4.0), 3.0, 1.4, rng.randf() * TAU,
			WEEDS if rng.randf() < 0.6 else STRAW, 16)

	## Round the landing: the first things seen are what people left.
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
		# Scrub and picked stones round the threshing floor, between the four ways to look: something near before the
		# far things. Placed by the seed alone, so that nothing else moves for them.
		for k in 16:
			var way := TAU * (floorf(k / 4.0) * 0.25 + 0.055 + 0.047 * (k % 4) + 0.02 * LevelNoise.hash2(k, 1, seed + 61))
			var spot := Vector2.from_angle(way) * (17.0 + 12.0 * LevelNoise.hash2(k, 2, seed + 61))
			var kind: int = [STONES, WEEDS, THISTLE, WEEDS][int(LevelNoise.hash2(k, 3, seed + 61) * 4.0)]
			drift(spot.x, spot.y, 2.4, 1.1, way + PI * 0.5, kind, 14)

	## What was left in an open field: stones heaped at its corners, marks, now and then a plough or a cart.
	func _field_things(f: Dictionary) -> void:
		var r: Rect2i = f.rect
		var inner := r.grow(-1)
		var corners: Array[Vector2i] = [inner.position, Vector2i(inner.end.x - 1, inner.position.y),
			Vector2i(inner.position.x, inner.end.y - 1), inner.end - Vector2i.ONE]
		shuffle(corners)
		_small("bf_stones", corners[0])
		if rng.randf() < 0.6:
			_small("bf_stake", corners[1])
		if rng.randf() < 0.5:
			_small("bf_stones", corners[2])
		for c in corners:
			if rng.randf() < 0.5:
				drift(at(c.x) + rng.randf_range(-6.0, 6.0), at(c.y) + rng.randf_range(-6.0, 6.0), 3.5, 1.5, rng.randf() * TAU,
					THISTLE if rng.randf() < 0.5 else WEEDS, 18)
		for k in 2:
			var cell := Vector2i(rng.randi_range(inner.position.x, inner.end.x - 1), rng.randi_range(inner.position.y, inner.end.y - 1))
			var roll := rng.randf()
			if f.role == "ploughed":
				if roll < 0.2:
					_small("bf_plough", cell)
				elif roll < 0.6:
					_small("bf_tools", cell)
			elif roll < 0.12:
				_small("bf_yard", cell)
			elif roll < 0.4:
				_small("bf_fence_broken", cell)

	func _small(tag: String, cell: Vector2i) -> void:
		var pl := put(pick(tag), cell, rng.randi() % 4)
		if not pl.is_empty():
			level_under(pl, 1.5, 4.0)

	## Scenes strewn over the map, about one to a square of sixty metres, so that there is always one to walk to.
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

	## Spoil beside the canal where it was dug out, and rock breaking through along the crests of the ridges.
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

	## Past the edge of the world the settlement goes on a little: heaps, marks, a house no one can reach.
	func _beyond() -> void:
		var half := MAP_BLOCKS * BLOCK * 0.5
		for k in 70:
			var side := k % 4
			var u := rng.randf_range(-half - 40.0, half + 40.0)
			var out := half + rng.randf_range(12.0, 75.0)
			var p: Vector2 = [Vector2(u, -out), Vector2(out, u), Vector2(u, out), Vector2(-out, u)][side]
			var roll := rng.randf()
			var tag := "bf_house" if roll < 0.14 else ("bf_heap" if roll < 0.34 else ("bf_stones" if roll < 0.55
				else ("bf_stake" if roll < 0.68 else ("bf_fence" if roll < 0.82 else "bf_windpump"))))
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
		# The land as it lies, before a plough touched it: what is dug is dug from this.
		var land := layout.terrain.duplicate()
		for f in fields:
			_field_ground(rect_of(f.rect), f)
		for k in RING.size():
			_field_ground(rect_of(RING[k]), {"role": "ploughed", "way": WAYS[(seed + k * 3) % WAYS.size()], "tone": -0.1 + 0.1 * k})
		_field_ground(rect_of(YARD), {"role": "yard", "way": WAYS[0], "tone": 0.12})
		_ring_furrows(land)
		_tones = Framing.comb(layout, _tones, land, aims)
		for line in lines:
			if line.kind == "ditch":
				_ditch(line)
		for t: Array in TRACKS:
			_track(t)
		_dig_canal(land)
		for arm in GULLY.size():
			_dig_gully(land, GULLY[arm], arm)
		for road: Array in ROADS:
			_dig_road(land, road)
		_tones = Levelling.level(layout, pads, _tones)
		_stamp_land()
		Framing.banks(layout, _tones, aims)
		for s in sown:
			_plough_furrow(s)
		_threshing_floor()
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
			var spot: Vector2 = pl.get("anchor", Vector2(c.x, c.z))
			# A shape of land has its own height in the ground: it stands on what was there before.
			var y: float = pl.get("base", layout.terrain[clampi(roundi(spot.y + outer), 0, n - 1) * n
				+ clampi(roundi(spot.x + outer), 0, n - 1)])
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
		# No far thing stands in a hollow, and the harvester stands on a knoll.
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

	## The swell of a field and its furrows: straight ones, or the closer rows of a sown field. A headland is left round
	## every field, and every field has its own tone.
	func _field_ground(r: Rect2, f: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(r)
		var role: String = f.role
		var way: Vector2 = f.way
		var own: float = f.tone
		var store: Vector2 = f.get("store", Vector2.ZERO)
		var period := ROW if role == "sown" else FURROW_PERIOD
		var depth := ROW_DEPTH if role == "sown" else FURROW_DEPTH
		if role == "fallow" or role == "burnt":
			depth = 0.12
		elif role == "yard" or role == "target":
			depth = 0.0 if role == "yard" else 0.2
		var strength := 0.55 if role == "fallow" or role == "burnt" else 1.25
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			var head_z := minf(z - r.position.y, r.end.y - z)
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var k := j * n + i
				var head := minf(minf(x - r.position.x, r.end.x - x), head_z)
				var w := clampf((head - 3.0) / 3.0, 0.0, 1.0)
				if w <= 0.0:
					_tones[k] += 0.14
					continue
				var s := 0.0
				var u := x * -way.y + z * way.x
				if role == "sown":
					u = (x - store.x) * -way.y + (z - store.y) * way.x + ROW * 0.5
				var t := u / period
				t -= floorf(t)
				s = 1.0 - absf(2.0 * t - 1.0)
				s = s * s * (3.0 - 2.0 * s) - 0.5
				layout.terrain[k] += s * depth * w
				_tones[k] += (s * strength + own) * w

	## Round the ancients' stones the settlers' furrows go in rings.
	func _ring_furrows(land: PackedFloat32Array) -> void:
		if ring == Vector2.ZERO:
			return
		var n := layout.samples()
		var outer := layout.outer_half()
		var span := _span(Rect2(ring, Vector2.ZERO).grow(RING_FURROWS))
		for j in range(span[2], span[3] + 1):
			var z := j - outer
			for i in range(span[0], span[1] + 1):
				var x := i - outer
				var d := Vector2(x, z).distance_to(ring)
				if d >= RING_FURROWS:
					continue
				var k := j * n + i
				var w := _ease((RING_FURROWS - d) / 6.0)
				var t := d / FURROW_PERIOD
				t -= floorf(t)
				var s := 1.0 - absf(2.0 * t - 1.0)
				s = s * s * (3.0 - 2.0 * s) - 0.5
				var ploughed := 1.0 if d > 25.0 else 0.0
				layout.terrain[k] = lerpf(layout.terrain[k], land[k] + s * FURROW_DEPTH * ploughed, w)
				_tones[k] = lerpf(_tones[k], s * 1.35 * ploughed - 0.1 + 0.3 * (1.0 - ploughed), w)

	## A ditch along a line between fields, with a level crossing every forty metres or so.
	func _ditch(line: Dictionary) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var from := float(line.from)
		var to := float(line.to)
		var at_line := float(line.at)
		var r := Rect2(at_line - 3.0, from, 6.0, to - from) if line.z else Rect2(from, at_line - 3.0, to - from, 6.0)
		var span := _span(r)
		var crossing := 12.0 + LevelNoise.hash2(int(at_line), int(from), seed) * 16.0
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var along := (j - outer) if line.z else (i - outer)
				var off := absf(((i - outer) if line.z else (j - outer)) - at_line)
				var deep := clampf((2.8 - off) / 2.0, 0.0, 1.0)
				deep = deep * deep * (3.0 - 2.0 * deep)
				deep *= clampf((minf(along - from, to - along) - 5.0) / 4.0, 0.0, 1.0)
				var t := (along - from - crossing) / 40.0
				t -= floorf(t)
				deep *= clampf((minf(t, 1.0 - t) * 40.0 - 3.0) / 3.0, 0.0, 1.0)
				if deep > 0.0:
					var k := j * n + i
					layout.terrain[k] -= DITCH_DEPTH * deep
					_tones[k] = lerpf(_tones[k], -1.0, deep)

	## A dirt track: beaten pale down two ruts.
	func _track(t: Array) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var along_z: bool = t[0]
		var at_line: float = t[1]
		var from: float = t[2]
		var to: float = t[3]
		var r := Rect2(at_line - TRACK_HALF, from, TRACK_HALF * 2.0, to - from) if along_z \
			else Rect2(from, at_line - TRACK_HALF, to - from, TRACK_HALF * 2.0)
		var span := _span(r)
		for j in range(span[2], span[3] + 1):
			for i in range(span[0], span[1] + 1):
				var off := absf(((i - outer) if along_z else (j - outer)) - at_line)
				var rut := 1.0 - clampf(absf(off - 1.5) / 1.0, 0.0, 1.0)
				var k := j * n + i
				_tones[k] = 0.75 - 1.15 * rut if off < TRACK_HALF - 0.5 else 0.35
				layout.terrain[k] -= 0.1 * rut

	## A footway trodden pale, two metres and a half wide.
	func _worn_way(way: Array) -> void:
		var touched := _measure(way, 3.0)
		for k in touched:
			var d := _dist[k]
			_tones[k] = lerpf(0.7, _tones[k], _ease((d - 1.2) / 1.8))
		_forget(touched)

	func _dig_canal(land: PackedFloat32Array) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var reach := CANAL_FLOOR + CANAL_RUN + 6.0
		var touched := _measure(CANAL, reach)
		for k in touched:
			var x := (k % n) - outer
			var z := (k / n) - outer
			var d := _dist[k]
			# Filled where one crosses: at every CROSSING metres, and where a track runs.
			var t := _along[k] / CROSSING
			t -= floorf(t)
			var crossing := minf(t, 1.0 - t) * CROSSING
			var track := minf(minf(absf(z - 45.0), absf(z + 45.0)), minf(absf(x - 45.0), absf(x + 45.0)))
			var open := _ease((minf(crossing, track) - 4.5) / 4.0)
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
			var track := minf(absf(x + 45.0), absf(z + 45.0))
			var open := down * _ease((track - 6.0) / 5.0)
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

	func _dig_road(land: PackedFloat32Array, road: Array) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var reach := ROAD_FLOOR + ROAD_RUN + 5.0
		var length := (road[0] as Vector2).distance_to(road[1])
		var touched := _measure(road, reach)
		for k in touched:
			var x := (k % n) - outer
			var z := (k / n) - outer
			var d := _dist[k]
			var open := _ease(minf(_along[k], length - _along[k]) / 22.0)
			# Level with the canal's causeway where it crosses.
			var dug := 1.0 - _ease((d - ROAD_FLOOR) / ROAD_RUN)
			var bank := _ease(1.0 - absf(d - (ROAD_FLOOR + ROAD_RUN + 1.6)) / 2.6)
			var keep := _ease((reach - d) / 2.0)
			var at_canal := _ease((Vector2(x, z).distance_to(Vector2(108.0, 48.0)) - 14.0) / 10.0)
			var y := land[k] + (-ROAD_DEPTH * dug + 0.7 * bank) * open * at_canal
			layout.terrain[k] = lerpf(layout.terrain[k], y, keep * at_canal)
			var rut := 1.0 - clampf(absf(d - 1.6) / 1.0, 0.0, 1.0)
			var tone := 0.6 - 1.0 * rut if d < ROAD_FLOOR - 0.6 else (-0.7 * dug * (1.0 - dug) * 4.0 + 0.4 * bank)
			_tones[k] = lerpf(_tones[k], tone, keep * at_canal)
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

	## Under the threshing floor's stones the earth is dark, so that their joints read; no line rounds it.
	func _threshing_floor() -> void:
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
				_tones[k] = lerpf(-0.3 + 0.5 * grain, _tones[k], _ease((d - 9.0) / 5.0))

	## The one furrow the plough cut through a sown field: the way in that wakes nothing.
	func _plough_furrow(s: Dictionary) -> void:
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

	## Where the old burning still shows: broad patches of ash (Layout.craters colour them, nothing is dug).
	func _burns() -> void:
		var half := MAP_BLOCKS * BLOCK * 0.5 + 60.0
		for k in 60:
			var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
			var r := rng.randf_range(4.0, 10.0)
			if p.length() < 40.0 + r or sown.any(func(s: Dictionary) -> bool: return p.distance_to(s.store) < 40.0):
				continue
			if layout.craters.size() < 22:
				layout.craters.append(Vector4(p.x, p.y, r, 0.0))

	## What lies in drifts beyond what the pieces brought: along the canal and the gully, by the tracks, round the
	## stones, and strewn over the open ground.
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
		for t: Array in TRACKS:
			var u: float = t[2]
			while u < float(t[3]):
				u += rng.randf_range(9.0, 22.0)
				var off := float(t[1]) + (TRACK_HALF + 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
				var p := Vector2(off, u) if t[0] else Vector2(u, off)
				drift(p.x, p.y, 2.8, 0.6, PI * 0.5 if t[0] else 0.0, WEEDS, 10)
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

	## The wires from pole to pole, after the poles have their ground.
	func _wires() -> void:
		var wires: Array = []
		for k in range(1, poles.size()):
			var a: Array = poles[k - 1]
			var b: Array = poles[k]
			if a[1] != b[1] or not (a[2] or b[2]):
				continue
			var from: Dictionary = a[0]
			var to: Dictionary = b[0]
			var p: Vector3 = from.center + Vector3(0.0, float(from.lift) + 7.3, 0.0)
			var q: Vector3 = to.center + Vector3(0.0, float(to.lift) + 7.3, 0.0)
			if p.distance_to(q) > 36.0:
				continue
			var broken: bool = not (a[2] and b[2])
			if not a[2]:
				wires.append([q, Vector3(p.x, float(from.lift) + 0.1, p.z), true])
			else:
				wires.append([p, Vector3(q.x, float(to.lift) + 0.1, q.z) if broken else q, broken])
		# None runs through a wall: such a span was carried off.
		layout.notes["bf_wires"] = wires.filter(func(w: Array) -> bool: return not Wires.blocked(layout, w))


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
	return plan.layout
