extends RefCounted
## The device of the Great Roots: the roots listen. Under the mother root lies a hollow with the ancients' work in it,
## closed by living wood. Three knots of the root stand about the map at the ends of its thickest veins; each one struck
## down opens the hollow by a third, from the top, and the forest near it stirs. Inside wait a hoard of the first
## expedition and the stone it set up.
##
## The server decides: the knots are entities, the door three solids, so whoever joins late sees what stands. Client:
## the knots and the door are drawn by roots_view.gd.

const RootsPlan := preload("roots_plan.gd")
const RootsView := preload("roots_view.gd")

const KNOT := "root_knot"
const BROKEN := "root_knot_broken"
const HOARD := "root_hoard"
const STELE := "root_stele"
const KNOT_HEALTH := 240.0
const DOOR_PARTS := 3
## Across the opening and through it, metres.
const DOOR_WIDE := RootsPlan.HOLLOW_HALF * 2.0 + 0.8
const DOOR_THICK := 1.8
## What comes when the first, the second and the third knot break; one spider more for each hero past the first.
const PACKS: Array = [["spider", "spider", "spider", "spider"], ["spider", "spider", "spider", "wisp", "wisp"],
	["spider", "spider", "spider", "wisp", "wisp", "golem"]]
const COLD := Color(0.45, 0.8, 1.0)

var planet := ""
var _doors: Array[int] = []
var _opened := 0


static func register(api: ModApi, planet_id: String) -> void:
	var heart: RefCounted = (load("res://mods/core/roots_heart.gd") as GDScript).new()
	heart.planet = planet_id
	heart.define(api)


func define(api: ModApi) -> void:
	api.sound({"id": "root_groan", "files": ["sounds/world/root_groan_01.wav", "sounds/world/root_groan_02.wav",
		"sounds/world/root_groan_03.wav"], "volume_db": -2.0, "priority": 1, "pitch_random": 0.03,
		"max_distance": 260.0, "subtitle": "CAPTION_ROOT_GROAN"})
	api.sound({"id": "knot_break", "files": ["sounds/world/knot_break_01.wav", "sounds/world/knot_break_02.wav"],
		"volume_db": 1.0, "priority": 1, "max_distance": 110.0, "subtitle": "CAPTION_KNOT_BREAK"})
	var view: RefCounted = RootsView.new()
	api.entity({"id": KNOT, "health": KNOT_HEALTH, "radius": 1.6, "height": 2.8, "side": "", "mark": "",
		"color": COLD,
		"on_death": func(world: World, e: Dictionary, _attacker: Dictionary) -> void: _struck(world, e),
		"view": func(_def: EntityDef, _entity: Dictionary) -> Node3D: return view.knot()})
	api.entity({"id": BROKEN, "health": 0.0, "radius": 1.6, "height": 1.0, "mark": "",
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.broken_knot(entity)})
	api.map_object({"id": HOARD, "count": 1, "planets": [planet], "placement": _inside.bind(6.0),
		"model": "models/chest.glb", "scale": 1.6, "cost": 0.0, "per_player": true, "mark": "", "sound": "chest_open",
		"body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.16, 0.24, 0.22), "trim": Color(0.55, 0.6, 0.58),
		"glow": COLD, "roll_tier": "rare", "rarity": "red", "rarities": {"epic": 50.0, "red": 50.0}})
	api.map_object({"id": STELE, "count": 1, "planets": [planet], "placement": _inside.bind(10.6),
		"model": "models/record_stone.glb", "scale": 0.72, "upright": true, "obstacle": true, "bot": false,
		"mark": "", "sound": "altar_use", "voice": "voice_stone", "body_size": Vector3(4.7, 6.5, 3.1),
		"glow": COLD, "color": Color(0.3, 0.36, 0.34), "trim": Color(0.5, 0.56, 0.52),
		"hint": _hint, "report": _report})
	# Found by coming here, and by the stone under the mother root. Any order past the story's own.
	api.record({"id": "great_roots_arrive", "found_by": "planet:" + planet, "order": 310,
		"needs": {"planets": [planet]}})
	api.record({"id": "great_roots_stele", "found_by": "object:" + STELE, "order": 311,
		"needs": {"planets": [planet]}})
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_close(ctx.world))
	api.on("level.changed", func(ctx: Dictionary) -> void: _close(ctx.world))
	api.on("solid.draw", func(ctx: Dictionary) -> void:
		var data: Dictionary = ctx.solid.data
		if data.has("root_door"):
			(ctx.node as Node3D).add_child(view.door(int(data.root_door), ctx.solid.size))
			ctx.cancel = true)
	api.on("solid.changed", func(ctx: Dictionary) -> void:
		if ctx.open and (ctx.solid.data as Dictionary).has("root_door"):
			Sfx.play_at("root_groan", (ctx.node as Node3D).global_position))


static func _hint(_world: World, _p: Player, _object: Dictionary) -> String:
	return String(TranslationServer.translate("JOURNAL_STONE_HINT"))


static func _report(_world: World, _p: Player, _object: Dictionary, _result: Dictionary) -> Array:
	return ["JOURNAL_STONE_READ"]


## A place in the hollow, `depth` metres in from the door.
static func _inside(level: Level, _rng: RandomNumberGenerator, depth: float) -> Variant:
	if level.layout == null or not level.layout.has_meta(RootsPlan.META):
		return null
	var plan: Dictionary = level.layout.get_meta(RootsPlan.META)
	var at: Vector2 = (plan.door as Vector2) - (plan.facing as Vector2) * depth
	return Vector3(at.x, level.layout.terrain_at(at.x, at.y), at.y)


# --- Server -------------------------------------------------------------------------------------------------------

## The knots and the closed door of a level of this planet that has just begun.
func _close(world: World) -> void:
	_doors.clear()
	_opened = 0
	if str(world.level_info().get("planet", "")) != planet:
		return
	var layout := world.level.layout
	if not layout.has_meta(RootsPlan.META):
		return
	var plan: Dictionary = layout.get_meta(RootsPlan.META)
	for knot: Vector2 in plan.knots:
		world.entities.spawn(KNOT, Vector3(knot.x, layout.terrain_at(knot.x, knot.y), knot.y))
	var door: Vector2 = plan.door
	var side := (plan.facing as Vector2).orthogonal()
	var high := RootsPlan.DOOR_HEIGHT / DOOR_PARTS
	for i in DOOR_PARTS:
		_doors.append(world.solids.add({"center": Vector3(door.x, float(plan.heart_floor) + high * (i + 0.5), door.y),
			"size": Vector3(DOOR_WIDE, high, DOOR_THICK), "yaw": atan2(-side.y, side.x),
			"color": Color(0.12, 0.1, 0.08), "data": {"root_door": i}}))


func _struck(world: World, e: Dictionary) -> void:
	world.entities.spawn(BROKEN, e.position, {"state": {"at": world.run_time}})
	if _opened >= _doors.size():
		return
	# From the top down: the way stays shut until the last knot.
	world.solids.open(_doors[_doors.size() - 1 - _opened])
	var pack: Array = (PACKS[_opened] as Array).duplicate()
	for i in maxi(world.players.size() - 1, 0):
		pack.append("spider")
	_opened += 1
	var turn := world.rng.randf() * TAU
	for i in pack.size():
		var off := Vector2.from_angle(turn + TAU * i / pack.size()) * world.rng.randf_range(9.0, 13.0)
		var at := Vector2(e.position.x, e.position.z) + off
		world.director.put(pack[i], Vector3(at.x, world.level.height_at(at.x, at.y) + 0.1, at.y))
