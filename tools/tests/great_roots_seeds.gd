extends Node
## The Great Roots on many seeds, what one seed does not show: the roots are drawn where they are solid, the models of
## the pieces are in the grid enemies walk by, the places for chests on height are on the wood and not in it, no wood is left
## in the air of the mother root's hollow, the ways stay wide, nothing traps a hero who jumps down into it, nothing of
## the pieces hangs over the ground, the giants stand once and each side of the landing has something of its own.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/great_roots_seeds.gd
## With SEEDS=1,2,3 in the environment it takes those seeds instead.

const RootsPlan := preload("res://mods/core/roots_plan.gd")
const RootsLand := preload("res://mods/core/roots_land.gd")
const RootsView := preload("res://mods/core/roots_view.gd")

const TIME_LIMIT := 900.0
const ID := "great_roots"
const SEEDS := [1, 2, 5, 13, 21, 24, 42, 124, 700, 1000, 20261229]
## Places (12 m squares) where a root is drawn more than a metre from anything solid. Thin ends of sticks, the edges of
## arches and knots at the feet of trunks leave up to ten on a seed of 48; skin that stands off the solid wood gives 25
## and more.
const LOOSE_PLACES := 12
## Square metres of a model at walking height that the grid of a seed may not know of (players hit them, enemies walk
## through). Thin ribs and stems between the cells of the grid leave up to about 80; the planet had 333 before its new
## pieces and over 1000 with them unboxed.
const UNKNOWN_LIMIT := 150.0
## Of 600 chest points of a seed, how many may stand within 0.35 m of such wood.
const CHESTS_IN_WOOD := 5
## The fewest places for chests on height a seed may have (57 to 113 of them on the seeds 1-60 and 100-123).
const HIGH_LEAST := 50
## The narrowest a way may be, metres.
const WAY := 8

var _frames := 0
var _failed := 0
var _surfaces := {}  # piece id -> points of its model at walking height


func _ready() -> void:
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_run()


func _run() -> void:
	var asked := OS.get_environment("SEEDS")
	var seeds: Array = SEEDS if asked == "" else Array(asked.split(",")).map(func(t: String) -> int: return int(t))
	for s: int in seeds:
		await _seed(s)
	print("[test] great_roots_seeds: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var plan: Dictionary = level.layout.get_meta(RootsPlan.META, {})
	if plan.is_empty():
		_fail(tag + "it has no plan")
		level.free()
		return
	for i in 2:
		await get_tree().physics_frame  # the bodies are there for rays
	_high(level, tag)
	_wood(level, plan, tag)
	_models(level, s, tag)
	_ways(level, plan, tag)
	_traps(level, tag)
	_hanging(level, plan, tag)
	_sights(plan, tag)
	level.free()


## The wood as it is drawn against what is solid.
func _wood(level: Level, plan: Dictionary, tag: String) -> void:
	var view: RefCounted = RootsView.new()
	if "_solid" in view:
		view.set("_solid", level.layout.terrain_at)
	var grown: Array = view._grow_roots(plan)
	view._draw_heart(grown[0], level.layout, plan)
	if view.has_method("_clear_hollow"):
		view._clear_hollow(grown[0], plan)
	var door: Vector2 = plan.door
	var facing: Vector2 = plan.facing
	var floor_h: float = plan.heart_floor
	var loose := {}
	var inside := 0
	var half := level.map_half - 3.0
	for key: Vector2i in grown[0].cells:
		var mesh: Object = grown[0].cells[key]
		var used := {}
		for i: int in mesh.indices:
			used[i] = true
		for i: int in used:
			var v: Vector3 = mesh.verts[i]
			var off := Vector2(v.x, v.z) - door
			var back := -off.dot(facing)
			if back > 1.0 and back < RootsPlan.HOLLOW_DEPTH - 1.0 \
					and absf(off.dot(facing.orthogonal())) < RootsPlan.HOLLOW_HALF - 0.8 \
					and v.y > floor_h + 0.3 and v.y < floor_h + 2.2:
				inside += 1
			if maxf(absf(v.x), absf(v.z)) > half:
				continue
			var over := v.y - RootsPlan.floor_at(plan, v.x, v.z)
			if over < 0.5 or over > 1.4 or level.height_at(v.x, v.z) >= v.y - 0.4 or level.in_roof(v):
				continue
			if not _solid_near(level, v, 1.0):
				loose[Vector2i((Vector2(v.x, v.z) / 12.0).floor())] = v.snapped(Vector3.ONE * 0.1)
	_check(tag + "the roots are drawn where they are solid (places more than 1 m off: %d, e.g. %s)" \
		% [loose.size(), loose.values().slice(0, 3)], loose.size() <= LOOSE_PLACES)
	_check(tag + "no wood in the air of the hollow (%d points)" % inside, inside == 0)


## The models of the pieces as players hit them against the height grid enemies walk by.
func _models(level: Level, s: int, tag: String) -> void:
	PlanetDef.current = Content.planets[ID]
	var half := level.map_half - 1.0
	var wood := {}  # 1 m square -> the points in it
	var count := 0
	for pl: Dictionary in level.layout.placements:
		if pl.kind != "piece" or not pl.props:
			continue
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if piece == null or piece.boxes.is_empty():
			continue
		var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER),
			(pl.center as Vector3) + Vector3(0.0, pl.lift, 0.0))
		for q: Vector3 in _surface(level, piece):
			var w := place * q
			if maxf(absf(w.x), absf(w.z)) > half:
				continue
			var over := w.y - level.layout.terrain_at(w.x, w.z)
			if over < 0.5 or over > 1.8 or _solid_near(level, w, 0.75):
				continue
			count += 1
			wood.get_or_add(Vector2i(floori(w.x), floori(w.z)), []).append(w)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var in_wood := 0
	for i in 600:
		var p := level.chest_point(rng)
		var hit := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for w: Vector3 in wood.get(Vector2i(floori(p.x) + dx, floori(p.z) + dz), []):
					hit = hit or (w.y > p.y + 0.3 and w.y < p.y + 1.5 and Vector2(w.x - p.x, w.z - p.z).length() < 0.35)
		if hit:
			in_wood += 1
	_check(tag + "the models are in the grid enemies walk by (%d m2 are not)" % roundi(count * 0.25),
		count * 0.25 <= UNKNOWN_LIMIT)
	_check(tag + "chests do not stand in wood (%d of 600)" % in_wood, in_wood <= CHESTS_IN_WOOD)


## A chest on height stands on wood or stone: not in the air under it, not inside it. Asked of the collision itself.
func _high(level: Level, tag: String) -> void:
	var space := level.get_world_3d().direct_space_state
	var high := level.high_points()
	var buried: Array = []
	for p in high:
		var on := p + Vector3(0.0, 0.02, 0.0)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(on, p - Vector3(0.0, 0.5, 0.0), 1)).is_empty() \
				and not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 30.0, 0.0), on, 1)).is_empty():
			buried.append(p.snapped(Vector3.ONE * 0.1))
	_check(tag + "no chest on height inside wood (%d of %d, e.g. %s)" % [buried.size(), high.size(), buried.slice(0, 3)],
		buried.is_empty())
	_check(tag + "enough places for chests on height (%d)" % high.size(), high.size() >= HIGH_LEAST)


## Points of a piece's model between 0.6 and 1.7 m over its ground, the lowest of each 0.5 m square.
func _surface(level: Level, piece: LevelPieceDef) -> Array:
	if _surfaces.has(piece.id):
		return _surfaces[piece.id]
	var faces := PieceSolid._faces(level._scene_of(piece))
	var cols := piece.size.x * 10 + 1
	var seen := {}
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var b := faces[f + 1]
		var c := faces[f + 2]
		var n := maxi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.25), 1)
		for i in n + 1:
			for j in n + 1 - i:
				var q := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
				var gi := clampi(roundi(q.x + piece.size.x * 5.0), 0, cols - 1)
				var gj := clampi(roundi(q.z + piece.size.y * 5.0), 0, piece.size.y * 10)
				var over := q.y - piece.heights[gj * cols + gi]
				if over > 0.6 and over < 1.7:
					var k := Vector2i(floori(q.x * 2.0), floori(q.z * 2.0))
					if not seen.has(k) or q.y < (seen[k] as Vector3).y:
						seen[k] = q
	_surfaces[piece.id] = seen.values()
	return _surfaces[piece.id]


## Ground at least as high as `v` within `far` metres of it.
func _solid_near(level: Level, v: Vector3, far: float) -> bool:
	for ring: float in [0.0, 0.5, far]:
		for a in 16:
			var q := Vector2(v.x, v.z) + Vector2.from_angle(TAU * a / 16.0) * ring
			if level.height_at(q.x, q.y) >= v.y - 0.4:
				return true
	return false


## Along every way, between the clearings: the widest run across it with nothing standing, no roof too low and no wall.
func _ways(level: Level, plan: Dictionary, tag: String) -> void:
	var narrow: Array = []
	for lane: PackedVector2Array in plan.lanes:
		for i in range(1, lane.size() - 1):
			var p := lane[i]
			if (plan.clearings as Array).any(func(c: Array) -> bool: return p.distance_to(c[0]) < float(c[1]) + 2.0):
				continue
			var across := (lane[i + 1] - lane[i - 1]).normalized().orthogonal()
			var best := 0
			var run := 0
			var before := INF
			for o in range(-9, 10):
				var q := p + across * o
				var y := level.height_at(q.x, q.y)
				var standing := y - level.layout.terrain_at(q.x, q.y) > 0.7
				var roof: Variant = level.roofs.get(level._cell_of(q.x, q.y))
				var low := roof != null and (roof as Vector2).x - y < 2.6 and (roof as Vector2).x - y > -0.5
				var wall := before != INF and absf(y - before) > 1.2
				before = y
				if standing or low or wall:
					run = 0
				else:
					run += 1
					best = maxi(best, run)
			if best < WAY:
				narrow.append([best, p.round()])
	_check(tag + "the ways are %d m wide (%d points narrower: %s)" % [WAY, narrow.size(), narrow.slice(0, 4)],
		narrow.is_empty())


## Ground that is walked or dropped into from the landing and not walked out of.
func _traps(level: Level, tag: String) -> void:
	var half := level.map_half
	var side := int(half * 2.0)
	var h := PackedFloat32Array()
	h.resize(side * side)
	var roofs := PackedFloat32Array()
	roofs.resize(side * side)
	for j in side:
		for i in side:
			var x := -half + i + 0.5
			var z := -half + j + 0.5
			h[j * side + i] = level.height_at(x, z)
			var r: Variant = level.roofs.get(level._cell_of(x, z))
			roofs[j * side + i] = INF if r == null else (r as Vector2).x
	var start := (side / 2) * side + side / 2
	var forth := _flood(h, roofs, side, start, false)
	var home := _flood(h, roofs, side, start, true)
	var done := {}
	var worst := [0, Vector2.ZERO]
	for k in side * side:
		if done.has(k) or forth[k] == 0 or home[k] == 1:
			continue
		var queue: Array[int] = [k]
		done[k] = true
		var at := 0
		while at < queue.size():
			var c := queue[at]
			at += 1
			for n: int in [c - 1, c + 1, c - side, c + side]:
				if n >= 0 and n < side * side and not done.has(n) and forth[n] == 1 and home[n] == 0:
					done[n] = true
					queue.append(n)
		if queue.size() > int(worst[0]):
			worst = [queue.size(), Vector2(-half + k % side, -half + k / side)]
	_check(tag + "nothing traps a hero (%d m2 at %s)" % worst, int(worst[0]) < 30)


func _flood(h: PackedFloat32Array, roofs: PackedFloat32Array, side: int, start: int, back: bool) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([start])
	seen[start] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1:
				continue
			var from := n if back else k
			var to := k if back else n
			if h[to] > h[from] + Reachability.STEP or (h[to] < roofs[to] and h[from] + 1.6 > roofs[to]):
				continue
			seen[n] = 1
			queue.append(n)
	return seen


## Every solid box of every piece reaches the ground under it somewhere: its underside is not over the highest ground
## of its footprint.
func _hanging(level: Level, plan: Dictionary, tag: String) -> void:
	var hung: Array = []
	for f: Dictionary in plan.features:
		var piece: LevelPieceDef = f.piece
		var at: Vector2 = f.at
		for b: Array in piece.rotated_boxes(int(f.rot)):
			if b.size() > 6 and not b[6]:
				continue
			var under := float(f.base) + float(b[1]) - float(b[4]) * 0.5
			var ground := -INF
			var wide := float(b[3]) * 0.5
			var deep := float(b[5]) * 0.5
			for u in 5:
				for v in 5:
					var q := at + Vector2(float(b[0]) + lerpf(-wide, wide, u / 4.0), float(b[2]) + lerpf(-deep, deep, v / 4.0))
					ground = maxf(ground, level.layout.terrain_at(q.x, q.y))
			if under > ground + 0.3:
				hung.append([piece.id, at, snappedf(under - ground, 0.1)])
	_check(tag + "nothing hangs over the ground (%s)" % [hung.slice(0, 3)], hung.is_empty())


## The giants stand once, and each quarter round the landing, as it is seen from it, has a giant or a scene of its own.
func _sights(plan: Dictionary, tag: String) -> void:
	var giants := {}
	var twice: Array = []
	for f: Dictionary in plan.features:
		if f.kind == "giant":
			if giants.has(f.piece.id):
				twice.append(f.piece.id)
			giants[f.piece.id] = true
	_check(tag + "a giant stands once (%s)" % [twice], twice.is_empty())
	var toward := (plan.heart as Vector2).angle()
	var seen: Array = []
	for k in 4:
		var near: Array = []
		for f: Dictionary in plan.features:
			if f.kind != "giant" and f.kind != "scene":
				continue
			var at: Vector2 = f.at
			if at.length() < 110.0 and absf(angle_difference(at.angle(), toward + PI * 0.5 * k)) < PI * 0.25:
				near.append([0 if f.kind == "giant" else 1, at.length(), f.piece.id])
		near.sort()
		# The mother root herself answers for her own side.
		seen.append("the mother root" if k == 0 else ("" if near.is_empty() else str(near[0][2])))
	var own := {}
	for id: String in seen:
		if id != "":
			own[id] = true
	_check(tag + "four different landmarks round the landing (%s)" % [seen], own.size() == 4)


func _check(what: String, good: bool) -> void:
	if not good:
		_fail(what)


func _fail(what: String) -> void:
	_failed += 1
	print("[test] FAILED: ", what)
