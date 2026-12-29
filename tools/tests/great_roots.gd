extends Node
## The Great Roots: the planet is registered; over many seeds the server and a client build the same ground, the
## landing and the boss's site are level, and the boss's site, the knots, the hollow's door and every spot a chest may
## take are walked to from the landing with the default jump. Then on a server: three knots and a closed door stand,
## the hollow cannot be walked into; each knot struck down opens a third of it and brings a pack; with all three down
## the hoard and the stele are walked to, give what they hold and the journal learns of it.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/great_roots.gd

const RootsPlan := preload("res://mods/core/roots_plan.gd")

const TIME_LIMIT := 420.0
const ID := "great_roots"
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 5151, 9090, 20261226, 3]
const SPOTS := 200
## A hero's height: nobody drops under a roof from higher than this below it.
const BODY := 1.6

var _frames := 0
var _failed := 0
var _planet: PlanetDef
var _world: World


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
	_check_registry()
	var made := {}
	for s: int in SEEDS:
		_check_seed(s, made)
	print("[test] great_roots: build %.0f ms on average" % (float(made.ms) / SEEDS.size()))
	_check_device()
	print("[test] great_roots: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Корневище", true])


func _check_seed(s: int, made: Dictionary) -> void:
	var tag := "seed %d: " % s
	var started := Time.get_ticks_msec()
	var level := Level.new()
	add_child(level)
	level.build(s, false, {"planet": ID})
	made["ms"] = int(made.get("ms", 0)) + Time.get_ticks_msec() - started
	var layout := level.layout
	var plan: Dictionary = layout.get_meta(RootsPlan.META, {})
	_check(tag + "it has its plan", plan.has("knots"), true)
	if not plan.has("knots"):
		level.free()
		return
	var again := RootsPlan.generate(s, PlanetDef.pieces_of(_planet), LevelGenerator.planet_rules(_planet))
	_check(tag + "the same ground from the same seed", [again.terrain == layout.terrain, again.boxes == layout.boxes,
		again.drawn_boxes == layout.drawn_boxes, again.barred == layout.barred,
		var_to_str(again.placements) == var_to_str(layout.placements)], [true, true, true, true, true])
	_check(tag + "the landing is level", _span(level, Rect2(-12.0, -12.0, 24.0, 24.0)) < 0.3, true)
	_check(tag + "the boss's site is level", _span(level, level.target_rect.grow(-1.0)) < 0.3, true)
	_check(tag + "... and nothing stands on it", _roofed(level, level.target_rect), false)

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to", _reached(level, seen, _on_floor(level, level.target_rect.get_center())), true)
	var knots: Array = plan.knots
	_check(tag + "three knots, all walked to", knots.map(func(k: Vector2) -> bool:
		return _reached(level, seen, _on_floor(level, k))), [true, true, true])
	var door: Vector2 = plan.door
	var facing: Vector2 = plan.facing
	_check(tag + "the door of the hollow is walked to", _reached(level, seen, _on_floor(level, door + facing * 4.0)), true)
	_check(tag + "... the hollow has a floor", _span(level, Rect2(door - facing * 6.0 - Vector2.ONE, Vector2.ONE * 2.0)) < 0.3, true)

	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	var climbed := 0
	for i in SPOTS:
		var p := level.chest_point(rng)
		if not _reached(level, seen, p):
			lost += 1
		if layout.is_barred(p.x, p.z):
			climbed += 1
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost <= SPOTS / 100, true)
	_check(tag + "... none of them where nothing is put", climbed, 0)
	var stones := 0
	for i in 40:
		var p := level.ground_point(rng, 3.0)
		if not _reached(level, seen, p):
			stones += 1
	_check(tag + "spots for structures are reached", stones, 0)
	level.free()


## The knots, the door they hold shut, and what is behind it.
func _check_device() -> void:
	var level := _world.level
	var plan: Dictionary = level.layout.get_meta(RootsPlan.META, {})
	var p := _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_world._create_player(2, "T2", false, Vector3(3.0, 0.1, 0.0))
	Hooks.emit("run.started", {"world": _world, "seed": SEEDS[0], "resumed": false})
	var knots := _entities("root_knot")
	_check("three knots stand", knots.size(), 3)
	_check("... where the plan has them", knots.map(func(e: Dictionary) -> Vector2:
		return Vector2(e.position.x, e.position.z)), plan.knots)
	var doors: Array = _world.solids.list.values().filter(func(d: Dictionary) -> bool: return d.data.has("root_door"))
	_check("the door is closed in three parts", [doors.size(), doors.filter(func(d: Dictionary) -> bool: return d.open).size()],
		[3, 0])
	var hoard := _objects("root_hoard")
	var stele := _objects("root_stele")
	_check("one hoard and one stele", [hoard.size(), stele.size()], [1, 1])
	if knots.size() != 3 or hoard.size() != 1 or stele.size() != 1:
		return
	var shut := _walk(level)
	_check("... neither is walked to while the door stands", [_stands_by(level, shut, hoard[0].pos),
		_stands_by(level, shut, stele[0].pos)], [false, false])
	_check_views(doors)
	var parts: Array = []
	var open: Array = []
	var came: Array = []
	for knot: Dictionary in knots:
		var before := _world.enemies.hostile_count()
		_world.entities.hurt(knot.id, 1000.0, {"kind": "player", "id": 1})
		came.append(_world.enemies.hostile_count() - before)
		open.append(doors.filter(func(d: Dictionary) -> bool: return d.open).size())
		parts.append(_entities("root_knot_broken").size())
	_check("each knot struck down opens another third", open, [1, 2, 3])
	_check("... and is left broken", [parts, _entities("root_knot").size()], [[1, 2, 3], 0])
	_check("... and the forest near it stirs, more each time, more for two", came, [5, 6, 7])
	_check("the top goes first", doors.filter(func(d: Dictionary) -> bool: return d.data.root_door == 2)[0].open, true)
	var seen := _walk(level)
	_check("the hoard and the stele are walked to then", [_stands_by(level, seen, hoard[0].pos),
		_stands_by(level, seen, stele[0].pos)], [true, true])
	var thrown := _world.pickups.list.size()
	p.position = hoard[0].pos
	_world.objects.use(p, hoard[0])
	var rewards: Array = _world.pickups.list.values().slice(thrown)
	_check("the hoard holds a sure reward for each player", [rewards.size(), rewards.all(func(d: Dictionary) -> bool:
		return Content.items[d.item].rarity in ["epic", "red"])], [2, true])
	var journal := _world.stats.journal
	journal._pending.clear()
	p.position = stele[0].pos
	_world.objects.use(p, stele[0])
	_check("the stele is read for the whole team", [journal._pending.get(1), journal._pending.get(2)],
		[["object:root_stele"], ["object:root_stele"]])
	_check("... and coming here and reading it are records", [_record("planet:great_roots"), _record("object:root_stele")],
		["great_roots_arrive", "great_roots_stele"])
	_world._clear_level()
	_check("nothing of it is left behind", [_world.entities.list.size(), _world.solids.list.size()], [0, 0])


## What a client makes of them: the knots and the living wood have their own looks.
func _check_views(doors: Array) -> void:
	for id: String in ["root_knot", "root_knot_broken"]:
		var def: EntityDef = Content.entities[id]
		var node: Node3D = def.view.call(def, {"state": {"at": 0.0}})
		add_child(node)
		_check(id + " is drawn", node.get_child_count() > 0, true)
		node.queue_free()
	for d: Dictionary in doors:
		var ctx := {"world": _world, "solid": d, "node": Node3D.new(), "cancel": false}
		add_child(ctx.node)
		Hooks.emit("solid.draw", ctx)
		_check("a part of the door is drawn as living wood", [ctx.cancel, ctx.node.get_child_count()], [true, 1])
		ctx.node.queue_free()


func _entities(def_id: String) -> Array:
	return _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == def_id)


func _objects(kind: String) -> Array:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == kind)


func _record(found_by: String) -> String:
	for def: RecordDef in Content.records.values():
		if def.found_by == found_by and Describe.t(def.title_key) != def.title_key \
				and Describe.t(def.text_key) != def.text_key:
			return def.id
	return ""


## How much the ground under `rect` differs.
func _span(level: Level, rect: Rect2) -> float:
	var low := INF
	var high := -INF
	var z := rect.position.y
	while z <= rect.end.y:
		var x := rect.position.x
		while x <= rect.end.x:
			var h := level.height_at(x, z)
			low = minf(low, h)
			high = maxf(high, h)
			x += 2.0
		z += 2.0
	return high - low


func _roofed(level: Level, rect: Rect2) -> bool:
	for b: Array in level.layout.drawn_boxes:
		if rect.intersects(Rect2(b[0] - b[3] * 0.5, b[2] - b[5] * 0.5, b[3], b[5])):
			return true
	return false


func _on_floor(level: Level, at: Vector2) -> Vector3:
	return Vector3(at.x, level.height_at(at.x, at.y), at.y)


## Cells (1 m) walked to from the spawn: up by no more than a jump, down by anything, but not through or past a roof.
func _walk(level: Level) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	var roofs := PackedFloat32Array()
	roofs.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-half + i + 0.5, -half + j + 0.5)
			# Where a roof begins, whether or not anybody fits under it (Level.ceiling says nothing of a low one).
			var roof: Variant = level.roofs.get(level._cell_of(-half + i + 0.5, -half + j + 0.5))
			roofs[j * side + i] = INF if roof == null else (roof as Vector2).x
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var up := heights[k] + Reachability.STEP
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1 or heights[n] > up:
				continue
			# From too high to pass below the roof over the next cell, down to what lies under it.
			if heights[n] < roofs[n] and heights[k] + BODY > roofs[n]:
				continue
			seen[n] = 1
			queue.append(n)
	return seen


## Whether a hero walks to the floor beside what stands at `p`: the walls of the hollow around it do not count.
func _stands_by(level: Level, seen: PackedByteArray, p: Vector3) -> bool:
	var side := int(level.map_half * 2.0)
	var floor_y := level.layout.terrain_at(p.x, p.z)
	for dj in range(-3, 4):
		for di in range(-3, 4):
			var i := clampi(floori(p.x + level.map_half) + di, 0, side - 1)
			var j := clampi(floori(p.z + level.map_half) + dj, 0, side - 1)
			if seen[j * side + i] == 1 and level.height_at(-level.map_half + i + 0.5, -level.map_half + j + 0.5) < floor_y + 1.0:
				return true
	return false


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
	if got != want:
		_failed += 1
		printerr("[test] great_roots: %s: %s != %s" % [what, got, want])
