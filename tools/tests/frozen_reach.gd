extends Node
## The Frozen Reach: the planet is registered whole; levels of many seeds are the same on a server and on a client, the
## landing and the boss's site are level, nothing is wet, the walls of the land stand and have their ways through, and the
## boss, the great chest's lake and the spots chests may take are all walked to with the default jump. The great chest
## stands open for ten minutes after the landing to a party of one as of many, then holds its item in ice for good, and
## who joins late is told the same. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/frozen_reach.gd

const Geography := preload("res://mods/core/frozen_geography.gd")
const Chest := preload("res://mods/core/frozen_chest.gd")
const Air := preload("res://mods/core/frozen_air.gd")

const ID := "frozen_reach"
const SEEDS := [2, 11, 29, 47, 88, 131, 700, 1234, 4321, 9001]
## Seeds on which the shaping once left square steps or a landing with a landmark short.
const SHAPED := [1, 3, 4, 5, 9, 11]
## Seeds on which chests once stood inside the stone of a model, and decor hung over the land.
const STONY := [3, 5, 8, 10, 15, 17, 42]
## Where the vistas round the landing stand (LevelGenerator VISTA_WELCOME).
const WELCOME := [Vector2(-20, -40), Vector2(40, -20), Vector2(20, 40), Vector2(-40, 20)]
const SPOTS := 300
## How much the ground may rise over a metre and still be walked up (a slope of 35 degrees), and a wall begins.
const WALKED := 0.75

var _world: World
var _frames := 0
var _failed := 0
var _planet: PlanetDef
var _seed: int = SEEDS[0]
## Piece id -> [the faces of its solid, metre square of the piece -> the faces over it].
var _solids := {}
## Piece id -> the corners of each part of its decor that stands on the piece's own ground.
var _decors := {}


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = _seed)
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEEDS[0])
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	_check_climbs()
	for s: int in SEEDS:
		_check_seed(s)
	for s: int in SHAPED:
		_check_shaping(s)
	_check_chest()
	_check_client()
	_check_threads()
	for s: int in STONY:
		_check_stone(s)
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
	_check("it is on the journey", Journey.route().has(_planet.id), true)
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


## The blade of rock and the two tall pillars are known to the enemies' grid to their tops, which stand on stone that
## overlaps their boxes: without the boxes of their own the grid stopped under them.
func _check_climbs() -> void:
	for entry: Array in [["fr_vista_blade_2x2", Vector2(1.75, 0.25), 18.0], ["fr_vista_pillars_2x2", Vector2(-6.75, 0.25), 18.0],
			["fr_vista_pillars_2x2", Vector2(-2.25, 0.25), 18.0]]:
		var piece: LevelPieceDef = Content.level_pieces[entry[0]]
		var solid := PieceSolid.of(piece, ModFiles.scene(piece.glb))
		var at: Vector2 = entry[1]
		var i := floori(at.x / Level.HCELL + solid.columns * 0.5)
		var j := floori(at.y / Level.HCELL + solid.rows * 0.5)
		var top := solid.tops[j * solid.columns + i]
		_check("%s at %s: the grid goes to its top (%.1f m)" % [entry[0], at, top], top >= float(entry[2]), true)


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

	var gap := 0.0
	for lake: Dictionary in land.lakes:
		for k in 120:
			var angle := TAU * k / 120.0
			var p: Vector2 = lake.at + Vector2.from_angle(angle) * (float(lake.r) * Geography.shore(lake, angle) + 1.2)
			gap = maxf(gap, float(lake.y) - layout.terrain_at(p.x, p.y))
	_check(tag + "no lake's ice hangs over its shore (%.2f m)" % gap, gap < 0.5, true)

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


## What the shaping of the land must not leave behind: a landing with a landmark short, and square steps where
## something keeps its ground (more than 2 m up over a metre, away from the walls, where the ground
## before the shaping was gentle).
func _check_shaping(s: int) -> void:
	var tag := "seed %d: " % s
	var shape := _planet.shape
	_planet.shape = Callable()
	var bare := _level(s, false)
	_planet.shape = shape
	var level := _level(s, false)
	var layout := level.layout

	var marks := []
	for spot: Vector2 in WELCOME:
		for pl: Dictionary in layout.placements:
			if str(pl.id).begins_with("fr_vista") and pl.props and not marks.has(pl.id) \
					and Vector2(pl.center.x, pl.center.z).distance_to(spot) < 32.0:
				marks.append(pl.id)
				break
	_check(tag + "a landmark of its own each way from the landing", marks.size(), WELCOME.size())

	var ridge: PackedFloat32Array = layout.get_meta(Geography.RIDGE)
	var n := layout.samples()
	var steep := 0.0
	var was := bare.layout.terrain
	var now := layout.terrain
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			for next: int in [k + 1, k + n]:
				if ridge[k] <= 0.3 and ridge[next] <= 0.3 and absf(was[k] - was[next]) < 0.8:
					steep = maxf(steep, absf(now[k] - now[next]))
	_check(tag + "no square step left in a slope (%.2f m over a metre)" % steep, steep < 2.0, true)
	# A square pit is banks and walls that run dead straight along an axis; the generator's own pads are the measure
	# (with the banks cut along the rects there were three to five times as much).
	var cut := _ruled(layout, now, ridge)
	var own := _ruled(layout, was, ridge)
	_check(tag + "no straight square edge the generator did not draw (%d m of them, %d before)" % [cut, own], cut <= own * 1.5, true)
	_check_edges_of_decor(tag, level, bare.layout)
	bare.free()
	level.free()


## The snow a piece draws along a brow lies on the land along all of it: what lay on the ground before the planet
## shaped it is not left in the air at one side.
func _check_edges_of_decor(tag: String, level: Level, bare: LevelGenerator.Layout) -> void:
	var lifted := []
	for pl: Dictionary in level.layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind != "piece" or not pl.props or piece == null:
			continue
		var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), pl.center + Vector3(0.0, pl.lift, 0.0))
		for part: PackedVector3Array in _decor(level, piece):
			for v in part:
				var at := place * v
				if at.y - bare.terrain_at(at.x, at.z) <= 0.25 \
						and at.y - level.layout.terrain_at(at.x, at.z) > 0.75:
					lifted.append([pl.id, at.round()])
					break
	_check(tag + "no edge of decor is lifted off the land (%d parts)" % lifted.size(), lifted.slice(0, 3), [])


## Metres of steep ground (away from the walls) that runs straight along an axis for eight of them or more.
func _ruled(layout: LevelGenerator.Layout, ground: PackedFloat32Array, ridge: PackedFloat32Array) -> int:
	var n := layout.samples()
	var total := 0
	for way: Array in [[1, n], [n, 1]]:
		var across: int = way[0]
		var along: int = way[1]
		for i in n - 1:
			var run := 0
			var falls := 0.0
			for j in range(1, n):
				var steep := 0.0
				if j < n - 1:
					var k := i * across + j * along
					var rise := ground[k + across] - ground[k]
					if absf(rise) > 0.45 and absf(ground[k + along] - ground[k - along]) < 0.12 \
							and ridge[k] <= 0.05 and ridge[k + across] <= 0.05:
						steep = signf(rise)
				if steep != 0.0 and steep == falls:
					run += 1
					continue
				if falls != 0.0 and run >= 8:
					total += run
				falls = steep
				run = 1
	return total


## A level made ahead while a match goes on (LevelPrep.expect) stays on the thread that makes it.
func _check_threads() -> void:
	var layout := LevelGenerator.Layout.new()
	layout.parallel = false
	var me := OS.get_thread_caller_id()
	var here := Geography._field(layout, 64, func(_j: int) -> PackedFloat32Array:
		var row := PackedFloat32Array()
		row.resize(64)
		row.fill(1.0 if OS.get_thread_caller_id() == me else 0.0)
		return row)
	_check("shaping without the workers keeps to the calling thread", here.count(1.0), 64 * 64)


## What is left standing keeps its boxes: taking a neighbour out of the level takes nothing from it.
func _check_boxes(s: int, level: Level) -> void:
	var has := {}  # metre square -> the middles of the boxes in it
	for box: Array in level.layout.boxes:
		var at := Vector2(box[0], box[2])
		has.get_or_add(Vector2i(at.floor()), []).append(at)
	var lost := []
	for pl: Dictionary in level.layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind != "piece" or not pl.props or piece == null:
			continue
		for b: Array in piece.rotated_boxes(pl.rot):
			if b.size() > 6 and not bool(b[6]):
				continue
			var at := Vector2(pl.center.x + b[0], pl.center.z + b[2])
			var found := false
			for k in 9:
				for other: Vector2 in has.get(Vector2i(at.floor()) + Vector2i(k % 3 - 1, k / 3 - 1), []):
					found = found or other.distance_to(at) < 0.05
			if not found:
				lost.append([pl.id, at.round()])
	_check("seed %d: every block left standing keeps its boxes (%d lost)" % [s, lost.size()], lost.slice(0, 3), [])


## The planet's second object can be walked to, and it stands on its ice: beside a held shape, or out on a lake.
func _check_frozen_stone(s: int, world: World) -> void:
	var layout := world.level.layout
	var stone: Dictionary = world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == Chest.STONE)[0]
	var at := Vector2(stone.pos.x, stone.pos.z)
	var on_ice := (layout.get_meta(Geography.META).lakes as Array).any(func(lake: Dictionary) -> bool:
		return at.distance_to(lake.at) < float(lake.r) * 0.6 and absf(stone.pos.y - float(lake.y)) < 0.4) \
		or layout.placements.any(func(pl: Dictionary) -> bool:
			return str(pl.id).begins_with("fr_held") and at.distance_to(Vector2(pl.center.x, pl.center.z)) < 12.0)
	_check("seed %d: the frozen stone stands inside the border, on the ice (at %s)" % [s, at],
		[maxf(absf(at.x), absf(at.y)) < layout.map_half(), on_ice], [true, true])


func _object(kind: String) -> Array:
	return _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == kind)


## The run's clock at `time`, one tick of it heard by the mods.
func _at(time: float) -> void:
	_world.run_time = time
	Hooks.emit("run.tick", {"world": _world, "delta": 0.6, "time": time})


func _check_chest() -> void:
	PlanetDef.current = _planet
	_check("one great chest and one frozen stone stand on the planet",
		[_object(Chest.CHEST).size(), _object(Chest.STONE).size()], [1, 1])
	var chest: Dictionary = _object(Chest.CHEST)[0]
	var layout := _world.level.layout
	var place: Vector2 = layout.get_meta(Geography.META).chest
	_check("... the chest on its lake", Vector2(chest.pos.x, chest.pos.z).distance_to(place) < 0.1, true)
	var crowding := []
	var walled := []
	for o: Dictionary in _world.objects.list.values():
		var at := Vector2(o.pos.x, o.pos.z)
		if o.kind != Chest.CHEST and at.distance_to(place) <= Chest.KEEP:
			crowding.append(o.kind)
		if o.pos.y - layout.terrain_at(at.x, at.y) < 0.3 and Geography.on_wall(layout, at.x, at.y, 0.0):
			walled.append([o.kind, at])
	_check("... nothing crowds it, nothing stands in a wall", [crowding, walled.slice(0, 4)], [[], []])

	var p := _world._create_player(1, "T1", false, chest.pos + Vector3(2.0, 0.1, 0.0))
	_at(100.0)
	_check("the clock starts at the landing", [chest.state.get("landed"), chest.state.get("span")], [100.0, Chest.SPAN])
	_at(100.0 + Chest.TELL_AT + 1.0)
	_check("... the party is told of it", _world.objects.last_note[1], "FROST_CHEST_STANDS")
	_at(100.0 + Chest.SPAN - Chest.WARN + 1.0)
	_check("... and warned", _world.objects.last_note[1], "FROST_CHEST_SOON")
	_check("... still open", Chest.frozen(chest.state, _world.run_time), false)
	var hint: Callable = Content.map_objects[Chest.CHEST].hint
	_check("... the key's line says how long", str(hint.call(_world, p, chest)).ends_with("1:59"), true)
	var breath := Air._Breath.new()
	breath.planet = ID
	var before := _world.get_child_count()
	breath.tick(_world, 0.1)
	breath.tick(_world, 0.1)
	_check("a hero's breath is seen, one cloud at a time", _world.get_child_count() - before, 1)
	var pickups := _world.pickups.list.size()
	_world.objects.use(p, chest)
	_check("one hero alone opens it in time and gets a legendary or an epic item", [chest.used, _world.pickups.list.size() - pickups,
		(Content.items[_world.pickups.list.values()[-1].item] as ItemDef).rarity in ["epic", "red"]], [true, 1, true])

	# The same planet again, come to too late.
	_world.objects.spawn()
	chest = _object(Chest.CHEST)[0]
	_at(1000.0)
	_at(1000.0 + Chest.SPAN + 1.0)
	_check("late, it has frozen over, with a legendary or an epic item inside", [chest.state.get("frozen"),
		(Content.items[chest.state.item] as ItemDef).rarity in ["epic", "red"], _world.objects.last_note[1]], [true, true, "FROST_CHEST_FROZE"])
	_check("... named by the key's line", str(hint.call(_world, p, chest)).contains(
		Describe.label(Content.items[chest.state.item].name_key, chest.state.item)), true)
	var had := [_world.pickups.list.size(), p.items.duplicate()]
	_world.objects.use(p, chest)
	_check("... which nobody gets", [chest.used, _world.pickups.list.size(), p.items], [false, had[0], had[1]])
	var packed: Array = _world.objects.pack().filter(func(e: Array) -> bool: return e[2] == Chest.CHEST)[0]
	_check("... and who joins late is told the same", [packed[6].get("frozen"), packed[6].get("item"),
		packed[6].get("landed")], [true, chest.state.item, 1000.0])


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


## Nothing is set down inside what a model draws: what the party finds on the map, and the high places chests may take.
func _check_stone(s: int) -> void:
	_seed = s
	var world := World.new()
	add_child(world)
	world.setup_server(s)
	world.set_physics_process(false)
	var level := world.level
	var stones := []
	for pl: Dictionary in level.layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind == "piece" and pl.props and piece != null and not piece.boxes.is_empty():
			var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), pl.center + Vector3(0.0, pl.lift, 0.0))
			var half := Vector2(pl.size) * LevelPieceDef.BLOCK * 0.5
			stones.append([Rect2(Vector2(pl.center.x, pl.center.z) - half, half * 2.0), place.affine_inverse(),
				_solid(level, piece)])
	var spots := []
	for o: Dictionary in world.objects.list.values():
		spots.append([o.kind, o.pos])
	for p: Vector3 in level.high_points():
		spots.append(["a high place", p])
	var inside := []
	for spot: Array in spots:
		var at: Vector3 = spot[1] + Vector3(0.0, 0.5, 0.0)
		for stone: Array in stones:
			if (stone[0] as Rect2).has_point(Vector2(at.x, at.z)) and _within(stone[2], stone[1] * at):
				inside.append([spot[0], (spot[1] as Vector3).round()])
				break
	_check("seed %d: nothing is set down inside stone (%d of %d places)" % [s, inside.size(), spots.size()], inside.slice(0, 4), [])
	_check_boxes(s, level)
	_check_frozen_stone(s, world)
	_check_decor(s, level)
	world.free()


## What is only drawn hangs over nothing either: every part of a piece's decor that stands on the ground in its model
## stands on the level's, whether or not the piece kept its solid part.
func _check_decor(s: int, level: Level) -> void:
	var layout := level.layout
	var hanging := []
	for pl: Dictionary in layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if pl.kind != "piece" or piece == null:
			continue
		var place := Transform3D(Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), pl.center + Vector3(0.0, pl.lift, 0.0))
		for part: PackedVector3Array in _decor(level, piece):
			var low := INF
			var sum := Vector3.ZERO
			for v in part:
				var at := place * v
				low = minf(low, at.y - layout.terrain_at(at.x, at.z))
				sum += at
			var middle := sum / part.size()
			if low > 0.8 and maxf(absf(middle.x), absf(middle.z)) <= level.map_half:
				hanging.append([pl.id, middle.round(), snappedf(low, 0.1)])
	_check("seed %d: no decor hangs over the land (%d parts)" % [s, hanging.size()], hanging.slice(0, 3), [])


func _decor(level: Level, piece: LevelPieceDef) -> Array:
	if _decors.has(piece.id):
		return _decors[piece.id]
	var out := []
	var scene: PackedScene = level._scene_of(piece)
	if scene:
		var root := scene.instantiate()
		var ids := {}
		var up: Array[int] = []
		var corners := PackedVector3Array()
		var find := func(i: int) -> int:
			while up[i] != i:
				up[i] = up[up[i]]
				i = up[i]
			return i
		for node: Node in root.find_children("*_decor", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var faces := mi.transform * mi.mesh.get_faces()
			var of := PackedInt32Array()
			for v in faces:
				var key := Vector3i((v * 100.0).round())
				if not ids.has(key):
					ids[key] = corners.size()
					up.append(corners.size())
					corners.append(v)
				of.append(ids[key])
			for t in range(0, of.size(), 3):
				var a: int = find.call(of[t])
				up[find.call(of[t + 1])] = a
				up[find.call(of[t + 2])] = a
		var parts := {}
		for i in corners.size():
			parts.get_or_add(find.call(i), []).append(corners[i])
		for part: Array in parts.values():
			var low := INF
			for v: Vector3 in part:
				low = minf(low, v.y - _own_ground(piece, v.x, v.z))
			if low < 0.3:
				out.append(PackedVector3Array(part))
		root.free()
	_decors[piece.id] = out
	return out


## The height of a piece's own ground under a point of its model.
func _own_ground(piece: LevelPieceDef, x: float, z: float) -> float:
	var columns := piece.size.x * LevelPieceDef.STEPS + 1
	var rows := piece.size.y * LevelPieceDef.STEPS + 1
	var fx := clampf((x / LevelPieceDef.BLOCK + piece.size.x * 0.5) * LevelPieceDef.STEPS, 0.0, columns - 1.001)
	var fz := clampf((z / LevelPieceDef.BLOCK + piece.size.y * 0.5) * LevelPieceDef.STEPS, 0.0, rows - 1.001)
	var i := int(fx)
	var j := int(fz)
	var h := piece.heights
	return lerpf(lerpf(h[j * columns + i], h[j * columns + i + 1], fx - i),
		lerpf(h[(j + 1) * columns + i], h[(j + 1) * columns + i + 1], fx - i), fz - j)


func _solid(level: Level, piece: LevelPieceDef) -> Array:
	if not _solids.has(piece.id):
		var scene: PackedScene = level._scene_of(piece)
		var faces := PackedVector3Array() if scene == null else PieceSolid._faces(scene)
		var over := {}
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var b := faces[f + 1]
			var c := faces[f + 2]
			for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
				for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
					over.get_or_add(Vector2i(x, z), []).append(f)
		_solids[piece.id] = [faces, over]
	return _solids[piece.id]


## Is a point of a piece inside its model: an odd number of its faces over it.
func _within(solid: Array, p: Vector3) -> bool:
	var faces: PackedVector3Array = solid[0]
	var from := Vector3(p.x + 0.0014, p.y, p.z + 0.0007)
	var over := 0
	for f: int in solid[1].get(Vector2i(floori(p.x), floori(p.z)), []):
		if Geometry3D.ray_intersects_triangle(from, Vector3.UP, faces[f], faces[f + 1], faces[f + 2]) != null:
			over += 1
	return over % 2 == 1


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
