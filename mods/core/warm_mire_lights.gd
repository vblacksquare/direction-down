extends RefCounted
## The wandering lights of the Warm Mire (planet_warm_mire.gd). Each goes out over the bog along its own way, laid by the
## land (warm_mire_land.gd). There is an honest way to tell them apart:
##  * a true light keeps its own hours. It sets out, goes to a hidden islet where a cache lies, stands over it, goes out
##    and comes again, whether anybody follows or not. Once the cache is opened it does not come back;
##  * a false light waits for you. It moves only while somebody is near, stops and hangs when they fall behind, and when
##    it has led them out into the bog it goes out, and what lies under the water gets up round them.
## The water knows too: a true light lies in it, a false one has no reflection (warm_mire_light_view.gd).
##
## A light is an entity of the mod. Where it is follows from its state and the run's clock alone (where), so the server
## and every client see the same light and nothing is sent while it moves; a false light's state changes only when it
## starts, stops or springs. The looks of it are warm_mire_light_view.gd's.
##
## state: {"honest", "path": [points], "phase": seconds}; a true one also {"out": since when it is gone for good}, a
## false one {"s": metres along the path at "t0" (run time), "going", "sprung": when (run time)}.

const Land := preload("warm_mire_land.gd")

const WISP := "mire_wisp"
const CACHE := "mire_cache"
## Metres above the ground or the water that the light hangs.
const HEIGHT := 1.35
## The way is laid with a point at least this often, metres.
const STRIDE := 3.0
## A true light: how fast it goes, how long it stands over its cache and how long it stays away, seconds.
const TRUE_SPEED := 2.6
const LINGER := 9.0
const DARK := 7.0
## A false light: how fast it leads, how near somebody must be for it to go on, how far before it stops to wait, and how
## near the end of its way they must have followed for the ambush.
const FALSE_SPEED := 3.6
const NEAR := 11.0
const LOSE := 15.0
const SPRING := 13.0
## Left alone this long with nobody within FORGET metres, a false light goes back to where it began.
const FORGET_AFTER := 25.0
const FORGET := 40.0
## Seconds it takes a light to kindle and to die.
const FADE := 1.2


static func register(api: ModApi, planet: String) -> void:
	# It reads this file's numbers, so it is loaded here rather than preloaded: no circle.
	var view: GDScript = load("res://mods/core/warm_mire_light_view.gd")
	api.sound({"id": "mire_wisp", "files": ["level/warm_mire/sounds/wisp_loop.wav"], "volume_db": -12.0, "loop": true,
		"pitch_random": 0.0, "volume_random_db": 0.0, "max_distance": 34.0})
	api.sound({"id": "mire_wisp_gone", "subtitle": "CAPTION_MIRE_WISP_GONE",
		"files": ["level/warm_mire/sounds/wisp_gone.wav"], "volume_db": -2.0, "priority": 1, "pitch_random": 0.02,
		"max_distance": 80.0})
	api.entity({"id": WISP, "health": 0.0, "radius": 0.4, "height": 2.0, "mark": "",
		"tick": func(world: World, e: Dictionary, delta: float) -> void: _tend(world, e, delta),
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.light(entity)})
	api.map_object({"id": CACHE, "count": 0, "placement": "ground", "model": "models/chest.glb", "mark": "",
		"sound": "chest_open", "body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.17, 0.13, 0.07),
		"trim": Color(0.5, 0.45, 0.3), "rarity": "green", "per_player": true, "gold": 18.0,
		"rarities": {"white": 208.0 / 3.0, "green": 80.0 / 3.0, "red": 4.0}, "roll_tier": "chest"})
	# A run gone on with from a save starts this way too, on a level built afresh.
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_kindle(ctx.world, planet))
	api.on("level.changed", func(ctx: Dictionary) -> void: _kindle(ctx.world, planet))
	api.on("object.used", _opened)


# --- Where a light is -----------------------------------------------------------------------------------------------

static func length_of(path: Array) -> float:
	var out := 0.0
	for i in path.size() - 1:
		out += (path[i] as Vector3).distance_to(path[i + 1])
	return out


## The point `s` metres along the path.
static func along(path: Array, s: float) -> Vector3:
	var left := maxf(s, 0.0)
	for i in path.size() - 1:
		var from: Vector3 = path[i]
		var to: Vector3 = path[i + 1]
		var d := from.distance_to(to)
		if left <= d and d > 0.0:
			return from.lerp(to, left / d)
		left -= d
	return path[path.size() - 1]


## Metres a false light has come along its way at `time`.
static func led(state: Dictionary, time: float) -> float:
	var s := float(state.get("s", 0.0))
	if state.get("going", false):
		s += maxf(time - float(state.get("t0", 0.0)), 0.0) * FALSE_SPEED
	return minf(s, length_of(state.path))


## {"at": where the light hangs, "shown": how bright, 0 to 1} at `time` of the run.
static func where(state: Dictionary, time: float) -> Dictionary:
	var path: Array = state.get("path", [])
	if path.size() < 2:
		return {"at": Vector3.ZERO, "shown": 0.0}
	var phase := float(state.get("phase", 0.0))
	var at: Vector3
	var shown := 1.0
	if state.get("honest", false):
		var walk := length_of(path) / TRUE_SPEED
		var t := fposmod(time + phase, walk + LINGER + DARK)
		if t < walk:
			at = along(path, t * TRUE_SPEED)
			shown = clampf(t / FADE, 0.0, 1.0)
		else:
			at = path[path.size() - 1]
			shown = clampf((walk + LINGER - t) / FADE, 0.0, 1.0)
		if state.has("out"):
			shown = minf(shown, clampf(1.0 - (time - float(state.out)) / FADE, 0.0, 1.0))
	else:
		at = along(path, led(state, time))
		if state.has("sprung"):
			shown = clampf(1.0 - (time - float(state.sprung)) / FADE, 0.0, 1.0)
	# It bobs and sways as it goes, never quite still.
	at += Vector3(sin(time * 1.3 + phase) * 0.22, sin(time * 2.1 + phase * 2.0) * 0.16, cos(time * 1.7 + phase) * 0.22)
	return {"at": at, "shown": shown}


## The way of a light as it flies it: along its trail, at its height over the ground or the water all the way, up
## the banks and down again. A point every few metres; each takes the highest ground of it and its two neighbours, so
## that the straight line between two never dips into what lies between, and the climb is gentle.
static func way(level: Level, points: PackedVector2Array) -> Array:
	var flat := PackedVector2Array([points[0]])
	for i in points.size() - 1:
		var parts := maxi(ceili(points[i].distance_to(points[i + 1]) / STRIDE), 1)
		for k in range(1, parts + 1):
			flat.append(points[i].lerp(points[i + 1], float(k) / parts))
	var ground := PackedFloat32Array()
	for p in flat:
		ground.append(maxf(level.layout.terrain_at(p.x, p.y), Land.LEVEL))
	var high := PackedFloat32Array()
	for i in flat.size():
		high.append(maxf(maxf(ground[maxi(i - 1, 0)], ground[i]), ground[mini(i + 1, flat.size() - 1)]))
	var out: Array = []
	for i in flat.size():
		var y := (high[maxi(i - 1, 0)] + high[i] + high[mini(i + 1, flat.size() - 1)]) / 3.0
		out.append(Vector3(flat[i].x, maxf(y, ground[i]) + HEIGHT, flat[i].y))
	return out


# --- Server ---------------------------------------------------------------------------------------------------------

## The lights and the caches of the level that has just begun, if it is this planet's.
static func _kindle(world: World, planet: String) -> void:
	if str(world.level_info().get("planet", "")) != planet:
		return
	var layout := world.level.layout
	if not layout.has_meta("mire"):
		return
	var trails: Array = layout.get_meta("mire").trails
	for trail: Dictionary in trails:
		var path := way(world.level, trail.path)
		var honest: bool = trail.honest
		var state := {"honest": honest, "path": path, "phase": trail.phase}
		if not honest:
			state.merge({"s": 0.0, "going": false})
		var id := world.entities.spawn(WISP, path[0], {"state": state})
		if id < 0 or not honest:
			continue
		var end: Vector3 = path[path.size() - 1]
		var spot := Vector3(end.x, world.level.height_at(end.x, end.z), end.z)
		world.entities.info(id).memory.cache = world.objects.add(CACHE, spot)


## A cache was opened: the light that led to it is not seen again.
static func _opened(ctx: Dictionary) -> void:
	if str(ctx.get("def_id", "")) != CACHE:
		return
	var world: World = ctx.world
	for e: Dictionary in world.entities.list.values():
		if e.def == WISP and e.memory.get("cache", -1) == ctx.id and not e.state.has("out"):
			var state: Dictionary = e.state.duplicate()
			state.out = world.run_time
			world.entities.set_state(e.id, state)


static func _tend(world: World, e: Dictionary, delta: float) -> void:
	var state: Dictionary = e.state
	if state.get("honest", true) or state.has("sprung"):
		return
	var time := world.run_time
	var s := led(state, time)
	var at := along(state.path, s)
	var nearest := INF
	for p: Player in world.players.values():
		if p.alive:
			nearest = minf(nearest, Vector2(p.position.x - at.x, p.position.z - at.z).length())
	var memory: Dictionary = e.memory
	memory.alone = 0.0 if nearest < FORGET else float(memory.get("alone", 0.0)) + delta
	var ended := s >= length_of(state.path) - 0.05
	var next := state.duplicate()
	if ended and nearest < SPRING:
		next.merge({"s": s, "going": false, "sprung": time}, true)
		_spring(world, at)
	elif not state.going and not ended and nearest < NEAR:
		next.merge({"s": s, "t0": time, "going": true}, true)
	elif state.going and (nearest > LOSE or ended):
		next.merge({"s": s, "going": false}, true)
	elif s > 0.0 and float(memory.alone) > FORGET_AFTER:
		next.merge({"s": 0.0, "going": false}, true)
	else:
		return
	world.entities.set_state(e.id, next)


## What waits where a false light ends: more of it for a larger party, and on a harder run something that drags under.
static func _spring(world: World, at: Vector3) -> void:
	var party := maxi(world.players.size(), 1)
	var guests: Array[String] = []
	for i in 2 + party:
		guests.append("spider")
	for i in 1 + party / 2:
		guests.append("coast_hopper")
	if world.difficulty >= 1.6:
		guests.append("coast_grabber")
	var turn := world.rng.randf() * TAU
	for i in guests.size():
		var p := at + Vector3(world.rng.randf_range(5.5, 8.5), 0.0, 0.0).rotated(Vector3.UP, turn + TAU * i / guests.size())
		p.y = world.level.height_at(p.x, p.z)
		world.director.put(guests[i], p)
