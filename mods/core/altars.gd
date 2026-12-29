extends RefCounted
## The altars of the ancients: risky deals. Each is an ordinary map object made with the same calls a mod has
## (api.map_object, api.sound), so a mod changes one by registering its id again (see docs/modding.md, Altars).
## Each has an outline and a light of its own (tools/blender/build_structures.py), so that one tells them apart. Prices and currency are those at difficulty 1. Numbers are placeholders until balancing.

## How far from the Challenge altar its guards rise, metres.
const GUARD_RING := Vector2(6.0, 10.0)
## Seconds between the altar waking and its guards appearing.
const WAKE_TIME := 1.2
const WATCH_EVERY := 0.25
## A guard rises no higher or lower than this from the altar, metres.
const GUARD_STEP := 3.0
const SPOT_TRIES := 12
## The structures are modelled as tall as houses and stand this share of it: 2 to 3 metres. Bodies are given unscaled.
const STRUCTURE_SCALE := 1.0 / 3.0
## The surfaces the structures share: what climbs the stone, and their chains.
const ROOT := Color(0.2, 0.17, 0.12)
const STEEL := Color(0.36, 0.38, 0.41)


static func register(api: ModApi) -> void:
	api.sound({"id": "altar_use", "files": ["sounds/world/altar_use_01.wav", "sounds/world/altar_use_02.wav"],
		"volume_db": -4.0, "max_distance": 70.0})
	var altar := {"mark": "altar", "sound": "altar_use", "bot": false, "upright": true, "obstacle": true,
		"scale": STRUCTURE_SCALE}
	api.map_object(_with(altar, {"id": "altar_blood", "count": 2, "model": "models/altar_blood.glb", "voice": "voice_blood",
		"body_size": Vector3(5.0, 6.0, 8.0), "glow": Color(0.36, 0.012, 0.012), "color": Color(0.45, 0.45, 0.43),
		"trim": Color(0.5, 0.49, 0.46), "health_cost": 0.5, "cost_growth": 1.3, "uses": 3, "gold": 25.0,
		"item_chance": 0.25, "rarities": {"white": 263.0 / 3.0, "green": 28.0 / 3.0, "epic": 8.0 / 3.0, "red": 1.0 / 3.0},
		"hint": _blood_hint, "report": _blood_report}))
	api.map_object(_with(altar, {"id": "altar_chance", "count": 2, "model": "models/altar_chance.glb", "voice": "voice_chance",
		"body_size": Vector3(3.1, 8.1, 0.9), "glow": Color(1.0, 0.62, 0.12), "lamp": Vector3(-0.3, 2.0, -0.28),
		"color": Color(0.45, 0.45, 0.43), "trim": Color(0.4, 0.31, 0.19),
		"paints": {"root": ROOT, "steel": STEEL, "patina": Color(0.29, 0.35, 0.29)}, "cost": 12.0, "cost_growth": 1.2, "chance": 0.45, "uses": 2,
		"price_curve": true, "price_follows": "chest",
		"rarities": {"white": 746.0 / 9.0, "green": 112.0 / 9.0, "epic": 4.0, "red": 2.0 / 3.0}, "hint": _chance_hint, "report": _chance_report}))
	api.map_object(_with(altar, {"id": "altar_challenge", "count": 1, "model": "models/altar_challenge.glb", "voice": "voice_trial",
		"body_size": Vector3(5.0, 7.4, 2.4), "glow": Color(0.62, 0.3, 1.0), "lamp": Vector3(0.28, 4.1, -0.74), "lamp_reach": 1.1,
		"color": Color(0.4, 0.41, 0.42), "trim": Color(0.5, 0.49, 0.46), "deferred": true, "per_player": true,
		"rarities": {"green": 82.5, "epic": 85.0 / 6.0, "red": 10.0 / 3.0}, "params": {"guards": 3, "guards_per_player": 2, "elite": true},
		"on_use": _awaken, "hint": _challenge_hint, "report": _challenge_report}))


static func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d


static func _title(def: MapObjectDef) -> String:
	return Describe.label(def.name_key, def.id)


static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


static func _left(def: MapObjectDef, object: Dictionary) -> int:
	return def.uses - int(object.get("wins", 0))


# --- Blood: health for currency, sometimes an item ----------------------------

static func _blood_hint(world: World, p: Player, object: Dictionary) -> String:
	var def := MapObjects.def_of(object)
	var share := MapObjects.health_share(object)
	return _t("ALTAR_BLOOD_HINT") % [_title(def), int(MapObjects.health_price(p.hp, share)), roundi(share * 100.0),
		roundi(world.gold_paid(MapObjects.price(def.gold, world.difficulty))), roundi(def.item_chance * 100.0), _left(def, object)]


static func _blood_report(world: World, _p: Player, object: Dictionary, result: Dictionary) -> Array:
	var key := "ALTAR_BLOOD_ITEM" if result.item != "" else "ALTAR_BLOOD_PAID"
	return [key, result.health, roundi(world.gold_paid(result.gold)), _left(MapObjects.def_of(object), object)]


# --- Chance: currency for a chance at an item ---------------------------------

static func _chance_hint(world: World, p: Player, object: Dictionary) -> String:
	var def := MapObjects.def_of(object)
	return _t("ALTAR_CHANCE_HINT") % [_title(def), world.objects.cost_of(object, p), roundi(def.chance * 100.0),
		_left(def, object)]


static func _chance_report(world: World, p: Player, object: Dictionary, result: Dictionary) -> Array:
	var left := _left(MapObjects.def_of(object), object)
	if result.spent:
		return ["ALTAR_CHANCE_LAST", result.cost]
	if result.won:
		return ["ALTAR_CHANCE_WON", result.cost, world.objects.cost_of(object, p), left]
	return ["ALTAR_CHANCE_LOST", result.cost, world.objects.cost_of(object, p)]


# --- Challenge: guards rise, beating them pays every player -------------------

## The guards this altar would wake now, the elite among them.
static func _guard_count(world: World, def: MapObjectDef) -> int:
	var living: int = world.players.values().filter(func(p: Player) -> bool: return p.alive).size()
	return int(def.params.guards) + int(def.params.guards_per_player) * maxi(living - 1, 0)


static func _challenge_hint(world: World, _p: Player, object: Dictionary) -> String:
	var def := MapObjects.def_of(object)
	if object.get("state", {}).get("awake", false):
		return _t("ALTAR_CHALLENGE_AWAKE") % [_title(def), int(object.state.get("left", 0))]
	var total := 0.0
	for weight: float in def.rarities.values():
		total += weight
	var red := roundi(100.0 * float(def.rarities.get("red", 0.0)) / maxf(total, 0.001))
	var key := "ALTAR_CHALLENGE_HINT_ELITE" if def.params.elite else "ALTAR_CHALLENGE_HINT"
	return _t(key) % [_title(def), _guard_count(world, def), red]


static func _challenge_report(world: World, _p: Player, object: Dictionary, _result: Dictionary) -> Array:
	var takers: int = world.players.values().filter(func(p: Player) -> bool: return p.alive).size()
	world.objects.tell(0, object, "ALTAR_CHALLENGE_WON", [takers])
	return []


static func _awaken(world: World, _p: Player, object: Dictionary) -> void:
	var count := _guard_count(world, MapObjects.def_of(object))
	object.state = {"awake": true, "left": count}
	world.objects.tell(0, object, "ALTAR_CHALLENGE_WOKE", [count])
	world.after(WAKE_TIME, _raise.bind(world, object, count))


static func _raise(world: World, object: Dictionary, count: int) -> void:
	var def := MapObjects.def_of(object)
	var types: Array[EnemyDef] = []
	for enemy: EnemyDef in Content.enemies.values():
		if enemy.min_difficulty <= world.difficulty and world.director.weight(enemy) > 0.0 and enemy.boss.is_empty():
			types.append(enemy)
	var elites: Array = Content.elites.values().filter(func(e: EliteDef) -> bool: return e.weight > 0.0)
	var guards: Array = []
	for i in count:
		if types.is_empty():
			break
		var enemy := types[world.rng.randi() % types.size()]
		var elite := ""
		if i == 0 and def.params.elite and not elites.is_empty():
			elite = (elites[world.rng.randi() % elites.size()] as EliteDef).id
		var slot := world.enemies.spawn(enemy.id, _guard_spot(world, object.pos), {},
			Dials.enemy_health_growth(world.difficulty), elite)
		if slot >= 0:
			guards.append([slot, world.enemies.gen[slot]])
	object["guards"] = guards
	_watch(world, object)


static func _guard_spot(world: World, from: Vector3) -> Vector3:
	var level := world.level
	for i in SPOT_TRIES:
		var angle := world.rng.randf() * TAU
		var to := from + Vector3(cos(angle), 0.0, sin(angle)) * world.rng.randf_range(GUARD_RING.x, GUARD_RING.y)
		if level.distance_outside(to) <= 0.0 and not level.is_water(to.x, to.z) \
				and absf(level.height_at(to.x, to.z) - from.y) <= GUARD_STEP:
			return to
	return from


## Counts the guards still standing; with none left the altar pays. World.after waits out pauses and is dropped with
## the run or the level, so nothing is left over.
static func _watch(world: World, object: Dictionary) -> void:
	var left: int = (object.guards as Array).filter(func(g: Array) -> bool:
		return world.enemies.alive[g[0]] == 1 and world.enemies.gen[g[0]] == g[1] \
			and not world.enemies.sides.is_ally(g[0])).size()
	if left == 0:
		object.state = {}
		world.objects.complete(object)
		return
	if left != int(object.state.left):
		object.state.left = left
		world.objects.refresh(object)
	world.after(WATCH_EVERY, _watch.bind(world, object))
