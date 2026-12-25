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
## The open mouth over the landing and the breach over the deepest hall, metres across (radius), and the slope of the
## shaft round them.
const MOUTH_OPEN := 15.0
const BREACH_OPEN := 11.0
const SHAFT := 2.4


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
	return p


static func generate(run_seed: int, _pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var layout := LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	var plan := draw(run_seed)
	var mouth: Hall = plan.halls.mouth
	var deep: Hall = plan.halls.deep
	layout.spawn_rect = Rect2(mouth.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_rect = Rect2(deep.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_cell = Vector2i(((layout.target_rect.position + Vector2.ONE * layout.outer_half()) / BLOCK).round())
	_carve(layout, plan)
	layout.lowest = deep.floor_y - 2.0
	layout.highest = ROCK
	return layout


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
		if d > 0.0:
			ground = minf(floor_y + d * WALL + swell, ROCK)
			roof = floor_y + high * EDGE + lump * (1.0 - LevelNoise.smooth(0.0, 3.0, d)) - d * DIP
		else:
			# Rubble banked a little against the walls.
			ground += 0.6 * LevelNoise.smooth(-3.0, 0.0, d) * (1.0 - flat)
		# The fallen roof of the mouth and the breach over the deepest hall: the sky.
		var from_mouth := Vector2(x - mouth.at.x, z - mouth.at.y).length() + lump * 1.4
		var from_deep := Vector2(x - deep.at.x, z - deep.at.y).length() + lump * 1.4
		var hole := minf(from_mouth - MOUTH_OPEN, from_deep - BREACH_OPEN)
		if hole < 0.0:
			roof = INF
		elif hole < 7.0 and d < 0.0:
			# The shaft round it goes up to the sky.
			var lift := 1.0 - hole / 7.0
			roof += lift * lift * 7.0 * SHAFT
		ground_row[gx] = ground
		vault_row[gx] = roof
