extends RefCounted
## The layout of the Storm Roost: shelves of rock at three heights, gullies between them and ramps that join them.
##
## The land is cut into irregular regions around jittered sites. Each region is a shelf at one of HEIGHTS; along some
## borders runs a gully, its floor at FLOOR. Shelves are joined by ramps (a way that climbs gently from one to the
## other, over a gully or through a cliff), and gullies are left by ramps cut into the shelf beside them. At the end
## the whole ground is walked from the landing and whatever cannot be walked out of gets a way up, so no run ever
## traps a player or an enemy. Pure: the same seed gives the same ground on the server and on every client.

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
## The noise that bends the borders and roughens the rock is read this far apart, metres, and blended in between.
const BEND_GRID := 4
const ROUGH_GRID := 2
## What stands on the shelves: tag of the piece -> how many inside the map and how many beyond its border.
const FURNITURE := {
	"storm_mother": [1, 0],
	"storm_spire": [34, 40],
	"storm_nest": [18, 0],
	"storm_bones": [14, 0],
	"storm_ancient": [14, 0],
	"storm_rock": [56, 0],
	"storm_snag": [20, 0],
	"storm_small": [34, 0],
}
## Places tried for one piece, the room between two pieces and the most the ground may differ under one, metres.
const TRIES := 60
const APART := 9.0
const EVEN := 0.9
## The seed of what stands on the ground, mixed with the ground's.
const FURNITURE_SALT := 0x4E455354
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
	## Per sample: the ground of the shelves, gullies and ramps, and the swell of the rock on top of it.
	var raw := PackedFloat32Array()
	var rough := PackedFloat32Array()

	## Where pieces stand: [middle, half the footprint].
	var taken: Array = []

	func make(run_seed: int) -> void:
		seed_value = (run_seed ^ SALT) & 0x7FFFFFFF
		rng.seed = seed_value
		layout = LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
		_place_sites()
		_choose_heights()
		_choose_gullies()
		_carve()
		_join_shelves()
		_leave_gullies()
		_finish(Rect2i(0, 0, layout.samples(), layout.samples()))
		_repair()
		# A way filled can leave a smaller cleft beside it: a second and a third look.
		for turn in 6:
			_fill_slots()
			if _fill_clefts() == 0:
				break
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
			if rng.randf() < chance and pair.x != target and pair.y != target:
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
		var bend_side := (n - 1) / BEND_GRID + 2
		var rough_side := (n - 1) / ROUGH_GRID + 2
		var rows: Array = []
		var rough_rows: Array = []
		rows.resize(n)
		rough_rows.resize(n)
		LevelTerrain.each(n, func(j: int) -> void:
			var row := PackedFloat32Array()
			var rock := PackedFloat32Array()
			row.resize(n)
			rock.resize(n)
			var z := -half + j
			for i in n:
				var x := -half + i
				var bx := _between(bend_x, bend_side, float(i) / BEND_GRID, float(j) / BEND_GRID) * BEND * 2.6
				var bz := _between(bend_z, bend_side, float(i) / BEND_GRID, float(j) / BEND_GRID) * BEND * 2.6
				row[i] = _rock(Vector2(x + bx, z + bz))
				rock[i] = _between(swell, rough_side, float(i) / ROUGH_GRID, float(j) / ROUGH_GRID) * 0.7
			rows[j] = row
			rough_rows[j] = rock
		, true)
		for j in n:
			raw.append_array(rows[j])
			rough.append_array(rough_rows[j])

	func _between(grid: PackedFloat32Array, side: int, x: float, z: float) -> float:
		var i := int(x)
		var j := int(z)
		var k := j * side + i
		return lerpf(lerpf(grid[k], grid[k + 1], x - i), lerpf(grid[k + side], grid[k + side + 1], x - i), z - j)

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
			for c in area.size.x:
				var i := area.position.x + c
				var x := -half + i
				var past := maxf(absf(x), absf(z)) - layout.map_half()
				var h := raw[j * n + i]
				if past > 0.0:
					# Past the border the land only goes on as it stood at the border, outwards and down: nothing
					# out there can hold anybody.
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
				h += rough[j * n + i] * flat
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

	## For each point of the grid, one bit for each of its four neighbours (+x, -x, +z, -z) that can be walked to from it.
	func _steps(side: int) -> PackedByteArray:
		var n := layout.samples()
		var h := layout.terrain
		var rows: Array = []
		rows.resize(side)
		LevelTerrain.each(side, func(j: int) -> void:
			var row := PackedByteArray()
			row.resize(side)
			if j > 0 and j < side - 1:
				for i in range(1, side - 1):
					var k := j * GRID * n + i * GRID
					var bits := 0
					var d := 0
					for way: int in [1, -1, n, -n]:
						var mid := h[k + way]
						if mid - h[k] <= STEP and h[k + way * 2] - mid <= STEP:
							bits |= 1 << d
						d += 1
					row[i] = bits
			rows[j] = row
		, true)
		var out := PackedByteArray()
		for row: PackedByteArray in rows:
			out.append_array(row)
		return out

	## The points of the grid a walker on the landing can reach (`climb` true) or can walk to the landing from (false).
	## Only the ground a player can get to (inside the wall).
	func _walk(steps: PackedByteArray, side: int, first: int, climb: bool) -> PackedByteArray:
		var seen := PackedByteArray()
		seen.resize(side * side)
		var middle := (side / 2) * side + side / 2
		var queue := PackedInt32Array([middle])
		seen[middle] = 1
		var last := side - 1 - first
		var ways: Array[int] = [1, -1, side, -side]
		var at := 0
		while at < queue.size():
			var u := queue[at]
			at += 1
			for d in 4:
				var v := u + ways[d]
				if seen[v] != 0:
					continue
				# Going out, the step from u to v; coming home, the step from v back to u.
				if (steps[u] >> d if climb else steps[v] >> (d ^ 1)) & 1 == 0:
					continue
				var x := v % side
				var z := v / side
				if x < first or x > last or z < first or z > last:
					continue
				seen[v] = 1
				queue.append(v)
		return seen

	## Marks in `out` the points of the grid one can stand on but not walk to from the landing or back to it.
	func _traps(out: PackedByteArray) -> int:
		var n := layout.samples()
		var h := layout.terrain
		var side := (n - 1) / GRID + 1
		var first := _first()
		var steps := _steps(side)
		var walks: Array = [null, null]
		LevelTerrain.each(2, func(way: int) -> void:
			walks[way] = _walk(steps, side, first, way == 0)
		, true)
		var there: PackedByteArray = walks[0]
		var back: PackedByteArray = walks[1]
		out.resize(side * side)
		out.fill(0)
		var count := 0
		for z in range(first, side - first):
			for x in range(first, side - first):
				var k := z * side + x
				if there[k] == 0 or back[k] == 0:
					var i := z * GRID * n + x * GRID
					# A point on a cliff face is nowhere to stand.
					if absf(h[i + 1] - h[i - 1]) < 1.0 and absf(h[i + n] - h[i - n]) < 1.0:
						out[k] = 1
						count += 1
		return count

	## Fills every slot a metre or two wide that lies more than a step under both its sides: a walker would wedge there.
	func _fill_slots() -> void:
		var n := layout.samples()
		var h := layout.terrain
		var rows: Array = []
		rows.resize(n)
		LevelTerrain.each(n, func(j: int) -> void:
			var row := h.slice(j * n, (j + 1) * n)
			if j > 2 and j < n - 3:
				for i in range(3, n - 3):
					var k := j * n + i
					var here := h[k]
					var rim := here
					for d: int in [1, n]:
						var near := minf(h[k - d], h[k + d])
						var wide := maxf(minf(h[k - d], h[k + 2 * d]), minf(h[k - 2 * d], h[k + d]))
						rim = maxf(rim, maxf(near, wide))
					if rim - here > STEP:
						row[i] = rim
			rows[j] = row
		, true)
		var all := PackedFloat32Array()
		for row: PackedFloat32Array in rows:
			all.append_array(row)
		layout.terrain = all

	## The first point of the grid a way may lie on: the ground past the border of the map is no way out of a gully, so
	## that nobody has to go into the haze to climb out of one.
	func _first() -> int:
		return ceili((layout.outer_half() - layout.map_half()) / GRID)

	## Cuts a way into every patch of ground nobody can walk to or from, until there is none worth the name.
	func _repair() -> void:
		var trapped := PackedByteArray()
		for turn in REPAIRS:
			if _traps(trapped) == 0:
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

	## What is left are clefts too small for the grid to see well: nobody may be caught in one. Each is filled until a
	## walker gets in and out of it.
	func _fill_clefts() -> int:
		var n := layout.samples()
		var h := layout.terrain
		var rows: Array = []
		rows.resize(n)
		LevelTerrain.each(n, func(j: int) -> void:
			var row := PackedByteArray()
			row.resize(n)
			if j > 0 and j < n - 1:
				for i in range(1, n - 1):
					var k := j * n + i
					var here := h[k] + STEP
					row[i] = int(h[k + 1] <= here) | int(h[k - 1] <= here) << 1 | int(h[k + n] <= here) << 2 \
						| int(h[k - n] <= here) << 3
			rows[j] = row
		, true)
		var steps := PackedByteArray()
		for row: PackedByteArray in rows:
			steps.append_array(row)
		# As far as a hero may get to, past the border too: a block short of the edge of the world.
		var first := int(LevelPieceDef.BLOCK)
		var walks: Array = [null, null]
		LevelTerrain.each(2, func(way: int) -> void:
			walks[way] = _walk(steps, n, first, way == 0)
		, true)
		var there: PackedByteArray = walks[0]
		var back: PackedByteArray = walks[1]
		var open := PackedByteArray()
		open.resize(n * n)
		var lost := PackedInt32Array()
		for z in range(first, n - first):
			for x in range(first, n - first):
				var k := z * n + x
				if there[k] != 0 and back[k] != 0:
					open[k] = 1
				# Walked into and not out of: a trap however steep. Never walked to: only where one could stand.
				elif there[k] != 0 or (absf(h[k + 1] - h[k - 1]) < 1.0 and absf(h[k + n] - h[k - n]) < 1.0):
					lost.append(k)
		for k in lost:
			if open[k] == 0:
				_reach(k, open)
		return lost.size()

	## A way from the lost sample to the nearest open one, its ground brought within a step from sample to sample.
	func _reach(start: int, open: PackedByteArray) -> void:
		var n := layout.samples()
		var from := {start: start}
		var queue := PackedInt32Array([start])
		var at := 0
		while at < queue.size():
			var u := queue[at]
			at += 1
			if open[u] != 0:
				var k := u
				while k != start:
					var next: int = from[k]
					var h := layout.terrain[k]
					layout.terrain[next] = clampf(layout.terrain[next], h - STEP * 0.8, h + STEP * 0.8)
					open[next] = 1
					k = next
				return
			for v: int in [u + 1, u - 1, u + n, u - n]:
				if v >= 0 and v < n * n and not from.has(v):
					from[v] = u
					queue.append(v)


	## Puts the pieces on level ground, clear of the landing, the boss's site and every ramp.
	func furnish(pieces: Array) -> void:
		var by_tag := {}
		var sorted := pieces.duplicate()
		sorted.sort_custom(func(a: LevelPieceDef, b: LevelPieceDef) -> bool: return a.id < b.id)
		for piece: LevelPieceDef in sorted:
			for tag: String in piece.tags:
				if FURNITURE.has(tag):
					if not by_tag.has(tag):
						by_tag[tag] = []
					by_tag[tag].append(piece)
		var things := RandomNumberGenerator.new()
		things.seed = seed_value ^ FURNITURE_SALT
		var map_half := layout.map_half()
		for tag: String in FURNITURE:
			if not by_tag.has(tag):
				continue
			var list: Array = by_tag[tag]
			for beyond in 2:
				for k in int(FURNITURE[tag][beyond]):
					var piece: LevelPieceDef = list[things.randi() % list.size()]
					var rot := things.randi() % 4
					for attempt in TRIES:
						var reach := map_half - 8.0 if beyond == 0 else layout.outer_half() - DROP_FROM - 6.0
						var at := Vector2(things.randf_range(-reach, reach), things.randf_range(-reach, reach))
						if beyond == 1 and maxf(absf(at.x), absf(at.y)) < map_half + 6.0:
							continue
						# The great pillar stands on the highest shelves, or nearly.
						var least := 6.0 if tag == "storm_mother" and attempt < TRIES * 2 / 3 else -INF
						if _put(piece, at, rot, least, beyond == 1):
							break

	## Stands `piece` with its middle at `at` if the ground there is level, free and no lower than `least`. `sunk`: the
	## ground need not be level, the piece stands as deep as the lowest of it (a stack of rock in the sea of cloud).
	func _put(piece: LevelPieceDef, at: Vector2, rot: int, least: float, sunk: bool = false) -> bool:
		var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
		var half := Vector2(size) * LevelPieceDef.BLOCK * 0.5
		var around := maxf(half.x, half.y)
		var rect := Rect2(at - half, half * 2.0)
		if rect.intersects(layout.spawn_rect.grow(4.0)) or rect.intersects(layout.target_rect.grow(SITE_MARGIN)):
			return false
		for other: Array in taken:
			if at.distance_to(other[0]) < around + float(other[1]) + APART - 6.0:
				return false
		for ramp: Array in ramps:
			if _from_segment(at, ramp[0], ramp[1]) < around + 3.0:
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
		if low < least:
			return false
		taken.append([at, around])
		var lift := low - 0.05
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
		return true

	func _from_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
		return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array, _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := _Plan.new()
	plan.make(run_seed)
	plan.furnish(pieces)
	return plan.layout
