extends Node
## A planet of the base game, the Barren Fields: the planet is registered whole; levels of many seeds hold the yard, the
## mast, the farmsteads and the sown fields, can be walked on (the boss's site, every store and every spot a chest may
## take are reached from the spawn with the default jump), the landing and the boss's site are level and dry, and the
## server and a client build the same ground. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/barren_fields.gd

const ID := "barren_fields"
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 5000, 90210, 7, 4096]
const SPOTS := 200

var _world: World
var _frames := 0
var _failed := 0
var _planet: PlanetDef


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
	var built := 0
	for s: int in SEEDS:
		built += _check_seed(s)
	print("  build: %d ms a level" % (built / SEEDS.size()))
	_check_placements()
	_check_client()
	print("[test] barren_fields: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Голая Пашня", true])
	_check("it is not on the journey yet", _planet.journey_order, -1)
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("bf_")), true)
	_check("... enough of them", own.size() >= 20, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("bf_")), false)
	PlanetDef.current = _planet
	_check("its own scatter and horizon", [str(PlanetDef.dress("scatter").bush[0]).contains("barren_fields"),
		str(PlanetDef.dress("vista")[0].path).contains("barren_fields")], [true, true])


## One seed: what stands there, and that everything that matters can be walked to. Returns the milliseconds its build took.
func _check_seed(s: int) -> int:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	var from := Time.get_ticks_msec()
	level.build(s, false, {"planet": ID})
	var took := Time.get_ticks_msec() - from
	var layout := level.layout
	var count := {}
	for pl: Dictionary in layout.placements:
		count[pl.id] = int(count.get(pl.id, 0)) + 1
	_check(tag + "one mast and one ring of the ancients", [count.get("bf_mast_3x3", 0), count.get("bf_ruin_3x3", 0)], [1, 1])
	_check(tag + "one dead tree", count.get("bf_tree_2x2", 0), 1)
	var big := 0
	for id: String in ["bf_barn_2x2", "bf_house_long_2x2", "bf_silo_2x2"]:
		big += int(count.get(id, 0))
	_check(tag + "farmsteads stand (barns, long houses, silos)", big >= 5, true)
	var sown: Array = layout.notes.get("bf_sown", [])
	_check(tag + "four sown fields", sown.size(), 4)
	var half := level.map_half
	var apart := sown.all(func(f: Dictionary) -> bool:
		var at: Vector2 = f.store
		return at.length() >= 60.0 and absf(at.x) < half - 20.0 and absf(at.y) < half - 20.0)
	_check(tag + "... away from the landing and inside the map", apart, true)

	var flat: Array[float] = []
	for rect: Rect2 in [layout.spawn_rect, layout.target_rect]:
		var lo := INF
		var hi := -INF
		var x := rect.position.x
		while x <= rect.end.x:
			var z := rect.position.y
			while z <= rect.end.y:
				var y := layout.terrain_at(x, z)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				z += 1.0
			x += 1.0
		flat.append(snappedf(hi - lo, 0.01))
	_check(tag + "the landing and the boss's site are level", flat, [0.0, 0.0] as Array[float])
	_check(tag + "the boss's site is far from the landing", layout.target_rect.get_center().length() >= 130.0, true)

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	_check(tag + "every store is walked to", sown.all(func(f: Dictionary) -> bool:
		var at: Vector2 = f.store
		return _reached(level, seen, Vector3(at.x, level.height_at(at.x, at.y), at.y))), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	for i in SPOTS:
		if not _reached(level, seen, level.chest_point(rng)):
			lost += 1
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost <= SPOTS / 100, true)

	var again := Level.new()
	add_child(again)
	again.build(s, false, {"planet": ID})
	_check(tag + "the same seed, the same level", [again.heights == level.heights, again.layout.boxes == layout.boxes,
		again.layout.terrain == layout.terrain, again.layout.notes == layout.notes], [true, true, true, true])
	again.free()
	level.free()
	return took


## Chests, terminals, the exchanger, altars, nests and outposts find room among the fields.
func _check_placements() -> void:
	var server := _world.level
	var kinds := {}
	var camps := 0
	for s: int in SEEDS.slice(0, 4):
		var level := Level.new()
		_world.add_child(level)
		level.build(s, false, {"planet": ID})
		_world.level = level
		_world.rng.seed = s
		_world.stages.info.seed = s
		_world.objects.spawn()
		_world.camps.plan()
		for o: Dictionary in _world.objects.list.values():
			kinds[o.kind] = int(kinds.get(o.kind, 0)) + 1
		camps += _world.camps.list.size()
		_world.objects.spawn()
		_world.camps.clear()
		_world.level = server
		level.free()
	_world.stages.info.seed = SEEDS[0]
	_world.objects.spawn()
	_world.camps.plan()
	_check("the terminals, the exchanger, chests and altars were placed",
		["terminal", "exchanger", "chest_small", "altar_blood", "altar_chance", "altar_challenge"].filter(
			func(k: String) -> bool: return not kinds.has(k)), [])
	_check("... and nests and outposts", camps > 0, true)


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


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


func _check_client() -> void:
	_world.objects._clear()
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes],
		[true, true])
	_check("its air is the planet's", level.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
	var dressed := 0
	for node: Node in level.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i)
			if material is ShaderMaterial and (material as ShaderMaterial).shader.resource_path.ends_with("barren_fields_thing.gdshader"):
				dressed += 1
	_check("what the settlers made is painted", dressed > 0, true)
	level.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
