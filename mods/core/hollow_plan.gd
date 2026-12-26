extends RefCounted
## The plan of the Hollow (PlanetDef.generator of planet_hollow.gd): a cave under the skin of a living planet. The
## whole world is rock but for halls and the galleries between them; the way leads down, from the mouth at one side of
## the map, where the ship comes down through the fallen roof, to the deepest hall at the other, forty metres below.
## The ground is one height field as everywhere, and the vault (Layout.vault) a second one over it: a wall is the
## ground rising steeply until it meets the vault coming down.
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order).

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 5
const SALT := 0x484F4C57

## Where the ground of solid rock stands (metres): above every floor, hidden behind the walls.
const ROCK := 14.0
## How steeply the walls rise (metres a metre), how high the vault stands at a wall as a share of its height in the
## middle, and how fast it comes down into the rock behind.
const WALL := 6.0
const EDGE := 0.62
const DIP := 1.6
## How far from the middle of a passage its vault is at its full height, metres.
const ARCH := 9.0
## How far the rock is shaped round a space, metres.
const REACH := 9.0
## Ground of the hollows blends over this many metres where two spaces meet.
const BLEND := 5.0
## The open mouth over the landing and the breach over the deepest hall, metres across (radius), and how high above the
## vault the shaft round them reaches.
const MOUTH_OPEN := 15.0
const BREACH_OPEN := 11.0
const SHAFT_HIGH := 40.0
## The Well: a pit in the floor of the "low" hall, its radius and depth, metres.
const WELL_R := 7.0
const WELL_DEPTH := 13.0
## The lake of the lake hall: its share of the hall's radius, how deep its bed lies and how far under the floor its water.
const LAKE_SHARE := 0.55
const LAKE_BED := 0.95
const LAKE_LEVEL := 0.25
## A way through a passage is left this wide, half of it, metres.
const LANE := 4.2


## A space carved out of the rock: a hall (a == b) or a length of gallery between two points.
class Cut:
	extends RefCounted
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var r := 6.0
	## The floor at both ends and the height of the vault over it.
	var fa := 0.0
	var fb := 0.0
	var high := 7.0
	## The share of the length the floor keeps its first height before going down to the second.
	var flat_a := 0.0
	var flat_b := 0.0
	## True: the floor drops at once at this share of the way, a ledge to jump down from.
	var drop := -1.0

	func nearest(x: float, z: float) -> float:
		var abx := b.x - a.x
		var abz := b.y - a.y
		var len2 := abx * abx + abz * abz
		return 0.0 if len2 == 0.0 else clampf(((x - a.x) * abx + (z - a.y) * abz) / len2, 0.0, 1.0)

	func floor_at(t: float) -> float:
		if drop >= 0.0:
			return fa if t < drop else fb
		var u := clampf((t - flat_a) / maxf(1.0 - flat_a - flat_b, 0.05), 0.0, 1.0)
		return lerpf(fa, fb, u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5)


## A hall of the cave: its middle, radius, floor, vault and what stands in it.
class Hall:
	extends RefCounted
	var at := Vector2.ZERO
	var r := 20.0
	var floor_y := 0.0
	var high := 14.0
	var kind := ""


class Plan:
	extends RefCounted
	var seed := 0
	var rng := RandomNumberGenerator.new()
	var halls: Dictionary = {}
	var cuts: Array = []
	## From the mouth towards the deepest hall, a unit vector, and across it.
	var along := Vector2.DOWN
	var across := Vector2.RIGHT
	## The middle of the Well.
	var well := Vector2.ZERO
	## The galleries between halls (not the halls themselves, nor the passages that are lost).
	var ways: Array = []

	func hall(id: String, u: float, v: float, r: float, floor_y: float, high: float, kind: String) -> Hall:
		var h := Hall.new()
		h.at = along * (u - 0.5) * 310.0 + across * v
		h.r = r
		h.floor_y = floor_y
		h.high = high
		h.kind = kind
		halls[id] = h
		var c := Cut.new()
		c.a = h.at
		c.b = h.at
		c.r = r
		c.fa = floor_y
		c.fb = floor_y
		c.high = high
		cuts.append(c)
		return h

	## A gallery between two halls, bent once on the way. `half` is half its width.
	func gallery(from: String, to: String, half: float, high: float, bend: float, drop: bool = false) -> void:
		var a: Hall = halls[from]
		var b: Hall = halls[to]
		var span := b.at - a.at
		var side := span.orthogonal().normalized() * bend
		var mid := a.at + span * 0.5 + side
		var first := a.at.distance_to(mid)
		var second := mid.distance_to(b.at)
		var total := first + second
		# The floor is level in both halls; the slope lies between their edges.
		var lead := clampf((a.r * 0.75) / total, 0.0, 0.45)
		var tail := clampf((b.r * 0.75) / total, 0.0, 0.45)
		var split := first / total
		var mid_floor := lerpf(a.floor_y, b.floor_y, clampf((split - lead) / maxf(1.0 - lead - tail, 0.05), 0.0, 1.0))
		if drop:
			# A ledge near the far end: the upper floor runs on to it and falls.
			mid_floor = a.floor_y
		var one := Cut.new()
		one.a = a.at
		one.b = mid
		one.r = half
		one.fa = a.floor_y
		one.fb = mid_floor
		one.high = high
		one.flat_a = clampf(lead / maxf(split, 0.05), 0.0, 0.8)
		var two := Cut.new()
		two.a = mid
		two.b = b.at
		two.r = half
		two.fa = mid_floor
		two.fb = b.floor_y
		two.high = high
		two.flat_b = clampf(tail / maxf(1.0 - split, 0.05), 0.0, 0.8)
		if drop:
			two.drop = 0.55
		cuts.append(one)
		cuts.append(two)
		ways.append(one)
		ways.append(two)

	## Metres from `at` to the middle line of the nearest gallery.
	func from_ways(at: Vector2) -> float:
		var near := INF
		for c: Cut in ways:
			near = minf(near, at.distance_to(c.a.lerp(c.b, c.nearest(at.x, at.y))))
		return near

	## A passage that runs off past the edge of the map and ends in the dark.
	func lost(from: String, out: Vector2) -> void:
		var a: Hall = halls[from]
		var half := 41.0 * 0.5 * BLOCK
		var reach := INF
		if out.x != 0.0:
			reach = minf(reach, (half * signf(out.x) - a.at.x) / out.x)
		if out.y != 0.0:
			reach = minf(reach, (half * signf(out.y) - a.at.y) / out.y)
		var c := Cut.new()
		c.a = a.at
		c.b = a.at + out * (reach + 34.0)
		c.r = 6.0
		c.fa = a.floor_y
		c.fb = a.floor_y - 3.0
		c.high = 6.5
		c.flat_a = 0.3
		cuts.append(c)


## The halls and galleries of the run `run_seed`.
static func draw(run_seed: int) -> Plan:
	var p := Plan.new()
	p.seed = run_seed ^ SALT
	var rng := p.rng
	rng.seed = p.seed
	var turn := rng.randf() * TAU
	p.along = Vector2(cos(turn), sin(turn))
	p.across = p.along.orthogonal()
	var mirror := 1.0 if rng.randf() < 0.5 else -1.0
	var j := func(amount: float) -> float: return rng.randf_range(-amount, amount)
	# Which of the four great halls is what: the two upper ones and the two lower ones change places.
	var upper := ["lake", "quarry"]
	var lower := ["nest", "forest"]
	if rng.randf() < 0.5:
		upper.reverse()
	if rng.randf() < 0.5:
		lower.reverse()

	p.hall("mouth", 0.0, j.call(10.0), 27.0, 0.0, 13.0, "mouth")
	p.hall("left", 0.21 + j.call(0.03), mirror * (58.0 + j.call(12.0)), 15.0, -8.0, 9.0, "fork")
	p.hall("right", 0.24 + j.call(0.03), -mirror * (62.0 + j.call(12.0)), 15.0, -10.0, 9.0, "fork")
	p.hall("west", 0.46 + j.call(0.04), mirror * (76.0 + j.call(14.0)), 30.0 + j.call(3.0), -18.0, 18.0, upper[0])
	p.hall("east", 0.5 + j.call(0.04), -mirror * (80.0 + j.call(14.0)), 31.0 + j.call(3.0), -21.0, 19.0, upper[1])
	p.hall("low", 0.7 + j.call(0.03), mirror * (30.0 + j.call(20.0)), 33.0 + j.call(3.0), -29.0, 22.0, lower[0])
	p.hall("side", 0.74 + j.call(0.03), -mirror * (62.0 + j.call(10.0)), 24.0 + j.call(2.0), -31.0, 14.0, lower[1])
	p.hall("deep", 1.0, j.call(16.0), 42.0, -40.0, 30.0, "deep")

	p.gallery("mouth", "left", 7.5, 8.0, j.call(14.0))
	p.gallery("mouth", "right", 7.5, 8.0, j.call(14.0))
	p.gallery("left", "west", 7.0, 8.0, mirror * (12.0 + j.call(8.0)))
	p.gallery("right", "east", 7.0, 8.0, -mirror * (12.0 + j.call(8.0)))
	p.gallery("west", "low", 7.5, 8.5, j.call(16.0))
	p.gallery("east", "side", 7.0, 8.0, j.call(14.0))
	p.gallery("low", "side", 7.0, 7.5, j.call(10.0))
	p.gallery("low", "deep", 8.0, 10.0, mirror * (10.0 + j.call(8.0)))
	p.gallery("side", "deep", 7.0, 9.0, -mirror * (14.0 + j.call(8.0)))
	# The long way across between the two sides, and the short drop from the fork down past a whole level.
	p.gallery("left", "right", 6.0, 7.0, p.rng.randf_range(20.0, 34.0))
	p.gallery("right", "low", 6.0, 8.0, mirror * (8.0 + j.call(6.0)), true)
	# Two chambers off the way, dead ends: somewhere to look.
	p.hall("nook_a", 0.34 + j.call(0.04), mirror * (132.0 + j.call(10.0)), 12.0, -13.0, 8.0, "nook")
	p.gallery("left", "nook_a", 6.0, 7.0, j.call(8.0))
	p.hall("nook_b", 0.6 + j.call(0.04), -mirror * (146.0 + j.call(8.0)), 12.0, -24.0, 8.0, "nook")
	p.gallery("east", "nook_b", 6.0, 7.0, j.call(8.0))
	p.lost("west", p.across * mirror)
	p.lost("east", -p.across * mirror)
	# The Well lies in the low hall where the ways through it pass farthest off.
	var low: Hall = p.halls.low
	var best := -1.0
	var turn_at := rng.randf() * TAU
	for k in 24:
		var at := low.at + Vector2.from_angle(turn_at + TAU * k / 24.0) * (low.r * 0.56)
		var room := p.from_ways(at)
		if room > best:
			best = room
			p.well = at
	return p


static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var layout := LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	var plan := draw(run_seed)
	var mouth: Hall = plan.halls.mouth
	var deep: Hall = plan.halls.deep
	layout.spawn_rect = Rect2(mouth.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_rect = Rect2(deep.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_cell = Vector2i(((layout.target_rect.position + Vector2.ONE * layout.outer_half()) / BLOCK).round())
	_carve(layout, plan)
	_fill_lake(layout, plan)
	var low: Hall = plan.halls.low
	layout.lowest = minf(deep.floor_y, low.floor_y - WELL_DEPTH) - 2.0
	layout.highest = ROCK
	# For hollow_well.gd: where the Well is, how wide, and the floor round it and at its bottom.
	layout.notes = {"well": plan.well, "well_radius": WELL_R, "well_top": low.floor_y,
		"well_bottom": low.floor_y - WELL_DEPTH, "halls": []}
	# For hollow_look.gd: the halls, [middle, radius, floor, how high the vault].
	for id: String in plan.halls:
		var h: Hall = plan.halls[id]
		layout.notes.halls.append([h.at, h.r, h.floor_y, h.high])
	_Furnisher.new(layout, plan, pieces).furnish()
	return layout


## Water lies in the hollow of the lake hall's floor.
static func _fill_lake(layout: LevelGenerator.Layout, plan: Plan) -> void:
	for hall: Hall in plan.halls.values():
		if hall.kind != "lake":
			continue
		var n := layout.samples()
		var half := layout.outer_half()
		var reach := hall.r * LAKE_SHARE + 3.0
		var level := hall.floor_y - LAKE_LEVEL
		for gz in range(maxi(floori(hall.at.y - reach + half), 0), mini(ceili(hall.at.y + reach + half), n - 1) + 1):
			for gx in range(maxi(floori(hall.at.x - reach + half), 0), mini(ceili(hall.at.x + reach + half), n - 1) + 1):
				var k := gz * n + gx
				if Vector2(gx - half - hall.at.x, gz - half - hall.at.y).length() < reach and layout.terrain[k] < level:
					layout.water[k] = level


## The ground and the vault of every sample, from the spaces cut into the rock. A row at a time and on several
## threads: each row only reads the plan and writes its own.
static func _carve(layout: LevelGenerator.Layout, plan: Plan) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	# The samples each space can touch: [x from, z from, x to, z to].
	var boxes: Array = []
	for c: Cut in plan.cuts:
		var lo := Vector2(minf(c.a.x, c.b.x), minf(c.a.y, c.b.y)) - Vector2.ONE * (c.r + REACH)
		var hi := Vector2(maxf(c.a.x, c.b.x), maxf(c.a.y, c.b.y)) + Vector2.ONE * (c.r + REACH)
		boxes.append([maxi(floori(lo.x + half), 0), maxi(floori(lo.y + half), 0),
			mini(ceili(hi.x + half), n - 1), mini(ceili(hi.y + half), n - 1)])
	var ground_rows: Array = []
	var vault_rows: Array = []
	ground_rows.resize(n)
	vault_rows.resize(n)
	var row := func(gz: int) -> void:
		var ground := PackedFloat32Array()
		var vault := PackedFloat32Array()
		ground.resize(n)
		vault.resize(n)
		_carve_row(plan, boxes, half, gz, ground, vault)
		ground_rows[gz] = ground
		vault_rows[gz] = vault
	LevelTerrain.each(n, row, true)
	var terrain := PackedFloat32Array()
	var over := PackedFloat32Array()
	for gz in n:
		terrain.append_array(ground_rows[gz])
		over.append_array(vault_rows[gz])
	layout.terrain = terrain
	layout.vault = over


static func _carve_row(plan: Plan, boxes: Array, half: float, gz: int, ground_row: PackedFloat32Array,
		vault_row: PackedFloat32Array) -> void:
	var mouth: Hall = plan.halls.mouth
	var deep: Hall = plan.halls.deep
	var lake: Hall = null
	for hall: Hall in plan.halls.values():
		if hall.kind == "lake":
			lake = hall
	var s := plan.seed & 0xFFFFFF
	var z := -half + gz
	var here: Array = []
	for index in plan.cuts.size():
		if gz >= boxes[index][1] and gz <= boxes[index][3]:
			here.append(index)
	# The spaces near one sample: how far into each (negative inside) and how far along it.
	var far := PackedFloat32Array()
	var along := PackedFloat32Array()
	var which := PackedInt32Array()
	far.resize(here.size())
	along.resize(here.size())
	which.resize(here.size())
	for gx in ground_row.size():
		var x := -half + gx
		var count := 0
		var near := 1.0e6
		for index: int in here:
			if gx < boxes[index][0] or gx > boxes[index][2]:
				continue
			var c: Cut = plan.cuts[index]
			var t := c.nearest(x, z)
			var d := Vector2(x - c.a.x - (c.b.x - c.a.x) * t, z - c.a.y - (c.b.y - c.a.y) * t).length() - c.r
			far[count] = d
			along[count] = t
			which[count] = index
			count += 1
			near = minf(near, d)
		if count == 0:
			ground_row[gx] = ROCK
			vault_row[gx] = ROCK - 30.0
			continue
		# Floor and vault height, blended from the spaces about as near as the nearest.
		var w := 0.0
		var floor_y := 0.0
		var high := 0.0
		var wide := 0.0
		for i in count:
			var part := far[i] - near
			if part >= BLEND:
				continue
			part = 1.0 - part / BLEND
			part *= part
			var c: Cut = plan.cuts[which[i]]
			w += part
			floor_y += part * c.floor_at(along[i])
			high += part * c.high
			wide += part * minf(c.r, ARCH)
		floor_y /= w
		high /= w
		wide /= w
		# The edge of the rock wanders.
		var d := near + (LevelNoise.fbm(x, z, 11.0, 2, s + 1) - 0.5) * 6.0 + (LevelNoise.value(x * 0.31, z * 0.31, s + 2) - 0.5) * 1.6
		# Flat ground where the party arrives and where the last of the cave waits.
		var flat := maxf(1.0 - LevelNoise.smooth(16.0, 24.0, Vector2(x - mouth.at.x, z - mouth.at.y).length()),
			1.0 - LevelNoise.smooth(17.0, 26.0, Vector2(x - deep.at.x, z - deep.at.y).length()))
		var swell := (LevelNoise.fbm(x, z, 23.0, 2, s + 3) - 0.5) * 1.6 * (1.0 - flat)
		var lump := (LevelNoise.fbm(x, z, 9.0, 3, s + 4) - 0.5) * 4.0 + (LevelNoise.value(x * 0.45, z * 0.45, s + 5) - 0.5) * 1.4
		var ground := floor_y + swell
		var roof := floor_y + high * (EDGE + (1.0 - EDGE) * LevelNoise.smooth(0.0, wide, -d)) + lump
		var wet := 0.0
		if lake != null:
			var shore := Vector2(x - lake.at.x, z - lake.at.y).length() + lump * 1.2
			wet = 1.0 - LevelNoise.smooth(lake.r * LAKE_SHARE * 0.6, lake.r * LAKE_SHARE, shore)
			ground -= LAKE_BED * wet
		if d > 0.0:
			ground = minf(floor_y + d * WALL + swell, ROCK)
			roof = floor_y + high * EDGE + lump * (1.0 - LevelNoise.smooth(0.0, 3.0, d)) - d * DIP
		else:
			# Rubble banked a little against the walls.
			ground += 0.6 * LevelNoise.smooth(-3.0, 0.0, d) * (1.0 - flat)
			# The Well: straight down.
			var from_well := Vector2(x - plan.well.x, z - plan.well.y).length()
			if from_well < WELL_R + 1.0:
				var fall := 1.0 - LevelNoise.smooth(WELL_R - 0.5, WELL_R + 0.5, from_well)
				ground = lerpf(ground, plan.halls.low.floor_y - WELL_DEPTH, fall)
		# The fallen roof of the mouth and the breach over the deepest hall: the sky.
		# Its rim is broken in broad bites, not in teeth.
		var bite := (LevelNoise.value(x * 0.16, z * 0.16, s + 9) - 0.5) * 4.0
		var from_mouth := Vector2(x - mouth.at.x, z - mouth.at.y).length() + bite
		var from_deep := Vector2(x - deep.at.x, z - deep.at.y).length() + bite
		var hole := minf(from_mouth - MOUTH_OPEN, from_deep - BREACH_OPEN)
		if hole < 0.0:
			roof = INF
		elif hole < 2.0 and d < 0.0:
			# A chimney goes up to the sky: its rim is so high that the broken edge of it is all but lost.
			roof += SHAFT_HIGH
		elif hole < 10.0 and d < 0.0:
			# The vault bells up towards it.
			var lift := 1.0 - (hole - 2.0) / 8.0
			roof += lift * lift * 6.0
		ground_row[gx] = ground
		vault_row[gx] = roof


## Sets the pieces of the planet (tools/blender/hollow_blocks.py) about the halls and passages. What has boxes is kept
## off the lanes through the passages, off the landing and the boss's site and off each other.
class _Furnisher:
	extends RefCounted
	var layout: LevelGenerator.Layout
	var plan: Plan
	var by_id: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	## What stands already: Vector3(x, z, radius).
	var taken: Array[Vector3] = []

	func _init(p_layout: LevelGenerator.Layout, p_plan: Plan, pieces: Array[LevelPieceDef]) -> void:
		layout = p_layout
		plan = p_plan
		rng.seed = plan.seed + 1
		for piece in pieces:
			by_id[piece.id] = piece

	func furnish() -> void:
		var mouth: Hall = plan.halls.mouth
		var deep: Hall = plan.halls.deep
		# Kept clear: the landing, the boss's site, the Well.
		taken.append(Vector3(mouth.at.x, mouth.at.y, 13.0))
		taken.append(Vector3(deep.at.x, deep.at.y, 20.0))
		taken.append(Vector3(plan.well.x, plan.well.y, WELL_R + 1.0))
		for id: String in plan.halls:
			_hall(plan.halls[id])
		_passages()

	func _hall(h: Hall) -> void:
		match h.kind:
			"mouth":
				_along_walls(h, "hw_lamp", 3, 1.0, 5.0)
				_along_walls(h, "hw_boulders_a", 3, 3.6, 3.0)
				_along_walls(h, "hw_boulders_b", 3, 3.2, 3.0)
				_along_walls(h, "hw_caps_b", 3, 3.0, 2.5)
				_hang(h, 7)
			"fork":
				_along_walls(h, "hw_lamp", 2, 1.0, 3.0)
				_along_walls(h, "hw_boulders_c", 3, 3.4, 2.5)
				_along_walls(h, "hw_teeth_a", 2, 3.2, 2.5)
				_along_walls(h, "hw_caps_a", 2, 2.4, 2.0)
				_hang(h, 5)
			"lake":
				_scattered(h, "hw_teeth_b", 4, 3.2, 0.55, 0.85)
				_scattered(h, "hw_pillar_b", 3, 2.6, 0.55, 0.8)
				_along_walls(h, "hw_caps_tall", 3, 3.0, 3.0)
				_along_walls(h, "hw_caps_a", 6, 2.4, 2.5)
				_along_walls(h, "hw_boulders_b", 3, 3.2, 3.0)
				_hang(h, 14)
			"quarry":
				_scattered(h, "hw_winch", 1, 4.5, 0.25, 0.5)
				_along_walls(h, "hw_woodpile", 3, 3.6, 4.0)
				_along_walls(h, "hw_cut_a", 3, 3.8, 3.5)
				_scattered(h, "hw_cut_b", 4, 3.2, 0.35, 0.75)
				_scattered(h, "hw_cut_a", 2, 3.8, 0.4, 0.8)
				_scattered(h, "hw_lamp", 4, 1.0, 0.3, 0.8)
				_scattered(h, "hw_pillar_a", 1, 4.0, 0.55, 0.75)
				_hang(h, 6)
			"nest":
				_scattered(h, "hw_sacs_b", 4, 3.0, 0.3, 0.85)
				_along_walls(h, "hw_sacs_a", 5, 2.4, 3.0)
				_along_walls(h, "hw_root_c", 5, 3.6, 3.0)
				_scattered(h, "hw_root_a", 2, 4.0, 0.45, 0.75)
				_along_walls(h, "hw_caps_b", 4, 3.0, 2.5)
				_hang(h, 9)
			"forest":
				_scattered(h, "hw_root_b", 6, 2.6, 0.25, 0.85)
				_scattered(h, "hw_root_a", 4, 4.0, 0.3, 0.85)
				_scattered(h, "hw_pillar_b", 5, 2.6, 0.3, 0.9)
				_scattered(h, "hw_pillar_a", 2, 4.0, 0.5, 0.8)
				_along_walls(h, "hw_caps_a", 4, 2.4, 2.5)
				_hang(h, 10)
			"deep":
				_scattered(h, "hw_pillar_a", 7, 4.0, 0.68, 0.86)
				_scattered(h, "hw_root_b", 6, 2.6, 0.55, 0.85)
				_along_walls(h, "hw_root_a", 4, 4.0, 3.5)
				_scattered(h, "hw_lamp", 5, 1.0, 0.45, 0.62)
				_along_walls(h, "hw_caps_tall", 4, 3.0, 3.0)
				_hang(h, 16)
			"nook":
				_along_walls(h, "hw_caps_tall", 2, 3.0, 2.5)
				_along_walls(h, "hw_lamp", 1, 1.0, 2.5)
				_along_walls(h, "hw_sacs_b", 1, 3.0, 2.5)
				_hang(h, 3)
		if h == plan.halls.low:
			for k in 7:
				var at := plan.well + Vector2.from_angle(TAU * k / 7.0 + 0.4) * (WELL_R + 2.6)
				_put("hw_caps_b", at, rng.randi() % 4)

	## Along the passages: arches over some, what grows and lies at their walls, teeth overhead. The deeper, the more
	## mushrooms; lamps only high up, where the ancients went.
	func _passages() -> void:
		var index := 0
		for c: Cut in plan.ways:
			var span := c.b - c.a
			var length := span.length()
			var way := span / maxf(length, 0.01)
			var side := way.orthogonal()
			var run := 9.0
			var flip := 1.0
			while run < length - 6.0:
				var t := run / length
				var mid := c.a + way * run
				var floor_y := c.floor_at(t)
				var deep := clampf(-floor_y / 40.0, 0.0, 1.0)
				flip = -flip
				var at := mid + side * flip * (c.r - 2.6)
				var roll := rng.randf()
				if roll < 0.22 + 0.4 * deep:
					_put_free("hw_caps_a" if rng.randf() < 0.5 else "hw_caps_b", at, 1.6)
				elif roll < 0.62:
					_put_free("hw_boulders_c" if rng.randf() < 0.6 else "hw_teeth_a", at, 2.6)
				elif deep < 0.6:
					_put_free("hw_lamp", at, 0.8)
				else:
					_put_free("hw_root_c", at, 3.0)
				if rng.randf() < 0.55:
					_put_hung("hw_hang_a" if rng.randf() < 0.5 else "hw_hang_b", mid + side * rng.randf_range(-3.0, 3.0))
				run += rng.randf_range(10.0, 15.0)
			index += 1
			if index % 3 == 0 and length > 30.0:
				var at := c.a + way * (length * 0.5)
				# The arch spans along its own x: turned across the way.
				var rot := 1 if absf(way.x) > absf(way.y) else 0
				_put("hw_arch", at, rot, c.floor_at(0.5) - 0.3)

	func _along_walls(h: Hall, id: String, count: int, radius: float, inset: float) -> void:
		var done := 0
		for attempt in count * 10:
			if done >= count:
				break
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var far := h.r * 0.5
			while far < h.r + 8.0 and _open(h.at + dir * (far + 1.0), h.floor_y):
				far += 1.0
			if _put_free(id, h.at + dir * (far - inset), radius):
				done += 1

	func _scattered(h: Hall, id: String, count: int, radius: float, near: float, far: float) -> void:
		var done := 0
		for attempt in count * 10:
			if done >= count:
				break
			var at := h.at + Vector2.from_angle(rng.randf() * TAU) * (h.r * rng.randf_range(near, far))
			if _open(at, h.floor_y) and _put_free(id, at, radius):
				done += 1

	func _hang(h: Hall, count: int) -> void:
		for i in count:
			var at := h.at + Vector2.from_angle(rng.randf() * TAU) * (h.r * sqrt(rng.randf()) * 0.92)
			_put_hung("hw_hang_a" if rng.randf() < 0.55 else "hw_hang_b", at)

	## Whether the floor at `at` is about that of the space there, with room over it.
	func _open(at: Vector2, floor_y: float) -> bool:
		var ground := layout.terrain_at(at.x, at.y)
		return absf(ground - floor_y) < 1.7 and layout.vault_at(at.x, at.y) - ground > 5.0

	func _put_free(id: String, at: Vector2, radius: float) -> bool:
		var ground := layout.terrain_at(at.x, at.y)
		if layout.vault_at(at.x, at.y) - ground < 5.0:
			return false
		if not id.begins_with("hw_caps") and plan.from_ways(at) < radius + LANE:
			return false
		for t in taken:
			if at.distance_to(Vector2(t.x, t.y)) < radius + t.z:
				return false
		taken.append(Vector3(at.x, at.y, radius))
		_put(id, at, rng.randi() % 4)
		return true

	func _put_hung(id: String, at: Vector2) -> void:
		var over := layout.vault_at(at.x, at.y)
		if is_inf(over) or over - layout.terrain_at(at.x, at.y) < 8.5:
			return
		_put(id, at, rng.randi() % 4, over)

	## `lift`: the height of the piece's origin; NAN: on the ground, sunk to its lowest round about.
	func _put(id: String, at: Vector2, rot: int, lift: float = NAN) -> void:
		var piece: LevelPieceDef = by_id.get(id)
		if piece == null:
			return
		if is_nan(lift):
			lift = layout.terrain_at(at.x, at.y)
			for off: Vector2 in [Vector2(1.5, 0.0), Vector2(-1.5, 0.0), Vector2(0.0, 1.5), Vector2(0.0, -1.5)]:
				lift = maxf(minf(lift, layout.terrain_at(at.x + off.x, at.y + off.y)), layout.terrain_at(at.x, at.y) - 1.2)
		var half := layout.outer_half()
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		layout.placements.append({"id": id, "cell": Vector2i(floori((at.x + half) / BLOCK), floori((at.y + half) / BLOCK)),
			"rot": rot, "size": size, "center": Vector3(at.x, 0.0, at.y), "kind": "piece", "lift": lift, "props": true})
		for b: Array in piece.rotated_boxes(rot):
			if b.size() < 7 or bool(b[6]):
				layout.boxes.append([at.x + float(b[0]), float(b[1]) + lift, at.y + float(b[2]), b[3], b[4], b[5]])
