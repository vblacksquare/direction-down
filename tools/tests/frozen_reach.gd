extends Node
## The Frozen Reach: the planet is registered whole; levels of many seeds are the same on a server and on a client, the
## landing and the boss's site are level, nothing is wet, the walls of the land stand and have their ways through, and the
## boss, the great chest's lake and the spots chests may take are all walked to with the default jump. Exits with code 1
## if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/frozen_reach.gd

const Geography := preload("res://mods/core/frozen_geography.gd")

const ID := "frozen_reach"
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 4321, 9001]
const SPOTS := 300
## How much the ground may rise over a metre and still be walked up (a slope of 35 degrees), and a wall begins.
const WALKED := 0.75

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
	for s: int in SEEDS:
		_check_seed(s)
	_check_client()
	print("[test] frozen_reach: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	printerr("[test] FAILED: %s: got %s, want %s" % [what, got, want])


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name, a line and words for its border", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != "",
		PlanetDef.border_words_of(_planet) != ""], ["Стынь", true, true])
	_check("it is not on the journey yet", _planet.journey_order, -1)
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("fr_")), true)
	_check("... enough of them", own.size() >= 25, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("fr_")), false)
	_check("its fauna is of the game's own, and it has no boss of its own",
		_planet.fauna.keys().all(func(e: String) -> bool: return Content.enemies.has(e)), true)
	PlanetDef.current = _planet
	var textures: Dictionary = PlanetDef.dress("textures").terrain
	_check("its own ground", [str(textures.grass.albedo).contains("frozen_reach"), str(textures.rock.albedo).contains("frozen_reach")],
		[true, true])
	_check("its own scatter and horizon", [str(PlanetDef.dress("scatter").bush[0]).contains("frozen_reach"),
		str(PlanetDef.dress("vista")[0].path).contains("frozen_reach")], [true, true])


func _level(s: int, client: bool) -> Level:
	var level := Level.new()
	add_child(level)
	level.build(s, client, {"planet": ID})
	return level


func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := _level(s, false)
	var layout := level.layout
	var land: Dictionary = layout.get_meta(Geography.META, {})
	_check(tag + "the land is laid", land.has("chest") and land.has("lakes") and land.has("walls"), true)
	for site: Array in [["the landing", layout.spawn_rect], ["the boss's site", layout.target_rect]]:
		var rect: Rect2 = site[1]
		var lo := INF
		var hi := -INF
		var z := rect.position.y + 0.5
		while z < rect.end.y:
			var x := rect.position.x + 0.5
			while x < rect.end.x:
				var y := layout.terrain_at(x, z)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				x += 1.0
			z += 1.0
		_check(tag + site[0] + " is level (%.2f m)" % (hi - lo), hi - lo < 0.35, true)

	_check(tag + "no water anywhere: every lake is ice", Array(layout.water).all(func(y: float) -> bool: return y <= LevelGenerator.WATER_NONE), true)

	var seen := _walk(level)
	var target := layout.target_rect.get_center()
	_check(tag + "the boss's site is walked to", _reached(level, seen, Vector3(target.x, 0.0, target.y)), true)
	var chest: Vector2 = land.chest
	_check(tag + "the great chest's place is a long walk from the landing", chest.length() > 100.0, true)
	var lo := INF
	var hi := -INF
	for k in 24:
		for r: float in [2.0, 5.0, 9.0]:
			var p := chest + Vector2.from_angle(TAU * k / 24.0) * r
			lo = minf(lo, level.height_at(p.x, p.y))
			hi = maxf(hi, level.height_at(p.x, p.y))
	_check(tag + "... on flat ice, nothing standing on it (%.2f m)" % (hi - lo), hi - lo < 0.2, true)
	_check(tag + "... and walked to", _reached(level, seen, Vector3(chest.x, 0.0, chest.y)), true)

	var ridge: PackedFloat32Array = layout.get_meta(Geography.RIDGE)
	var walled := 0
	for h: float in ridge:
		if h > 2.0:
			walled += 1
	var share := float(walled) / (level.map_half * level.map_half * 4.0)
	_check(tag + "walls stand across the land (%.3f of it)" % share, share > 0.015 and share < 0.12, true)

	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost := 0
	for i in SPOTS:
		var spot := level.chest_point(rng)
		# A tower's lookout is climbed by steps a metre grid cannot follow: the game's own search finds the way up.
		if not _reached(level, seen, spot) and not (spot.y - layout.terrain_at(spot.x, spot.z) > 2.0
				and Reachability.from_ground(level, spot)):
			lost += 1
	_check(tag + "spots for chests are walked to (%d of %d lost)" % [lost, SPOTS], lost <= SPOTS / 33, true)
	level.free()


func _check_client() -> void:
	_world.objects._clear()
	for s: int in [SEEDS[0], SEEDS[3]]:
		var server := _level(s, false)
		var client := _level(s, true)
		_check("seed %d: a client builds the same ground" % s,
			[client.heights == server.heights, client.layout.boxes == server.layout.boxes,
			client.layout.get_meta(Geography.META).chest == server.layout.get_meta(Geography.META).chest], [true, true, true])
		_check("... in the planet's air", client.air.sun_pitch, float(_planet.atmosphere.sun_pitch))
		client.free()
		server.free()


## Cells (1 m) walked to from the spawn: up a slope or, onto what stands on the ground, by a jump; down by anything.
func _walk(level: Level) -> PackedByteArray:
	var side := int(level.map_half * 2.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	var stands := PackedByteArray()
	heights.resize(side * side)
	stands.resize(side * side)
	for j in side:
		for i in side:
			var x := -half + i + 0.5
			var z := -half + j + 0.5
			var k := j * side + i
			heights[k] = level.height_at(x, z)
			stands[k] = 1 if heights[k] - level.layout.terrain_at(x, z) > 0.2 else 0
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1:
				continue
			var up := Reachability.STEP if stands[n] == 1 or stands[k] == 1 else WALKED
			if heights[n] > heights[k] + up:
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
