extends RefCounted
## The hidden altar, the only way to the Threshold (planet_threshold.gd). It stands out in the fog, well past the border
## of the map: one more heap of the planet's own stones, the altar leaning against its far side. Two things give it away
## to those who walk along the edge: near it the words of the fog are other ones, and farther in the void comes through
## the air (void_altar_look.gd). It is on the last planet of every round, and now and then on the one before.
## Called upon, it takes a share of everybody's health for good, and a hole opens over it; whoever steps in then draws
## the whole party after them.
##
## It is on no map, has no voice and is in no journal: it is a secret the players find by themselves.

const Site := preload("threshold_site.gd")
const Look := preload("void_altar_look.gd")

const ID := "void_altar"
## The share of their full health it takes from everybody, until the end of the run: no healing and no card brings it
## back. Called upon again on a later planet, it takes the same share of what is left. It never kills.
const BLOOD := 0.3
## The stat that holds what it took, percent, and the source of it (World.set_modifier).
const TAKEN := "void_blood"
## After everything else that changes the health.
const LAST := 200
## The chance that it stands on the last planet but one of a round as well.
const EARLY := 0.3
## Seconds the hole takes to open, before anybody can step in.
const OPENING := 2.5
## Seconds between the first one stepping in and the party being gone, and how many are left once everybody alive is
## within GATHERED metres of it.
const LEAVING := 15.0
const READY := 3.0
const GATHERED := 9.0
const WATCH_EVERY := 0.25

## How near its words are heard, metres: just as far as the border, for those who walk along it.
const WORDS_REACH := 46.0

## Where it stands: metres past the border of the map, in the fog, and from the corners.
const OUT := Vector2(30.0, 42.0)
## As much of a shallower fog as it may take, and how much of its depth the place may differ by, metres.
const DEEPEST := 0.7
const CORNER := 24.0
## Where no such place is found: metres inside the border.
const INSIDE := Vector2(4.0, 14.0)
const TRIES := 240
## Of so many places that will do, the one where the planet's own rocks and ruins hide it best from those on the map: seen
## from so far inside the border, and so far to both sides, metres.
const CHOICE := 10
const SEEN_FROM := 10.0
const SEEN_ASIDE: Array[float] = [-44.0, -28.0, -14.0, 0.0, 14.0, 28.0, 44.0]
const FAR_TRIES := 24
## The way to it is looked at from so far, metres, at least from so far inside the border, and may climb or drop so much
## a metre. It is a straight one, but may come from aside, by one of these angles.
const WAY := 14.0
const WAY_INSIDE := 6.0
const WAY_ASIDE: Array[float] = [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9]
## ... and so far past it, where the altar faces and who uses it stands.
const BEYOND := 6.0
const STEP := 0.55
## The ground under it is level within this, metres, as far as this round its middle.
const LEVEL := 0.7
const ROOM := 3.4
## Clear of the boss point and of where the party comes down, metres.
const APART := 30.0

## Server: what it has taken in this run, {player name: percent of their full health}.
static var _taken: Dictionary = {}


static func register(api: ModApi) -> void:
	api.stat({"id": TAKEN, "group": "body", "percent": true, "default": 0.0, "min": 0.0, "max": 100.0})
	api.on("stats.compute", _on_stats, LAST)
	api.on("run.save", func(ctx: Dictionary) -> void: _save(ctx, api.mod.id))
	api.on("run.load", func(ctx: Dictionary) -> void: _load(ctx, api.mod.id))
	api.on("run.started", func(_ctx: Dictionary) -> void: _taken.clear())
	api.on("player.joined", _on_joined)
	api.sound({"id": "void_altar_open", "files": ["level/threshold/sounds/groan_01.ogg",
		"level/threshold/sounds/groan_02.ogg", "level/threshold/sounds/groan_03.ogg"], "volume_db": 2.0,
		"max_distance": 160.0, "priority": 1})
	api.sound({"id": "void_altar_hum", "files": ["level/threshold/sounds/hum_loop.ogg"], "volume_db": -4.0, "loop": true,
		"max_distance": 45.0, "pitch_random": 0.0, "volume_random_db": 0.0})
	api.map_object({"id": ID, "count": 1, "placement": _place, "turn": _turn, "uses": 2, "bot": false, "upright": true,
		"obstacle": true, "body_size": Vector3(5.0, 2.0, 2.6), "mark": "", "ping": "-", "sound": "altar_use",
		"look": func(_def: MapObjectDef) -> Node3D: return Look.new(), "update": _show,
		"can_use": _can_use, "on_use": _on_use, "hint": _hint,
		"words": _words, "words_reach": WORDS_REACH})
	# What the hole has to compile, drawn once by the loading's warm-up.
	api.vfx({"id": "void_altar_hole", "play": Look.warm})


# --- Where it stands -----------------------------------------------------------

## Whether the level `info` (Stages.info) has one: only on the way of a drawn journey, which can end at the Threshold.
static func stands_on(info: Dictionary) -> bool:
	var end: PlanetDef = Content.planets.get(Site.ID)
	var here: PlanetDef = Content.planets.get(str(info.get("planet", "")))
	if end == null or not end.journey_end or not Journey.on() or not Journey.drawn() or (here and here.journey_end):
		return false
	var stage := int(info.get("stage", 0))
	var last := mini(Journey.ROUND, Journey.route().size()) - 1
	var place := Journey.place_of(stage).y
	if place != last - 1:
		return place == last
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(info.get("run", 0)), ID, stage])
	return rng.randf() < EARLY


## Drawn by a generator of its own, so that nothing else on the level lies elsewhere because of it.
static func _place(level: Level, _rng: RandomNumberGenerator) -> Variant:
	var world := ModMessages.world
	if world == null or not stands_on(world.level_info()):
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(world.level_info().get("seed", 0)), ID])
	var taken := world.objects.list.values().map(func(o: Dictionary) -> Vector3: return o.pos)
	return spot(level, rng, taken)


## Out in the fog, where one can walk up to it; without such a place nearer and nearer to the map, then right inside the
## border; and as a last resort the farthest open ground from the landing: it is always somewhere.
static func spot(level: Level, rng: RandomNumberGenerator, taken: Array) -> Vector3:
	var wide := OUT.y - OUT.x
	var deepest := minf(OUT.y, level.fog_depth() * DEEPEST)
	var reaches: Array[Vector2] = []
	while deepest > wide * 0.5:
		reaches.append(Vector2(maxf(deepest - wide, 0.0), deepest))
		deepest -= wide
	reaches.append(Vector2(-INSIDE.y, -INSIDE.x))
	for reach in reaches:
		var best := Vector3.ZERO
		var hidden := -1
		var found := 0
		for i in TRIES:
			var along := rng.randf_range(CORNER - level.map_half, level.map_half - CORNER)
			var out := level.map_half + rng.randf_range(reach.x, reach.y)
			var side := rng.randi() % 4
			var at := Vector2(along, out if side == 0 else -out) if side < 2 else Vector2(out if side == 2 else -out, along)
			var p := Vector3(at.x, level.layout.terrain_at(at.x, at.y), at.y)
			if not _fits(level, p, taken):
				continue
			found += 1
			var cover := _cover(level, p)
			if cover > hidden:
				hidden = cover
				best = p
			if found >= CHOICE:
				break
		if found > 0:
			return best
	var landing := level.spawn_rect.get_center()
	var lonely := Vector3.ZERO
	var farthest := -1.0
	for i in FAR_TRIES:
		var p := level.ground_point(rng, ROOM)
		var far := Vector2(p.x, p.z).distance_to(landing)
		if far > farthest and not _crowded(p, taken):
			lonely = p
			farthest = far
	return lonely


## From how many of the places the players come from it is not to be seen.
static func _cover(level: Level, p: Vector3) -> int:
	var inward := -_front(level, p)
	var eyes := p + inward * (level.distance_outside(p) + SEEN_FROM)
	var out := 0
	for aside in SEEN_ASIDE:
		var from := eyes + inward.cross(Vector3.UP) * aside
		from.y = level.layout.terrain_at(from.x, from.z) + 1.8
		var to := p + Vector3.UP * 1.6
		var steps := int(from.distance_to(to) / 1.5)
		for k in range(1, steps - 2):
			var at := from.lerp(to, float(k) / steps)
			if level.height_at(at.x, at.z) > at.y:
				out += 1
				break
	return out


static func _fits(level: Level, p: Vector3, taken: Array) -> bool:
	var flat := Vector2(p.x, p.z)
	if level.target_rect.grow(APART).has_point(flat) or level.spawn_rect.grow(APART).has_point(flat):
		return false
	if _crowded(p, taken):
		return false
	for k in 12:
		for far: float in [0.5, 1.0]:
			var at := p + Vector3(ROOM * far, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 12.0)
			if not _dry(level, at.x, at.z) or absf(level.layout.terrain_at(at.x, at.z) - p.y) > LEVEL:
				return false
	# The ground before its front, and the way to it from well inside the map.
	var front := _front(level, p)
	if not _leads(level, p, front, BEYOND):
		return false
	for aside in WAY_ASIDE:
		var along := -front.rotated(Vector3.UP, aside)
		var way := maxf(WAY, (level.distance_outside(p) + WAY_INSIDE) / cos(aside))
		var from := p + along * way
		if level.distance_outside(from) <= 0.0 and level.is_open(from.x, from.z) and _leads(level, p, along, way):
			return true
	return false


static func _leads(level: Level, p: Vector3, along: Vector3, metres: float) -> bool:
	var was := p.y
	for metre in range(1, int(metres) + 1):
		var at := p + along * metre
		var ground := level.layout.terrain_at(at.x, at.z)
		if absf(ground - was) > STEP or not _dry(level, at.x, at.z):
			return false
		was = ground
	return true


static func _crowded(p: Vector3, taken: Array) -> bool:
	return taken.any(func(o: Vector3) -> bool: return Vector2(o.x - p.x, o.z - p.z).length() < ROOM * 2.0)


## Open ground that is there at any time: nothing on it, no water over it, no rock low over it.
static func _dry(level: Level, x: float, z: float) -> bool:
	var ground := level.layout.terrain_at(x, z)
	return level.height_at(x, z) <= ground + 0.05 and level.layout.is_firm(x, z, Level.EDGE_CLEAR) \
		and not level.layout.is_barred(x, z) and not level.is_water(x, z, 0.5) \
		and not (level.tide and level.tide.floods(Vector3(x, ground, z))) \
		and not (level.has_vault() and level.room(x, z) < Level.HEADROOM + 2.0)


## The heap to those who come from inside the map, the altar to the nearest edge of the world.
static func _turn(_level: Level, p: Vector3) -> float:
	if absf(p.x) > absf(p.z):
		return PI * 0.5 if p.x > 0.0 else -PI * 0.5
	return 0.0 if p.z > 0.0 else PI


static func _front(level: Level, p: Vector3) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, _turn(level, p))


## Whether `p` stands where the altar is to be seen: until there is a hole over it, the heap tells nobody what it is.
static func _sees_it(world: World, p: Player, object: Dictionary) -> bool:
	return object.state.get("open", false) or _front(world.level, object.pos).dot(p.position - object.pos) > 0.0


# --- What it does --------------------------------------------------------------

static func _can_use(world: World, p: Player, object: Dictionary) -> String:
	if not _sees_it(world, p, object) or not world.journey.can_cross() or world.run_time < float(object.state.get("opens_at", 0.0)):
		return "HUD_OBJECT_BUSY"
	return ""


## The first time it takes, the second time it lets in.
static func _on_use(world: World, p: Player, object: Dictionary) -> void:
	if not object.state.get("open", false):
		_bleed(world)
		object.state = {"open": true, "opens_at": world.run_time + OPENING}
		world.objects.tell(0, object, "VOID_ALTAR_OPEN", [roundi(BLOOD * 100.0)])
		return
	object.state = {"open": true, "opens_at": 0.0, "leaves_at": world.run_time + LEAVING}
	world.objects.refresh(object)
	world.objects.tell(0, object, "VOID_ALTAR_LEAVING", [p.player_name, roundi(LEAVING)])
	world.journey.expect(Site.ID)
	_watch(world, object)


## From the fallen as well: they get up again on the next planet.
static func _bleed(world: World) -> void:
	for p: Player in world.players.values():
		if not p.waiting:
			var taken := taken_from(p.modifiers)
			_taken[p.player_name] = taken + (100.0 - taken) * BLOOD
			world.set_modifier({"kind": "player", "id": p.peer_id}, ID, {TAKEN: _taken[p.player_name]})


## What it has taken from whoever has these Player.modifiers, percent of their full health.
static func taken_from(modifiers: Dictionary) -> float:
	return float((modifiers.get(ID, {}) as Dictionary).get(TAKEN, 0.0))


static func _on_stats(ctx: Dictionary) -> void:
	var taken := float(ctx.stats.get(TAKEN, 0.0))
	if taken > 0.0:
		ctx.stats.max_health = float(ctx.stats.max_health) * (1.0 - minf(taken, 100.0) / 100.0)


## What it has taken in this run goes into a saved one, which keeps no modifiers, and back: to those who are here at
## once, to those who come back later as they enter.
static func _save(ctx: Dictionary, mod: String) -> void:
	if not _taken.is_empty():
		ctx.data.get_or_add(mod, {})[TAKEN] = _taken.duplicate()


static func _load(ctx: Dictionary, mod: String) -> void:
	_taken.clear()
	var kept: Variant = ctx.data.get(mod)
	var from: Variant = (kept as Dictionary).get(TAKEN) if kept is Dictionary else null
	if not from is Dictionary:
		return
	for pname: Variant in from:
		if from[pname] is float or from[pname] is int:
			_taken[str(pname)] = clampf(float(from[pname]), 0.0, 100.0)
	for p: Player in ctx.world.players.values():
		_take_again(ctx.world, p)


static func _on_joined(ctx: Dictionary) -> void:
	var p: Player = ctx.world.players.get(ctx.player.id)
	if p and ctx.returning:
		_take_again(ctx.world, p)


## The health they came back with is already without it.
static func _take_again(world: World, p: Player) -> void:
	var taken := float(_taken.get(p.player_name, 0.0))
	if taken <= 0.0 or taken_from(p.modifiers) > 0.0:
		return
	var hp := p.hp
	world.set_modifier({"kind": "player", "id": p.peer_id}, ID, {TAKEN: taken})
	p.hp = minf(hp, float(p.stats["max_health"]))


## World.after waits out pauses and is dropped with the run or the level.
static func _watch(world: World, object: Dictionary) -> void:
	# The ship was quicker: it has them.
	if not world.journey.can_cross():
		return
	var living := world.players.values().filter(func(p: Player) -> bool: return p.alive and not p.waiting)
	var here := living.all(func(p: Player) -> bool: return p.position.distance_to(object.pos) <= GATHERED)
	if here and not living.is_empty():
		object.state.leaves_at = minf(object.state.leaves_at, world.run_time + READY)
	if world.run_time >= float(object.state.leaves_at):
		world.journey.cross(Site.ID)
		return
	world.after(WATCH_EVERY, _watch.bind(world, object))


# --- What is seen of it ----------------------------------------------------------

static func _hint(world: World, p: Player, object: Dictionary) -> String:
	if not _sees_it(world, p, object):
		return ""
	var name := Describe.t("OBJECT_VOID_ALTAR_NAME")
	if object.state.get("open", false):
		return Describe.t("VOID_ALTAR_HINT_OPEN") % name
	return Describe.t("VOID_ALTAR_HINT") % [name, roundi(BLOOD * 100.0)]


## Until there is a hole over it, which speaks for itself.
static func _words(_world: World, object: Dictionary) -> String:
	return "" if object.state.get("open", false) else Describe.t("VOID_ALTAR_WORDS")


static func _show(node: Node3D, object: Dictionary) -> void:
	var look := node.get_node_or_null("Look") as Look
	if look:
		look.show_state(object.state.get("open", false), object.state.has("leaves_at"))
