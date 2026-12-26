extends RefCounted
## The third sowing of the Barren Fields (planet_barren_fields.gd): in a few fields stand rows of what came up, pale
## stalks that turn after whoever passes, and in the middle of each the settlers' store. Who goes slowly, or cuts them
## down from the one furrow the plough left, is let be; who rushes through the rows or shoots into them wakes the
## field, and a pack rises out of the furrows round them. Alone or in a party the same.
##
## Each sown field is an entity of the mod (api.entity); where it lies is the plan's (Layout.notes["bf_sown"]:
## {"store", "half" (of the rows, metres each way), "axis" (the rows run along x: 0, or z: 1), "mouth" (where the
## plough's furrow to the store comes in)}), the same on every machine. The server alone decides: state {"i": field,
## "woke": run time it woke or -1, "at": where, "cut": [Vector3(x, z, radius)...]}. The rows are drawn and turned by
## barren_fields_stalks.gd.

const FIELD := "bf_sowing"
const STORE := "bf_store"
## Metres between two rows (barren_fields_plan.gd raises the ridges under them), half the bare width of the plough's
## furrow and the clearing round the store.
const ROW := 3.0
const FURROW := 2.3
const CLEARING := 3.8
## Faster than this a hero who stands up is noticed, m/s (a crouch walks at 2.5, a walk at 5); faster than FAST even a
## crouched one (a slide).
const SLOW := 3.2
const FAST := 6.0
## Above this over the ground the rows are not stirred, metres.
const OVER := 2.2
## Seconds of rushing among the rows that wake them, and how fast that wears off (seconds a second).
const NOTICE := 0.6
const CALM := 0.5
## How far a shot wakes a field it is aimed into, and how low over the ground it has to pass, metres.
const SHOT := 24.0
const SHOT_LOW := 1.45
## Seconds between the field waking and the pack rising out of it.
const RISE := 0.9
const PACK := "spider"
const PACK_HEAVY := "golem"
const PACK_BASE := 4
const CUT_RADIUS := 2.3
const CUTS := 48

var _planet := ""
## Peer id -> true once told what the rows do, this level.
var _told: Dictionary = {}


static func register(api: ModApi, planet: String) -> void:
	# It reads this file's numbers, so it is loaded here rather than preloaded: no circle.
	var view: GDScript = load("res://mods/core/barren_fields_stalks.gd")
	var rules: RefCounted = load("res://mods/core/barren_fields_sowing.gd").new()
	rules._planet = planet
	api.sound({"id": "bf_wake", "subtitle": "CAPTION_BF_WAKE", "files": ["sounds/world/bf_wake_01.wav"], "volume_db": 0.0,
		"priority": 1, "pitch_random": 0.02, "max_distance": 80.0})
	api.sound({"id": "bf_rustle", "files": ["sounds/world/bf_rustle_01.wav", "sounds/world/bf_rustle_02.wav"],
		"volume_db": -8.0, "pitch_random": 0.05, "min_interval": 0.7})
	api.entity({"id": FIELD, "health": 0.0, "radius": 0.1, "height": 0.1, "mark": "",
		"tick": rules._tick,
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.new(entity)})
	# The store: a chest of the settlers, free, one to a sown field.
	api.map_object({"id": STORE, "count": 0, "cost": 0.0, "mark": "chest", "sound": "chest_open", "bot": false,
		"model": "models/barren_fields/store.glb", "body_size": Vector3(1.8, 0.95, 1.05), "rarity": "green",
		"color": Color(0.17, 0.12, 0.08), "trim": Color(0.42, 0.06, 0.035), "roll_tier": "large",
		"rarities": {"white": 25.0, "green": 60.0, "red": 15.0}})
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			rules._sow(ctx.world))
	api.on("level.changed", func(ctx: Dictionary) -> void: rules._sow(ctx.world))
	api.on("ability.used", rules._on_ability)


# --- The shape of a field -------------------------------------------------------------------------------------------

static func in_field(field: Dictionary, at: Vector2) -> bool:
	var store: Vector2 = field.store
	var half: Vector2 = field.half
	return absf(at.x - store.x) <= half.x and absf(at.y - store.y) <= half.y


## Bare ground of a sown field: the plough's furrow from its mouth to the store, and the clearing round the store.
static func in_furrow(field: Dictionary, at: Vector2) -> bool:
	var store: Vector2 = field.store
	if at.distance_to(store) < CLEARING:
		return true
	var axis: int = field.axis
	var mouth: float = field.mouth
	return absf(at[1 - axis] - store[1 - axis]) < FURROW and at[axis] >= minf(mouth, store[axis]) - 1.0 \
		and at[axis] <= maxf(mouth, store[axis]) + 1.0


## Whether stalks stand at `at`: in the field, off the furrow, not cut down.
static func among(field: Dictionary, cuts: Array, at: Vector2) -> bool:
	if not in_field(field, at) or in_furrow(field, at):
		return false
	return not cuts.any(func(c: Vector3) -> bool: return at.distance_to(Vector2(c.x, c.y)) < c.z)


# --- Server ---------------------------------------------------------------------------------------------------------

## The rows and the stores of the level that has just begun, if it is this planet's.
func _sow(world: World) -> void:
	if str(world.level_info().get("planet", "")) != _planet:
		return
	_told.clear()
	var sown: Array = world.level.layout.notes.get("bf_sown", [])
	for i in sown.size():
		var store: Vector2 = sown[i].store
		var at := Vector3(store.x, world.level.layout.terrain_at(store.x, store.y), store.y)
		world.entities.spawn(FIELD, at, {"state": {"i": i, "woke": -1.0, "cut": []}})
		world.objects.add(STORE, at)


func _field_of(world: World, e: Dictionary) -> Dictionary:
	var sown: Array = world.level.layout.notes.get("bf_sown", [])
	var i := int(e.state.get("i", -1))
	return sown[i] if i >= 0 and i < sown.size() else {}


func _tick(world: World, e: Dictionary, delta: float) -> void:
	var field := _field_of(world, e)
	if field.is_empty():
		return
	var memory: Dictionary = e.memory
	if float(e.state.woke) >= 0.0:
		if memory.has("pack") and world.run_time >= float(memory.pack):
			memory.erase("pack")
			_raise(world, field, memory.get("waker", e.state.at))
		return
	var noticed: Dictionary = memory.get_or_add("notice", {})
	for p: Player in world.players.values():
		var flat := Vector2(p.position.x, p.position.z)
		var held: float = noticed.get(p.peer_id, 0.0)
		if p.alive and in_field(field, flat):
			if not _told.has(p.peer_id):
				_told[p.peer_id] = true
				world.push_event(["msg", p.peer_id, "BF_SOWN_HINT"])
			var speed := Vector2(p.velocity.x, p.velocity.z).length()
			var quick := speed > FAST or (speed > SLOW and not bool(p.motor.get("crouching", false)))
			var low := p.position.y - world.level.layout.terrain_at(flat.x, flat.y) < OVER
			if quick and low and among(field, e.state.cut, flat):
				held += delta * minf(speed / 5.0, 1.6)
			else:
				held = maxf(held - delta * CALM, 0.0)
		else:
			held = maxf(held - delta * CALM, 0.0)
		noticed[p.peer_id] = held
		if held >= NOTICE:
			_wake(world, e, p.position)
			return


## A blow or a shot of a hero: from the furrow it cuts the stalks before them down; among the rows, or into them from
## outside, it wakes the field.
func _on_ability(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var caster: Dictionary = ctx.caster
	if caster.get("kind", "") != "player" or str(world.level_info().get("planet", "")) != _planet:
		return
	var def: AbilityDef = Content.abilities.get(ctx.ability)
	var p: Player = world.players.get(caster.id)
	if def == null or not def.attack or p == null:
		return
	var aim := world.ref_aim(caster)
	for id: int in world.entities.list.keys():
		var e: Dictionary = world.entities.list[id]
		if e.def != FIELD or float(e.state.woke) >= 0.0:
			continue
		var field := _field_of(world, e)
		if field.is_empty():
			continue
		var flat := Vector2(p.position.x, p.position.z)
		if in_field(field, flat):
			if among(field, e.state.cut, flat):
				if p.position.y - world.level.layout.terrain_at(flat.x, flat.y) < OVER:
					_wake(world, e, p.position)
					continue
			else:
				_cut(world, e, field, flat, aim.dir)
				continue
		if _shot_into(world, field, e.state.cut, aim.origin, aim.dir):
			_wake(world, e, p.position)


static func _shot_into(world: World, field: Dictionary, cuts: Array, origin: Vector3, dir: Vector3) -> bool:
	var far := 2.0
	while far <= SHOT:
		var at := origin + dir * far
		var ground := world.level.layout.terrain_at(at.x, at.z)
		if at.y < ground:
			return false
		if at.y - ground < SHOT_LOW and among(field, cuts, Vector2(at.x, at.z)):
			return true
		far += 1.0
	return false


func _cut(world: World, e: Dictionary, field: Dictionary, from: Vector2, dir: Vector3) -> void:
	var toward := Vector2(dir.x, dir.z).normalized()
	var at := from + toward * (CUT_RADIUS + 0.6)
	if not in_field(field, at):
		return
	var state: Dictionary = e.state.duplicate(true)
	state.cut.append(Vector3(at.x, at.y, CUT_RADIUS))
	if state.cut.size() > CUTS:
		state.cut.pop_front()
	world.entities.set_state(e.id, state)


func _wake(world: World, e: Dictionary, at: Vector3) -> void:
	var state: Dictionary = e.state.duplicate(true)
	state.woke = world.run_time
	state.at = at
	world.entities.set_state(e.id, state)
	e.memory.pack = world.run_time + RISE
	e.memory.waker = at


## The pack rises out of the furrows round `waker`: within the field, never at a hero's feet.
func _raise(world: World, field: Dictionary, waker: Vector3) -> void:
	var store: Vector2 = field.store
	var half: Vector2 = field.half
	var heroes: Array = world.players.values().filter(func(p: Player) -> bool: return p.alive)
	var pack: Array[String] = []
	for i in PACK_BASE + heroes.size():
		pack.append(PACK)
	pack.append(PACK_HEAVY)
	for kind in pack:
		var spot := Vector2.ZERO
		for attempt in 12:
			var turn := world.rng.randf() * TAU
			spot = Vector2(waker.x, waker.z) + Vector2.from_angle(turn) * world.rng.randf_range(5.0, 11.0)
			spot = spot.clamp(store - half, store + half)
			if not heroes.any(func(p: Player) -> bool: return Vector2(p.position.x, p.position.z).distance_to(spot) < 4.0):
				break
		world.director.put(kind, Vector3(spot.x, world.level.height_at(spot.x, spot.y) + 0.1, spot.y))
