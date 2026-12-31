extends Node
## The Threshold's station, over twenty seeds: the server and a client build the same level; the dock and the deck of the
## anchor are level and free; two ways lead north, and either alone is enough to walk from one to the other; every cache
## can be reached on foot; and nothing is put down over the void. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threshold.gd

const ID := "threshold"
const SEEDS := 20
const Site := preload("res://mods/core/threshold_site.gd")
## The decks of one way and of the other; those of neither join them or lead aside.
const RING: PackedStringArray = ["ring", "ring_bay_a", "ring_bay_b"]
const HALLS: PackedStringArray = ["hall_low", "hall_mid", "hall_high", "court", "stair_in", "stair_mid", "gallery",
	"stair_out", "stair_court"]
## What both ways share is never taken out of a walk.
const SHARED: PackedStringArray = ["dock", "jetty", "causeway", "fork", "yard", "gatehouse", "anchor"]
## A walking hero covers the way back in 45 to 60 seconds at 5 to 7.5 metres a second.
const WALK := Vector2(250.0, 450.0)

var _frames := 0
var _failed := 0
## Failures of the checks made once a seed, by their name: the seeds that failed.
var _bad := {}


func _ready() -> void:
	Settings.load_file("user://threshold_test_%d.cfg" % OS.get_process_id())
	Mods.load_all("server")
	InputSetup.apply()


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	_check_same_level()
	_check_other_rules()
	var mirrors := {}
	var shapes := {}
	for i in SEEDS:
		# The first two had a wall with air under it once.
		var run_seed: int = [9, 12][i] if i < 2 else 101 + i * 37
		var level := _build(run_seed, false)
		mirrors[level.layout.notes.mirror] = true
		shapes[hash(level.layout.terrain.to_byte_array())] = true
		_check_places(level, run_seed)
		_check_ways(level, run_seed)
		_check_caches(level, run_seed)
		_check_over_the_void(level, run_seed)
		level.free()
	for what: String in _bad:
		_check("%s (seeds that failed)" % what, _bad[what], [])
	_check("the ring goes round either side", mirrors.size(), 2)
	_check("every seed draws its own station", shapes.size(), SEEDS)
	DirAccess.remove_absolute(Settings.path)
	print("[test] threshold: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _build(run_seed: int, with_visuals: bool) -> Level:
	var level := Level.new()
	add_child(level)
	level.build(run_seed, with_visuals, {"planet": ID, "stage": 4, "seed": run_seed})
	return level


func _check_same_level() -> void:
	var server := _build(77, false)
	var client := _build(77, true)
	_check("the client's level has the server's ground", client.layout.terrain == server.layout.terrain, true)
	_check("... its things", var_to_bytes(client.layout.placements) == var_to_bytes(server.layout.placements), true)
	_check("... and its solid boxes", var_to_bytes(client.layout.boxes) == var_to_bytes(server.layout.boxes), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var off := 0
	for i in 4000:
		var p := Vector2(rng.randf_range(-140.0, 140.0), rng.randf_range(-190.0, 190.0))
		if absf(server.height_at(p.x, p.y) - client.height_at(p.x, p.y)) > 0.01:
			off += 1
	_check("... and as high everywhere a body may stand", off, 0)
	server.free()
	client.free()


## A mod's "level.rules" shrinks or grows every map: the station keeps its own size, on the server and on a client.
func _check_other_rules() -> void:
	var as_it_is := _build(77, false)
	for asked: Dictionary in [{"map_blocks": 15, "ring_blocks": 2}, {"map_blocks": 71, "ring_blocks": 14}]:
		var shrink := func(ctx: Dictionary) -> void: ctx.rules.merge(asked, true)
		Hooks.on("level.rules", shrink)
		for with_visuals: bool in [false, true]:
			var level := _build(77, with_visuals)
			_check("with %s the %s's station is as it is" % [asked, "client" if with_visuals else "server"],
				[level.layout.terrain == as_it_is.layout.terrain, level.map_half == as_it_is.map_half,
				level.spawn_rect == as_it_is.spawn_rect, level.open_spots().size() > 1000], [true, true, true, true])
			level.free()
		Hooks.off("level.rules", shrink)
	as_it_is.free()


## Notes a failure of a check made once a seed, to be told once.
func _per_seed(what: String, run_seed: int, ok: bool) -> void:
	if not _bad.has(what):
		_bad[what] = []
	if not ok:
		_bad[what].append(run_seed)


## The dock and the deck of the anchor.
func _check_places(level: Level, run_seed: int) -> void:
	var flat := true
	for x in range(-9, 10, 3):
		for z in range(-9, 10, 3):
			flat = flat and absf(level.height_at(Site.DOCK.x + x, Site.DOCK.y + z)) < 0.05
	_per_seed("the dock is level and free", run_seed, flat)
	_per_seed("the heroes come down on the dock", run_seed,
		level.layout.spawn_rect.get_center().distance_to(Site.DOCK) < 12.0)
	_per_seed("the boss stands on the anchor", run_seed,
		level.layout.target_rect.get_center().distance_to(Site.ANCHOR) < 1.0)
	var even := true
	for k in 48:
		for share: float in [0.0, 0.3, 0.6, 0.95]:
			var p := Site.ANCHOR + Vector2.from_angle(TAU * k / 48) * Site.ANCHOR_RADIUS * share
			even = even and level.layout.is_firm(p.x, p.y) and absf(level.layout.terrain_at(p.x, p.y)) < 0.05
	_per_seed("the deck of the anchor is round, whole and level", run_seed, even)
	var stumps := 0
	var near := 100.0
	var others: Array = []
	for placed: Dictionary in level.layout.placements:
		if placed.kind != "piece" or not placed.props:
			continue
		var far := Vector2(placed.center.x, placed.center.z).distance_to(Site.ANCHOR)
		if str(placed.id).begins_with("th_anchor_stump"):
			stumps += 1
			near = minf(near, far)
		elif far < Site.ANCHOR_RADIUS - 2.0:
			others.append(placed.id)
	_per_seed("5 to 7 stumps stand on the anchor, 10 m or more from its middle", run_seed,
		stumps >= 5 and stumps <= 7 and near >= 10.0)
	_per_seed("... and nothing else does", run_seed, others.is_empty())


## Two ways north: the whole station, then each way with the other taken out.
func _check_ways(level: Level, run_seed: int) -> void:
	var half := int(level.layout.outer_half())
	var wide := half * 2
	var open := PackedByteArray()
	open.resize(wide * wide)
	for z in wide:
		for x in wide:
			var at := Vector2(x - half + 0.5, z - half + 0.5)
			if level.layout.is_firm(at.x, at.y, 0.9) \
					and level.height_at(at.x, at.y) - level.layout.terrain_at(at.x, at.y) < 0.6:
				open[z * wide + x] = 1
	var whole := _walk(level, open, PackedStringArray())
	_per_seed("a walk leads from the dock to the anchor", run_seed, whole > 0.0)
	_per_seed("... of a length to run back in a minute", run_seed, whole >= WALK.x and whole <= WALK.y)
	_per_seed("the way by the ring alone is whole", run_seed, _walk(level, open, HALLS) > 0.0)
	_per_seed("the way through the halls alone is whole", run_seed, _walk(level, open, RING) > 0.0)
	_per_seed("with both taken out there is none (the walks do take them out)", run_seed,
		_walk(level, open, RING + HALLS) < 0.0)
	var narrow: Array = []
	for deck: Dictionary in level.layout.notes.decks:
		if deck.shape == "way" and float(deck.half) < 4.0:
			narrow.append(deck.name)
	_per_seed("every way is 8 m wide or more", run_seed, narrow.is_empty())


## The length in metres of a walk on the ground from the dock to the middle of the anchor with the decks `without`
## taken out; -1 if there is none.
func _walk(level: Level, open: PackedByteArray, without: PackedStringArray) -> float:
	var half := int(level.layout.outer_half())
	var wide := half * 2
	var taken: Array = []
	var kept: Array = []
	for deck: Dictionary in level.layout.notes.decks:
		if deck.name in without:
			taken.append(deck)
		elif deck.name in SHARED:
			kept.append(deck)
	var start := int(Site.DOCK.y + half) * wide + int(Site.DOCK.x + half)
	var goal := int(Site.ANCHOR.y + half) * wide + int(Site.ANCHOR.x + half)
	var far := PackedFloat32Array()
	far.resize(open.size())
	far.fill(-1.0)
	far[start] = 0.0
	var queue := PackedInt32Array([start])
	var i := 0
	var steps := [[-1, 1.0], [1, 1.0], [-wide, 1.0], [wide, 1.0], [-wide - 1, 1.414], [-wide + 1, 1.414],
		[wide - 1, 1.414], [wide + 1, 1.414]]
	while i < queue.size():
		var at := queue[i]
		i += 1
		if at == goal:
			return far[at]
		var here := level.layout.terrain_at(at % wide - half + 0.5, at / wide - half + 0.5)
		for step: Array in steps:
			var next: int = at + step[0]
			if next < 0 or next >= open.size() or far[next] >= 0.0 or open[next] == 0:
				continue
			var p := Vector2(next % wide - half + 0.5, next / wide - half + 0.5)
			if absf(level.layout.terrain_at(p.x, p.y) - here) > 0.7:
				continue
			if not taken.is_empty() and _on(taken, p) and not _on(kept, p):
				continue
			far[next] = far[at] + float(step[1])
			queue.append(next)
	return -1.0


func _on(decks: Array, p: Vector2) -> bool:
	for deck: Dictionary in decks:
		match deck.shape:
			"disc":
				if p.distance_to(deck.at) <= float(deck.radius):
					return true
			"oct":
				var off: Vector2 = (p - (deck.at as Vector2)).abs()
				if off.x <= (deck.half as Vector2).x and off.y <= (deck.half as Vector2).y:
					return true
			"way":
				var points: PackedVector3Array = deck.points
				for k in points.size() - 1:
					var a := Vector2(points[k].x, points[k].z)
					var b := Vector2(points[k + 1].x, points[k + 1].z)
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= float(deck.half):
						return true
	return false


func _check_caches(level: Level, run_seed: int) -> void:
	var caches: Array = level.layout.notes.caches
	_per_seed("a cache waits on six side decks", run_seed, caches.size() == 6)
	var lost: Array = []
	for spot: Vector3 in caches:
		if not level.layout.is_firm(spot.x, spot.z, 1.0) or not Reachability.from_ground(level, spot):
			lost.append(spot)
	_per_seed("every cache can be reached on foot", run_seed, lost.is_empty())


func _check_over_the_void(level: Level, run_seed: int) -> void:
	var hanging := 0
	for box: Array in level.layout.boxes:
		var x: float = box[0]
		var z: float = box[2]
		# A post on the very edge may lean a hand past it.
		var hx: float = float(box[3]) * 0.5 - 0.12
		var hz: float = float(box[5]) * 0.5 - 0.12
		for corner: Vector2 in [Vector2(0, 0), Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(-hx, hz), Vector2(hx, hz)]:
			if level.layout.is_void(x + corner.x, z + corner.y):
				hanging += 1
				break
	_per_seed("nothing solid is put down over the void", run_seed, hanging == 0)
	_per_seed("nothing that stands on the ground has air under it", run_seed, _hovering(level) < 0.35)
	var placed := 0
	for p: Dictionary in level.layout.placements:
		if p.kind == "piece" and p.props:
			placed += 1
			_per_seed("no thing stands over the void", run_seed, level.layout.is_firm(p.center.x, p.center.z))
	# A plan whose things are nearly all refused would pass the checks above and be bare.
	_per_seed("the station is furnished", run_seed, placed >= 110)


## The most air, metres, under a corner of a box that rests on the ground at its middle.
func _hovering(level: Level) -> float:
	var most := 0.0
	for box: Array in level.layout.boxes:
		var bottom: float = float(box[1]) - float(box[4]) * 0.5
		if bottom - level.layout.terrain_at(box[0], box[2]) > 0.2:
			continue
		var hx: float = float(box[3]) * 0.5 - 0.12
		var hz: float = float(box[5]) * 0.5 - 0.12
		for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(-hx, hz), Vector2(hx, hz)]:
			most = maxf(most, bottom - level.layout.terrain_at(float(box[0]) + corner.x, float(box[2]) + corner.y))
	return most


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
