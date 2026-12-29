extends RefCounted
## The plan of the Great Roots (PlanetDef.generator of planet_great_roots.gd): clearings joined by winding lanes, and
## the roots of one tree round them. A root is a curve with a radius at every point; where it meets a lane or a clearing
## it rises and arches over, elsewhere it lies half buried and is a wall or, from its thin end, a ridge to walk up. The
## same curves shape the ground here and are drawn by roots_view.gd, so what is seen is what is walked into. In the
## heart of it all stands the mother root with a hollow at its foot, shut by living wood (roots_heart.gd), and three
## knots that open it, each found by following a thick vein in the ground.
##
## Pure: the server and every client run it with the same result (one seeded RandomNumberGenerator, fixed order,
## LevelNoise). The plan is kept on the layout (set_meta META) for whoever needs more than the layout says.

const RootsLand := preload("roots_land.gd")

const META := "great_roots"
const SALT := 0x524F4F54
const MAP_BLOCKS := 41
const RING_BLOCKS := 10
const BLOCK := LevelPieceDef.BLOCK

## Half the width of a lane, metres.
const LANE_HALF := 6.5
## Round the landing no root comes nearer than this.
const SPAWN_CLEAR := 36.0
## Round the middle of the boss's site too.
const BOSS_CLEAR := 33.0
## Room under an arch, metres: enough for a hero with a double jump and the big beasts.
const ARCH := 5.8
## The middle of a buried root stands this share of its radius over the ground.
const SINK := 0.16
## The share of a root's radius the ground takes under it: less than 1, so the ground stays inside what is drawn.
const SOLID := 0.9
## Metres between two points of a root.
const STEP := 3.0
## How far one sample of ground may stand over all the samples round it, metres.
const SPIKE := 0.5
const TALL_SPIKE := 2.4
## The last metres of a root, which go into the ground even where the rest of it arches.
const TIP := 6.0
## The grid the distance to open ground is worked out on, metres.
const CELL := 2.0

## The mother root: the foot of its mound, its height, and the hollow cut into the side that faces the landing.
const HEART_RADIUS := 19.0
const HEART_HEIGHT := 21.0
## The hollow: half its width, how deep it goes from the foot of the mound, and where the door stands (from the middle
## of the mound). The jambs are the walls beside it.
const HOLLOW_HALF := 4.6
const HOLLOW_DEPTH := 13.0
const DOOR_AT := HEART_RADIUS - 1.0
const DOOR_HEIGHT := 6.6
const JAMB := 4.0
const JAMB_HEIGHT := 10.0

const KNOTS := 3
## The highest step a hero climbs between two points of the ground 2 m apart.
const POCKET_STEP := 1.4


## PlanetDef.generator.
static func generate(run_seed: int, pieces: Array[LevelPieceDef], _rules: Dictionary) -> LevelGenerator.Layout:
	var plan := make(run_seed, pieces)
	var layout := LevelGenerator.blank(MAP_BLOCKS, RING_BLOCKS)
	var target: Vector2 = plan.target
	layout.target_rect = Rect2(target - Vector2.ONE * 15.0, Vector2.ONE * 30.0)
	layout.target_cell = Vector2i(((layout.target_rect.position + Vector2.ONE * layout.outer_half()) / BLOCK).round())
	_ground(layout, plan)
	_pieces(layout, plan, pieces)
	_free_props(layout)
	_roofs(layout, plan)
	layout.set_meta(META, plan)
	layout.set_meta(Level.HIGH_ON_MODELS, true)  # ragged wood set down anywhere: chests on height go by the model
	return layout


## The plan of `run_seed`, without the level: {"seed", "target", "heart", "facing" (from the heart to its door),
## "door", "knots", "clearings" ([Vector2, radius]), "lanes" (PackedVector2Array), "features" (RootsLand.choose),
## "trench" (the sunken way), "floor" (RootsLand.floor_grid), "roots" ({"pts", "y" (of the middle over the ground),
## "r", "pillar"}), "veins" ({"pts", "w0", "w1", "glow"}), "light" (Vector2: where the sun comes down on the way from
## the landing to the mother root), "groves" ([Vector2, radius]: shaded), "dead" ([Vector2, radius]: the dead grove),
## "shafts" (Vector2)}.
static func make(run_seed: int, pieces: Array = []) -> Dictionary:
	var p := _Plan.new()
	p.seed = run_seed
	p.rng.seed = run_seed ^ SALT
	p.pieces = pieces
	p.run()
	_floor(p.out)
	return p.out


## The height of the forest floor without roots at (x, z): the swells, the sunken way and the shapes of land.
static func floor_at(plan: Dictionary, x: float, z: float) -> float:
	var grid: PackedFloat32Array = plan.get("floor", PackedFloat32Array())
	if grid.is_empty():
		return swell_at(plan, x, z)
	var half := (MAP_BLOCKS + 2 * RING_BLOCKS) * BLOCK * 0.5
	var n := int(half * 2.0) + 1
	var fx := clampf(x + half, 0.0, n - 1.001)
	var fz := clampf(z + half, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var a := j * n + i
	fx -= i
	fz -= j
	return lerpf(lerpf(grid[a], grid[a + 1], fx), lerpf(grid[a + n], grid[a + n + 1], fx), fz)


## The gentle swells of the floor before anything stands on it, flat round the landing, the boss's site and the mother
## root.
static func swell_at(plan: Dictionary, x: float, z: float) -> float:
	var run_seed: int = plan.seed
	var h := (LevelNoise.fbm(x, z, 74.0, 2, run_seed + 5) - 0.5) * 8.0 \
		+ (LevelNoise.fbm(x, z, 23.0, 1, run_seed + 9) - 0.5) * 1.1
	var at := Vector2(x, z)
	h *= LevelNoise.smooth(24.0, 52.0, at.length())
	h *= LevelNoise.smooth(24.0, 46.0, at.distance_to(plan.target))
	var heart: Vector2 = plan.heart
	var near := 1.0 - LevelNoise.smooth(HEART_RADIUS + 6.0, HEART_RADIUS + 26.0, at.distance_to(heart))
	return lerpf(h, float(plan.heart_floor), near)


## The floor, once everything that shapes it is known.
static func _floor(out: Dictionary) -> void:
	var half := (MAP_BLOCKS + 2 * RING_BLOCKS) * BLOCK * 0.5
	var n := int(half * 2.0) + 1
	# The swells on a grid of 4 m, straight in between: a sixteenth of the noise to work out.
	var cn := (n - 1) / 4 + 2
	var coarse := PackedFloat32Array()
	coarse.resize(cn * cn)
	for j in cn:
		for i in cn:
			coarse[j * cn + i] = swell_at(out, i * 4.0 - half, j * 4.0 - half)
	var swells := PackedFloat32Array()
	swells.resize(n * n)
	for j in n:
		var cj := j / 4
		var fj := 0.25 * (j % 4)
		var left := 0.0
		var right := 0.0
		for i in n:
			var ci := i / 4
			if i % 4 == 0:
				var a := cj * cn + ci
				left = lerpf(coarse[a], coarse[a + cn], fj)
				right = lerpf(coarse[a + 1], coarse[a + cn + 1], fj)
			swells[j * n + i] = lerpf(left, right, 0.25 * (i % 4))
	out.trench = RootsLand.trench(out, out.features)
	out.floor = RootsLand.floor_grid(n, swells, out.trench, out.features)


# --- The ground ---------------------------------------------------------------------------------------------

## The floor, the roots' backs, the pillars and the mother root into the height grid; where the roots stand high,
## nothing of the run is put down (Layout.barred).
static func _ground(layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var floor_h: PackedFloat32Array = plan.floor
	layout.terrain = floor_h.duplicate()
	for root: Dictionary in plan.roots:
		_stamp_root(layout, floor_h, root)
	_blunt_spikes(layout, floor_h)
	_stamp_heart(layout, floor_h, plan)
	var barred := PackedByteArray()
	barred.resize(n * n)
	var high := 0.0
	var low := 0.0
	for k in n * n:
		var h := layout.terrain[k]
		if h - floor_h[k] > 0.9:
			barred[k] = 1
		high = maxf(high, h)
		low = minf(low, h)
	# After what is barred is known: the filled hollows are ground like any other.
	_open_pockets(layout)
	_bar_disc(layout, barred, plan.door, 9.0)
	# Nothing of the run inside the hollow either.
	_bar_disc(layout, barred, (plan.door as Vector2) - (plan.facing as Vector2) * HOLLOW_DEPTH * 0.5, 9.0)
	for knot: Vector2 in plan.knots:
		_bar_disc(layout, barred, knot, 4.0)
	# The water of the pools and of the ancients' wells, inside the rim of the piece.
	for f: Dictionary in plan.features:
		var piece: LevelPieceDef = f.piece
		if not piece.has_water():
			continue
		var at: Vector2 = f.at
		var size: Vector2 = f.half
		for j in range(maxi(int(at.y - size.y + half) + 2, 0), mini(int(at.y + size.y + half) - 2, n - 1) + 1):
			for i in range(maxi(int(at.x - size.x + half) + 2, 0), mini(int(at.x + size.x + half) - 2, n - 1) + 1):
				layout.water[j * n + i] = f.base + piece.water_level
	layout.barred = barred
	layout.highest = high
	layout.lowest = low
	layout.tones = _tones(layout, plan)


## Where roots close round a hollow of the ground nobody could climb out of, the earth has gathered in it. Worked out on a
## grid of 2 m: what cannot come home to the landing, stepping up no higher than a jump, is filled to under its lowest rim.
static func _open_pockets(layout: LevelGenerator.Layout) -> void:
	var n := layout.samples()
	var half := int(layout.map_half())
	var from := int(layout.outer_half()) - half
	var side := half + 1
	var h := PackedFloat32Array()
	h.resize(side * side)
	for j in side:
		var row := (from + j * 2) * n + from
		for i in side:
			h[j * side + i] = layout.terrain[row + i * 2]
	var home := PackedByteArray()
	home.resize(side * side)
	var queue := PackedInt32Array()
	queue.resize(side * side)
	var start := (side / 2) * side + side / 2
	queue[0] = start
	home[start] = 1
	var end := 1
	var at := 0
	var around := PackedInt32Array([-1, 1, -side, side])
	while at < end:
		var k := queue[at]
		at += 1
		var i := k % side
		var top := h[k] - POCKET_STEP
		for way in 4:
			var m := k + around[way]
			if m < 0 or m >= side * side or home[m] == 1 or (way == 0 and i == 0) or (way == 1 and i == side - 1):
				continue
			if h[m] >= top:
				home[m] = 1
				queue[end] = m
				end += 1
	if end == side * side:
		return
	for k in side * side:
		if home[k] == 1:
			continue
		var pocket: Array[int] = [k]
		home[k] = 1
		var rim := INF
		var next := 0
		while next < pocket.size():
			var c := pocket[next]
			next += 1
			for way in 4:
				var m := c + around[way]
				if m < 0 or m >= side * side or (way == 0 and c % side == 0) or (way == 1 and c % side == side - 1):
					continue
				if home[m] == 0:
					home[m] = 1
					pocket.append(m)
				elif h[m] - h[c] > POCKET_STEP:
					rim = minf(rim, h[m])
		if rim == INF:
			continue
		var full := rim - POCKET_STEP * 0.7
		for c in pocket:
			var x := from + (c % side) * 2
			var z := from + (c / side) * 2
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var s := (z + dz) * n + x + dx
					layout.terrain[s] = maxf(layout.terrain[s], full)


## The top of a prop is above whatever root runs under it: a chest may stand there.
static func _free_props(layout: LevelGenerator.Layout) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for box: Array in layout.boxes:
		if box.size() > 6 and not box[6]:
			continue
		# A strip one metre wide is only the outline of wood (root_blocks.py, cover): nothing to stand on.
		if minf(box[3], box[5]) <= 1.01:
			continue
		var at := Vector2(box[0], box[2]) + Vector2.ONE * half
		var wide := Vector2(box[3], box[5]) * 0.5 + Vector2.ONE * 0.5
		for j in range(maxi(ceili(at.y - wide.y), 0), mini(floori(at.y + wide.y), n - 1) + 1):
			for i in range(maxi(ceili(at.x - wide.x), 0), mini(floori(at.x + wide.x), n - 1) + 1):
				layout.barred[j * n + i] = 0


## Lit clearings and shaded groves by turns, and the patches of sun on the way to the mother root.
static func _tones(layout: LevelGenerator.Layout, plan: Dictionary) -> PackedFloat32Array:
	var n := layout.samples()
	var tones := PackedFloat32Array()
	tones.resize(n * n)
	for c: Array in plan.clearings:
		_tone_disc(layout, tones, c[0], float(c[1]) * 1.5, 0.16)
	for c: Array in plan.groves:
		_tone_disc(layout, tones, c[0], float(c[1]) * 1.25, -0.5)
	for at: Vector2 in plan.light:
		_tone_disc(layout, tones, at, 7.5, 0.42)
	return tones


static func _tone_disc(layout: LevelGenerator.Layout, tones: PackedFloat32Array, at: Vector2, radius: float,
		by: float) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for j in range(maxi(floori(at.y - radius + half), 0), mini(ceili(at.y + radius + half), n - 1) + 1):
		for i in range(maxi(floori(at.x - radius + half), 0), mini(ceili(at.x + radius + half), n - 1) + 1):
			var d := Vector2(i - half, j - half).distance_to(at)
			if d < radius:
				var k := j * n + i
				tones[k] = clampf(tones[k] + by * (1.0 - LevelNoise.smooth(radius * 0.35, radius, d)), -1.0, 1.0)


static func _bar_disc(layout: LevelGenerator.Layout, barred: PackedByteArray, at: Vector2, radius: float) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	for j in range(maxi(floori(at.y - radius + half), 0), mini(ceili(at.y + radius + half), n - 1) + 1):
		for i in range(maxi(floori(at.x - radius + half), 0), mini(ceili(at.x + radius + half), n - 1) + 1):
			if Vector2(i - half, j - half).distance_to(at) <= radius:
				barred[j * n + i] = 1


## A thin root that touches one sample alone makes a pointed cone of the ground: it is cut down to SPIKE over the
## samples round it.
static func _blunt_spikes(layout: LevelGenerator.Layout, floor_h: PackedFloat32Array) -> void:
	var n := layout.samples()
	var from := layout.terrain.duplicate()
	for k in range(n + 1, n * n - n - 1):
		# A low one stays: it is all that makes the thin end of a root solid.
		if from[k] - floor_h[k] <= TALL_SPIKE:
			continue
		var round_it := maxf(maxf(from[k - 1], from[k + 1]), maxf(from[k - n], from[k + n]))
		round_it = maxf(round_it, maxf(maxf(from[k - n - 1], from[k - n + 1]), maxf(from[k + n - 1], from[k + n + 1])))
		layout.terrain[k] = minf(from[k], round_it + SPIKE)


## The back of a root into the ground, wherever its belly touches it.
static func _stamp_root(layout: LevelGenerator.Layout, floor_h: PackedFloat32Array, root: Dictionary) -> void:
	var pts: PackedVector2Array = root.pts
	var ys: PackedFloat32Array = root.y
	var rs: PackedFloat32Array = root.r
	var n := layout.samples()
	var half := layout.outer_half()
	var pillar: bool = root.pillar
	for s in pts.size() - 1:
		var a := pts[s]
		var b := pts[s + 1]
		if pillar and s > 0:
			break  # a pillar goes up: only its foot is on the ground
		var ra := rs[s]
		var rb := rs[s + 1]
		if not pillar and (ys[s] - ra > 1.2 and ys[s + 1] - rb > 1.2):
			continue  # an arch: overhead
		var reach := maxf(ra, rb)
		var ab := b - a if not pillar else Vector2.ZERO
		var len2 := ab.length_squared()
		var from := Vector2(minf(a.x, b.x), minf(a.y, b.y)) if not pillar else a
		var to := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) if not pillar else a
		for j in range(maxi(floori(from.y - reach + half), 0), mini(ceili(to.y + reach + half), n - 1) + 1):
			for i in range(maxi(floori(from.x - reach + half), 0), mini(ceili(to.x + reach + half), n - 1) + 1):
				var at := Vector2(i - half, j - half)
				var t := clampf((at - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
				var d2 := at.distance_squared_to(a + ab * t)
				# The wall of a pillar slopes out by up to a metre over the 1 m samples, so it is stamped a little narrower than
				# the trunk drawn round it.
				var r := lerpf(ra, rb, t) * SOLID - (0.25 if pillar else 0.0)
				if d2 >= r * r:
					continue
				var k := j * n + i
				var top := floor_h[k] + (12.0 if pillar else lerpf(ys[s], ys[s + 1], t) + sqrt(r * r - d2))
				if pillar:
					# A wall 8 m up, higher only deep inside: the trunk is drawn round all of it.
					var deep := r * 0.4
					top = floor_h[k] + 8.0 + sqrt(maxf(deep * deep - d2, 0.0))
				elif lerpf(ys[s], ys[s + 1], t) - lerpf(ra, rb, t) > 1.2:
					continue
				layout.terrain[k] = maxf(layout.terrain[k], top)


## How high the mound of the mother root is over the floor at `at`, 0 outside it; the hollow is cut out of it and
## the jambs stand beside the hollow.
static func heart_rise(plan: Dictionary, at: Vector2) -> float:
	var heart: Vector2 = plan.heart
	var facing: Vector2 = plan.facing
	var off := at - heart
	if off.length_squared() > (HEART_RADIUS * 1.4) * (HEART_RADIUS * 1.4):
		return 0.0
	var v := off.dot(facing)
	var u := off.dot(facing.orthogonal())
	var deep := HEART_RADIUS - HOLLOW_DEPTH
	if v > deep and absf(u) < HOLLOW_HALF:
		return 0.0
	var lobes := 1.0 + 0.13 * sin(off.angle() * 5.0 + float(plan.seed % 97)) + 0.07 * sin(off.angle() * 11.0 + 1.7)
	var q := off.length() / (HEART_RADIUS * lobes)
	var rise := HEART_HEIGHT * sqrt(1.0 - q * q) if q < 1.0 else 0.0
	if v > deep and v < DOOR_AT + 1.6 and absf(u) < HOLLOW_HALF + JAMB:
		var edge := 1.0 - maxf(absf(u) - HOLLOW_HALF - JAMB * 0.5, 0.0) / (JAMB * 0.5)
		rise = maxf(rise, JAMB_HEIGHT * (0.75 + 0.25 * edge))
	return rise


static func _stamp_heart(layout: LevelGenerator.Layout, floor_h: PackedFloat32Array, plan: Dictionary) -> void:
	var n := layout.samples()
	var half := layout.outer_half()
	var heart: Vector2 = plan.heart
	var reach := HEART_RADIUS * 1.4
	var facing: Vector2 = plan.facing
	for j in range(maxi(floori(heart.y - reach + half), 0), mini(ceili(heart.y + reach + half), n - 1) + 1):
		for i in range(maxi(floori(heart.x - reach + half), 0), mini(ceili(heart.x + reach + half), n - 1) + 1):
			var at := Vector2(i - half, j - half)
			var k := j * n + i
			var off := at - heart
			var v := off.dot(facing)
			var u := off.dot(facing.orthogonal())
			# The floor of the hollow and of the ground before its door stays bare.
			if v > HEART_RADIUS - HOLLOW_DEPTH and v < HEART_RADIUS + 8.0 and absf(u) < HOLLOW_HALF:
				layout.terrain[k] = floor_h[k]
				continue
			var rise := heart_rise(plan, at)
			if rise > 0.0:
				layout.terrain[k] = maxf(layout.terrain[k], floor_h[k] + rise)


# --- Overhead -----------------------------------------------------------------------------------------------

## The arches and the roof of the hollow: solid overhead (they are drawn inside the roots of roots_view.gd).
static func _roofs(layout: LevelGenerator.Layout, plan: Dictionary) -> void:
	var wood := Color(0.11, 0.1, 0.085)
	for root: Dictionary in plan.roots:
		if root.pillar:
			continue
		var pts: PackedVector2Array = root.pts
		var ys: PackedFloat32Array = root.y
		var rs: PackedFloat32Array = root.r
		for i in pts.size():
			var r := rs[i]
			if ys[i] - r <= 1.2 or r < 0.9:
				continue
			var y := floor_at(plan, pts[i].x, pts[i].y) + ys[i]
			var bottom := y - r * 0.45
			var top := y + r * 0.45
			# Over the hollow the wood is taken out of its air (roots_view): a box left there shows as a black block.
			var off := pts[i] - (plan.door as Vector2)
			var back := -off.dot(plan.facing)
			var wide := r * 0.7
			if back > -wide and back < HOLLOW_DEPTH + wide and absf(off.dot((plan.facing as Vector2).orthogonal())) < HOLLOW_HALF + wide:
				bottom = maxf(bottom, float(plan.heart_floor) + DOOR_HEIGHT)
				if top - bottom < 0.3:
					continue
			# No wider than a cube that lies within the skin, or its corners stand out of the root in black points.
			layout.add_box(Vector3(pts[i].x, (bottom + top) * 0.5, pts[i].y), Vector3(r * 0.98, top - bottom, r * 0.98), wood, false)
	var heart: Vector2 = plan.heart
	var facing: Vector2 = plan.facing
	var floor_y := float(plan.heart_floor)
	# Over the hollow, from its back to its door: flat slices, as the hollow may lie at any angle. They are square to
	# the world, so each is wide enough to close the gaps to its neighbours however the hollow is turned.
	var from := HEART_RADIUS - HOLLOW_DEPTH + 1.0
	# Barely past the door: what draws the living wood over the hollow ends there.
	var to := DOOR_AT - 1.7
	var slices := ceili((to - from) / 2.6) + 1
	for i in slices:
		var v := lerpf(from, to, float(i) / (slices - 1))
		for u: float in [-3.2, 0.0, 3.2]:
			var at := heart + facing * v + facing.orthogonal() * u
			layout.add_box(Vector3(at.x, floor_y + DOOR_HEIGHT + 1.4, at.y), Vector3(4.2, 2.6, 4.2), wood, false)


# --- What stands about ---------------------------------------------------------------------------------------

## The pieces of the planet: the giants, scenes, pools and shapes of land where the plan has them; then, between the
## roots, by tag, so a piece of a mod with one of these tags and this planet in its `planets` takes its turn: gr_tree and
## gr_dead (in groves and alone), gr_big (2x2), gr_mid (1x1, solid), gr_deco (1x1, nothing solid: also by the lanes),
## gr_hero (round the landing and in clearings) and gr_far (3x3, beyond the border).
static func _pieces(layout: LevelGenerator.Layout, plan: Dictionary, pieces: Array[LevelPieceDef]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x50434553
	var by_tag := RootsLand.by_tag(pieces)
	var mid := layout.total / 2
	for z in range(mid - 1, mid + 2):
		for x in range(mid - 1, mid + 2):
			layout.placements.append(_flat_placement(layout, Vector2i(x, z), Vector2i.ONE, "spawn"))
	layout.placements.append(_flat_placement(layout, layout.target_cell, Vector2i(3, 3), "target"))
	for f: Dictionary in plan.features:
		_put(layout, plan, f.piece, f.at, f.rot, f.base)
	if by_tag.is_empty():
		return
	var grid := Open.new(plan.lanes, plan.clearings)
	var placed: Array = []
	var map_half := layout.map_half()
	var target: Vector2 = plan.target
	var heart: Vector2 = plan.heart
	# `over`: whether it may stand on a shape of land.
	var keep := func(at: Vector2, size: float, room: float, over: bool) -> bool:
		if at.length() < 30.0 or at.distance_to(target) < 28.0 or at.distance_to(heart) < HEART_RADIUS + 8.0 + size:
			return false
		for knot: Vector2 in plan.knots:
			if at.distance_to(knot) < 9.0 + size:
				return false
		if grid.at(at) < room:
			return false
		for f: Dictionary in plan.features:
			if (f.kind != "land" or not over) and RootsLand.to_rect(at, f) < size:
				return false
		for other: Array in placed:
			if at.distance_to(other[0]) < size + float(other[1]):
				return false
		# Not into a root (the ground under all of it is the bare floor), nor on a steep side.
		var here := floor_at(plan, at.x, at.y)
		for j in 5:
			for i in 5:
				var p := at + Vector2(i - 2, j - 2) * size * 0.5
				var under := floor_at(plan, p.x, p.y)
				if absf(layout.terrain_at(p.x, p.y) - under) > 0.6 or absf(under - here) > 0.45 + size * 0.24:
					return false
		return true
	_grow_trees(layout, plan, by_tag, keep, placed, rng)
	# [tag, how many, how large (half a side), how far from open ground (below 0: may reach into it), inside the map,
	# may stand on a shape of land]
	for kind: Array in [["gr_big", 16, 7.0, 6.0, true, false], ["gr_big", 20, 7.0, 4.0, false, false],
			["gr_mid", 150, 3.6, 2.6, true, true], ["gr_mid", 90, 3.6, 2.6, false, true],
			["gr_deco", 520, 2.4, -1.5, true, true], ["gr_deco", 160, 2.4, -1.5, false, true],
			["gr_far", 26, 12.0, 6.0, false, false]]:
		var list: Array = by_tag.get(kind[0], [])
		if list.is_empty():
			continue
		var made := 0
		var tries := 0
		var deck: Array = []
		while made < int(kind[1]) and tries < int(kind[1]) * 30:
			tries += 1
			var reach: float = map_half - 4.0 if kind[4] else layout.outer_half() - 16.0
			var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
			if not kind[4] and maxf(absf(at.x), absf(at.y)) < map_half + 6.0:
				continue
			if not keep.call(at, float(kind[2]), float(kind[3]), kind[5]):
				continue
			if deck.is_empty():
				deck = _deal(list, rng)
			_put(layout, plan, deck.pop_back(), at, rng.randi() % 4)
			placed.append([at, float(kind[2])])
			made += 1
	# Something worth a look right where the ship comes down, and in every clearing: at its edge, off the lanes' middles.
	var heroes: Array = by_tag.get("gr_hero", [])
	if heroes.is_empty():
		return
	var deck: Array = []
	var spots: Array = [[Vector2.ZERO, 24.0, 3]]
	for c: Array in plan.clearings:
		spots.append([c[0], float(c[1]) - 3.0, 1])
	for spot: Array in spots:
		var turn := rng.randf() * TAU
		for i in int(spot[2]):
			for attempt in 12:
				var at: Vector2 = spot[0] + Vector2.from_angle(turn + TAU * i / int(spot[2]) + attempt * 0.5) * float(spot[1])
				if at.distance_to(target) < 28.0 or at.distance_to(heart) < HEART_RADIUS + 12.0 \
						or placed.any(func(o: Array) -> bool: return at.distance_to(o[0]) < 4.0 + float(o[1])) \
						or plan.features.any(func(f: Dictionary) -> bool: return RootsLand.to_rect(at, f) < 4.0) \
						or absf(layout.terrain_at(at.x, at.y) - floor_at(plan, at.x, at.y)) > 0.4:
					continue
				if deck.is_empty():
					deck = _deal(heroes, rng)
				_put(layout, plan, deck.pop_back(), at, rng.randi() % 4)
				placed.append([at, 4.0])
				break


## The trees: groves of one age (young, broad, old), the dead grove, single ones between and a wood beyond the border.
static func _grow_trees(layout: LevelGenerator.Layout, plan: Dictionary, by_tag: Dictionary, keep: Callable,
		placed: Array, rng: RandomNumberGenerator) -> void:
	var live: Array = by_tag.get("gr_tree", [])
	var dead: Array = by_tag.get("gr_dead", [])
	var of := func(list: Array, small: bool, old: bool) -> Array:
		return list.filter(func(p: LevelPieceDef) -> bool: return p.tags.has("gr_small") == small and p.tags.has("gr_old") == old)
	var young: Array = of.call(live, true, false)
	var grown: Array = of.call(live, false, false)
	var old: Array = of.call(live, false, true)
	var dead_dome: Array = plan.dead
	# How much room a tree wants round its foot.
	var room := func(piece: LevelPieceDef) -> float:
		return 3.0 if piece.tags.has("gr_small") else (6.5 if piece.tags.has("gr_old") else 4.6)
	var plant := func(list: Array, at: Vector2, deck: Array) -> bool:
		if list.is_empty():
			return false
		if deck.is_empty():
			deck.append_array(_deal(list, rng))
		var piece: LevelPieceDef = deck.back()
		var size: float = room.call(piece)
		if not keep.call(at, size, size - 1.0, true):
			return false
		deck.pop_back()
		_put(layout, plan, piece, at, rng.randi() % 4)
		placed.append([at, size])
		return true
	var dead_deck: Array = []
	for attempt in 500:
		var at: Vector2 = (dead_dome[0] as Vector2) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(dead_dome[1])
		plant.call(dead, at, dead_deck)
	var kinds := [young + grown, grown, old + grown + young, grown.slice(0, 2) + young]
	for g in plan.groves.size():
		var grove: Array = plan.groves[g]
		var list: Array = kinds[g % kinds.size()]
		var deck: Array = []
		var made := 0
		for attempt in 60:
			if made >= 9:
				break
			var at: Vector2 = (grove[0] as Vector2) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(grove[1])
			if plant.call(list, at, deck):
				made += 1
	for pass_i: Array in [[90, false], [110, true]]:
		var deck: Array = []
		var made := 0
		for attempt in int(pass_i[0]) * 20:
			if made >= int(pass_i[0]):
				break
			var reach: float = layout.outer_half() - 14.0 if pass_i[1] else layout.map_half() - 4.0
			var at := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
			if pass_i[1] and maxf(absf(at.x), absf(at.y)) < layout.map_half() + 4.0:
				continue
			if at.distance_to(dead_dome[0]) < float(dead_dome[1]) + 6.0:
				continue
			if plant.call(grown + young + (old.slice(0, 1) if pass_i[1] else []), at, deck):
				made += 1


## The list repeated by weight and shuffled.
static func _deal(list: Array, rng: RandomNumberGenerator) -> Array:
	var deck: Array = []
	for piece: LevelPieceDef in list:
		for i in maxi(roundi(piece.weight), 1):
			deck.append(piece)
	for i in range(deck.size() - 1, 0, -1):
		var o := rng.randi() % (i + 1)
		var held: Variant = deck[i]
		deck[i] = deck[o]
		deck[o] = held
	return deck


static func _flat_placement(layout: LevelGenerator.Layout, cell: Vector2i, size: Vector2i, kind: String) -> Dictionary:
	var mid := layout.total * 0.5
	return {"id": "flat", "cell": cell, "rot": 0, "size": size,
		"center": Vector3((cell.x + size.x * 0.5 - mid) * BLOCK, 0.0, (cell.y + size.y * 0.5 - mid) * BLOCK),
		"kind": kind, "lift": 0.0, "props": true}


## A piece standing anywhere (its middle at `at`), lifted onto the floor (or to `base`, when the floor already has the
## piece's own ground in it); its props into the level.
static func _put(layout: LevelGenerator.Layout, plan: Dictionary, piece: LevelPieceDef, at: Vector2, rot: int,
		base: float = NAN) -> void:
	var size := Vector2i(piece.size.y, piece.size.x) if rot % 2 == 1 else piece.size
	var lift := floor_at(plan, at.x, at.y) if is_nan(base) else base
	var cell := Vector2i(((at + Vector2.ONE * layout.outer_half()) / BLOCK - Vector2(size) * 0.5).round())
	var pl := {"id": piece.id, "cell": cell, "rot": rot, "size": size, "center": Vector3(at.x, 0.0, at.y),
		"kind": "piece", "lift": lift, "props": true}
	if piece.boxes.is_empty():
		pl["overlay"] = true
	layout.placements.append(pl)
	for b: Array in piece.rotated_boxes(rot):
		if b.size() < 7 or bool(b[6]):
			layout.boxes.append([at.x + float(b[0]), lift + float(b[1]), at.y + float(b[2]), b[3], b[4], b[5]])


# --- The grid of open ground ----------------------------------------------------------------------------------

## The distance from open ground (lanes and clearings) on a grid of CELL metres: below 0 inside it, FAR far off.
class Open:
	extends RefCounted
	const FAR := 60.0
	var n := 0
	var half := 0.0
	var d := PackedFloat32Array()

	func _init(lanes: Array, clearings: Array) -> void:
		half = (MAP_BLOCKS + 2 * RING_BLOCKS) * BLOCK * 0.5
		n = int(half * 2.0 / CELL) + 1
		d.resize(n * n)
		d.fill(FAR)
		for lane: PackedVector2Array in lanes:
			for s in lane.size() - 1:
				_stamp(lane[s], lane[s + 1], LANE_HALF)
		for c: Array in clearings:
			_stamp(c[0], c[0], float(c[1]))

	func _stamp(a: Vector2, b: Vector2, wide: float) -> void:
		var reach := wide + 26.0
		var ab := b - a
		var len2 := ab.length_squared()
		var i0 := maxi(floori((minf(a.x, b.x) - reach + half) / CELL), 0)
		var i1 := mini(ceili((maxf(a.x, b.x) + reach + half) / CELL), n - 1)
		var j0 := maxi(floori((minf(a.y, b.y) - reach + half) / CELL), 0)
		var j1 := mini(ceili((maxf(a.y, b.y) + reach + half) / CELL), n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var at := Vector2(i * CELL - half, j * CELL - half)
				var t := clampf((at - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
				var k := j * n + i
				d[k] = minf(d[k], at.distance_to(a + ab * t) - wide)

	func at(point: Vector2) -> float:
		var i := clampi(roundi((point.x + half) / CELL), 0, n - 1)
		var j := clampi(roundi((point.y + half) / CELL), 0, n - 1)
		return d[j * n + i]


# --- The plan ------------------------------------------------------------------------------------------------

class _Plan:
	extends RefCounted
	var seed := 0
	var rng := RandomNumberGenerator.new()
	var out: Dictionary = {}
	## Circles no root enters: [Vector2, radius].
	var keep: Array = []
	var grid: Open
	var pieces: Array = []
	## The nodes lanes join: [Vector2, radius]; the first is the landing, then the boss's site, the door and the knots.
	var nodes: Array = []
	## Index of node -> [[other, lane index]].
	var joins: Dictionary = {}

	func run() -> void:
		out = {"seed": seed, "roots": [], "lanes": [], "veins": [], "shafts": []}
		_places()
		_lanes()
		out.clearings = nodes.duplicate()
		grid = Open.new(out.lanes, out.clearings)
		out.features = RootsLand.choose(out, grid, pieces, seed)
		# Roots go round what was built here and what holds water.
		for f: Dictionary in out.features:
			if f.kind != "land":
				var size: Vector2 = f.half
				keep.append([f.at, maxf(size.x, size.y) + (4.0 if f.kind == "giant" else 0.0)])
		_grow()
		_veins()
		_woods()

	## Where the groves are thick, where the dead one is, and where the sun comes down on the way to the mother root.
	func _woods() -> void:
		var wood := RandomNumberGenerator.new()
		wood.seed = seed ^ 0x574F4F44
		var clear := func(at: Vector2, radius: float) -> bool:
			return at.length() > 40.0 + radius * 0.6 and at.distance_to(out.target) > 36.0 + radius * 0.5 \
				and at.distance_to(out.heart) > HEART_RADIUS + 16.0 \
				and out.features.all(func(f: Dictionary) -> bool: return f.kind != "giant" or RootsLand.to_rect(at, f) > radius * 0.5)
		var dead: Array = [Vector2(120.0, 0.0), 34.0]
		for attempt in 200:
			var at := Vector2.from_angle(wood.randf() * TAU) * wood.randf_range(96.0, 150.0)
			if clear.call(at, 40.0):
				dead = [at, 40.0]
				break
		out.dead = dead
		var groves: Array = []
		for attempt in 900:
			if groves.size() >= 24:
				break
			var at := Vector2(wood.randf_range(-190.0, 190.0), wood.randf_range(-190.0, 190.0))
			var radius := wood.randf_range(15.0, 24.0)
			if grid.at(at) < 9.0 or not clear.call(at, radius) or at.distance_to(dead[0]) < float(dead[1]) + radius \
					or groves.any(func(g: Array) -> bool: return at.distance_to(g[0]) < radius + float(g[1]) + 8.0):
				continue
			groves.append([at, radius])
		out.groves = groves

	func _polar(angle: float, far: float) -> Vector2:
		return Vector2.from_angle(angle) * far

	func _places() -> void:
		var turn := rng.randf() * TAU
		var target := _polar(turn, rng.randf_range(135.0, 165.0))
		target = (target / 10.0).round() * 10.0
		out.target = target
		var heart := _polar(turn + PI + rng.randf_range(-0.55, 0.55), rng.randf_range(108.0, 132.0))
		out.heart = heart
		out.heart_floor = (LevelNoise.fbm(heart.x, heart.y, 74.0, 2, seed + 5) - 0.5) * 4.0
		var facing := (-heart).normalized()
		out.facing = facing
		out.door = heart + facing * DOOR_AT
		nodes = [[Vector2.ZERO, 27.0], [target, 26.0], [heart + facing * (HEART_RADIUS + 14.0), 15.0]]
		# The knots: round the map, far from each other and from the landing.
		var knots: Array = []
		var start := rng.randf() * TAU
		for k in KNOTS:
			var best := Vector2.ZERO
			var score := -INF
			for attempt in 40:
				var at := _polar(start + TAU * k / KNOTS + rng.randf_range(-0.7, 0.7), rng.randf_range(82.0, 172.0))
				var mine := minf(at.distance_to(target), 80.0) + minf(at.distance_to(heart), 90.0)
				for other: Vector2 in knots:
					mine += minf(at.distance_to(other), 120.0)
				mine -= maxf(maxf(absf(at.x), absf(at.y)) - 176.0, 0.0) * 6.0
				if mine > score:
					score = mine
					best = at
			knots.append(best)
			nodes.append([best, 14.0])
		out.knots = knots
		# Sudden clearings between.
		var tries := 0
		while nodes.size() < 3 + KNOTS + 11 and tries < 600:
			tries += 1
			var at := Vector2(rng.randf_range(-182.0, 182.0), rng.randf_range(-182.0, 182.0))
			var radius := rng.randf_range(9.0, 18.0)
			if at.distance_to(heart) < HEART_RADIUS + radius + 8.0:
				continue
			if nodes.any(func(o: Array) -> bool: return at.distance_to(o[0]) < radius + float(o[1]) + 22.0):
				continue
			nodes.append([at, radius])
		keep = [[Vector2.ZERO, SPAWN_CLEAR], [target, BOSS_CLEAR], [nodes[2][0], 16.0]]
		for knot: Vector2 in knots:
			keep.append([knot, 13.0])

	## The shortest tree over the nodes and a few loops over it; never through the mother root.
	func _lanes() -> void:
		var inside: Array[int] = [0]
		var left: Array = range(1, nodes.size())
		while not left.is_empty():
			var best := [INF, 0, 0]
			for a: int in inside:
				for b: int in left:
					var d := _cost(a, b)
					if d < best[0]:
						best = [d, a, b]
			_join(best[1], best[2])
			inside.append(best[2])
			left.erase(best[2])
		var extra: Array = []
		for a in nodes.size():
			for b in range(a + 1, nodes.size()):
				if not joins.get(a, []).any(func(j: Array) -> bool: return j[0] == b):
					extra.append([_cost(a, b), a, b])
		extra.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] if x[0] != y[0] else x[1] * 100 + x[2] < y[1] * 100 + y[2])
		var more := 0
		for e: Array in extra:
			if more >= 8 or float(e[0]) > 130.0:
				break
			if (joins.get(e[1], []) as Array).size() >= 4 or (joins.get(e[2], []) as Array).size() >= 4:
				continue
			_join(e[1], e[2])
			more += 1

	func _cost(a: int, b: int) -> float:
		var from: Vector2 = nodes[a][0]
		var to: Vector2 = nodes[b][0]
		var heart: Vector2 = out.heart
		var near := Geometry2D.get_closest_point_to_segment(heart, from, to).distance_to(heart)
		return from.distance_to(to) + (400.0 if near < HEART_RADIUS + 12.0 else 0.0)

	func _join(a: int, b: int) -> void:
		var from: Vector2 = nodes[a][0]
		var to: Vector2 = nodes[b][0]
		var long := from.distance_to(to)
		var side := (to - from).orthogonal().normalized()
		var steps := maxi(ceili(long / 4.0), 2)
		var sway := minf(long * 0.22, 26.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		var phase := rng.randf() * 100.0
		var lane := PackedVector2Array()
		var heart: Vector2 = out.heart
		for i in steps + 1:
			var t := float(i) / steps
			var wind := sin(t * PI) * sway * (0.55 + 0.9 * LevelNoise.value(t * long / 38.0, phase, seed + 3)) \
				+ sin(t * PI) * (LevelNoise.value(t * long / 17.0, phase + 40.0, seed + 4) - 0.5) * 9.0
			var at := from.lerp(to, t) + side * wind
			# Round the mother root, not through it.
			var away := at - heart
			if away.length() < HEART_RADIUS + 11.0 and i > 0 and i < steps:
				at = heart + away.normalized() * (HEART_RADIUS + 11.0)
			at = at.clamp(Vector2.ONE * -196.0, Vector2.ONE * 196.0)
			lane.append(at)
		var k: int = out.lanes.size()
		out.lanes.append(lane)
		joins.get_or_add(a, []).append([b, k])
		joins.get_or_add(b, []).append([a, k])

	# --- Roots ------------------------------------------------------------------------------------------------

	func _grow() -> void:
		var heart: Vector2 = out.heart
		var facing: Vector2 = out.facing
		var front := facing.angle()
		# The great roots: out of the mother root every way but the one her door looks, each making for its own side of
		# the map, so that they cross the whole of it.
		var count := 12
		var first := rng.randf() * TAU
		for k in count:
			var goal := _polar(first + TAU * (k + rng.randf_range(-0.25, 0.25)) / count, rng.randf_range(235.0, 290.0))
			var angle := front + clampf(wrapf((goal - heart).angle() - front, -PI, PI), -PI, PI)
			var off := wrapf(angle - front, -PI, PI)
			if absf(off) < 0.6:
				angle = front + (0.6 if off >= 0.0 else -0.6)
			var path := _wander(heart + _polar(angle, 7.0), angle, 520.0, 0.3, goal)
			var r0 := rng.randf_range(5.2, 7.2)
			var root := _add_root(path, r0, rng.randf_range(3.0, 4.2), 9.0, 27.0, k)
			if root.is_empty():
				continue
			# Its own branches.
			var at := rng.randi_range(8, 14)
			var pts: PackedVector2Array = root.pts
			while at < pts.size() - 6:
				var along := (pts[at + 1] - pts[at]).angle()
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				var branch := _wander(pts[at], along + side * rng.randf_range(0.7, 1.25), rng.randf_range(36.0, 84.0), 0.34)
				_add_root(branch, float(root.r[at]) * rng.randf_range(0.52, 0.7), 0.9, 3.0, 20.0, 100 + at)
				at += rng.randi_range(11, 18)
		# Roots that come in from the forest on the side the mother root is not, so that no part of the map is bare.
		for k in 5:
			var side := front + lerpf(-1.5, 1.5, k / 4.0) + rng.randf_range(-0.15, 0.15)
			var from := _polar(side, rng.randf_range(270.0, 285.0))
			var goal := heart + _polar(rng.randf() * TAU, 30.0)
			var path := _wander(from, (goal - from).angle() + rng.randf_range(-0.7, 0.7), rng.randf_range(160.0, 280.0), 0.3, goal)
			var r0 := rng.randf_range(3.8, 5.4)
			_add_root(path, r0, rng.randf_range(2.2, 3.0), 12.0, 24.0, 500 + k)
		# Walls that curl round clearings.
		for i in range(1, nodes.size()):
			if i == 2 or rng.randf() < 0.15:
				continue
			var c: Vector2 = nodes[i][0]
			var thick := rng.randf_range(2.8, 4.2)
			var far: float = float(nodes[i][1]) + thick + 4.0 if i != 1 else BOSS_CLEAR + 6.0
			var from := rng.randf() * TAU
			var sweep := rng.randf_range(3.0, 4.9)
			var arc := PackedVector2Array()
			var steps := ceili(far * sweep / STEP)
			for s in steps + 1:
				var a := from + sweep * s / steps
				var wobble := (LevelNoise.value(s * 0.31, i * 7.3, seed + 8) - 0.5) * 5.0
				arc.append(c + _polar(a, far + wobble))
			_add_root(arc, thick, 2.0, 16.0, 18.0, 200 + i, true)
		# Walls along the lanes, now on one side, now on the other.
		for k in (out.lanes as Array).size():
			var lane: PackedVector2Array = out.lanes[k]
			var turn := 1.0 if rng.randf() < 0.5 else -1.0
			for side: float in [turn, -turn]:
				if rng.randf() < (0.2 if side == turn else 0.55) or lane.size() < 14:
					continue
				var thick := rng.randf_range(2.2, 3.6)
				var from := rng.randi_range(2, lane.size() / 3)
				var to := rng.randi_range(lane.size() * 2 / 3, lane.size() - 3)
				var path := PackedVector2Array()
				for i in range(from, to + 1):
					var along := (lane[mini(i + 1, lane.size() - 1)] - lane[maxi(i - 1, 0)]).normalized()
					var off := LANE_HALF + thick + 3.4 + LevelNoise.value(i * 0.4, k * 3.3 + side, seed + 11) * 3.0
					path.append(lane[i] + along.orthogonal() * side * off)
				_add_root(_evenly(path), thick, 1.6, 15.0, 15.0, 400 + k, true)
		# And the young ones that fill the ground between.
		var tries := 0
		var made := 0
		while made < 70 and tries < 1400:
			tries += 1
			var at := Vector2(rng.randf_range(-236.0, 236.0), rng.randf_range(-236.0, 236.0))
			if grid.at(at) < 9.0 or at.distance_to(heart) < HEART_RADIUS + 14.0:
				continue
			var path := _wander(at, (at - heart).angle() + rng.randf_range(-1.1, 1.1), rng.randf_range(30.0, 78.0), 0.42)
			if not _add_root(path, rng.randf_range(2.0, 4.0), 0.8, 14.0, 18.0, 300 + made).is_empty():
				made += 1
		_pillars()

	## A path of points STEP apart from `from`, heading `angle`, `long` metres, turning as it goes and keeping off what
	## is to be kept clear.
	func _wander(from: Vector2, angle: float, long: float, turn: float,
			goal: Vector2 = Vector2.INF) -> PackedVector2Array:
		var path := PackedVector2Array([from])
		var at := from
		var heading := angle
		var phase := rng.randf() * 100.0
		var heart: Vector2 = out.heart
		var door: Vector2 = out.door
		for i in ceili(long / STEP):
			heading += (LevelNoise.value(i * 0.21, phase, seed + 6) - 0.5) * turn * 1.6 \
				+ (LevelNoise.value(i * 0.57, phase + 9.0, seed + 7) - 0.5) * turn * 0.7
			if goal != Vector2.INF and i > 4:
				heading = rotate_toward(heading, (goal - at).angle(), 0.075)
				if at.distance_to(goal) < 24.0:
					break
			for c: Array in keep:
				var away: Vector2 = at - (c[0] as Vector2)
				var near := (away.length() - float(c[1])) / 30.0
				if near < 1.0:
					heading = rotate_toward(heading, away.angle(), (1.0 - maxf(near, 0.0)) * 0.34)
			at += Vector2.from_angle(heading) * STEP
			if maxf(absf(at.x), absf(at.y)) > 292.0:
				break
			if keep.any(func(c: Array) -> bool: return at.distance_to(c[0]) < float(c[1])):
				break
			if path.size() > 8 and (at.distance_to(heart) < HEART_RADIUS + 2.0 or at.distance_to(door) < 20.0):
				break
			path.append(at)
		return path

	## The points of `way` STEP apart.
	func _evenly(way: PackedVector2Array) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		if way.is_empty():
			return out_pts
		out_pts.append(way[0])
		for i in range(1, way.size()):
			var last := out_pts[out_pts.size() - 1]
			while last.distance_to(way[i]) >= STEP:
				last = last.move_toward(way[i], STEP)
				out_pts.append(last)
		return out_pts

	## A root along `path`, `r0` thick at its start and `r1` at its far end, which thins to nothing over `tail` metres
	## (and its start over `head`): {} if too little of it is left. It rises over every lane and clearing.
	func _add_root(path: PackedVector2Array, r0: float, r1: float, head: float, tail: float, id: int,
			both: bool = false) -> Dictionary:
		var heart: Vector2 = out.heart
		var from_heart := not both and path.size() > 0 and path[0].distance_to(heart) < HEART_RADIUS
		# Cut what of it runs into what is kept clear, and ends that would hang in the air over a lane.
		var first := 0
		var last := path.size() - 1
		while first <= last and _blocked(path[first]):
			first += 1
		while last >= first and _blocked(path[last]):
			last -= 1
		var longest := Vector2i(0, -1)
		var run := first
		for i in range(first, last + 2):
			if i > last or _blocked(path[i]):
				if i - run > longest.y - longest.x + 1:
					longest = Vector2i(run, i - 1)
				run = i + 1
		first = longest.x
		last = longest.y
		while first <= last and not from_heart and grid.at(path[first]) < 3.0:
			first += 1
		while last >= first and grid.at(path[last]) < 3.0:
			last -= 1
		if last - first < 5:
			return {}
		var pts := path.slice(first, last + 1)
		var n := pts.size()
		var long := (n - 1) * STEP
		var rs := PackedFloat32Array()
		rs.resize(n)
		for i in n:
			var s := i * STEP
			var r := lerpf(r0, r1, float(i) / (n - 1))
			r *= 0.86 + 0.3 * LevelNoise.value(i * 0.23, id * 3.7, seed + 12)
			if not from_heart:
				r = lerpf(0.45, r, LevelNoise.smooth(0.0, minf(head, long * 0.45), s))
			r = lerpf(0.45, r, LevelNoise.smooth(0.0, minf(tail, long * 0.45), long - s))
			rs[i] = r
		# How far up: 1 over open ground, 0 well away from it, spread and smoothed so that an arch climbs gently.
		var lift := PackedFloat32Array()
		lift.resize(n)
		for i in n:
			var d := grid.at(pts[i])
			lift[i] = 1.0 - LevelNoise.smooth(rs[i] + 0.6, rs[i] + 4.0, d)
		for pass_i in 2:
			var wide := lift.duplicate()
			for i in n:
				wide[i] = maxf(lift[i], maxf(lift[maxi(i - 1, 0)], lift[mini(i + 1, n - 1)]))
			lift = wide
		for pass_i in 3:
			var soft := lift.duplicate()
			for i in range(1, n - 1):
				soft[i] = (lift[i - 1] + lift[i] * 2.0 + lift[i + 1]) * 0.25
			lift = soft
		var ys := PackedFloat32Array()
		ys.resize(n)
		for i in n:
			var r := rs[i]
			var buried := r * SINK + (LevelNoise.value(i * 0.29, id * 5.1, seed + 13) - 0.5) * r * 0.4
			# Its thin ends go into the earth.
			var s := i * STEP
			var to_end := minf(long - s, s if not from_heart else long)
			var dive := 1.0 - LevelNoise.smooth(0.0, 7.0, to_end)
			buried -= dive * (r + 0.6)
			# Even over open ground: a thin end left in the air at walking height is wood nothing solid stands for.
			ys[i] = lerpf(buried, r + ARCH, lift[i] * LevelNoise.smooth(0.0, TIP, to_end))
		var root := {"pts": pts, "y": ys, "r": rs, "pillar": false}
		out.roots.append(root)
		return root

	func _blocked(at: Vector2) -> bool:
		return keep.any(func(c: Array) -> bool: return at.distance_to(c[0]) < float(c[1]))

	## The roots that stand up into the sky, some within the map, the greatest beyond its border.
	func _pillars() -> void:
		var heart: Vector2 = out.heart
		var stood: Array[Vector2] = [heart]
		var tries := 0
		var within := 0
		var beyond := 0
		while (within < 9 or beyond < 16) and tries < 1200:
			tries += 1
			var at := Vector2(rng.randf_range(-270.0, 270.0), rng.randf_range(-270.0, 270.0))
			var out_there := maxf(absf(at.x), absf(at.y)) > 216.0
			if (out_there and beyond >= 16) or (not out_there and within >= 9):
				continue
			var r := rng.randf_range(7.0, 12.0) if out_there else rng.randf_range(3.6, 5.6)
			if grid.at(at) < r + 5.0 or at.length() < 60.0 or at.distance_to(out.target) < 50.0:
				continue
			if stood.any(func(o: Vector2) -> bool: return o.distance_to(at) < 62.0):
				continue
			stood.append(at)
			if out_there:
				beyond += 1
			else:
				within += 1
			_pillar(at, r, rng.randf_range(95.0, 170.0) if out_there else rng.randf_range(46.0, 82.0))
		# The mother root herself, the thickest, up out of her mound.
		_pillar(heart - (out.facing as Vector2) * 3.0, 10.0, 130.0)

	## A root that rises `tall` metres from `at`, bending as it goes and thinning.
	func _pillar(at: Vector2, r: float, tall: float) -> void:
		var steps := 14
		var pts := PackedVector2Array()
		var ys := PackedFloat32Array()
		var rs := PackedFloat32Array()
		var lean := Vector2.from_angle(rng.randf() * TAU) * tall * rng.randf_range(0.12, 0.42)
		var phase := rng.randf() * 100.0
		for i in steps + 1:
			var t := float(i) / steps
			var wave := Vector2(LevelNoise.value(t * 3.0, phase, seed + 14) - 0.5,
				LevelNoise.value(t * 3.0, phase + 30.0, seed + 15) - 0.5) * r * 2.2
			pts.append(at + lean * t * t + wave * sin(t * PI * 0.9))
			ys.append(lerpf(-1.0, tall, t))
			rs.append(r * lerpf(1.0, 0.42, t) * (1.0 + 0.45 * (1.0 - LevelNoise.smooth(0.0, 0.12, t))))
		out.roots.append({"pts": pts, "y": ys, "r": rs, "pillar": true})

	# --- Veins and light --------------------------------------------------------------------------------------

	## The thick veins run from the mother root's door along the lanes to each knot; thin dead ones lie beside others.
	func _veins() -> void:
		# The shortest way over the lanes from the door (node 2) to every node.
		var dist := {2: 0.0}
		var back := {}
		var open: Array = [2]
		while not open.is_empty():
			open.sort_custom(func(a: int, b: int) -> bool: return dist[a] < dist[b] if dist[a] != dist[b] else a < b)
			var a: int = open.pop_front()
			for j: Array in joins.get(a, []):
				var b: int = j[0]
				var d: float = dist[a] + (nodes[a][0] as Vector2).distance_to(nodes[b][0])
				if d < float(dist.get(b, INF)):
					dist[b] = d
					back[b] = [a, j[1]]
					if not open.has(b):
						open.append(b)
		# Patches of sun along the way from the landing to the mother root's door, wide apart.
		var lit := PackedVector2Array()
		var walk := 0
		var gone := 12.0
		while back.has(walk):
			var step: Array = back[walk]
			var lane: PackedVector2Array = (out.lanes[step[1]] as PackedVector2Array).duplicate()
			if lane[0].distance_squared_to(nodes[walk][0]) > lane[lane.size() - 1].distance_squared_to(nodes[walk][0]):
				lane.reverse()
			for i in lane.size() - 1:
				gone += lane[i].distance_to(lane[i + 1])
				if gone >= 21.0 and lane[i].length() > 16.0:
					lit.append(lane[i])
					gone = 0.0
			walk = step[0]
		lit.append(out.door)
		out.light = lit
		var used := {}
		for k in KNOTS:
			var at := 3 + k
			var way := PackedVector2Array([nodes[at][0]])
			while back.has(at):
				var step: Array = back[at]
				var lane: PackedVector2Array = (out.lanes[step[1]] as PackedVector2Array).duplicate()
				if lane[0].distance_squared_to(way[way.size() - 1]) > lane[lane.size() - 1].distance_squared_to(way[way.size() - 1]):
					lane.reverse()
				way.append_array(lane)
				used[step[1]] = true
				at = step[0]
			way.append(out.door)
			way.reverse()
			out.veins.append({"pts": _sway(way, 2.4, 40 + k), "w0": 1.5, "w1": 0.9, "glow": true})
		for k in (out.lanes as Array).size():
			if not used.has(k):
				out.veins.append({"pts": _sway(out.lanes[k], 4.0, 60 + k), "w0": 0.45, "w1": 0.12, "glow": false})
		# Where light comes down between the roots.
		for i in nodes.size():
			var c: Vector2 = nodes[i][0]
			for s in (3 if i < 3 + KNOTS else 1):
				out.shafts.append(c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, float(nodes[i][1])))

	## A way swayed to and fro, points every 2 m.
	func _sway(way: PackedVector2Array, wide: float, id: int) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		var gone := 0.0
		for s in way.size() - 1:
			var a := way[s]
			var b := way[s + 1]
			var long := a.distance_to(b)
			if long < 0.01:
				continue
			var side := (b - a).orthogonal() / long
			var steps := maxi(ceili(long / 2.0), 1)
			for i in steps:
				var t := float(i) / steps
				var along := gone + long * t
				out_pts.append(a.lerp(b, t) + side * (LevelNoise.value(along / 9.0, id * 4.3, seed + 16) - 0.5) * wide * 2.0)
			gone += long
		out_pts.append(way[way.size() - 1])
		return out_pts
