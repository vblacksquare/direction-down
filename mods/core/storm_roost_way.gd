extends RefCounted
## The way from the landing to the Storm Roost's boss (storm_roost_plan.gd, _keep_way): where it runs over a grid of
## cells, and the graded strip laid on the ground wherever that way is closed. Deterministic: server and client run it.

## Metres the strip is level across, to each side; over BLEND more it goes back into the ground.
const HALF := 8.0
const BLEND := 5.0
## The steepest a strip is meant to climb.
const SLOPE := 0.34
## Cells between the points a strip is drawn through.
const NODE := 2
## A sample's height is the mean of the heights along the strip within ROUND metres of it, the nearest counting most:
## no step inside a corner, where two legs at different heights meet.
const ROUND := 15.0
## The level run at each end of a strip, so that the mean there is the end's own height.
const LEVEL := ROUND * 0.5


## The cheapest way over `across` x `across` cells from `start` to `end`: a step on to an open cell costs `near`, on to
## a closed one `far`, and costs[cell] more; a cell of cost below zero is never entered. (Dial: the costs are small
## whole numbers, so the cells wait in one list for each distance.)
static func find(across: int, open: PackedByteArray, costs: PackedInt32Array, start: int, end: int, near: int,
		far: int) -> PackedInt32Array:
	var best := PackedInt32Array()
	best.resize(across * across)
	best.fill(0x3FFFFFFF)
	var from := PackedInt32Array()
	from.resize(across * across)
	from.fill(-1)
	best[start] = 0
	var waiting := {0: PackedInt32Array([start])}
	var distance := 0
	while not waiting.is_empty() and from[end] < 0:
		var here: PackedInt32Array = waiting.get(distance, PackedInt32Array())
		waiting.erase(distance)
		for u in here:
			if best[u] != distance:
				continue
			for v: int in [u + 1, u - 1, u + across, u - across]:
				if v < 0 or v >= across * across or costs[v] < 0:
					continue
				var step := (near if open[v] != 0 else far) + costs[v]
				if distance + step < best[v]:
					best[v] = distance + step
					from[v] = u
					if not waiting.has(distance + step):
						waiting[distance + step] = PackedInt32Array()
					waiting[distance + step].append(v)
		distance += 1
	var path := PackedInt32Array()
	var at := end
	while at >= 0:
		path.append(at)
		at = from[at]
	path.reverse()
	return path


## The closed stretches of a way, as [first, last] places along it: each reaches out on to open ground, and further
## while the climb between its ends is too steep for its length; those that meet are one.
static func stretches(path: PackedInt32Array, open: PackedByteArray, heights: PackedFloat32Array,
		metres: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var last := path.size() - 1
	var done := 0
	while done <= last:
		if open[path[done]] != 0:
			done += 1
			continue
		var a := done
		var b := done
		while b < last and open[path[b + 1]] == 0:
			b += 1
		a = maxi(a - 2, 0)
		b = mini(b + 2, last)
		while true:
			if not out.is_empty() and a <= out[-1].y + 1:
				a = out[-1].x
				b = maxi(b, out[-1].y)
				out.pop_back()
			if (a == 0 and b == last) or absf(heights[b] - heights[a]) <= ((b - a) * metres - LEVEL * 2.0) * SLOPE:
				break
			a = maxi(a - 1, 0)
			b = mini(b + 1, last)
		out.append(Vector2i(a, b))
		done = b + 1
	return out


## Lays a strip through `points` (samples), climbing evenly from `low` to `high` between its level ends, on the ground `raw` of n x n samples.
## What is paved is also kept by itself (its height, and how much of the ground it is), to be put back over whatever
## shapes the ground afterwards. Returns [raw, heights, shares, the samples that changed].
static func lay(raw: PackedFloat32Array, paved: PackedFloat32Array, share: PackedFloat32Array, n: int,
		points: PackedVector2Array, low: float, high: float) -> Array:
	var reach := HALF + BLEND
	var box := Rect2(points[0], Vector2.ZERO)
	var length := 0.0
	for k in range(1, points.size()):
		box = box.expand(points[k])
		length += points[k - 1].distance_to(points[k])
	box = box.grow(reach)
	var x0 := clampi(floori(box.position.x), 0, n - 1)
	var z0 := clampi(floori(box.position.y), 0, n - 1)
	var wide := clampi(ceili(box.end.x), 0, n - 1) - x0 + 1
	var deep := clampi(ceili(box.end.y), 0, n - 1) - z0 + 1
	var nearest := PackedFloat32Array()
	nearest.resize(wide * deep)
	nearest.fill(reach)
	var sum := PackedFloat32Array()
	sum.resize(wide * deep)
	var weights := PackedFloat32Array()
	weights.resize(wide * deep)
	# Points every 2 metres, with a level run past each end so that the ends keep their own heights.
	var dots: Array[Vector3] = []
	var on := PackedByteArray()
	var first := (points[1] - points[0]).normalized()
	var last := (points[-1] - points[-2]).normalized()
	for k in range(int(ROUND / 2.0), 0, -1):
		var p := points[0] - first * (k * 2.0)
		dots.append(Vector3(p.x, p.y, low))
		on.append(0)
	var along := 0.0
	for s in points.size() - 1:
		var span := points[s].distance_to(points[s + 1])
		for k in ceili(span / 2.0):
			var t := k * 2.0 / span
			var p := points[s].lerp(points[s + 1], t)
			var climbed := (along + span * t - LEVEL) / maxf(length - LEVEL * 2.0, 1.0)
			dots.append(Vector3(p.x, p.y, lerpf(low, high, clampf(climbed, 0.0, 1.0))))
			on.append(1)
		along += span
	dots.append(Vector3(points[-1].x, points[-1].y, high))
	on.append(1)
	for k in range(1, int(ROUND / 2.0) + 1):
		var p := points[-1] + last * (k * 2.0)
		dots.append(Vector3(p.x, p.y, high))
		on.append(0)
	for d in dots.size():
		var dot := dots[d]
		for j in range(maxi(floori(dot.y - ROUND), z0), mini(ceili(dot.y + ROUND), z0 + deep - 1) + 1):
			for i in range(maxi(floori(dot.x - ROUND), x0), mini(ceili(dot.x + ROUND), x0 + wide - 1) + 1):
				var far := (i - dot.x) * (i - dot.x) + (j - dot.y) * (j - dot.y)
				if far >= ROUND * ROUND:
					continue
				var k := (j - z0) * wide + i - x0
				if on[d] != 0:
					nearest[k] = minf(nearest[k], sqrt(far))
				var w := 1.0 - far / (ROUND * ROUND)
				w *= w * w
				sum[k] += w * dot.z
				weights[k] += w
	for k in wide * deep:
		if weights[k] <= 0.0 or nearest[k] >= reach:
			continue
		var at := (z0 + k / wide) * n + x0 + k % wide
		var w := 1.0 - LevelNoise.smooth(HALF, reach, nearest[k])
		var h := sum[k] / weights[k]
		raw[at] = lerpf(raw[at], h, w)
		paved[at] = lerpf(paved[at], h, w) if share[at] > 0.0 else h
		share[at] = maxf(share[at], w)
	return [raw, paved, share, Rect2i(x0, z0, wide, deep)]
