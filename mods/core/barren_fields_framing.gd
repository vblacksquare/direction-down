extends RefCounted
## The middle distance of the Barren Fields (barren_fields_plan.gd): between the landing and each of the four far
## things lies a shape of land of its own that frames it, and the furrows there run towards it. To the north a sunken
## lane between two banks, to the east two terrace edges, to the south a windbreak on a bank with a low field edge
## across from it, to the west two long swells with a notch in their crests.
##
## A side's `aim` is the middle of the far thing that stands on it, metres. `d` is how far a spot is from the landing
## towards it, `s` how far off that line to the side.
##
## Pure, and only + - * / and sqrt: the server and every client make the same ground.

enum { NORTH, EAST, SOUTH, WEST }

## Where the shapes begin, metres from the landing, and how far short of the far thing they end.
const FROM := 20.0
const SHORT := 26.0
## Nothing tall or wide is built this close to a line to a far thing: at the yard, and beyond it.
const SIGHT_NEAR := 9.0
const SIGHT_FAR := 21.0
## The row of the windbreak: this far off the line to the south, one tree-pair every so many metres.
const ROW_OFF := 15.0
const ROW_STEP := 10.5
## Each shape lies within this of its line (by side); the lane widens towards the landing, see `_lane`.
const EDGE: Array[float] = [20.0, 60.0, 24.0, 68.0]
const TERRACE_LIPS: Array[float] = [28.0, 46.0, 66.0]
## Where, half width, height.
const SWELLS: Array[Vector3] = [Vector3(48.0, 17.0, 5.0), Vector3(90.0, 22.0, 7.0)]
## A side is flat when less than one sample in so many of its middle distance stands this high; it then gets a low
## bank across it, this far from the landing, this wide either way and this high.
const FLAT_HIGH := 1.5
const FLAT_ONE_IN := 12
const BANK := Vector3(28.0, 8.0, 3.0)


static func _ease(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## How far `p` is from the line to `aim`, and how far along it: [d, s].
static func _along(p: Vector2, aim: Vector2) -> Vector2:
	var u := aim.normalized()
	return Vector2(p.dot(u), p.dot(Vector2(-u.y, u.x)))


## Is `p` where only low things may lie: between the landing and a far thing, near the line.
static func in_sight(p: Vector2, aims: Array[Vector2]) -> bool:
	for aim in aims:
		if aim == Vector2.ZERO:
			continue
		var at := _along(p, aim)
		if at.x > 12.0 and at.x < aim.length() - 14.0 and absf(at.y) < (SIGHT_NEAR if at.x < 42.0 else SIGHT_FAR):
			return true
	return false


## The distance of `p` from the nearest line to a far thing.
static func off_sight(p: Vector2, aims: Array[Vector2]) -> float:
	var best := INF
	for aim in aims:
		if aim != Vector2.ZERO:
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, aim).distance_to(p))
	return best


## The spots of the windbreak's trees, from the landing outwards.
static func row(aim: Vector2) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if aim == Vector2.ZERO:
		return spots
	var u := aim.normalized()
	var v := Vector2(-u.y, u.x)
	var d := FROM + 8.0
	while d < aim.length() - SHORT:
		spots.append(u * d + v * ROW_OFF)
		d += ROW_STEP
	return spots


## The four shapes of land, added to a grid of `m` by `m` points `step` metres apart over the whole map (heights and
## tones). They are broad: the coarse grid the swells are made on holds them, at a twentieth of the cost of metres.
static func raise(high: PackedFloat32Array, tone: PackedFloat32Array, m: int, step: int, outer: float,
		aims: Array[Vector2], seed: int) -> void:
	for side in aims.size():
		var aim := aims[side]
		if aim == Vector2.ZERO:
			continue
		var far := aim.length()
		var u := aim / far
		var v := Vector2(-u.y, u.x)
		var half := EDGE[side]
		if side == NORTH:
			half += maxf(far - SHORT - FROM, 0.0) * 0.12
		var box := Rect2(u * FROM - v * half, Vector2.ZERO)
		for corner: Vector2 in [u * FROM + v * half, u * (far + 24.0) - v * half, u * (far + 24.0) + v * half]:
			box = box.expand(corner)
		for j in range(maxi(int((box.position.y + outer) / step), 0), mini(int((box.end.y + outer) / step) + 2, m)):
			var z := j * step - outer
			for i in range(maxi(int((box.position.x + outer) / step), 0), mini(int((box.end.x + outer) / step) + 2, m)):
				var x := i * step - outer
				var d := x * u.x + z * u.y
				var s := x * v.x + z * v.y
				if d <= FROM or d >= far + 24.0 or absf(s) >= half:
					continue
				var add := Vector2.ZERO  # (height, tone)
				match side:
					NORTH:
						add = _lane(d, s, far, seed)
					EAST:
						add = _terraces(d, s, far, seed)
					SOUTH:
						add = _bank(d, s, far, seed)
					WEST:
						add = _swells(d, s, seed)
				var k := j * m + i
				high[k] += add.x
				tone[k] = clampf(tone[k] + add.y, -1.0, 1.0)


## A farmstead's level ground can take a whole side's swells with it. Such a side gets a bank between the floor and
## the yard's houses, with a way through on the line to its far thing. Called on the levelled land; it goes round
## whatever stands there.
static func banks(layout: LevelGenerator.Layout, tones: PackedFloat32Array, aims: Array[Vector2]) -> void:
	var n := layout.samples()
	var outer := layout.outer_half()
	var stands: Array[Rect2] = []
	for pl: Dictionary in layout.placements:
		var c := Vector2(pl.center.x, pl.center.z)
		if pl.kind == "piece" and absf(c.x) < 80.0 and absf(c.y) < 80.0:
			var size := Vector2(pl.size) * LevelPieceDef.BLOCK
			# The threshing floor is under the landing itself: nothing to go round.
			if c.length() > 1.0:
				stands.append(Rect2(c - size * 0.5, size))
	for aim in aims:
		if aim == Vector2.ZERO or not _flat(layout, aim):
			continue
		var u := aim.normalized()
		var v := Vector2(-u.y, u.x)
		var box := Rect2(u * (BANK.x - BANK.y) - v * 22.0, Vector2.ZERO)
		for corner: Vector2 in [u * (BANK.x - BANK.y) + v * 22.0, u * (BANK.x + BANK.y) - v * 22.0,
				u * (BANK.x + BANK.y) + v * 22.0]:
			box = box.expand(corner)
		for j in range(maxi(int(box.position.y + outer), 0), mini(int(box.end.y + outer) + 2, n)):
			for i in range(maxi(int(box.position.x + outer), 0), mini(int(box.end.x + outer) + 2, n)):
				var p := Vector2(i - outer, j - outer)
				var d := p.dot(u)
				var s := p.dot(v)
				var across := (d - BANK.x) / BANK.y
				if absf(across) >= 1.0 or absf(s) >= 22.0:
					continue
				var free := 1.0
				for r in stands:
					var off := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0),
							maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()
					free = minf(free, _ease((off - 1.0) / 4.0))
				var w := _ease((22.0 - absf(s)) / 8.0) * (1.0 - 0.85 * _ease(1.0 - absf(s) / 7.0)) * free
				if w <= 0.0:
					continue
				var h := _ease(1.0 - absf(across)) * w
				var k := j * n + i
				layout.terrain[k] += BANK.z * h
				# Dark on the face towards the landing, pale along the crest.
				tones[k] = clampf(tones[k] + 0.6 * _ease(1.0 - absf(across) * 2.8) * w
						- (0.5 * h * (1.0 - h) * 4.0 if across < 0.0 else 0.0), -1.0, 1.0)


static func _flat(layout: LevelGenerator.Layout, aim: Vector2) -> bool:
	var u := aim.normalized()
	var v := Vector2(-u.y, u.x)
	var high := 0
	var all := 0
	for i in range(10, 36):
		var d := i * 2.0
		for k in range(-10, 11):
			var p := u * d + v * (d * 0.0577 * k)
			all += 1
			if layout.terrain_at(p.x, p.y) >= FLAT_HIGH:
				high += 1
	return high * FLAT_ONE_IN < all


## 1 along the shape, falling to 0 at its two ends.
static func _ends(d: float, far: float) -> float:
	return _ease((d - FROM) / 24.0) * _ease((far - SHORT + 10.0 - d) / 24.0)


static func _lane(d: float, s: float, far: float, seed: int) -> Vector2:
	var ends := _ends(d, far)
	# The banks close in on the far thing: from the landing their flanks are seen, not their ends.
	var apart := 10.0 + maxf(far - SHORT - d, 0.0) * 0.12
	if ends <= 0.0 or absf(s) >= apart + 10.0:
		return Vector2.ZERO
	var rise := 0.75 + 0.5 * LevelNoise.value(d * 0.05, signf(s) * 3.0, seed + 71)
	var off := absf(absf(s) - apart)
	var bank := _ease(1.0 - off / 10.0) * ends
	var floor_ := _ease(1.0 - absf(s) / 6.0) * ends
	var crest := _ease(1.0 - off / 3.5) * ends
	return Vector2(5.0 * rise * bank - 0.5 * floor_, 0.6 * crest + 0.55 * floor_ - 0.3 * (bank - crest))


static func _terraces(d: float, s: float, far: float, seed: int) -> Vector2:
	var wide := _ease((60.0 - absf(s)) / 18.0)
	if wide <= 0.0:
		return Vector2.ZERO
	# The edges bend away to the sides and are eaten ragged; on the line they are all but worn away: a way up.
	var bent := d - absf(s) * 0.16 - (LevelNoise.value(s * 0.05, 7.0, seed + 73) - 0.5) * 7.0
	var mid := _ease(1.0 - (absf(s) - 3.0) / 11.0)
	var run := 3.0 + 7.0 * mid
	var keep := _ease((far - 24.0 - d) / 30.0) * wide
	var out := Vector2.ZERO
	for lip: float in TERRACE_LIPS:
		var t := (bent - lip) / run + 0.5
		var face := _ease(t)
		out.x += 2.1 * face * keep * (1.0 - 0.8 * mid)
		if t > 0.0 and t < 1.0:
			out.y -= 0.6 * face * (1.0 - face) * 4.0 * keep
		elif t >= 1.0:
			out.y += 0.75 * _ease(1.0 - (bent - lip - run * 0.5) / 3.0) * keep
	return out


static func _bank(d: float, s: float, far: float, seed: int) -> Vector2:
	var ends := _ends(d, far)
	if ends <= 0.0:
		return Vector2.ZERO
	var bank := _ease(1.0 - absf(s - ROW_OFF) / 9.0) * ends
	var edge := _ease(1.0 - absf(s + 18.0) / 6.0) * ends
	var rise := 0.85 + 0.3 * LevelNoise.value(d * 0.06, 11.0, seed + 75)
	return Vector2(4.8 * rise * bank + 3.0 * edge, 0.5 * bank * bank - 0.3 * bank * (1.0 - bank) * 4.0 + 0.65 * edge * edge
		- 0.5 * edge * (1.0 - edge) * 4.0)


static func _swells(d: float, s: float, seed: int) -> Vector2:
	var wide := _ease((68.0 - absf(s)) / 20.0)
	if wide <= 0.0:
		return Vector2.ZERO
	var bent := d + (LevelNoise.value(s * 0.034, 13.0, seed + 77) - 0.5) * 14.0
	var notch := 1.0 - 0.7 * _ease(1.0 - absf(s) / 18.0)
	var out := Vector2.ZERO
	for swell in SWELLS:
		var at := (bent - swell.x) / swell.y
		var h := _ease(1.0 - absf(at))
		out.x += swell.z * h * wide * notch
		# Dark on the face towards the landing, pale along the crest.
		out.y += (0.75 * _ease(1.0 - absf(at) * 2.8) - (0.45 * h * (1.0 - h) * 4.0 if at < 0.0 else 0.0)) * wide
	return out


## The furrows before each far thing: they run towards it, wider apart near the landing. `land` is the ground before a
## plough touched it.
static func comb(layout: LevelGenerator.Layout, tones: PackedFloat32Array, land: PackedFloat32Array,
		aims: Array[Vector2]) -> PackedFloat32Array:
	var n := layout.samples()
	var outer := layout.outer_half()
	for aim in aims:
		if aim == Vector2.ZERO:
			continue
		var far := aim.length()
		var u := aim / far
		var v := Vector2(-u.y, u.x)
		var box := Rect2(u * 22.0, Vector2.ZERO).expand(u * far).grow(40.0)
		for j in range(maxi(int(box.position.y + outer), 0), mini(int(box.end.y + outer) + 1, n)):
			var z := j - outer
			for i in range(maxi(int(box.position.x + outer), 0), mini(int(box.end.x + outer) + 1, n)):
				var x := i - outer
				var d := x * u.x + z * u.y
				if d <= 22.0 or d >= far - 16.0:
					continue
				var s := x * v.x + z * v.y
				var half := 10.0 + d * 0.22
				var w := _ease((half - absf(s)) / 6.0) * _ease((d - 22.0) / 8.0) * _ease((far - 16.0 - d) / 16.0)
				if w <= 0.0:
					continue
				var k := j * n + i
				# By s over what is left of the way: every furrow ends at the far thing.
				var t := s / (far - d) * 17.0 + 0.5
				t -= floorf(t)
				var wave := 1.0 - absf(2.0 * t - 1.0)
				wave = wave * wave * (3.0 - 2.0 * wave) - 0.5
				layout.terrain[k] = lerpf(layout.terrain[k], land[k] + wave * 0.34, w)
				tones[k] = lerpf(tones[k], clampf(wave * 1.3 + 0.3, -1.0, 1.0), w)
	return tones
