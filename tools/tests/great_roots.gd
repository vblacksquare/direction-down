extends Node
## The Great Roots: the planet is registered; over many seeds the server and a client build the same ground, the
## landing and the boss's site are level, and the boss's site, the knots, the hollow's door and every spot a chest may
## take are walked to from the landing with the default jump; the hollow cannot be got into while its door stands.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/great_roots.gd

const RootsPlan := preload("res://mods/core/roots_plan.gd")

const TIME_LIMIT := 420.0
const ID := "great_roots"
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 5151, 9090, 20261226, 3]
const SPOTS := 200

var _frames := 0
var _failed := 0
var _planet: PlanetDef


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	var made := {}
	for s: int in SEEDS:
		_check_seed(s, made)
	print("[test] great_roots: build %.0f ms on average" % (float(made.ms) / SEEDS.size()))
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


## Cells (1 m) walked to from the spawn: up by no more than a jump, down by anything.
func _walk(level: Level) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-half + i + 0.5, -half + j + 0.5)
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
	if got != want:
		_failed += 1
		printerr("[test] great_roots: %s: %s != %s" % [what, got, want])
