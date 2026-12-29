extends RefCounted
## Levels the Barren Fields' ground under what stands (barren_fields_plan.gd gathers the spots as "pads": a rect, the
## height it is to have or NAN, how far its bank runs, and whether it keeps the ground's tones).

## Between two levelled spots the ground climbs no more than this, metres a metre; and no bank round one is longer.
const PAD_SLOPE := 0.4
const PAD_BANK := 16.0
## Where two of them could not agree, the land between is let down until no metre of it climbs more than this.
const STEEPEST := 0.9


## Level ground under what stands: the heights of the spots are agreed first, then the land is laid to all of them
## at once. Levelled one after another, each cut a wall into its neighbour.
static func level(layout: LevelGenerator.Layout, pads: Array[Dictionary], tones: PackedFloat32Array) -> PackedFloat32Array:
	var n := layout.samples()
	var outer := layout.outer_half()
	_agree_pads(layout, pads)
	var weights := PackedFloat32Array()
	var sums := PackedFloat32Array()
	var cover := PackedFloat32Array()
	var quiet := PackedFloat32Array()
	weights.resize(n * n)
	sums.resize(n * n)
	cover.resize(n * n)
	quiet.resize(n * n)
	quiet.fill(1.0)
	var pinned := PackedByteArray()
	pinned.resize(n * n)
	var touched := PackedInt32Array()
	for pad in pads:
		var r: Rect2 = pad.rect
		var y: float = pad.y
		# A bank long enough for the height it has to make up.
		var off := 0.0
		for u: Vector2 in [Vector2.ZERO, Vector2(0.5, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.5), Vector2.ONE,
				Vector2(0.5, 1.0), Vector2(0.0, 1.0), Vector2(0.0, 0.5)]:
			off = maxf(off, absf(_land_at(layout, r.position + r.size * u) - y))
		var blend := maxf(float(pad.blend), minf(off / PAD_SLOPE * 1.5, PAD_BANK))
		var grown := r.grow(blend)
		for j in range(maxi(ceili(grown.position.y + outer), 0), mini(floori(grown.end.y + outer), n - 1) + 1):
			var z := j - outer
			var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
			if dz >= blend:
				continue
			var reach := sqrt(blend * blend - dz * dz)
			for i in range(maxi(ceili(r.position.x - reach + outer), 0), mini(floori(r.end.x + reach + outer), n - 1) + 1):
				var x := i - outer
				var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
				var d := sqrt(dx * dx + dz * dz)
				if d >= blend:
					continue
				var t := d / blend
				var a := 1.0 - t * t * (3.0 - 2.0 * t)
				var w := a / maxf(d, 0.001)
				var k := j * n + i
				if weights[k] == 0.0:
					touched.append(k)
				if d == 0.0 and not pad.tones:
					pinned[k] = 1
				weights[k] += w
				sums[k] += w * y
				cover[k] = maxf(cover[k], a)
				if not pad.tones:
					quiet[k] = minf(quiet[k], 1.0 - a)
	for k in touched:
		if weights[k] > 0.0:
			layout.terrain[k] = lerpf(layout.terrain[k], sums[k] / weights[k], cover[k])
			tones[k] *= quiet[k]
	_ease_steps(layout, touched, cover, pinned)
	return tones


## Every spot starts at the height of the land under its middle (the landing's ground is given), then pairs that
## ask for more than PAD_SLOPE between them are drawn together, the smaller giving way the more, until none does (what
## little is left after the last turn, _ease_steps takes).
static func _agree_pads(layout: LevelGenerator.Layout, pads: Array[Dictionary]) -> void:
	var high := PackedFloat32Array()
	var give := PackedFloat32Array()
	for pad in pads:
		var r: Rect2 = pad.rect
		var given: bool = not is_nan(pad.y)
		high.append(float(pad.y) if given else _land_at(layout, r.get_center()))
		give.append(0.0 if given else 1.0 / pow(maxf(r.get_area(), 1.0), 0.25))
	var ties := PackedInt32Array()
	var room := PackedFloat32Array()
	for a in pads.size():
		var r: Rect2 = pads[a].rect
		for b in a:
			var q: Rect2 = pads[b].rect
			var gx := maxf(maxf(q.position.x - r.end.x, r.position.x - q.end.x), 0.0)
			var gz := maxf(maxf(q.position.y - r.end.y, r.position.y - q.end.y), 0.0)
			var gap := sqrt(gx * gx + gz * gz)
			if gap < PAD_BANK * 2.0 and give[a] + give[b] > 0.0:
				ties.append(a)
				ties.append(b)
				room.append(PAD_SLOPE * gap)
	for turn in 120:
		var moved := false
		for k in room.size():
			var a := ties[k * 2]
			var b := ties[k * 2 + 1]
			var d := high[b] - high[a]
			var over := absf(d) - room[k]
			if over <= 0.05:
				continue
			moved = true
			var move := 1.6 * over * signf(d) / (give[a] + give[b])  # past the mark: it settles sooner
			high[a] += move * give[a]
			high[b] -= move * give[b]
		if not moved:
			break
	for k in pads.size():
		pads[k].y = high[k]


## Lets down the steps left in the levelled land, sharing each between its two sides; the landing and the boss's
## site (`pinned`) do not give way, nor does land no spot has touched.
static func _ease_steps(layout: LevelGenerator.Layout, touched: PackedInt32Array, cover: PackedFloat32Array,
		pinned: PackedByteArray) -> void:
	var n := layout.samples()
	# Only where a step is: looking at every neighbour of every touched sample took longer than the levelling.
	var queue := PackedInt32Array()
	var land := layout.terrain
	for k in touched:
		if k < n * n - n:
			var y := land[k]
			if absf(land[k + 1] - y) > STEEPEST or absf(land[k + n] - y) > STEEPEST:
				queue.append(k)
	var head := 0
	while head < queue.size() and head < n * n * 8:
		var k := queue[head]
		head += 1
		if k < n or k >= n * n - n or k % n == 0 or k % n == n - 1:
			continue
		for o: int in [k - 1, k + 1, k - n, k + n]:
			var d := layout.terrain[o] - layout.terrain[k]
			var over := absf(d) - STEEPEST
			if over <= 0.02:
				continue
			var here := 1.0 if cover[k] > 0.0 and not pinned[k] else 0.0
			var there := 1.0 if cover[o] > 0.0 and not pinned[o] else 0.0
			if here + there == 0.0:
				continue
			var move := over * signf(d) / (here + there)
			layout.terrain[k] += move * here
			layout.terrain[o] -= move * there
			queue.append(k)
			queue.append(o)


## The height of the land at a spot, as it lies when called.
static func _land_at(layout: LevelGenerator.Layout, p: Vector2) -> float:
	var n := layout.samples()
	var outer := layout.outer_half()
	return layout.terrain[clampi(roundi(p.y + outer), 0, n - 1) * n + clampi(roundi(p.x + outer), 0, n - 1)]
