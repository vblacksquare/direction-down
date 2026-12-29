extends RefCounted
## The great chest of the Frozen Reach and the stone beside the shapes in the ice (planet_frozen_reach.gd).
##
## The chest stands open to whoever comes for SPAN seconds after the landing, costs nothing and gives a legendary or
## an epic item, even odds.
## Then it freezes over for good: a block of ice with an item seen inside, that nobody gets. So a party that hurries to
## it leaves other chests behind, and one that does not loses it.
##
## The server alone decides. The state of the object is {"landed": run time, "span": seconds, "told": 0..2,
## "frozen": true, "item": id}; clients grow the frost from the run's clock and these two numbers, so nothing is sent
## while it freezes, and one who joins late sees it as it is. A resumed run starts the ten minutes again: a run is saved
## on arrival.

const Geography := preload("frozen_geography.gd")
const View := preload("frozen_chest_view.gd")

const CHEST := "frost_chest"
const STONE := "frozen_stone"
## Seconds after the landing until it freezes, and those left when the party is warned.
const SPAN := 600.0
const WARN := 120.0
## Seconds after the landing until the party is told of it.
const TELL_AT := 20.0
## Nothing else is put this near to the chest, metres.
const KEEP := 12.0
## How far about a thing no stone may stand higher than STEP over its foot, metres.
const BESIDE := 0.7
const STEP := 0.4
const SCALE := 2.4
## How far inside the border the stone's ice is looked for, metres.
const INSIDE := 14.0


static func register(api: ModApi, planet: String) -> void:
	api.map_object({"id": CHEST, "count": 1, "planets": [planet], "placement": _chest_spot,
		"model": "models/chest.glb", "scale": SCALE, "body_size": Vector3(1.3, 1.05, 0.9), "upright": true,
		"obstacle": true, "bot": false, "mark": "chest", "sound": "chest_open", "voice": "frost_chest_voice", "rarity": "red",
		"roll_tier": CHEST, "rarities": {"epic": 50.0, "red": 50.0}, "color": Color(0.09, 0.12, 0.21),
		"trim": Color(0.36, 0.42, 0.56), "can_use": _refuse, "hint": _hint, "update": View.update})
	api.map_object({"id": STONE, "count": 1, "planets": [planet], "placement": _stone_spot,
		"model": "models/record_stone.glb", "body_size": Vector3(4.7, 6.5, 3.1), "scale": 0.7, "upright": true,
		"obstacle": true, "bot": false, "mark": "dot", "sound": "altar_use", "voice": "voice_stone",
		"glow": Color(0.55, 0.8, 1.0), "color": Color(0.16, 0.19, 0.3), "trim": Color(0.42, 0.5, 0.66),
		"hint": _stone_hint, "report": _stone_report})
	_journal(api, planet)
	api.on("run.tick", func(ctx: Dictionary) -> void: _tick(ctx.world, ctx.delta))
	api.on("object.spawn", func(ctx: Dictionary) -> void: _make_way(ctx, planet))


## The record of the arrival, the one read from the stone beside the shapes, and the two things of the planet among the
## places.
static func _journal(api: ModApi, planet: String) -> void:
	var needs := {"needs": {"planets": [planet]}}
	var arrival := {"id": "frozen_arrival", "found_by": "planet:" + planet, "order": 320}
	arrival.merge(needs)
	api.record(arrival)
	var read := {"id": "stone_frozen", "found_by": "object:" + STONE, "order": 321}
	read.merge(needs)
	api.record(read)
	for place: Array in [[CHEST, 320], [STONE, 321]]:
		var d := {"id": place[0], "found_by": "object:" + str(place[0]), "order": place[1]}
		d.merge(needs)
		api.place(d)


## Seconds left before it freezes; SPAN before the landing is known.
static func left(state: Dictionary, time: float) -> float:
	if not state.has("landed"):
		return SPAN
	return maxf(float(state.landed) + float(state.span) - time, 0.0)


static func frozen(state: Dictionary, time: float) -> bool:
	return bool(state.get("frozen", false)) or state.has("landed") and left(state, time) <= 0.0


static func _chest_spot(level: Level, _rng: RandomNumberGenerator) -> Variant:
	var land: Dictionary = level.layout.get_meta(Geography.META, {})
	if land.is_empty():
		return null
	var at: Vector2 = land.chest
	return Vector3(at.x, level.layout.terrain_at(at.x, at.y), at.y)


## Beside one of the shapes held in the ice, the farthest of them from the landing and from the chest, and inside the
## border: the ice of the outer ring is out of everyone's reach. A land that holds none inside has it out on the ice of
## a lake.
static func _stone_spot(level: Level, rng: RandomNumberGenerator) -> Variant:
	var layout := level.layout
	var land: Dictionary = layout.get_meta(Geography.META, {})
	var chest: Vector2 = land.get("chest", Vector2.ZERO)
	var within := layout.map_half() - INSIDE
	var best: Variant = null
	var farthest := 0.0
	for p: Dictionary in layout.placements:
		var at := Vector2(p.center.x, p.center.z)
		var score := minf(at.length(), at.distance_to(chest))
		if str(p.id).begins_with("fr_held") and p.props and maxf(absf(at.x), absf(at.y)) < within and score > farthest:
			farthest = score
			best = at
	if best != null:
		for i in 24:
			var at: Vector2 = best + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.0, 8.0)
			if not Geography.on_wall(layout, at.x, at.y, 3.0):
				var ground := layout.terrain_at(at.x, at.y)
				if absf(layout.terrain_at(at.x + 2.0, at.y) - ground) < 0.5 \
						and absf(layout.terrain_at(at.x, at.y + 2.0) - ground) < 0.5:
					return Vector3(at.x, ground, at.y)
	farthest = 0.0
	best = null
	# The first lake is the chest's.
	for lake: Dictionary in land.get("lakes", []).slice(1):
		var at: Vector2 = lake.at
		var score := minf(at.length(), at.distance_to(chest))
		if maxf(absf(at.x), absf(at.y)) < within and score > farthest:
			farthest = score
			best = at
	if best != null:
		return Vector3(best.x, layout.terrain_at(best.x, best.y), best.y)
	return level.ground_point(rng, 2.0)


## What the party buys, fights over and reads is not put inside a wall of ice or against stone, nor crowded against the
## chest.
static func _make_way(ctx: Dictionary, planet: String) -> void:
	var world: World = ctx.world
	if ctx.def_id == CHEST or PlanetDef.current == null or PlanetDef.current.id != planet:
		return
	var layout := world.level.layout
	var chest: Vector2 = layout.get_meta(Geography.META, {}).get("chest", Vector2.INF)
	for i in 12:
		var at := Vector2(ctx.position.x, ctx.position.z)
		if at.distance_to(chest) > KEEP and not Geography.on_wall(layout, at.x, at.y) and _open(world.level, ctx.position):
			return
		ctx.position = world.level.ground_point(ctx.get("rng", world.rng), 1.0)


## Whether nothing stands higher than a step about `at`. The level asks the height of one half metre cell, so a spot by
## the edge of a tipped slate passes it with the slate over the thing put there.
static func _open(level: Level, at: Vector3) -> bool:
	for k in 8:
		var side := at + Vector3(BESIDE, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 8.0)
		if level.height_at(side.x, side.z) > at.y + STEP:
			return false
	return true


static func _tick(world: World, delta: float) -> void:
	# Twice a second is often enough for a clock of minutes.
	if int(world.run_time * 2.0) == int((world.run_time - delta) * 2.0):
		return
	for object: Dictionary in world.objects.list.values():
		if object.kind == CHEST and not object.used:
			_age(world, object)


static func _age(world: World, object: Dictionary) -> void:
	var state: Dictionary = object.state
	if not state.has("landed"):
		state["landed"] = world.run_time
		state["span"] = SPAN
		world.objects.refresh(object)
		return
	if state.get("frozen", false):
		return
	var seconds := left(state, world.run_time)
	var told := int(state.get("told", 0))
	if seconds <= 0.0:
		state["frozen"] = true
		state["item"] = world.objects.roll_item(CHEST, Content.map_objects[CHEST].rarities)
		world.objects.refresh(object)
		world.objects.tell(0, object, "FROST_CHEST_FROZE")
	elif told < 2 and seconds <= WARN:
		state["told"] = 2
		world.objects.refresh(object)
		world.objects.tell(0, object, "FROST_CHEST_SOON")
	elif told < 1 and world.run_time - float(state.landed) >= TELL_AT:
		state["told"] = 1
		world.objects.refresh(object)
		world.objects.tell(0, object, "FROST_CHEST_STANDS")


static func _refuse(world: World, _p: Player, object: Dictionary) -> String:
	return "HUD_FROST_CHEST_ICE" if frozen(object.state, world.run_time) else ""


static func _hint(world: World, _p: Player, object: Dictionary) -> String:
	if not frozen(object.state, world.run_time):
		var seconds := ceili(left(object.state, world.run_time))
		@warning_ignore("integer_division")
		return String(TranslationServer.translate("HUD_FROST_CHEST_OPEN")) % [seconds / 60, seconds % 60]
	var def: ItemDef = Content.items.get(str(object.state.get("item", "")))
	if def == null:
		return String(TranslationServer.translate("HUD_FROST_CHEST_ICE"))
	return String(TranslationServer.translate("HUD_FROST_CHEST_HOLDS")) % Describe.label(def.name_key, def.id)


static func _stone_hint(_world: World, _p: Player, _object: Dictionary) -> String:
	return String(TranslationServer.translate("JOURNAL_STONE_HINT"))


static func _stone_report(_world: World, _p: Player, _object: Dictionary, _result: Dictionary) -> Array:
	return ["JOURNAL_STONE_READ"]
