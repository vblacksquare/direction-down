extends RefCounted
## The plan of the Hollow (PlanetDef.generator of planet_hollow.gd): a cave under the skin of a living planet. The
## whole world is rock but for halls and the galleries between them; the way leads down, from the mouth at one side of
## the map, where the ship comes down through the fallen roof, to the deepest hall at the other, forty metres below.
## The ground is one height field as everywhere, and the vault (Layout.vault) a second one over it: a wall is the
## ground rising steeply until it meets the vault coming down.
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order).

const Land := preload("hollow_land.gd")
const Furnish := preload("hollow_furnish.gd")
const Chimney := preload("hollow_chimney.gd")

const BLOCK := LevelPieceDef.BLOCK
const MAP_BLOCKS := 41
const RING_BLOCKS := 5
const SALT := 0x484F4C57

## Where the ground of solid rock stands (metres): above every floor, hidden behind the walls.
const ROCK := 14.0
## How steeply the walls rise (metres a metre), how high the vault stands at a wall as a share of its height in the
## middle, and how fast it comes down into the rock behind.
const WALL := 4.6
## Metres past the edge over which the floor curves up into the wall, so that no crease runs along its foot.
const TOE := 2.4
## Deeper than any pit or swell of the land could bring the wall back down from the height of the rock.
const SOLID := 16.0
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
	## The ribbed galleries bear a rib of rock every so many metres.
	const RIB_EVERY := 9.0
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
	## "from>to" -> the gallery's middle line, [end, bend, end].
	var legs: Dictionary = {}
	## The shapes of the land (hollow_land.gd).
	var land: Array = []

	## The middle line of a gallery with its ends drawn back to the edges of its halls.
	func gallery_run(pair: String) -> PackedVector2Array:
		var line: Array = legs[pair]
		var ids := pair.split(">")
		var first: Hall = halls[ids[0]]
		var last: Hall = halls[ids[1]]
		return PackedVector2Array([first.at + (line[1] - first.at).normalized() * first.r * 0.9, line[1],
			last.at + (line[1] - last.at).normalized() * last.r * 0.9])

	## The middle line of the way through these halls, one after another.
	func route(through: Array) -> PackedVector2Array:
		var line := PackedVector2Array()
		for i in through.size() - 1:
			var leg: Array = legs[through[i] + ">" + through[i + 1]]
			for point: Vector2 in leg.slice(0 if i == 0 else 1):
				line.append(point)
		return line

	## The directions, radians, in which the ways leave hall `id`.
	func doors(id: String) -> Array:
		var out: Array = []
		var middle: Vector2 = (halls[id] as Hall).at
		for pair: String in legs:
			var ids := pair.split(">")
			if ids[0] == id or ids[1] == id:
				out.append(((legs[pair][1] as Vector2) - middle).angle())
		if id == "west" or id == "east":
			# The lost passage runs out beside it.
			var mirror := signf((halls.west as Hall).at.dot(across))
			out.append((across * mirror * (1.0 if id == "west" else -1.0)).angle())
		return out

	## The direction from the middle of hall `id` nearest to `prefer` that is `apart` radians clear of every way in,
	## or the one clearest of them all.
	func free_way(id: String, prefer: Vector2, apart: float) -> Vector2:
		var ways_in := doors(id)
		var want := prefer.angle()
		var best := want
		var best_score := -INF
		for k in 72:
			var angle := want + TAU * k / 72.0
			var clear := PI
			for door: float in ways_in:
				clear = minf(clear, absf(angle_difference(angle, door)))
			var score := cos(angle - want) + (10.0 if clear >= apart else clear * 4.0)
			if score > best_score:
				best_score = score
				best = angle
		return Vector2.from_angle(best)

	## Where the great root of the stone forest comes down.
	func heart(id: String) -> Vector2:
		var h: Hall = halls[id]
		var dir := (h.at - well).normalized() if id == "low" else free_way(id, across, 0.6)
		return h.at + dir * (h.r * 0.24)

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
		legs[from + ">" + to] = [a.at, mid, b.at]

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
	p.land = Land.of(p)
	return p


static func generate(run_seed: int, pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout:
	var layout := LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	var plan := draw(run_seed)
	var mouth: Hall = plan.halls.mouth
	var deep: Hall = plan.halls.deep
	layout.spawn_rect = Rect2(mouth.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_rect = Rect2(deep.at - Vector2(15, 15), Vector2(30, 30))
	layout.target_cell = Vector2i(((layout.target_rect.position + Vector2.ONE * layout.outer_half()) / BLOCK).round())
	_carve(layout, plan, bool(rules.get("parallel", true)))
	_fill_lake(layout, plan)
	var low: Hall = plan.halls.low
	layout.lowest = minf(deep.floor_y, low.floor_y - WELL_DEPTH) - 2.0
	layout.highest = ROCK
	# For hollow_well.gd: where the Well is, how wide, and the floor round it and at its bottom.
	layout.notes = {"well": plan.well, "well_radius": WELL_R, "well_top": low.floor_y,
		"well_bottom": low.floor_y - WELL_DEPTH, "halls": [], "lake": []}
	for hall: Hall in plan.halls.values():
		if hall.kind == "lake":
			layout.notes.lake.append([hall.at, hall.r * LAKE_SHARE, hall.floor_y - LAKE_LEVEL])
	# For hollow_shapes.gd: the two holes to the sky, [middle, radius, floor], and the two ways down from the mouth to
	# the deepest hall, which the great roots follow.
	layout.notes.holes = [[mouth.at, MOUTH_OPEN, mouth.floor_y], [deep.at, BREACH_OPEN, deep.floor_y]]
	# The broken rock of each, drawn and solid, and the lid over it.
	layout.notes.chimneys = []
	for i in layout.notes.holes.size():
		var hole: Array = layout.notes.holes[i]
		var rock := Chimney.rock(layout, hole[0], hole[1], hole[2], i)
		layout.notes.chimneys.append(rock)
		layout.solids.append(rock)
		layout.solids.append(Chimney.lid(hole[0], hole[1], hole[2]))
	layout.notes.routes = [plan.route(["mouth", "left", "west", "low", "deep"]),
		plan.route(["mouth", "right", "east", "side", "deep"])]
	# For hollow_look.gd: the halls, [middle, radius, floor, how high the vault, kind].
	for id: String in plan.halls:
		var h: Hall = plan.halls[id]
		layout.notes.halls.append([h.at, h.r, h.floor_y, h.high, h.kind])
	Furnish.furnish(layout, plan, pieces)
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
		_wet(layout, hall.at, reach, level, n, half)
		for shape: Land.Shape in plan.land:
			if shape.kind == Land.Kind.BOWL and shape.at.distance_to(hall.at) < hall.r:
				_wet(layout, shape.at, shape.r + 0.6, hall.floor_y - 0.07, n, half)


static func _wet(layout: LevelGenerator.Layout, at: Vector2, reach: float, level: float, n: int, half: float) -> void:
	for gz in range(maxi(floori(at.y - reach + half), 0), mini(ceili(at.y + reach + half), n - 1) + 1):
		for gx in range(maxi(floori(at.x - reach + half), 0), mini(ceili(at.x + reach + half), n - 1) + 1):
			var k := gz * n + gx
			if Vector2(gx - half - at.x, gz - half - at.y).length() < reach and layout.terrain[k] < level:
				layout.water[k] = level


## The ground and the vault of every sample, from the spaces cut into the rock. A row at a time and on several
## threads: each row only reads the plan and writes its own.
static func _carve(layout: LevelGenerator.Layout, plan: Plan, parallel: bool) -> void:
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
	LevelTerrain.each(n, row, parallel)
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
		if gz >= int(boxes[index][1]) and gz <= int(boxes[index][3]):
			here.append(index)
	var shapes: Array = plan.land.filter(func(s: Land.Shape) -> bool:
		return z >= s.box.position.y and z <= s.box.end.y)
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
			if gx < int(boxes[index][0]) or gx > int(boxes[index][2]):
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
		# The edge of the rock wanders in broad bays and buttresses; finer, a steep wall on a metre grid turns to spikes.
		var d := near + (LevelNoise.fbm(x, z, 17.0, 1, s + 1) - 0.5) * 5.0 + (LevelNoise.value(x * 0.09, z * 0.09, s + 2) - 0.5) * 2.0
		# Flat ground where the party arrives and where the last of the cave waits.
		var flat := maxf(1.0 - LevelNoise.smooth(16.0, 24.0, Vector2(x - mouth.at.x, z - mouth.at.y).length()),
			1.0 - LevelNoise.smooth(17.0, 26.0, Vector2(x - deep.at.x, z - deep.at.y).length()))
		var still := 0.0 if not is_instance_valid(lake) else 1.0 - LevelNoise.smooth(lake.r * 0.78, lake.r * 0.98,
			Vector2(x - lake.at.x, z - lake.at.y).length())
		# Most of the map is rock: what cannot show there is not reckoned. `up` is how high the wall stands over the floor,
		# and past SOLID over the rock's own height nothing of the land changes it.
		var up := 0.0 if d <= 0.0 else d * d * WALL / (2.0 * TOE) if d < TOE else (d - TOE * 0.5) * WALL
		var solid := floor_y + up - SOLID >= ROCK
		var swell := 0.0 if solid else (LevelNoise.fbm(x, z, 23.0, 2, s + 3) - 0.5) * 1.6 * (1.0 - maxf(flat, still))
		# The shapes of the land, and of the vault over it.
		var lift := 0.0
		var rise := 0.0
		if not solid:
			for shape: Land.Shape in shapes:
				if x >= shape.box.position.x and x <= shape.box.end.x:
					lift += shape.ground(x, z)
					if d <= 0.0:
						rise += shape.roof(x, z)
		var lump := 0.0
		if d < 3.0:
			lump = (LevelNoise.fbm(x, z, 9.0, 3, s + 4) - 0.5) * 4.0 + (LevelNoise.value(x * 0.45, z * 0.45, s + 5) - 0.5) * 1.4
		var ground := floor_y + swell + lift
		var roof := floor_y + high * (EDGE + (1.0 - EDGE) * LevelNoise.smooth(0.0, wide, -d)) + lump
		roof += rise * LevelNoise.smooth(0.0, 4.0, -d)
		var wet := 0.0
		if is_instance_valid(lake) and d <= 0.0:
			var shore := Vector2(x - lake.at.x, z - lake.at.y).length() + lump * 1.2
			wet = 1.0 - LevelNoise.smooth(lake.r * LAKE_SHARE * 0.6, lake.r * LAKE_SHARE, shore)
			ground -= LAKE_BED * wet
		if d > 0.0:
			ground = ROCK if solid else minf(floor_y + up + 0.6 * (1.0 - flat) + swell + lift, ROCK)
			roof = floor_y + high * EDGE + lump * (1.0 - LevelNoise.smooth(0.0, 3.0, d)) - d * DIP
		else:
			# Rubble banked a little against the walls.
			ground += 0.6 * LevelNoise.smooth(-3.0, 0.0, d) * (1.0 - flat)
			# The Well: straight down.
			var from_well := Vector2(x - plan.well.x, z - plan.well.y).length()
			if from_well < WELL_R + 1.0:
				var fall := 1.0 - LevelNoise.smooth(WELL_R - 0.5, WELL_R + 0.5, from_well)
				var low: Hall = plan.halls.low
				ground = lerpf(ground, low.floor_y - WELL_DEPTH, fall)
		# The fallen roof of the mouth and the breach over the deepest hall: the sky.
		# Its rim is a plain ring: the broken rock that hides it hangs inside (hollow_shapes.gd).
		var from_mouth := Vector2(x - mouth.at.x, z - mouth.at.y).length()
		var from_deep := Vector2(x - deep.at.x, z - deep.at.y).length()
		var hole := minf(from_mouth - MOUTH_OPEN, from_deep - BREACH_OPEN)
		if hole < 0.0:
			roof = INF
		elif hole < 2.0 and d < 0.0:
			# A chimney goes up to the sky: its rim is so high that the broken edge of it is all but lost.
			roof += SHAFT_HIGH
		elif hole < 10.0 and d < 0.0:
			# The vault bells up towards it.
			var bell := 1.0 - (hole - 2.0) / 8.0
			roof += bell * bell * 6.0
		ground_row[gx] = ground
		vault_row[gx] = roof
