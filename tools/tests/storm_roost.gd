extends Node
## The Storm Roost: the planet is registered whole; a seed gives the server and a client the same ground; over ten seeds
## and more the landing and the boss's site are level, everything can be walked to and nothing walked into can keep
## a walker; on seeds where pieces once hung or went missing, every giant stands once and nothing floats; the rock drawn
## on the cliffs stands on nothing a walker can cross, lets no walker far into it and takes its light as the face it
## stands on; the five clutches lie where they are reached, break one by one, wake those near, and the fifth brings the
## mother, whose death leaves every living player a red or an epic item. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/storm_roost.gd

const Clutches := preload("res://mods/core/storm_clutches.gd")
const Cliffs := preload("res://mods/core/storm_roost_cliffs.gd")

const ID := "storm_roost"
const SEEDS := [1, 2, 3, 4, 5, 7, 11, 23, 29, 47, 88, 131]
## Seeds that once left a shape of land or a scene hanging over lower ground, or a giant out of the map.
const AWKWARD := [0, 4009, 8894, 10848, 12802, 22572, 24526, 25503, 26480, 34296, 44066, 2147483647]
## The seeds whose way to the boss's site is measured: the review's 48.
const WAYS := [6, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 24, 100, 101, 102, 103, 104, 105, 106, 107,
	108, 109, 110, 111, 112, 113, 114, 115, 31337, 77777, 123456, 999999, 7654321, 1234567890, -1, -12345,
	999999937, 2147483646, 4294967295, 55, 61, 73, 97, 202]
## What a walker cannot step over or climb in a metre: what closes that way.
const LEDGE := 0.7
## What must stand on every map exactly once.
const ONCE := ["sr_mother_3x3_a", "sr_sisters_4x4_a", "sr_blade_3x3_a", "sr_arch_5x3_a", "sr_carcass_4x4_a",
	"sr_watch_3x3_a", "sr_column_2x2_a"]
## The seeds whose cliffs are looked over, and of the rock at the height of a walker's body the most that may stand
## where no ground stops them within 3 m, or reach further than 1.2 m past the ground that does.
const DRAWN := [23, 25503]
const WALLED := 0.01
const DEEP := 0.04
## ... and the most that may stand half a metre into ground that walks, or be lit as if turned more than 75 degrees
## away from downhill (such faces show as dark squares).
const INTO := 0.065
const ASIDE := 0.06
## The seeds whose cliffs a walker is taken into, from three metres out until the ground rises steeper than 45
## degrees. Their middle stops some CAPSULE short of that; of the rock at the height of their body, the most that may
## lie more than 0.3 m, and more than 0.6 m, further in than that.
const WALKED := [23, 25503, 6, 100, 113, 999999]
const CAPSULE := 0.25
const SUNK := 0.012
const BURIED := 0.0012
## The most the foot of a model may be above the ground, metres.
const HOVER := 0.6
const SPOTS := 200
## The most the ground may rise over a metre to be walked up without a jump.
const FOOT := 0.7
const DT := 1.0 / 30.0

var _world: World
var _planet: PlanetDef
var _frames := 0
var _failed := 0
var _notes: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEEDS[0])
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEEDS[0])
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check_registry()
	for s: int in SEEDS:
		_check_seed(s)
	_check_ways()
	_check_standing()
	_check_cliffs()
	_check_walk_in()
	_check_clutches()
	_check_client()
	print("[test] storm_roost: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Гнездовье", true])
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("sr_")), true)
	_check("... enough of them: shapes of land, scenes and giants", [own.size() >= 50, _tagged(own, "storm_land") >= 12,
		_tagged(own, "storm_scene") >= 8, _tagged(own, "storm_giant") >= 4], [true, true, true, true])
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("sr_")), false)
	PlanetDef.current = _planet
	_check("its own ground, scatter and horizon", [str(PlanetDef.dress("textures").terrain.grass.albedo).contains(ID),
		str(PlanetDef.dress("scatter").bush[0]).contains(ID), str(PlanetDef.dress("vista")[0].path).contains(ID)],
		[true, true, true])
	_check("... with far scenery of many shapes", PlanetDef.dress("vista").size() >= 8, true)
	var mother: EnemyDef = Content.enemies[Clutches.MOTHER]
	_check("the mother is a mini-boss nobody else brings", [mother.is_mini(), mother.weight], [true, 0.0])
	_check("... named, and the clutches too", [tr("ENEMY_STORM_MOTHER"), tr("OBJECT_STORM_CLUTCH_NAME")],
		["Мать гнездовья", "кладка"])
	_check("weather of its own odds: more storms", WeatherClock.chances(_planet).storm > WeatherClock.chances(null).storm,
		true)
	_check("three moods", Content.planet_moods.values().filter(func(m: PlanetMoodDef) -> bool:
		return m.planet == ID).size(), 3)
	var heard := Content.ambiences.values().filter(func(d: AmbienceDef) -> bool:
		return d.belongs(ID, _planet.ambience, "clear", 3.0)).map(func(d: AmbienceDef) -> String: return d.id)
	_check("it sounds of the wind and the storm under it",
		["roost_wind", "roost_thunder"].filter(func(i: String) -> bool: return i not in heard), [])
	_check("... and nothing of a meadow", ["field", "growth", "insects", "bird"].filter(func(i: String) -> bool:
		return i in heard), [])
	_check("who lives there is known", _planet.fauna.keys().all(func(i: String) -> bool: return Content.enemies.has(i)),
		true)
	_check("the other planets have no clutches", Content.map_objects[Clutches.CLUTCH].planets, [ID])
	for id: String in ["roost_arrival", "roost_stone"]:
		var record: RecordDef = Content.records[id]
		_check("record %s has its words" % id, [tr(record.title_key) != record.title_key,
			tr(record.text_key) != record.text_key], [true, true])


static func _tagged(pieces: Array, tag: String) -> int:
	return pieces.filter(func(p: LevelPieceDef) -> bool:
		return Array(p.tags).any(func(t: String) -> bool: return t.begins_with(tag))).size()


## One seed: the ground, and where a walker gets and gets back from.
func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	var layout := level.layout
	_check(tag + "the landing is level and dry", _spread(layout, layout.spawn_rect.grow(-2.0)) <= 0.06
		and absf(layout.terrain_at(0.0, 0.0)) < 0.06, true)
	_check(tag + "the boss's site is level", _spread(layout, layout.target_rect) <= 0.06, true)

	var side := int(level.map_half * 2.0)
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-level.map_half + i + 0.5, -level.map_half + j + 0.5)
	var seen := _walk(heights, side, true)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	for i in SPOTS:
		if not _reached(level, seen, level.chest_point(rng)):
			lost += 1
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost <= SPOTS / 100, true)
	# The ground alone, without what stands on it, as far as a hero may go (past the border too, to a block short of the
	# edge of the world): a gully walked into can be walked out of by foot. Taken at the height samples themselves, so
	# that every step is along an edge of the ground's mesh.
	var wide := int((layout.outer_half() - LevelPieceDef.BLOCK) * 2.0) + 1
	var ground := PackedFloat32Array()
	ground.resize(wide * wide)
	for j in wide:
		for i in wide:
			ground[j * wide + i] = layout.terrain_at(-wide / 2 + i, -wide / 2 + j)
	var down := _walk(ground, wide, true, FOOT)
	var up := _walk(ground, wide, false, FOOT)
	var trapped := 0
	for k in down.size():
		if down[k] == 1 and up[k] == 0:
			trapped += 1
	_check(tag + "no gully keeps whoever walks into it", trapped, 0)
	_check(tag + "... and nearly all of the ground is walked to", down.count(1) > wide * wide * 99 / 100, true)
	_check(tag + "shelves at three heights and gullies between them", [_share(ground, -20.0, -4.0) > 0.02,
		_share(ground, -1.5, 1.5) > 0.02, _share(ground, 5.5, 8.5) > 0.02, _share(ground, 11.5, 14.5) > 0.01],
		[true, true, true, true])
	level.free()


## A way 8 metres wide leads from the landing to the boss's site: a square of that side, with nothing on it that stands
## over a step and no step inside it, can be pushed all the way.
func _check_ways() -> void:
	var shut := []
	var in_stone := []
	for s: int in WAYS:
		var level := Level.new()
		add_child(level)
		level.build(s, false, {"planet": ID})
		if not _wide_way(level):
			shut.append(s)
		# A chest set on one of the cairn's leaning stones would stand inside it.
		for placement: Dictionary in level.layout.placements:
			if placement.get("id", "") == "sr_scene_cairn_1x1_a":
				var at := Vector2(placement.center.x, placement.center.z)
				if level.high_points().any(func(p: Vector3) -> bool: return at.distance_to(Vector2(p.x, p.z)) < 5.0):
					in_stone.append(s)
		level.free()
	_check("a way 8 m wide leads to the boss's site, on each of %d seeds" % WAYS.size(), shut, [])
	_check("... and no chest is put on a standing stone of a cairn", in_stone, [])


func _wide_way(level: Level) -> bool:
	var side := int(level.map_half * 2.0)
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var bare := PackedFloat32Array()
	bare.resize(side * side)
	for j in side:
		for i in side:
			var x := -level.map_half + i + 0.5
			var z := -level.map_half + j + 0.5
			heights[j * side + i] = level.height_at(x, z)
			bare[j * side + i] = level.layout.terrain_at(x, z)
	# How many places that are in the way lie up to and with each one, counted down each column of the row before.
	var row := side + 1
	var sums := PackedInt32Array()
	sums.resize(row * row)
	for j in side:
		var run := 0
		for i in side:
			var k := j * side + i
			var h := heights[k]
			if h - bare[k] > LEDGE or (i + 1 < side and absf(heights[k + 1] - h) > LEDGE) \
					or (j + 1 < side and absf(heights[k + side] - h) > LEDGE):
				run += 1
			sums[(j + 1) * row + i + 1] = sums[j * row + i + 1] + run
	# 1 where the square from 3 m before this place to 4 m after it is free.
	var open := PackedByteArray()
	open.resize(side * side)
	for j in range(4, side - 4):
		for i in range(4, side - 4):
			var in_it := sums[(j + 5) * row + i + 5] - sums[(j - 3) * row + i + 5] - sums[(j + 5) * row + i - 3] \
				+ sums[(j - 3) * row + i - 3]
			open[j * side + i] = 1 if in_it == 0 else 0
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array()
	for dj in range(-10, 11):
		for di in range(-10, 11):
			var k := (side / 2 + dj) * side + side / 2 + di
			if open[k] == 1:
				seen[k] = 1
				queue.append(k)
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		for next: int in [k - 1, k + 1, k - side, k + side]:
			if next >= 0 and next < side * side and seen[next] == 0 and open[next] == 1:
				seen[next] = 1
				queue.append(next)
	var target := level.target_rect.get_center()
	var ci := int(target.x + level.map_half)
	var cj := int(target.y + level.map_half)
	for dj in range(-12, 13):
		for di in range(-12, 13):
			if seen[clampi(cj + dj, 0, side - 1) * side + clampi(ci + di, 0, side - 1)] == 1:
				return true
	return false


## On the awkward seeds, by the plan alone: every giant stands once, and no model on the map has its foot in the air.
func _check_standing() -> void:
	var pieces := PlanetDef.pieces_of(_planet)
	var by_id := {}
	var models := {}
	for piece: LevelPieceDef in pieces:
		by_id[piece.id] = piece
		var points := PackedVector3Array()
		if piece.glb != "":
			var model := ModFiles.scene(piece.glb).instantiate()
			_points(model, Transform3D.IDENTITY, points)
			model.free()
		models[piece.id] = points
	# Past the footprint of the carcass the wings lie on the ground: what stands as high as a walker's knee to head has
	# a box, or enemies would walk through bone.
	var bare := 0
	for point: Vector3 in models["sr_carcass_4x4_a"]:
		if absf(point.x) <= 11.0 or point.y <= 0.8 or point.y >= 2.0:
			continue
		var held := false
		for box: Array in by_id["sr_carcass_4x4_a"].boxes:
			held = held or (absf(point.x - box[0]) < box[3] * 0.5 + 0.3 and absf(point.z - box[2]) < box[5] * 0.5 + 0.3)
		if not held:
			bare += 1
	_check("the carcass's wings have nothing to walk through past its boxes", bare, 0)
	# The long jaw of its skull reaches out past the ribs.
	bare = 0
	for point: Vector3 in models["sr_carcass_4x4_a"]:
		if point.z > -13.0 or absf(point.x) > 4.0 or point.y <= 0.8 or point.y >= 2.0:
			continue
		var held := false
		for box: Array in by_id["sr_carcass_4x4_a"].boxes:
			held = held or (absf(point.x - box[0]) < box[3] * 0.5 + 0.3 and absf(point.z - box[2]) < box[5] * 0.5 + 0.3)
		if not held:
			bare += 1
	_check("the snout of the carcass's skull has nothing to walk through", bare, 0)

	for s: int in AWKWARD:
		var layout: LevelGenerator.Layout = _planet.generator.call(s, pieces,
			Level.rules_of(s, {"planet": ID, "stage": 2, "seed": s}))
		var count := {}
		var hanging := {}
		for placement: Dictionary in layout.placements:
			if placement.kind != "piece" or not by_id.has(placement.id):
				continue
			count[placement.id] = int(count.get(placement.id, 0)) + 1
			# Beyond the border of the map the land goes down under the cloud.
			if maxf(absf(placement.center.x), absf(placement.center.z)) > layout.map_half():
				continue
			var at := Transform3D(Basis(Vector3.UP, int(placement.rot) * LevelPieceDef.QUARTER),
				placement.center + Vector3(0.0, placement.lift, 0.0))
			# The underside of the model, metre by metre.
			var feet := {}
			for point: Vector3 in models[placement.id]:
				var w := at * point
				var cell := Vector2i(floori(w.x), floori(w.z))
				if not feet.has(cell) or w.y < (feet[cell] as Vector3).y:
					feet[cell] = w
			for w: Vector3 in feet.values():
				if w.y - float(placement.lift) <= 0.3 and w.y - layout.terrain_at(w.x, w.z) > HOVER:
					hanging[placement.id] = true
		# A sheet of litter is tens of metres wide: drawn flat at one height, most of it would be under the ground.
		var sheets: Array = layout.placements.filter(func(p: Dictionary) -> bool: return p.id == "sr_floor_3x3_a")
		_check("seed %d: litter is strewn, to be laid over the relief, at places on the map" % s, [not sheets.is_empty(),
			sheets.all(func(p: Dictionary) -> bool: return p.kind == "litter" and (p.center as Vector3).is_finite())],
			[true, true])
		# It reads as a small arch: many of them made the great one a common sight.
		_check("seed %d: the rock eye is a rare sight" % s, int(count.get("sr_eye_2x2_a", 0)) <= 4, true)
		_check("seed %d: every giant stands once" % s, ONCE.filter(func(i: String) -> bool:
			return int(count.get(i, 0)) != 1), [])
		_check("seed %d: nothing hangs over the ground" % s, hanging.keys(), [])


func _check_cliffs() -> void:
	var pieces := PlanetDef.pieces_of(_planet)
	for s: int in DRAWN:
		var layout: LevelGenerator.Layout = _planet.generator.call(s, pieces,
			Level.rules_of(s, {"planet": ID, "stage": 2, "seed": s}))
		var skin: Node3D = Cliffs.build(layout)
		var looked := 0
		var walled := 0
		var deep := 0
		var into := 0
		var sloped := 0
		var aside := 0
		for child in skin.get_children():
			var arrays: Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			# One face in twenty.
			for k in range(0, points.size() - 2, 60):
				var p := (points[k] + points[k + 1] + points[k + 2]) / 3.0
				var ground := layout.terrain_at(p.x, p.z)
				var facing := Vector2(normals[k].x, normals[k].z)
				var down := Vector2(layout.terrain_at(p.x - 3.0, p.z) - layout.terrain_at(p.x + 3.0, p.z),
					layout.terrain_at(p.x, p.z - 3.0) - layout.terrain_at(p.x, p.z + 3.0))
				if facing.length() >= 0.6 and down.length() >= 2.0:
					sloped += 1
					if absf(facing.angle_to(down)) > deg_to_rad(75.0):
						aside += 1
				if p.y - ground < 0.4 or p.y - ground > 1.8:
					continue
				looked += 1
				if _walks(layout, p, ground):
					into += 1
				if not _near(layout, p, 3.0, func(h: float, r: float) -> bool: return absf(h - ground) > r * FOOT):
					walled += 1
				if not _near(layout, p, 1.2, func(h: float, _r: float) -> bool: return h >= p.y):
					deep += 1
		_check("seed %d: the rock drawn walls off no open ground" % s, walled < looked * WALLED, true)
		_check("seed %d: ... and hardly reaches past what stops a walker" % s, deep < looked * DEEP, true)
		_check("seed %d: ... nor far into ground that walks" % s, into < looked * INTO, true)
		_check("seed %d: ... and takes its light as the face it stands on" % s, aside < sloped * ASIDE, true)
		print("      of %d faces: %d walled, %d deep, %d into; %d of %d turned aside" % [looked, walled, deep, into,
			aside, sloped])
		skin.free()


func _check_walk_in() -> void:
	var pieces := PlanetDef.pieces_of(_planet)
	for s: int in WALKED:
		var layout: LevelGenerator.Layout = _planet.generator.call(s, pieces,
			Level.rules_of(s, {"planet": ID, "stage": 2, "seed": s}))
		var skin: Node3D = Cliffs.build(layout)
		var looked := 0
		var sunk := 0
		var buried := 0
		for child in skin.get_children():
			# Not the hanging straw.
			if (child as MeshInstance3D).visibility_range_end > 0.0:
				continue
			var arrays: Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			# A third of the faces.
			for k in range(0, points.size() - 2, 9):
				var p := (points[k] + points[k + 1] + points[k + 2]) / 3.0
				var out := Vector2(normals[k].x, normals[k].z)
				if out.length() < 0.6 or maxf(absf(p.x), absf(p.z)) > layout.map_half():
					continue
				var deep := _walked_in(layout, p, out.normalized())
				if deep == -INF:
					continue
				looked += 1
				sunk += 1 if deep > 0.3 else 0
				buried += 1 if deep > 0.6 else 0
		_check("seed %d: a walker goes no further than 0.3 m into the rock" % s, sunk < looked * SUNK, true)
		_check("seed %d: ... and is nowhere buried in it" % s, buried < looked * BURIED, true)
		print("      of %d faces: %d sunk, %d buried" % [looked, sunk, buried])
		skin.free()


## How far past the rock at `p`, which faces `out`, a walker coming at it gets; -INF where the rock is not at the
## height of their body.
func _walked_in(layout: LevelGenerator.Layout, p: Vector3, out: Vector2) -> float:
	var from := Vector2(p.x, p.z)
	var at := 3.0
	var h := layout.terrain_at(from.x + out.x * at, from.y + out.y * at)
	if h > p.y - 0.3:
		return -INF
	while at > -4.0:
		var next := from + out * (at - 0.2)
		var rise := layout.terrain_at(next.x, next.y)
		if rise - h > 0.2:
			break
		at -= 0.2
		h = rise
	if p.y - h < 0.3 or p.y - h > 1.8:
		return -INF
	return -at - CAPSULE


## Whether all the ground half a metre round `p` is as low as under it, so that a walker stands there.
func _walks(layout: LevelGenerator.Layout, p: Vector3, ground: float) -> bool:
	for d in 8:
		var q := Vector2.from_angle(d * TAU / 8.0) * 0.5
		if absf(layout.terrain_at(p.x + q.x, p.z + q.y) - ground) >= 0.5:
			return false
	return true


## Whether the ground somewhere within `reach` of `p` answers `what` (its height, how far out it is).
func _near(layout: LevelGenerator.Layout, p: Vector3, reach: float, what: Callable) -> bool:
	for step in 4:
		var r := reach * (step + 1) / 4.0
		for d in 16:
			var q := Vector2.from_angle(d * TAU / 16.0) * r
			if what.call(layout.terrain_at(p.x + q.x, p.z + q.y), r):
				return true
	return false


static func _points(node: Node, at: Transform3D, out: PackedVector3Array) -> void:
	# A shape of land keeps its ground in the model too, which the level takes away.
	if node.name == "terrain":
		return
	if node is Node3D:
		at = at * (node as Node3D).transform
	var shown := node as MeshInstance3D
	if shown and shown.mesh:
		for surface in shown.mesh.get_surface_count():
			for point: Vector3 in shown.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				out.append(at * point)
	for child in node.get_children():
		_points(child, at, out)


## The device: five on the map, reached, and broken one after another.
func _check_clutches() -> void:
	var server := _world.level
	for s: int in SEEDS:
		var level := Level.new()
		_world.add_child(level)
		level.build(s, false, {"planet": ID})
		_world.level = level
		_world.rng.seed = s
		_world.stages.info.seed = s
		_world.objects.spawn()
		var found := _clutches()
		var side := int(level.map_half * 2.0)
		var heights := PackedFloat32Array()
		heights.resize(side * side)
		for j in side:
			for i in side:
				heights[j * side + i] = level.height_at(-level.map_half + i + 0.5, -level.map_half + j + 0.5)
		var seen := _walk(heights, side, true)
		var apart := INF
		for a in found.size():
			for b in a:
				apart = minf(apart, Vector2(found[a].pos.x, found[a].pos.z).distance_to(Vector2(found[b].pos.x, found[b].pos.z)))
		_check("seed %d: five clutches, apart, each walked to" % s, [found.size(), apart >= Clutches.APART - 0.1,
			found.all(func(o: Dictionary) -> bool: return _reached(level, seen, o.pos))], [5, true, true])
		_world.objects._clear()
		_world.level = server
		level.free()
	_world.stages.info.seed = SEEDS[0]
	_world.objects.spawn()

	var a := _world._join_player(1, "A", "")
	var b := _world._join_player(2, "B", "")
	for p: Player in [a, b]:
		p.set_process(false)
	_world.enemies_frozen = true
	var clutches := _clutches()
	_check("a hint tells how many are whole", InteractHint.text(_world, a) is String, true)
	var before := _world.enemies.alive_count
	_world.enemies.step(DT)
	_check("left alone, nothing hatches", _world.enemies.alive_count, before)
	for i in 4:
		a.position = clutches[i].pos
		_world.objects.use(a, clutches[i])
		_check("clutch %d breaks, %d left" % [i + 1, 4 - i], [clutches[i].used, clutches[4].state.get("left"),
			_world.objects.last_note.slice(1)], [true, 4 - i, ["STORM_CLUTCH_BROKEN", [4 - i]]])
		var alive := _world.enemies.alive_count
		_step(Clutches.CRY_AFTER + 0.2)
		_check("... and wakes those near", _world.enemies.alive_count - alive >= 4, true)
		_check("... with no mother yet", _mother(), -1)
	_world.objects.use(a, clutches[0])
	_check("a broken clutch is broken once", _world.objects.last_note.slice(1), ["STORM_CLUTCH_BROKEN", [1]])
	_world.objects.use(a, clutches[4])
	_check("the last one is told as such", _world.objects.last_note.slice(1), ["STORM_CLUTCH_LAST", []])
	_step(Clutches.MOTHER_AFTER + 0.2)
	var slot := _mother()
	_check("the mother comes", slot >= 0, true)
	if slot < 0:
		return
	_check("... as a mini-boss fight", _world.boss_fight.fight_of(slot) >= 0, true)
	_check("... stronger for two players", _world.enemies.max_hp[slot] > Content.enemies[Clutches.MOTHER].health * 1.5 * Dials.of("boss_health"), true)
	var items := _world.pickups.list.size()
	_world.on_killed({"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, {})
	var thrown: Array = _world.pickups.list.values().slice(items)
	_check("she leaves every living player a red or an epic item", [thrown.size(), thrown.all(func(p: Dictionary) -> bool:
		return Content.items[p.item].rarity in ["epic", "red"])], [2, true])
	_world.enemies_frozen = false


## A client's level of the same seed: the same ground and the same things on it, with its own sky.
func _check_client() -> void:
	_world.objects._clear()
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes,
		level.layout.placements == server.layout.placements], [true, true, true])
	_check("its air is the planet's", level.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
	_check("it stands over a sea of cloud", level.get_node_or_null("RoostSky") != null, true)
	var land := level.get_node_or_null("FarGround") as Node3D
	_check("... with no land beyond its edge", land != null and land.visible, false)
	level.free()
	# What the client draws of the device: the clutch whole and broken, and what the mother wears.
	var clutch: MapObjectDef = Content.map_objects[Clutches.CLUTCH]
	var node := Node3D.new()
	add_child(node)
	var whole := clutch.look.call(clutch) as Node3D
	whole.name = "Look"
	node.add_child(whole)
	clutch.update.call(node, {"used": true})
	_check("a broken clutch looks broken", [whole.visible, node.get_child_count()], [false, 2])
	var body := ViewNodes.make(Content.enemies[Clutches.MOTHER].view, node, {})
	_check("the mother's body is made, with two wings", body != null
		and body.find_child("wing_l", true, false) != null and body.find_child("wing_r", true, false) != null, true)
	if body:
		body.free()
	node.free()


func _clutches() -> Array:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == Clutches.CLUTCH)


func _mother() -> int:
	var e := _world.enemies
	for i in e.size:
		if e.alive[i] == 1 and e.def_of(i).id == Clutches.MOTHER:
			return i
	return -1


func _step(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_world._run_delayed(DT)


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


## The most the ground differs over a rectangle.
func _spread(layout: LevelGenerator.Layout, rect: Rect2) -> float:
	var low := INF
	var high := -INF
	var x := rect.position.x
	while x <= rect.end.x:
		var z := rect.position.y
		while z <= rect.end.y:
			low = minf(low, layout.terrain_at(x, z))
			high = maxf(high, layout.terrain_at(x, z))
			z += 1.0
		x += 1.0
	return high - low


func _share(heights: PackedFloat32Array, from: float, to: float) -> float:
	var n := 0
	for h in heights:
		if h >= from and h <= to:
			n += 1
	return float(n) / heights.size()


## Points (1 m apart) joined to the spawn: `from_spawn` those walked to from it, else those it can be walked to from. Up by no
## more than `step`, down by anything.
func _walk(heights: PackedFloat32Array, side: int, from_spawn: bool, step: float = Reachability.STEP) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var h := heights[k]
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1:
				continue
			var rise := heights[n] - h if from_spawn else h - heights[n]
			if rise > step:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector3) -> bool:
	var side := int(level.map_half * 2.0)
	var i := clampi(floori(p.x + level.map_half), 0, side - 1)
	var j := clampi(floori(p.z + level.map_half), 0, side - 1)
	for dj in [0, -1, 1]:
		for di in [0, -1, 1]:
			if seen[clampi(j + dj, 0, side - 1) * side + clampi(i + di, 0, side - 1)] == 1:
				return true
	return false


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
