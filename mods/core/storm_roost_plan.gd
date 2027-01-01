extends RefCounted
## The layout of the Storm Roost: shelves of rock at three heights, gullies between them and ramps that join them.
##
## The landing is composed: a chasm opens just north of it with a column in it that carries a nest, and each of the
## other three ways has a landmark of its own (an arch of rock, the bones of a great bird, a tower of the ancients).
## Over the flat shelves lie the shapes of land the planet's pieces bring (tag "storm_land").
##
## The land is cut into irregular regions around jittered sites. Each region is a shelf at one of HEIGHTS; along some
## borders runs a gully, its floor at FLOOR. Shelves are joined by ramps (a way that climbs gently from one to the
## other, over a gully or through a cliff), and gullies are left by ramps cut into the shelf beside them. At the end
## the whole ground is walked from the landing and whatever cannot be walked out of gets a way up, so no run ever
## traps a player or an enemy. Pure: the same seed gives the same ground on the server and on every client.

const Way := preload("storm_roost_way.gd")
const Walk := preload("storm_roost_walk.gd")

const MAP_BLOCKS := 41
const RING_BLOCKS := 6
const SALT := 0x524F4F53

## Heights of the shelves, metres, and of the gully floors. The landing stands on the lowest shelf, at 0.
const HEIGHTS: Array[float] = [0.0, 7.0, 13.0]
const FLOOR := -9.0
## Width of a region, metres, and how far its middle strays from the middle of its cell (share of the width).
const REGION := 68.0
const JITTER := 0.32
## How far noise bends the borders, metres, and over what length.
const BEND := 11.0
const BEND_LENGTH := 46.0
## Half the width of a gully, metres.
const GULLY_HALF := 7.0
const GULLY_CHANCE := 0.42
## Rise over run of a ramp, its half width and the least length, metres.
const SLOPE := 0.36
const RAMP_HALF := 6.0
const RAMP_LEAST := 18.0
## How wide the foot of a cliff is, metres: the ground changes over this much, too steep to walk.
const CLIFF := 3.0
## Traps are looked for on a grid this coarse, metres; a walker goes from one point of it to the next when neither metre
## of the way rises more than STEP, what an enemy takes (EnemyWorld.STEP_UP).
const GRID := 2
const STEP := 0.7
## The way to the boss's site (storm_roost_way.gd) is sought over cells WAY_CELL grid points apart, a cell being open
## where the ground WAY_REACH metres round its middle rises no more than WAY_STEP a metre (8 m of walkable ground).
## Nothing is stood within WAY_CLEAR of it.
const WAY_CELL := 2
const WAY_REACH := 4
const WAY_STEP := 0.65
const WAY_CLEAR := 5.5
const WAY_TURNS := 6
## What a step of the way costs: over open ground, through closed ground, through the chasm near the landing and through
## what is already laid or kept.
const COST_OPEN := 1
const COST_CUT := 12
const COST_CHASM := 60
const COST_TAKEN := 300
## The noise that bends the borders and roughens the rock is read this far apart, metres, and blended in between.
const BEND_GRID := 4
const ROUGH_GRID := 2
## The squares the ground is first looked over in, metres, and the furthest the bent borders reach past the world.
const FLAT := 8.0
const OVER := 16.0
## What stands on the shelves: tag of the piece -> how many inside the map and how many beyond its border. In the
## order they are placed: what needs the most room first.
const FURNITURE := {
	"storm_mother": [1, 0],
	"storm_giant_sisters": [1, 0],
	"storm_giant_blade": [1, 0],
	"storm_scene": [18, 0],
	"storm_eye": [2, 2],
	"storm_stack": [22, 24],
	"storm_spire": [8, 14],
	"storm_nest": [16, 0],
	"storm_bones": [12, 0],
	"storm_ancient": [12, 0],
	"storm_floor": [10, 0],
	"storm_rock": [40, 0],
	"storm_snag": [18, 0],
	"storm_small": [28, 0],
}
## How many places are weighed for a thing that should stand far from the others (of these the loneliest wins).
const SPREAD := {"storm_scene": 8, "storm_eye": 6, "storm_stack": 3, "storm_floor": 4, "storm_ancient": 3}
## Places tried for one piece, the room between two pieces and the most the ground may differ under one, metres.
const TRIES := 60
const APART := 9.0
const EVEN := 0.9
## The seed of what stands on the ground, mixed with the ground's.
const FURNITURE_SALT := 0x4E455354
const LAND_SALT := 0x4C414E44
const GIANT_SALT := 0x42494721
## Ground level round the landing and past the edge of the boss's site, metres.
const HOME_RADIUS := 26.0
const SITE_MARGIN := 8.0
## The land ends at the outer edge of the world: it falls to DROP over the last metres, behind the wall.
const DROP := -34.0
const DROP_FROM := 9.0
## Past the border of the map the land goes down under the sea of cloud (storm_roost_sky.gd) to the floor of the
## gullies, by a slope that can be walked back up: from this far past the border, over this many metres.
const SINK_FROM := 2.0
const SINK_OVER := 52.0
## Most rounds of looking for traps and cutting a way out of them.
const REPAIRS := 16
## A trapped patch of fewer points of the grid than this is left alone: a cleft between two rocks.
const CLEFT := 3
## Fewer samples than this filled in one look, and there is no need of another.
const HANDFUL := 8
## What a hero can stand on, rise over run (CharacterBody3D.floor_max_angle is 45 degrees), with a little to spare.
const FLOOR_SLOPE := 0.95
## A way out of a place that holds (storm_roost_walk.gd, held): half its width, metres, slope, side slope, longest.
const OUT_HALF := 2.0
const OUT_SLOPE := 0.55
const OUT_BANK := 2.0
const OUT_REACH := 80
## Looks for such places, and places of one patch a way out is tried from.
const OUT_LOOKS := 16
const OUT_FROM := 16

## The chasm north of the landing: [a point of its middle line, its half width there]. It bends west or east by the
## seed, clear of the boss's site, and runs on past the border.
const CHASM: Array = [[Vector2(2, -36), 14.0], [Vector2(3, -52), 17.0], [Vector2(-7, -82), 11.0],
	[Vector2(-32, -108), 9.0], [Vector2(-66, -134), 10.0], [Vector2(-90, -176), 9.0], [Vector2(-106, -240), 12.0]]
## Ways down into the chasm and up again, so that it can be crossed: [from, to, height at from, height at to].
const CHASM_WAYS: Array = [[Vector2(8, -110), Vector2(-22, -98), 0.0, FLOOR],
	[Vector2(-24, -101), Vector2(-50, -86), FLOOR, 0.0]]
## The climb from the landing up to the western shelf.
const WEST_WAY: Array = [Vector2(-27, 2), Vector2(-52, -3)]
## What stands round the landing: [piece, x, z, quarter turns]. The chasm's mirroring turns the ones marked so.
const LANDMARKS: Array = [
	["sr_column_2x2_a", 3.0, -50.0, 0, true],
	["sr_arch_5x3_a", 66.0, 4.0, 1, false],
	["sr_carcass_4x4_a", 4.0, 60.0, 1, false],
	["sr_watch_3x3_a", -74.0, -6.0, 0, false],
	["sr_floor_3x3_a", 0.0, 0.0, 0, false],
	["sr_scene_trees_2x2_a", 26.0, 22.0, 0, false],
	["sr_scene_hatchery_2x2_a", 30.0, -18.0, 2, false],
	["sr_nest_2x2_a", -9.0, 27.0, 1, false],
	["sr_shells_1x1_a", 17.0, -17.0, 0, false],
	["sr_plumes_1x1_a", -16.0, -19.0, 2, false],
]
## The giants of the furniture, by their tags: ground is kept for them before anything else is laid on the shelves,
## in this order: the widest first, while there is room for it.
const GIANTS: Array[String] = ["storm_giant_sisters", "storm_mother", "storm_giant_blade"]
## Places tried at random for one of them before the whole map is gone through, this far apart, metres.
const GIANT_TRIES := 300
const GIANT_STEP := 5.0
## The most the ground may differ under a giant: it is tall enough to stand this far into it, metres.
const GIANT_EVEN := 2.7
## The landmark that stands where the ground is anything but level: in the chasm.
const IN_THE_CHASM := "sr_column_2x2_a"
## No ramp between shelves is cut this near the landing, metres.
const CLEAR_VIEW := 52.0
## Level ground under the landmarks: [rect, height, how wide the way back to the ground round it is].
const PADS: Array = [
	[Rect2(48, -22, 36, 52), 0.0, 10.0],
	[Rect2(-23, 39, 48, 42), 0.0, 10.0],
	[Rect2(-90, -22, 32, 32), 7.0, 6.0],
]
## Regions whose height is fixed and along whose borders no gully runs: [a point of it, which of HEIGHTS].
const CALM: Array = [[Vector2(0, 0), 0], [Vector2(62, 4), 0], [Vector2(4, 68), 0], [Vector2(-72, -8), 1],
	[Vector2(32, -46), 0], [Vector2(-36, -46), 0]]
## Copies of each shape of land laid over the shelves; the smallest ones more often.
const LAND_COPIES := 3
const LAND_TRIES := 90


class _Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var layout: LevelGenerator.Layout
	var seed_value := 0
	## Regions on a side and where the first one starts, metres.
	var cells := 0
	var origin := 0.0
	var sites := PackedVector2Array()
	var heights := PackedFloat32Array()
	## Gully borders: Vector2i(lower region, higher region) -> true.
	var gullies: Dictionary = {}
	var ramps: Array = []
	## The way to the boss's site, as segments [from, to]: nothing is stood on it.
	var roads: Array = []
	## Per sample: the height of the strips laid for that way, and how much of the ground they are (0: none).
	var paved := PackedFloat32Array()
	var share := PackedFloat32Array()
	## Per sample: the ground of the shelves, gullies and ramps, and the swell of the rock on top of it.
	var raw := PackedFloat32Array()
	var rough := PackedFloat32Array()
	## Per sample: 0 inside the chasm, 1 outside it.
	var chasm := PackedFloat32Array()
	## Per point of the grid: 1 under what already stands, for the ways cut last (_mark_standing).
	var stood := PackedByteArray()
	## Per sample: 1 on the level of a way cut last.
	var laid_out := PackedByteArray()

	## Where pieces stand: [middle, half the footprint].
	var taken: Array = []
	## Piece id of a giant -> [middle, quarter turns], the ground kept for it.
	var reserved: Dictionary = {}
	## The shapes of land laid: what each put into the layout, to take it out again.
	var laid_land: Array = []
	## Regions of CALM -> which of HEIGHTS.
	var calm: Dictionary = {}
	## 1 or -1: which way the chasm bends.
	var bend_way := 1.0

	func make(run_seed: int, pieces: Array = []) -> void:
		seed_value = (run_seed ^ SALT) & 0x7FFFFFFF
		rng.seed = seed_value
		layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
		bend_way = 1.0 if rng.randf() < 0.5 else -1.0
		paved.resize(layout.samples() * layout.samples())
		share.resize(paved.size())
		_place_sites()
		_choose_heights()
		_choose_gullies()
		_carve()
		_join_shelves()
		_leave_gullies()
		for way: Array in CHASM_WAYS:
			_cut(_mirrored(way[0]), _mirrored(way[1]), way[2], way[3], 5.0)
		_cut(WEST_WAY[0], WEST_WAY[1], HEIGHTS[0], HEIGHTS[1], 7.0)
		_keep_landmarks(pieces)
		_reserve_giants(pieces)
		_lay_land(pieces)
		_finish(Rect2i(0, 0, layout.samples(), layout.samples()))
		_repair()
		_keep_way()
		_lift_off()
		layout.terrain = Walk.calm_outside(layout.terrain, rough, layout.samples(), int(layout.outer_half() - layout.map_half()),
			int(DROP_FROM), Vector3(SINK_FROM, SINK_OVER, FLOOR))
		for turn in 6:
			_fill_slots()
			if _fill_clefts() < HANDFUL:
				break
		# Last: no slot a hero wedges in, and a way out of every place that holds by the slope a hero stands on (the
		# looks above go by an enemy's step). A way cut can leave a new one, so again.
		_mark_standing()
		for turn in OUT_LOOKS:
			if _let_out() == 0:
				break
			_fill_slots()
		var low := 0.0
		var high := 0.0
		for h in layout.terrain:
			low = minf(low, h)
			high = maxf(high, h)
		# The fall behind the wall is no part of the ground.
		layout.lowest = FLOOR - 2.0 if low < FLOOR else low
		layout.highest = high

	func _place_sites() -> void:
		var half := layout.outer_half()
		cells = ceili(2.0 * half / REGION)
		origin = -cells * REGION * 0.5
		sites.resize(cells * cells)
		for j in cells:
			for i in cells:
				var jitter := Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
				sites[j * cells + i] = Vector2(origin + (i + 0.5) * REGION, origin + (j + 0.5) * REGION) + jitter * REGION
		# The landing has a region of its own in the middle.
		sites[_region_at(Vector2.ZERO)] = Vector2.ZERO

	func _mirrored(p: Vector2) -> Vector2:
		return Vector2(p.x * bend_way, p.y)

	## The region whose site is nearest to a point.
	func _nearest(p: Vector2) -> int:
		var best := 0
		for k in sites.size():
			if p.distance_squared_to(sites[k]) < p.distance_squared_to(sites[best]):
				best = k
		return best

	## 0 inside the chasm, 1 outside it, its rims as steep as any cliff's.
	func _chasm(x: float, z: float) -> float:
		if z > -18.0 or absf(x) > 140.0:
			return 1.0
		var p := Vector2(x * bend_way, z)
		var best := INF
		for k in CHASM.size() - 1:
			var a: Vector2 = CHASM[k][0]
			var b: Vector2 = CHASM[k + 1][0]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			best = minf(best, p.distance_to(a + ab * t) - lerpf(CHASM[k][1], CHASM[k + 1][1], t))
		if best > 6.0:
			return 1.0
		best += (LevelNoise.fbm(x, z, 9.0, 2, seed_value + 67) - 0.5) * 4.0
		return LevelNoise.smooth(-CLIFF * 0.5, CLIFF * 0.5, best)

	func _region_at(p: Vector2) -> int:
		var i := clampi(floori((p.x - origin) / REGION), 0, cells - 1)
		var j := clampi(floori((p.y - origin) / REGION), 0, cells - 1)
		return j * cells + i

	func _choose_heights() -> void:
		heights.resize(sites.size())
		var home := _region_at(Vector2.ZERO)
		var target := layout.target_rect.get_center()
		for k in sites.size():
			var roll := LevelNoise.fbm(sites[k].x, sites[k].y, 150.0, 2, seed_value + 7)
			roll += rng.randf_range(-0.16, 0.16)
			var level := 0 if roll < 0.44 else (1 if roll < 0.6 else 2)
			heights[k] = HEIGHTS[level]
		heights[home] = HEIGHTS[0]
		# The first climb is near: two neighbours of the landing stand a shelf higher.
		var around := _neighbours(home)
		for n in 2:
			var k: int = around[rng.randi() % around.size()]
			heights[k] = HEIGHTS[1]
		# The boss's site stands high: it is climbed to.
		heights[_region_at(target)] = HEIGHTS[1 + rng.randi() % 2]
		for entry: Array in CALM:
			var k := _nearest(entry[0])
			if not calm.has(k):
				calm[k] = entry[1]
				heights[k] = HEIGHTS[entry[1]]

	func _neighbours(k: int) -> Array[int]:
		var out: Array[int] = []
		var i := k % cells
		var j := k / cells
		if i > 0:
			out.append(k - 1)
		if i < cells - 1:
			out.append(k + 1)
		if j > 0:
			out.append(k - cells)
		if j < cells - 1:
			out.append(k + cells)
		return out

	func _borders() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for k in sites.size():
			for n in _neighbours(k):
				if n > k:
					out.append(Vector2i(k, n))
		return out

	func _choose_gullies() -> void:
		var home := _region_at(Vector2.ZERO)
		var target := _region_at(layout.target_rect.get_center())
		for pair in _borders():
			var chance := GULLY_CHANCE
			if heights[pair.x] == heights[pair.y]:
				chance += 0.2
			if pair.x == home or pair.y == home:
				chance *= 0.5
			if rng.randf() < chance and pair.x != target and pair.y != target and not calm.has(pair.x) \
					and not calm.has(pair.y):
				gullies[pair] = true

	## Ramps between shelves: every region joined to the others (a spanning tree, small climbs first), and some more.
	func _join_shelves() -> void:
		var order := _borders()
		var keys := {}
		for pair in order:
			keys[pair] = absf(heights[pair.x] - heights[pair.y]) + rng.randf() * 9.0
		order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return keys[a] < keys[b] if keys[a] != keys[b] else (a.x * 4096 + a.y) < (b.x * 4096 + b.y))
		var group := PackedInt32Array()
		group.resize(sites.size())
		for k in sites.size():
			group[k] = k
		for pair in order:
			var a := _find(group, pair.x)
			var b := _find(group, pair.y)
			var joined := a == b
			if not joined:
				group[a] = b
			if not joined or rng.randf() < 0.3:
				_bridge(pair)

	func _find(group: PackedInt32Array, k: int) -> int:
		while group[k] != k:
			k = group[k]
		return k

	func _bridge(pair: Vector2i) -> void:
		var ha := heights[pair.x]
		var hb := heights[pair.y]
		# Level ground with no gully between needs no way.
		if ha == hb and not gullies.has(pair):
			return
		var a := sites[pair.x]
		var b := sites[pair.y]
		var along := (b - a).normalized()
		var side := Vector2(-along.y, along.x)
		var mid := (a + b) * 0.5 + side * rng.randf_range(-12.0, 12.0)
		var run := maxf(absf(hb - ha) / SLOPE, RAMP_LEAST)
		if gullies.has(pair):
			run = maxf(run, GULLY_HALF * 2.0 + 12.0)
		var from := mid - along * run * 0.5
		var to := mid + along * run * 0.5
		# A ramp over the chasm near the landing would dam it, and one across the landing's view would wall it in.
		for k in 17:
			var at := from.lerp(to, k / 16.0)
			if at.length() < CLEAR_VIEW or (at.y > -100.0 and _chasm(at.x, at.y) < 0.9):
				return
			for pad: Array in PADS:
				if (pad[0] as Rect2).grow(RAMP_HALF).has_point(at):
					return
		_cut(from, to, _rock_at(from), _rock_at(to), RAMP_HALF + rng.randf_range(0.0, 1.5))

	## A new ramp: the ground along a - b now climbs from ha to hb, and is returned as the samples it changed.
	func _cut(a: Vector2, b: Vector2, ha: float, hb: float, half: float) -> Rect2i:
		ramps.append([a, b, ha, hb])
		var n := layout.samples()
		var outer := layout.outer_half()
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(half + CLIFF)
		var x0 := clampi(floori(box.position.x + outer), 0, n - 1)
		var x1 := clampi(ceili(box.end.x + outer), 0, n - 1)
		var z0 := clampi(floori(box.position.y + outer), 0, n - 1)
		var z1 := clampi(ceili(box.end.y + outer), 0, n - 1)
		var ab := b - a
		var length := maxf(ab.length(), 1.0)
		for j in range(z0, z1 + 1):
			for i in range(x0, x1 + 1):
				var p := Vector2(i - outer, j - outer) - a
				var t := p.dot(ab) / (length * length)
				var past := maxf(maxf(-t, t - 1.0), 0.0) * length
				if past >= CLIFF:
					continue
				var off := absf(p.cross(ab)) / length
				var w := (1.0 - LevelNoise.smooth(half, half + CLIFF * 0.7, off)) * (1.0 - LevelNoise.smooth(0.0, CLIFF, past))
				if w > 0.0:
					var k := j * n + i
					raw[k] = lerpf(raw[k], lerpf(ha, hb, clampf(t, 0.0, 1.0)), w)
		return Rect2i(x0, z0, x1 - x0 + 1, z1 - z0 + 1)

	## Ramps from a gully floor up into one of the two shelves beside it.
	func _leave_gullies() -> void:
		var list: Array = gullies.keys()
		for pair: Vector2i in list:
			if rng.randf() > 0.62:
				continue
			var up := pair.x if rng.randf() < 0.5 else pair.y
			var other := pair.y if up == pair.x else pair.x
			var a := sites[other]
			var b := sites[up]
			var along := (b - a).normalized()
			var side := Vector2(-along.y, along.x)
			# Slanted up the shelf, so that it reads as a path along the wall rather than a slot.
			var turn := (along * 0.72 + side * (0.7 if rng.randf() < 0.5 else -0.7)).normalized()
			var foot := (a + b) * 0.5 + side * rng.randf_range(-14.0, 14.0)
			if _rock_at(foot) > FLOOR + 0.5:
				continue
			var run := (heights[up] - FLOOR) / SLOPE
			var to := foot + turn * run
			_cut(foot - turn * 3.0, to, FLOOR, _rock_at(to), RAMP_HALF)

	func _rock_at(p: Vector2) -> float:
		var n := layout.samples()
		var half := layout.outer_half()
		return raw[clampi(roundi(p.y + half), 0, n - 1) * n + clampi(roundi(p.x + half), 0, n - 1)]

	## Noise read every `step` metres over the whole world: (side)^2 values.
	func _noise_grid(step: int, wavelength: float, noise_seed: int) -> PackedFloat32Array:
		var side := (layout.samples() - 1) / step + 2
		var half := layout.outer_half()
		var rows: Array = []
		rows.resize(side)
		LevelTerrain.each(side, func(j: int) -> void:
			var row := PackedFloat32Array()
			row.resize(side)
			for i in side:
				row[i] = LevelNoise.fbm(i * step - half, j * step - half, wavelength, 3, noise_seed) - 0.5
			rows[j] = row
		, true)
		var out := PackedFloat32Array()
		for row: PackedFloat32Array in rows:
			out.append_array(row)
		return out

	## The shelves, the cliffs between them and the gullies, with the borders bent by noise; and the swell of the rock.
	func _carve() -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		var bend_x := _noise_grid(BEND_GRID, BEND_LENGTH, seed_value + 11)
		var bend_z := _noise_grid(BEND_GRID, BEND_LENGTH, seed_value + 29)
		var swell := _noise_grid(ROUGH_GRID, 13.0, seed_value + 41)
		var flats := _flats()
		var flat_side := int(sqrt(flats.size()))
		var bend_side := (n - 1) / BEND_GRID + 2
		var rough_side := (n - 1) / ROUGH_GRID + 2
		var rows: Array = []
		var rough_rows: Array = []
		var open_rows: Array = []
		rows.resize(n)
		rough_rows.resize(n)
		open_rows.resize(n)
		LevelTerrain.each(n, func(j: int) -> void:
			var row := PackedFloat32Array()
			var rock := PackedFloat32Array()
			var openness := PackedFloat32Array()
			row.resize(n)
			rock.resize(n)
			openness.resize(n)
			var z := -half + j
			var bend_row := int(float(j) / BEND_GRID) * bend_side
			var bend_v := float(j) / BEND_GRID - int(float(j) / BEND_GRID)
			var rough_row := int(float(j) / ROUGH_GRID) * rough_side
			var rough_v := float(j) / ROUGH_GRID - int(float(j) / ROUGH_GRID)
			for i in n:
				var x := -half + i
				var across := float(i) / BEND_GRID
				var u := across - int(across)
				var k := bend_row + int(across)
				var bx := lerpf(lerpf(bend_x[k], bend_x[k + 1], u), lerpf(bend_x[k + bend_side], bend_x[k + bend_side + 1], u),
					bend_v) * BEND * 2.6
				var bz := lerpf(lerpf(bend_z[k], bend_z[k + 1], u), lerpf(bend_z[k + bend_side], bend_z[k + bend_side + 1], u),
					bend_v) * BEND * 2.6
				var cell_i := int((x + bx + half + OVER) / FLAT)
				var cell_j := int((z + bz + half + OVER) / FLAT)
				var shelf := flats[cell_j * flat_side + cell_i]
				if is_nan(shelf):
					shelf = _rock(Vector2(x + bx, z + bz))
				# No lobe of a higher shelf stands between the landing and what is seen from it, but to the west.
				var away := sqrt(x * x + z * z)
				if away < CLEAR_VIEW and x > -22.0:
					shelf = lerpf(minf(shelf, HEIGHTS[0]), shelf, maxf(LevelNoise.smooth(CLEAR_VIEW - 4.0, CLEAR_VIEW, away),
						1.0 - LevelNoise.smooth(-22.0, -18.0, x)))
				openness[i] = _chasm(x, z) if z <= -18.0 else 1.0
				row[i] = lerpf(FLOOR, shelf, openness[i])
				var wide := float(i) / ROUGH_GRID
				var w := wide - int(wide)
				var m := rough_row + int(wide)
				rock[i] = lerpf(lerpf(swell[m], swell[m + 1], w),
					lerpf(swell[m + rough_side], swell[m + rough_side + 1], w), rough_v) * 0.7
			rows[j] = row
			rough_rows[j] = rock
			open_rows[j] = openness
		, true)
		for j in n:
			raw.append_array(rows[j])
			rough.append_array(rough_rows[j])
			chasm.append_array(open_rows[j])

	## For squares of FLAT metres: the height where the whole square lies far from every border of its shelf, so that
	## nothing has to be worked out there metre by metre; NAN elsewhere.
	func _flats() -> PackedFloat32Array:
		var half := layout.outer_half() + OVER
		var side := ceili(half * 2.0 / FLAT) + 1
		var out := PackedFloat32Array()
		out.resize(side * side)
		out.fill(NAN)
		var need := maxf(CLIFF * 0.5, GULLY_HALF + CLIFF) + FLAT * 0.71
		for j in side:
			for i in side:
				var p := Vector2(i + 0.5, j + 0.5) * FLAT - Vector2(half, half)
				var ci := clampi(floori((p.x - origin) / REGION), 0, cells - 1)
				var cj := clampi(floori((p.y - origin) / REGION), 0, cells - 1)
				var near: Array[int] = []
				var k1 := -1
				for dj in range(maxi(cj - 1, 0), mini(cj + 2, cells)):
					for di in range(maxi(ci - 1, 0), mini(ci + 2, cells)):
						near.append(dj * cells + di)
						if k1 < 0 or p.distance_squared_to(sites[near[-1]]) < p.distance_squared_to(sites[k1]):
							k1 = near[-1]
				var own := p.distance_squared_to(sites[k1])
				if near.all(func(k: int) -> bool:
						return k == k1 or p.distance_squared_to(sites[k]) - own >= need * 2.0 * sites[k1].distance_to(sites[k])):
					out[j * side + i] = heights[k1]
		return out

	## The ground at a point of the bent world, before any ramp.
	func _rock(p: Vector2) -> float:
		var ci := clampi(floori((p.x - origin) / REGION), 0, cells - 1)
		var cj := clampi(floori((p.y - origin) / REGION), 0, cells - 1)
		var d1 := INF
		var d2 := INF
		var k1 := 0
		var k2 := 0
		for dj in range(maxi(cj - 1, 0), mini(cj + 2, cells)):
			for di in range(maxi(ci - 1, 0), mini(ci + 2, cells)):
				var k := dj * cells + di
				var d := p.distance_squared_to(sites[k])
				if d < d1:
					d2 = d1
					k2 = k1
					d1 = d
					k1 = k
				elif d < d2:
					d2 = d
					k2 = k
		# Distance to the border between the two nearest regions.
		var d := (d2 - d1) / maxf(2.0 * sites[k1].distance_to(sites[k2]), 1.0)
		var here := heights[k1]
		var h := here
		if d < CLIFF * 0.5:
			h = lerpf((here + heights[k2]) * 0.5, here, clampf(d / (CLIFF * 0.5), 0.0, 1.0))
		if d < GULLY_HALF + CLIFF and gullies.has(Vector2i(mini(k1, k2), maxi(k1, k2))):
			h = lerpf(FLOOR, h, LevelNoise.smooth(GULLY_HALF - CLIFF * 0.5, GULLY_HALF + CLIFF * 0.5, d))
		return h

	## The ground of these samples: the rock and ramps, what must stand level, the swell and the edge of the world.
	func _finish(area: Rect2i) -> void:
		var n := layout.samples()
		var half := layout.outer_half()
		var site := layout.target_rect.grow(SITE_MARGIN)
		var site_height := heights[_region_at(layout.target_rect.get_center())]
		var rows: Array = []
		rows.resize(area.size.y)
		LevelTerrain.each(area.size.y, func(row_index: int) -> void:
			var j := area.position.y + row_index
			var row := PackedFloat32Array()
			row.resize(area.size.x)
			var z := -half + j
			# Where along this row the landing, the boss's site or a pad shapes the ground.
			var spans := PackedVector2Array()
			if absf(z) < HOME_RADIUS + 14.0:
				var wide := sqrt((HOME_RADIUS + 14.0) * (HOME_RADIUS + 14.0) - z * z)
				spans.append(Vector2(-wide, wide))
			if z > site.position.y - 16.0 and z < site.end.y + 16.0:
				spans.append(Vector2(site.position.x - 16.0, site.end.x + 16.0))
			for pad: Array in PADS:
				var rect: Rect2 = pad[0]
				if z > rect.position.y - float(pad[2]) and z < rect.end.y + float(pad[2]):
					spans.append(Vector2(rect.position.x - float(pad[2]), rect.end.x + float(pad[2])))
			var inland := absf(z) <= layout.map_half()
			for c in area.size.x:
				var i := area.position.x + c
				var x := -half + i
				if inland and absf(x) <= layout.map_half():
					var shaped := false
					for span in spans:
						shaped = shaped or (x > span.x and x < span.y)
					# Open shelf: the rock and its swell and nothing else.
					if not shaped:
						var k := j * n + i
						row[c] = lerpf(raw[k] + rough[k], paved[k], share[k])
						continue
				var past := maxf(absf(x), absf(z)) - layout.map_half()
				var h := raw[j * n + i]
				if past > 0.0:
					var edge := int(half - layout.map_half())
					h = raw[clampi(j, edge, n - 1 - edge) * n + clampi(i, edge, n - 1 - edge)]
				var flat := 1.0
				# The landing.
				var home := sqrt(x * x + z * z)
				if home < HOME_RADIUS + 14.0:
					var w := LevelNoise.smooth(HOME_RADIUS, HOME_RADIUS + 14.0, home)
					h = lerpf(HEIGHTS[0], h, w)
					flat = w
				# The boss's site.
				var dx := maxf(maxf(site.position.x - x, x - site.end.x), 0.0)
				var dz := maxf(maxf(site.position.y - z, z - site.end.y), 0.0)
				if dx < 16.0 and dz < 16.0:
					var w := LevelNoise.smooth(0.0, 16.0, sqrt(dx * dx + dz * dz))
					h = lerpf(site_height, h, w)
					flat = minf(flat, w)
				# What stands round the landing has level ground under it.
				for pad: Array in PADS:
					var rect: Rect2 = pad[0]
					var px := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
					var pz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
					var near: float = pad[2]
					if px < near and pz < near:
						var w := LevelNoise.smooth(0.0, pad[2], sqrt(px * px + pz * pz))
						h = lerpf(pad[1], h, w)
						flat = minf(flat, w)
				# The chasm cuts through all of that.
				var open := chasm[j * n + i]
				if open < 1.0:
					h = lerpf(raw[j * n + i], h, open)
				h += rough[j * n + i] * flat
				# The way to the boss goes over all that, swell, shapes of land and all, but leaves the landing and the site.
				if share[j * n + i] > 0.0:
					h = lerpf(h, paved[j * n + i], share[j * n + i] * LevelNoise.smooth(HOME_RADIUS, HOME_RADIUS + 3.0, home)
						* LevelNoise.smooth(0.0, 2.0, sqrt(dx * dx + dz * dz)))
				if past > SINK_FROM:
					h = lerpf(h, FLOOR, LevelNoise.smooth(SINK_FROM, SINK_FROM + SINK_OVER, past))
				# The edge of the world, behind the wall.
				var from_edge := half - maxf(absf(x), absf(z))
				if from_edge < DROP_FROM:
					h = lerpf(DROP, h, LevelNoise.smooth(0.0, DROP_FROM, from_edge))
				row[c] = h
			rows[row_index] = row
		, area.size.y > 64)
		if area.size.x == n and area.size.y == n:
			var all := PackedFloat32Array()
			for row: PackedFloat32Array in rows:
				all.append_array(row)
			layout.terrain = all
			return
		for row_index in area.size.y:
			var row: PackedFloat32Array = rows[row_index]
			var at := (area.position.y + row_index) * n + area.position.x
			for c in area.size.x:
				layout.terrain[at + c] = row[c]

	## Marks in `out` the points of the grid one can stand on but not walk to from the landing or back to it.
	func _traps(out: PackedByteArray) -> int:
		var n := layout.samples()
		var h := layout.terrain
		var side := (n - 1) / GRID + 1
		var first := _first()
		var walks := Walk.both_ways(Walk.steps(h, n, side, GRID, STEP), side, first)
		var there: PackedByteArray = walks[0]
		var back: PackedByteArray = walks[1]
		out.resize(side * side)
		out.fill(0)
		var count := 0
		for z in range(first, side - first):
			for x in range(first, side - first):
				var k := z * side + x
				if there[k] != 1 or back[k] != 1:
					var i := z * GRID * n + x * GRID
					# A point on a cliff face is nowhere to stand.
					if absf(h[i + 1] - h[i - 1]) < 1.0 and absf(h[i + n] - h[i - n]) < 1.0:
						out[k] = 1
						count += 1
		return count

	func _fill_slots() -> void:
		layout.terrain = Walk.fill_slots(layout.terrain, layout.samples(), STEP)

	## Fills what is left too small for the grid to see; returns how many samples were caught.
	func _fill_clefts() -> int:
		var made := Walk.fill_clefts(layout.terrain, layout.samples(), int(LevelPieceDef.BLOCK), STEP)
		layout.terrain = made[0]
		return made[1]

	## Cuts a way out of every place a walker can get into and not leave; returns how many there were.
	func _let_out() -> int:
		var n := layout.samples()
		var first := int(LevelPieceDef.BLOCK)
		var seen := Walk.held(layout.terrain, n, first, FLOOR_SLOPE)
		var home: PackedByteArray = seen[0]
		var holding: Array = seen[1]
		laid_out.resize(n * n)
		laid_out.fill(0)
		# The widest first: a smaller one may open along with it.
		holding.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool:
			return a.size() > b.size() if a.size() != b.size() else a[0] < b[0])
		for cells: PackedInt32Array in holding:
			_way_from(cells, home, first)
		return holding.size()

	## The shortest straight way, not too steep, from a patch to floor that leads home, rather round what stands.
	func _way_from(cells: PackedInt32Array, home: PackedByteArray, first: int) -> void:
		var n := layout.samples()
		var h := layout.terrain
		var best := INF
		var best_from := Vector2i.ZERO
		var best_to := Vector2i.ZERO
		var every := maxi(cells.size() / OUT_FROM, 1)
		for s in range(0, cells.size(), every):
			var from := Vector2i(cells[s] % n, cells[s] / n)
			for turn in 24:
				var d := Vector2.from_angle(turn * TAU / 24.0)
				for reach in range(3, OUT_REACH, 1):
					if reach >= best:
						break
					var to := from + Vector2i((d * reach).round())
					if to.x < first or to.y < first or to.x >= n - 1 - first or to.y >= n - 1 - first:
						break
					var k := to.y * n + to.x
					if home[k] == 0 or absf(h[k] + h[k + n + 1] - h[cells[s]] - h[cells[s] + n + 1]) > OUT_SLOPE * 2.0 * (reach - 2):
						continue
					var cost := float(reach)
					cost += _standing(from, to) * 1000.0
					if cost < best:
						best = cost
						best_from = from
						best_to = to
					break
		if best < INF:
			_carve_way(best_from, best_to)

	## At how many points, a couple of metres apart, a way from `a` to `b` (samples) would cut under something standing.
	func _standing(a: Vector2i, b: Vector2i) -> int:
		var side := (layout.samples() - 1) / GRID + 1
		var steps := maxi(int(Vector2(b - a).length() / GRID), 1)
		var count := 0
		for i in steps + 1:
			var at := Vector2i((Vector2(a).lerp(Vector2(b), float(i) / steps) / GRID).round())
			count += stood[at.y * side + at.x]
		return count

	## Marks in `stood`, on the grid, the landing and the ground under landmarks, giants' places and shapes of land.
	func _mark_standing() -> void:
		var side := (layout.samples() - 1) / GRID + 1
		var outer := layout.outer_half()
		stood.resize(side * side)
		stood.fill(0)
		var circles: Array = taken.duplicate()
		circles.append([Vector2.ZERO, HOME_RADIUS - OUT_HALF])
		for other: Array in circles:
			var middle: Vector2 = other[0] + Vector2(outer, outer)
			var round_it := float(other[1]) + OUT_HALF
			for z in range(maxi(floori((middle.y - round_it) / GRID), 0), mini(ceili((middle.y + round_it) / GRID), side - 1) + 1):
				for x in range(maxi(floori((middle.x - round_it) / GRID), 0), mini(ceili((middle.x + round_it) / GRID), side - 1) + 1):
					if Vector2(x * GRID, z * GRID).distance_to(middle) < round_it:
						stood[z * side + x] = 1
		var areas: Array = []
		for land: Dictionary in laid_land:
			areas.append((land["area"] as Rect2i).grow(2))
		for pad: Array in PADS:
			var rect := (pad[0] as Rect2).grow(OUT_HALF)
			areas.append(Rect2i(Vector2i(rect.position + Vector2(outer, outer)), Vector2i(rect.size)))
		for area: Rect2i in areas:
			for z in range(maxi(area.position.y / GRID, 0), mini(area.end.y / GRID, side - 1) + 1):
				for x in range(maxi(area.position.x / GRID, 0), mini(area.end.x / GRID, side - 1) + 1):
					stood[z * side + x] = 1

	## Lays a narrow way from `a` to `b` (samples): level across, climbing evenly, banks steep. The boss's way stays.
	func _carve_way(a: Vector2i, b: Vector2i) -> void:
		var n := layout.samples()
		var h := layout.terrain
		var from := Vector2(a) + Vector2(0.5, 0.5)
		var to := Vector2(b) + Vector2(0.5, 0.5)
		var low := (h[a.y * n + a.x] + h[(a.y + 1) * n + a.x + 1]) * 0.5
		var high := (h[b.y * n + b.x] + h[(b.y + 1) * n + b.x + 1]) * 0.5
		var span := to - from
		var length := span.length()
		var reach := OUT_HALF + 6.0
		# For the cliffs' skin, which keeps off it (storm_roost_cliffs.gd).
		var ends := PackedVector2Array([from - Vector2.ONE * layout.outer_half(), to - Vector2.ONE * layout.outer_half()])
		layout.set_meta("sr_cuts", layout.get_meta("sr_cuts", PackedVector2Array()) + ends)
		var box := Rect2(from, Vector2.ZERO).expand(to).grow(reach)
		for z in range(maxi(floori(box.position.y), 3), mini(ceili(box.end.y), n - 4) + 1):
			for x in range(maxi(floori(box.position.x), 3), mini(ceili(box.end.x), n - 4) + 1):
				var p := Vector2(x, z)
				var t := clampf((p - from).dot(span) / (length * length), 0.0, 1.0)
				var away := p.distance_to(from + span * t)
				if away >= reach:
					continue
				var level := lerpf(low, high, clampf((t * length - 1.0) / maxf(length - 2.0, 1.0), 0.0, 1.0))
				var bank := maxf(away - OUT_HALF, 0.0) * OUT_BANK
				var k := z * n + x
				if laid_out[k] != 0:
					continue
				h[k] = lerpf(clampf(h[k], level - bank, level + bank), h[k], share[k])
				laid_out[k] = int(away <= OUT_HALF)
		layout.terrain = h

	## The first point of the grid a way may lie on: the ground past the border of the map is no way out of a gully, so
	## that nobody has to go into the haze to climb out of one.
	func _first() -> int:
		return ceili((layout.outer_half() - layout.map_half()) / GRID)

	## Cuts a way into every patch of ground nobody can walk to or from, until there is none worth the name.
	func _repair() -> void:
		var trapped := PackedByteArray()
		var least := 1 << 30
		var stale := 0
		for turn in REPAIRS:
			var count := _traps(trapped)
			# What the cuts no longer lessen (under a pad or the boss's site they change nothing) is left to the last
			# look (_let_out), which works on the finished ground.
			stale = 0 if count < least else stale + 1
			least = mini(least, count)
			if count == 0 or stale >= 2:
				return
			var changed := _ways_out(trapped)
			if changed.is_empty():
				return
			for area: Rect2i in changed:
				_finish(area)

	## One ramp for each trapped patch: the shortest gentle way from a point of it to free ground.
	func _ways_out(trapped: PackedByteArray) -> Array[Rect2i]:
		var changed: Array[Rect2i] = []
		var n := layout.samples()
		var h := layout.terrain
		var side := (n - 1) / GRID + 1
		var half := layout.outer_half()
		var first := _first()
		var done := PackedByteArray()
		done.resize(side * side)
		for start in side * side:
			if trapped[start] == 0 or done[start] != 0:
				continue
			var patch := PackedInt32Array([start])
			done[start] = 1
			var at := 0
			while at < patch.size():
				var u := patch[at]
				at += 1
				for v: int in [u - 1, u + 1, u - side, u + side]:
					if trapped[v] != 0 and done[v] == 0:
						done[v] = 1
						patch.append(v)
			if patch.size() < CLEFT:
				continue
			var best := INF
			var best_from := Vector2i.ZERO
			var best_to := Vector2i.ZERO
			var every := maxi(patch.size() / 30, 1)
			for s in range(0, patch.size(), every):
				var u := patch[s]
				var from := Vector2i(u % side, u / side)
				for turn in 16:
					var d := Vector2.from_angle(turn * TAU / 16.0)
					for reach in range(4, 34, 2):
						var to := from + Vector2i((d * reach).round())
						if to.x < first or to.y < first or to.x >= side - first or to.y >= side - first:
							break
						var v := to.y * side + to.x
						var k := to.y * GRID * n + to.x * GRID
						if trapped[v] != 0 or absf(h[k + 1] - h[k - 1]) >= 1.0 or absf(h[k + n] - h[k - n]) >= 1.0:
							continue
						var metres := reach * float(GRID)
						var slope := absf(h[k] - h[from.y * GRID * n + from.x * GRID]) / metres
						# A steeper way only if nothing gentle is found, and rather not one that saws through a shelf: that
						# leaves new traps behind.
						var cost := metres + maxf(slope - SLOPE - 0.04, 0.0) * 1000.0
						if cost < best:
							cost += _sawn(from * GRID, to * GRID) * 2.0
						# Nor through what is already laid on a shelf or kept for a giant.
						if cost < best:
							cost += _through(from * GRID, to * GRID) * 500.0
						if cost < best:
							cost += _across_road(from * GRID, to * GRID) * 200.0
						if cost < best:
							best = cost
							best_from = from
							best_to = to
						if slope <= SLOPE + 0.04:
							break
			if best == INF:
				continue
			var a := Vector2(best_from) * GRID - Vector2(half, half)
			var b := Vector2(best_to) * GRID - Vector2(half, half)
			changed.append(_cut(a, b, raw[best_from.y * GRID * n + best_from.x * GRID],
				raw[best_to.y * GRID * n + best_to.x * GRID], RAMP_HALF))
		return changed

	## Sees to it that a wide way leads from the landing to the boss's site on every seed, and keeps it.
	func _keep_way() -> void:
		var n := layout.samples()
		var side := (n - 1) / GRID + 1
		var across := (side - 1) / WAY_CELL + 1
		var costs := _way_costs(across)
		var outer := Vector2.ONE * layout.outer_half()
		var home := Vector2i((outer / (WAY_CELL * GRID)).round())
		var goal := Vector2i(((layout.target_rect.get_center() + outer) / (WAY_CELL * GRID)).round())
		for turn in WAY_TURNS:
			var open := _open_cells(across)
			var path := Way.find(across, open, costs, home.y * across + home.x, goal.y * across + goal.x, COST_OPEN,
				COST_CUT)
			# It runs from the edge of the landing to the edge of the site: those are level and stay as they are.
			var site := layout.target_rect.grow(SITE_MARGIN)
			var from := 0
			var to := 0
			for k in path.size():
				var at := _cell_at(path[k], across)
				if at.length() <= HOME_RADIUS:
					from = k
				to = k
				if site.has_point(at):
					break
			path = path.slice(from, to + 1)
			# Known to the ways cut out of traps, which then keep off it.
			roads.clear()
			for k in range(0, path.size() - 1, 2):
				roads.append([_cell_at(path[k], across), _cell_at(path[mini(k + 2, path.size() - 1)], across)])
			var heights_of := PackedFloat32Array()
			for cell in path:
				var k := (cell / across) * WAY_CELL * GRID * n + (cell % across) * WAY_CELL * GRID
				heights_of.append(layout.terrain[k])
			var closed := Way.stretches(path, open, heights_of, WAY_CELL * GRID)
			if closed.is_empty():
				break
			for stretch in closed:
				var points := PackedVector2Array()
				var k := stretch.x
				while true:
					points.append(_cell_at(path[k], across) + outer)
					if k == stretch.y:
						break
					k = mini(k + Way.NODE, stretch.y)
				var laid := Way.lay(raw, paved, share, n, points, heights_of[stretch.x], heights_of[stretch.y])
				raw = laid[0]
				paved = laid[1]
				share = laid[2]
				_finish(laid[3])
			_repair()

	func _cell_at(cell: int, across: int) -> Vector2:
		var outer := layout.outer_half()
		return Vector2(cell % across, cell / across) * (WAY_CELL * GRID) - Vector2(outer, outer)

	## 1 for each cell that is open, by the ground as it now is: no sample within WAY_REACH metres of its middle rises or
	## falls more than WAY_STEP to the next.
	func _open_cells(across: int) -> PackedByteArray:
		var n := layout.samples()
		var h := layout.terrain
		var rows: Array = []
		rows.resize(n)
		LevelTerrain.each(n, func(j: int) -> void:
			# How many of this row's samples up to each one are too steep.
			var row := PackedInt32Array()
			row.resize(n + 1)
			var run := 0
			for i in n:
				var k := j * n + i
				if i < n - 1 and j < n - 1 and (absf(h[k + 1] - h[k]) > WAY_STEP or absf(h[k + n] - h[k]) > WAY_STEP):
					run += 1
				row[i + 1] = run
			rows[j] = row
		, true)
		var out := PackedByteArray()
		out.resize(across * across)
		for cell in across * across:
			var x := (cell % across) * WAY_CELL * GRID
			var z := (cell / across) * WAY_CELL * GRID
			if x < WAY_REACH or z < WAY_REACH or x >= n - WAY_REACH or z >= n - WAY_REACH:
				continue
			out[cell] = 1
			for dz in range(-WAY_REACH, WAY_REACH + 1):
				var row: PackedInt32Array = rows[z + dz]
				if row[x + WAY_REACH + 1] != row[x - WAY_REACH]:
					out[cell] = 0
					break
		return out

	## For each cell, what a step on to it costs over and above the ground: 0, what is near the chasm or what is taken;
	## -1 past the border of the map.
	func _way_costs(across: int) -> PackedInt32Array:
		var n := layout.samples()
		var out := PackedInt32Array()
		out.resize(across * across)
		var inside := layout.map_half() - 6.0
		for cell in across * across:
			var at := _cell_at(cell, across)
			if maxf(absf(at.x), absf(at.y)) > inside:
				out[cell] = -1
				continue
			var k := (cell / across) * WAY_CELL * GRID * n + (cell % across) * WAY_CELL * GRID
			if at.y > -100.0 and chasm[k] < 0.9:
				out[cell] = COST_CHASM
			for other: Array in taken:
				if at.distance_to(other[0]) < float(other[1]) + WAY_CLEAR:
					out[cell] = COST_TAKEN
			for pad: Array in PADS:
				if (pad[0] as Rect2).grow(WAY_CLEAR).has_point(at):
					out[cell] = maxi(out[cell], COST_CHASM)
		return out

	## How many things on the shelves a way from `a` to `b` (samples) would cut into.
	func _through(a: Vector2i, b: Vector2i) -> int:
		var outer := Vector2.ONE * layout.outer_half()
		var from := Vector2(a) - outer
		var to := Vector2(b) - outer
		var box := Rect2(from, Vector2.ZERO).expand(to)
		var count := 0
		for other: Array in taken:
			var spot: Vector2 = other[0]
			var reach := float(other[1]) + RAMP_HALF
			if spot.x > box.position.x - reach and spot.x < box.end.x + reach and spot.y > box.position.y - reach \
					and spot.y < box.end.y + reach and _from_segment(spot, from, to) < reach:
				count += 1
		return count

	## At how many of a few points a way from `a` to `b` (samples) would raise or sink the way to the boss.
	func _across_road(a: Vector2i, b: Vector2i) -> int:
		var n := layout.samples()
		var outer := Vector2.ONE * layout.outer_half()
		var ha := raw[a.y * n + a.x]
		var hb := raw[b.y * n + b.x]
		var count := 0
		for k in range(1, 8):
			var at := a + (b - a) * k / 8
			if not _off_road(Vector2(at) - outer, RAMP_HALF - WAY_CLEAR) \
					and absf(raw[at.y * n + at.x] - lerpf(ha, hb, k / 8.0)) > 1.0:
				count += 1
		return count

	## How much higher than a way from `a` to `b` (samples) the ground stands along it, added over a few points.
	func _sawn(a: Vector2i, b: Vector2i) -> float:
		var n := layout.samples()
		var ha := raw[a.y * n + a.x]
		var hb := raw[b.y * n + b.x]
		var sum := 0.0
		for k in range(1, 6):
			var at := a + (b - a) * k / 6
			sum += maxf(raw[at.y * n + at.x] - lerpf(ha, hb, k / 6.0) - 1.0, 0.0)
		return sum


	## Whether a footprint may carry a shape of land: a flat shelf, clear of everything that must stay as it is.
	func _land_fits(at: Vector2, half: Vector2) -> bool:
		var rect := Rect2(at - half, half * 2.0)
		var around := maxf(half.x, half.y)
		if rect.intersects(layout.spawn_rect.grow(14.0)) or rect.intersects(layout.target_rect.grow(SITE_MARGIN + 6.0)):
			return false
		for pad: Array in PADS:
			if rect.intersects((pad[0] as Rect2).grow(float(pad[2]))):
				return false
		for other: Array in taken:
			if at.distance_to(other[0]) < around + float(other[1]):
				return false
		for ramp: Array in ramps:
			if _from_segment(at, ramp[0], ramp[1]) < around + RAMP_HALF:
				return false
		var low := INF
		var high := -INF
		var steps := ceili(half.x / 2.5) + 1
		var rows := ceili(half.y / 2.5) + 1
		for j in range(-rows, rows + 1):
			for i in range(-steps, steps + 1):
				var x := at.x + (half.x + 2.5) * i / steps
				var z := at.y + (half.y + 2.5) * j / rows
				var h := _rock_at(Vector2(x, z))
				low = minf(low, h)
				high = maxf(high, h)
				if high - low > 0.3 or _chasm(x, z) < 1.0:
					return false
		return true

	## The ground under what stands round the landing is taken from the first, so that no later way is cut into it.
	func _keep_landmarks(pieces: Array) -> void:
		for entry: Array in LANDMARKS:
			if entry[0] == IN_THE_CHASM:
				continue
			for piece: LevelPieceDef in pieces:
				if piece.id == entry[0] and not piece.boxes.is_empty():
					var half := _half(piece, entry[3])
					var spot := Vector2(entry[1], entry[2])
					taken.append([_mirrored(spot) if entry[4] else spot, maxf(half.x, half.y)])

	## A flat place on a shelf for every giant of the furniture, far from the others and from the landmarks.
	func _reserve_giants(pieces: Array) -> void:
		var draw := RandomNumberGenerator.new()
		draw.seed = seed_value ^ GIANT_SALT
		for tag: String in GIANTS:
			for piece: LevelPieceDef in pieces:
				if piece.tags.has(tag):
					_reserve(piece, tag, draw)

	func _reserve(piece: LevelPieceDef, tag: String, draw: RandomNumberGenerator) -> void:
		var rot := draw.randi() % 4
		var half := _half(piece, rot)
		var around := maxf(half.x, half.y)
		var reach := layout.map_half() - around - 4.0
		# The great pillar stands on the highest shelves if there is room on them.
		var floors: Array = [6.0, -INF] if tag == "storm_mother" else [-INF]
		var best := Vector2.INF
		for least: float in floors:
			var room := -1.0
			var found := 0
			for attempt in GIANT_TRIES:
				var at := Vector2(draw.randf_range(-reach, reach), draw.randf_range(-reach, reach)).round()
				var lonely := _room(at, around)
				if lonely <= room or _rock_at(at) < least or not _land_fits(at, half):
					continue
				room = lonely
				best = at
				found += 1
				if found >= 4:
					break
			if best.is_finite():
				break
			var steps := floori(reach * 2.0 / GIANT_STEP)
			for k in (steps + 1) * (steps + 1):
				var at := Vector2(k % (steps + 1), k / (steps + 1)) * GIANT_STEP - Vector2(reach, reach)
				at = at.round()
				var lonely := _room(at, around)
				if lonely > room and _rock_at(at) >= least and _land_fits(at, half):
					room = lonely
					best = at
			if best.is_finite():
				break
		if best.is_finite():
			reserved[piece.id] = [best, rot]
			# The circle round the whole footprint, so that nothing clips its corners.
			taken.append([best, half.length()])
			_still(best, half)

	## Takes the swell of the rock out from under a footprint, so that a wide piece finds its ground level there.
	func _still(at: Vector2, half: Vector2) -> void:
		var n := layout.samples()
		var outer := layout.outer_half()
		var rect := Rect2(at - half, half * 2.0).grow(2.0)
		var around := rect.grow(6.0)
		for j in range(floori(around.position.y + outer), ceili(around.end.y + outer) + 1):
			var z := j - outer
			var dz := maxf(maxf(rect.position.y - z, z - rect.end.y), 0.0)
			for i in range(floori(around.position.x + outer), ceili(around.end.x + outer) + 1):
				var x := i - outer
				var dx := maxf(maxf(rect.position.x - x, x - rect.end.x), 0.0)
				rough[j * n + i] *= LevelNoise.smooth(0.0, 6.0, sqrt(dx * dx + dz * dz))

	## How far a spot lies from the landing, what is taken and the landmarks; below zero if it covers a landmark.
	func _room(at: Vector2, around: float) -> float:
		var room := at.length() - around
		for other: Array in taken:
			room = minf(room, at.distance_to(other[0]) - float(other[1]))
		for entry: Array in LANDMARKS:
			var spot := Vector2(entry[1], entry[2])
			if entry[4]:
				spot = _mirrored(spot)
			if at.distance_to(spot) < around + 20.0:
				return -INF
		return room

	## Takes out the shapes of land whose ground was changed after they were laid: their rocks would hang over it.
	func _lift_off() -> void:
		var n := layout.samples()
		# The last first, so that the places of the earlier ones stay true.
		for k in range(laid_land.size() - 1, -1, -1):
			var land: Dictionary = laid_land[k]
			var area: Rect2i = land["area"]
			var base: float = land["base"]
			var cut := false
			for j in area.size.y:
				for i in area.size.x:
					var at := (area.position.y + j) * n + area.position.x + i
					# Cut into, or the ground round the landing drawn down from under it.
					if absf(raw[at] - base) > 0.3 or absf(layout.terrain[at] - base - rough[at]) > 0.45:
						cut = true
						break
				if cut:
					break
			if not cut:
				continue
			var before: PackedFloat32Array = land["rough"]
			for j in area.size.y:
				for i in area.size.x:
					rough[(area.position.y + j) * n + area.position.x + i] = before[j * area.size.x + i]
			layout.placements.remove_at(land["placement"])
			for box in range(int(land["to"]) - 1, int(land["from"]) - 1, -1):
				layout.boxes.remove_at(box)
			_finish(area)

	## Lays the shapes of land over the flat shelves: their heights join the swell of the rock, so that they stay through
	## every later change of the ground, and their rocks become boxes and placements.
	func _lay_land(pieces: Array) -> void:
		var deck: Array = []
		for piece: LevelPieceDef in pieces:
			if not piece.tags.has("storm_land"):
				continue
			for copy in LAND_COPIES + (1 if piece.size == Vector2i.ONE else 0):
				deck.append(piece)
		# The widest first, while there is room.
		deck.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool:
			var wide := a.size.x * a.size.y
			var other := b.size.x * b.size.y
			return wide > other if wide != other else a.id < b.id)
		var land := RandomNumberGenerator.new()
		land.seed = seed_value ^ LAND_SALT
		var n := layout.samples()
		var outer := layout.outer_half()
		var laid: Array = []
		for piece: LevelPieceDef in deck:
			var rot := land.randi() % 4
			var turned: Dictionary = piece.rotated(rot)
			var size: Vector2i = turned["size"]
			var half := Vector2(size) * LevelPieceDef.BLOCK * 0.5
			var reach := layout.map_half() - maxf(half.x, half.y) - 2.0
			var best := Vector2.ZERO
			var room := -1.0
			var found := 0
			for attempt in LAND_TRIES:
				var at := Vector2(land.randf_range(-reach, reach), land.randf_range(-reach, reach)).round()
				if not _land_fits(at, half):
					continue
				var lonely := INF
				for other: Vector2 in laid:
					lonely = minf(lonely, at.distance_to(other))
				if lonely > room:
					room = lonely
					best = at
				found += 1
				if found >= 5:
					break
			if found == 0:
				continue
			laid.append(best)
			taken.append([best, maxf(half.x, half.y)])
			var base := _rock_at(best)
			var heights_of: PackedFloat32Array = turned["heights"]
			var columns := size.x * 10 + 1
			var x0 := int(best.x - half.x + outer)
			var z0 := int(best.y - half.y + outer)
			var area := Rect2i(x0, z0, columns, size.y * 10 + 1)
			var before := PackedFloat32Array()
			for j in area.size.y:
				before.append_array(rough.slice((z0 + j) * n + x0, (z0 + j) * n + x0 + columns))
			for j in size.y * 10 + 1:
				for i in columns:
					var h := heights_of[j * columns + i]
					var k := (z0 + j) * n + x0 + i
					rough[k] = h + rough[k] * (1.0 - clampf(absf(h) / 0.6, 0.0, 1.0))
			var boxes_before := layout.boxes.size()
			_place(piece, best, rot, base)
			laid_land.append({"area": area, "base": base, "rough": before, "placement": layout.placements.size() - 1,
				"from": boxes_before, "to": layout.boxes.size()})

	## The placement of a piece and the boxes of its props, its level ground at `lift`.
	func _place(piece: LevelPieceDef, at: Vector2, rot: int, lift: float) -> void:
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		var half := Vector2(size) * LevelPieceDef.BLOCK * 0.5
		var outer := layout.outer_half()
		var placement := {"id": piece.id, "cell": Vector2i(floori((at.x - half.x + outer) / LevelPieceDef.BLOCK),
			floori((at.y - half.y + outer) / LevelPieceDef.BLOCK)), "rot": rot, "size": size,
			"center": Vector3(at.x, 0.0, at.y), "kind": "piece", "lift": lift, "props": true}
		if piece.boxes.is_empty():
			placement["overlay"] = true
		layout.placements.append(placement)
		for box: Array in piece.rotated_boxes(rot):
			var placed := [at.x + float(box[0]), float(box[1]) + lift, at.y + float(box[2]), box[3], box[4], box[5]]
			if box.size() > 6:
				placed.append(box[6])
			layout.boxes.append(placed)

	## Puts the pieces on level ground, clear of the landing, the boss's site and every ramp.
	func furnish(pieces: Array) -> void:
		var by_tag := {}
		var by_id := {}
		var sorted := pieces.duplicate()
		sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
		for piece: LevelPieceDef in sorted:
			by_id[piece.id] = piece
			for tag: String in piece.tags:
				if FURNITURE.has(tag):
					if not by_tag.has(tag):
						by_tag[tag] = []
					by_tag[tag].append(piece)
		for entry: Array in LANDMARKS:
			if not by_id.has(entry[0]):
				continue
			var spot := Vector2(entry[1], entry[2])
			if entry[4]:
				spot = _mirrored(spot)
			var piece: LevelPieceDef = by_id[entry[0]]
			if piece.has_tag("storm_floor"):
				_strew(piece, spot, entry[3])
				continue
			# As deep as the lowest ground under it, so that no edge of it hangs.
			var ground := layout.terrain_at(spot.x, spot.y) if entry[0] == IN_THE_CHASM \
				else _lowest(spot, _half(piece, entry[3]))
			_place(piece, spot, entry[3], ground - 0.05)
			# The others were taken before anything was laid (_keep_landmarks).
			if entry[0] == IN_THE_CHASM:
				taken.append([spot, maxf(piece.size.x, piece.size.y) * LevelPieceDef.BLOCK * 0.5])
		var things := RandomNumberGenerator.new()
		things.seed = seed_value ^ FURNITURE_SALT
		for tag: String in FURNITURE:
			if not by_tag.has(tag):
				continue
			var list: Array = by_tag[tag]
			for beyond in 2:
				# Every one of a kind before any comes again.
				var order := list.duplicate()
				for k in int(FURNITURE[tag][beyond]):
					if k % order.size() == 0:
						for i in range(order.size() - 1, 0, -1):
							var j := things.randi() % (i + 1)
							var held: LevelPieceDef = order[i]
							order[i] = order[j]
							order[j] = held
					_furnish_one(order[k % order.size()], tag, beyond == 1, things)

	func _furnish_one(piece: LevelPieceDef, tag: String, beyond: bool, things: RandomNumberGenerator) -> void:
		var rot := things.randi() % 4
		if GIANTS.has(tag):
			_stand_giant(piece, rot)
			return
		var map_half := layout.map_half()
		var reach := layout.outer_half() - DROP_FROM - 6.0 if beyond else map_half - 8.0
		var wanted: int = 1 if beyond else SPREAD.get(tag, 1)
		var best := Vector2.INF
		var room := -INF
		var found := 0
		for attempt in TRIES * (6 if wanted > 1 else 1):
			var at := Vector2(things.randf_range(-reach, reach), things.randf_range(-reach, reach))
			if beyond and maxf(absf(at.x), absf(at.y)) < map_half + 6.0:
				continue
			if not _fits(piece, at, rot, -INF, beyond, tag == "storm_floor"):
				continue
			var lonely := INF
			for other: Array in taken:
				lonely = minf(lonely, at.distance_to(other[0]) - float(other[1]))
			if lonely > room:
				room = lonely
				best = at
			found += 1
			if found >= wanted:
				break
		if found == 0:
			return
		var half := _half(piece, rot)
		taken.append([best, maxf(half.x, half.y)])
		if tag == "storm_floor":
			_strew(piece, best, rot)
		else:
			_place(piece, best, rot, _lowest(best, half) - 0.05)

	## Litter is not a piece to the level: storm_roost_litter.gd lays it over the relief, for one flat sheet this wide
	## would lie mostly under it.
	func _strew(piece: LevelPieceDef, at: Vector2, rot: int) -> void:
		_place(piece, at, rot, 0.0)
		layout.placements[-1].kind = "litter"

	## A giant stands on the ground kept for it, a little into it where a way or a shape of land has clipped it; where
	## that is spoilt, on the loneliest place of the finished ground that will carry it.
	func _stand_giant(piece: LevelPieceDef, rot: int) -> void:
		if reserved.has(piece.id):
			var spot: Vector2 = reserved[piece.id][0]
			var turned: int = reserved[piece.id][1]
			if _uneven(spot, _half(piece, turned)) <= GIANT_EVEN:
				_place(piece, spot, turned, _lowest(spot, _half(piece, turned)) - 0.05)
				return
		var half := _half(piece, rot)
		var around := maxf(half.x, half.y)
		var reach := layout.map_half() - around - 4.0
		var steps := floori(reach * 2.0 / GIANT_STEP)
		var best := Vector2.INF
		var room := 0.0
		for k in (steps + 1) * (steps + 1):
			var at := (Vector2(k % (steps + 1), k / (steps + 1)) * GIANT_STEP - Vector2(reach, reach)).round()
			var lonely := _room(at, around)
			if lonely <= room or not _clear(at, half) or _uneven(at, half) > GIANT_EVEN:
				continue
			room = lonely
			best = at
		if best.is_finite():
			taken.append([best, half.length()])
			_place(piece, best, rot, _lowest(best, half) - 0.05)

	## Whether a footprint keeps off the landing, the boss's site and every ramp.
	func _clear(at: Vector2, half: Vector2) -> bool:
		var rect := Rect2(at - half, half * 2.0)
		if rect.intersects(layout.spawn_rect.grow(14.0)) or rect.intersects(layout.target_rect.grow(SITE_MARGIN)):
			return false
		for ramp: Array in ramps:
			if _from_segment(at, ramp[0], ramp[1]) < maxf(half.x, half.y) + 3.0:
				return false
		return _off_road(at, maxf(half.x, half.y))

	func _off_road(at: Vector2, around: float) -> bool:
		for road: Array in roads:
			if _from_segment(at, road[0], road[1]) < around + WAY_CLEAR:
				return false
		return true

	## How much the ground differs under a footprint.
	func _uneven(at: Vector2, half: Vector2) -> float:
		var high := -INF
		var steps := ceili(half.x / 2.5)
		var rows := ceili(half.y / 2.5)
		for j in range(-rows, rows + 1):
			for i in range(-steps, steps + 1):
				high = maxf(high, layout.terrain_at(at.x + half.x * i / steps, at.y + half.y * j / rows))
		return high - _lowest(at, half)

	func _half(piece: LevelPieceDef, rot: int) -> Vector2:
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		return Vector2(size) * LevelPieceDef.BLOCK * 0.5

	func _lowest(at: Vector2, half: Vector2) -> float:
		var low := INF
		var steps := ceili(half.x)
		var rows := ceili(half.y)
		for j in range(-rows, rows + 1):
			for i in range(-steps, steps + 1):
				low = minf(low, layout.terrain_at(at.x + half.x * i / steps, at.y + half.y * j / rows))
		return low

	## Whether `piece` may stand with its middle at `at`: the ground there level, free and no lower than `least`. `sunk`:
	## the ground need not be level, the piece stands as deep as the lowest of it (a stack of rock in the sea of cloud).
	## `loose`: it has nothing solid and may lie against anything.
	func _fits(piece: LevelPieceDef, at: Vector2, rot: int, least: float, sunk: bool, loose: bool) -> bool:
		var half := _half(piece, rot)
		var around := maxf(half.x, half.y)
		var rect := Rect2(at - half, half * 2.0)
		if rect.intersects(layout.spawn_rect.grow(4.0)) or rect.intersects(layout.target_rect.grow(SITE_MARGIN)):
			return false
		for other: Array in taken:
			if not loose and at.distance_to(other[0]) < around + float(other[1]) + APART - 6.0:
				return false
		for ramp: Array in ramps:
			if not loose and _from_segment(at, ramp[0], ramp[1]) < around + 3.0:
				return false
		if not loose and not _off_road(at, around):
			return false
		var low := INF
		var high := -INF
		var steps := ceili(half.x / 2.5)
		var rows := ceili(half.y / 2.5)
		for j in range(-rows, rows + 1):
			for i in range(-steps, steps + 1):
				var h := layout.terrain_at(at.x + half.x * i / steps, at.y + half.y * j / rows)
				low = minf(low, h)
				high = maxf(high, h)
				if (high - low > EVEN and not sunk):
					return false
		return low >= least and not (sunk and Walk.steep(layout.terrain, layout.samples(), rect.grow(1.0)))

	func _from_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
		return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array, _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.make(run_seed, pieces)
	plan.furnish(pieces)
	return plan.layout
