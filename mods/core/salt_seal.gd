extends RefCounted
## The sealed work of the Salt Waste (planet_salt_waste.gd) and the two plates that shut it. A plate goes down under
## whoever stands on it and, once left, stays down for as long as a run to the other one takes, so one alone can open
## the seal too. With both down the leaves of the work fall open, two strong ones rise out of it at once, and when both
## are dead what was shut with them is there for everybody.
##
## The looks of it are salt_seal_view.gd's. Everything is decided here, on the server: the clients get the states of
## the entities, also one who joins late.
##
## Entities: "salt_plate" {"held", "until": the run time at which a plate left alone rises, "linger": seconds it stays
## down once left, "open": the seal is open and it stays down}; "salt_seal", shut and solid; "salt_seal_open"
## {"at": the run time it opened}.

const PLATE := "salt_plate"
const SEAL := "salt_seal"
const OPENED := "salt_seal_open"
const HOARD := "salt_hoard"
const PLATE_TAG := "salt_plate"
const COURT_TAG := "salt_court"
const PAIR: Array[String] = ["salt_warden", "salt_lantern"]
## A hero stands on a plate within this of its middle, metres.
const PLATE_REACH := 1.9
## How long a plate left alone stays down: the run between the two at this many metres a second, and a little more.
const LINGER_SPEED := 5.0
const LINGER_SPARE := 6.0
## The shut work: how wide and tall its body is, metres.
const BODY_RADIUS := 3.4
const BODY_HEIGHT := 7.0
## Seconds from the opening until the two are out.
const RISE := 3.2
## Nothing of the level's may lie this near the seal or a plate, metres.
const CLEAR_SEAL := 7.0
const CLEAR_PLATE := 3.0


static func register(api: ModApi, planet: String) -> void:
	# It reads this file's numbers, so it is loaded here rather than preloaded: no circle.
	var view: GDScript = load("res://mods/core/salt_seal_view.gd")
	_the_pair(api)
	api.map_object({"id": HOARD, "model": "models/chest.glb", "mark": "dot", "sound": "chest_open", "bot": false,
		"per_player": true, "body_size": Vector3(1.3, 1.05, 0.9), "scale": 1.5, "cost": 0.0, "gold": 40.0,
		"rarity": "red", "roll_tier": "large", "rarities": {"green": 85.0, "red": 15.0},
		"color": Color(0.5, 0.5, 0.54), "trim": Color(0.35, 0.55, 0.75),
		"hint": func(_world: World, _player: Player, _object: Dictionary) -> String:
			return String(TranslationServer.translate("HUD_SALT_HOARD"))})
	api.entity({"id": PLATE, "health": 0.0, "radius": 1.7, "height": 0.3, "mark": "dot",
		"color": Color(0.62, 0.8, 1.0),
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.plate(entity)})
	api.entity({"id": SEAL, "health": 0.0, "radius": BODY_RADIUS, "height": BODY_HEIGHT, "solid": true, "mark": "dot",
		"color": Color(0.62, 0.8, 1.0),
		"tick": func(world: World, e: Dictionary, _delta: float) -> void: _watch(world, e),
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.seal(entity, false)})
	api.entity({"id": OPENED, "health": 0.0, "radius": BODY_RADIUS, "height": 0.2, "mark": "",
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.seal(entity, true)})
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_build(ctx.world, planet))
	api.on("level.changed", func(ctx: Dictionary) -> void: _build(ctx.world, planet))
	api.on("boss.killed", func(ctx: Dictionary) -> void: _fallen(ctx.world, int(ctx.get("fight", 0))))


## The two that were shut in with it: the ancients' own keeper of stone, grown huge, and a lamp of theirs that flies.
## Both are mini-bosses with the bodies of the golem and the wisp.
static func _the_pair(api: ModApi) -> void:
	api.enemy_attack({"id": "salt_stamp", "shape": "circle", "at": "self", "radius": 6.0, "damage": 24.0,
		"windup": 1.3, "cooldown": 7.0, "recover": 0.8, "max_range": 6.5, "warn_sound": "boss_warning",
		"hit_sound": "boss_slam", "knock": 7.0, "knock_up": 6.0})
	api.enemy_attack({"id": "salt_heave", "shape": "circle", "at": "players", "count": 1, "radius": 3.2,
		"damage": 20.0, "windup": 1.5, "cooldown": 8.0, "recover": 0.4, "min_range": 7.0, "max_range": 45.0,
		"warn_sound": "boss_warning", "hit_sound": "boss_slam", "knock_up": 4.0})
	api.enemy_attack({"id": "salt_glare", "shape": "circle", "at": "players", "count": 3, "radius": 2.4,
		"damage": 16.0, "windup": 1.4, "cooldown": 6.5, "recover": 0.3, "max_range": 40.0,
		"warn_sound": "boss_warning", "hit_sound": "boss_slam"})
	api.enemy({"id": PAIR[0], "faction": "fauna", "health": 900.0, "speed": 2.6, "damage": 20.0,
		"attack_range": 24.0, "preferred_range": 9.0, "attack_cooldown": 3.6, "projectile": "boulder", "radius": 1.9,
		"height": 4.3, "cost": 140.0, "gold": 40.0, "weight": 0.0, "control_resist": 70.0, "mass": 8.0,
		"color": Color(0.72, 0.74, 0.8), "model": "models/golem.glb", "stats": {"size_pct": 80.0},
		"attack_sound": "golem_throw", "death_sound": "golem_death",
		"boss": {"mini": true, "health_per_player": 0.7, "health_per_difficulty": 1.0, "health_difficulty_power": 1.5,
			"phases": [{"below": 1.0, "attacks": ["salt_stamp", "salt_heave"]},
				{"below": 0.45, "attacks": ["salt_stamp", "salt_heave"], "items": {}}]}})
	api.enemy({"id": PAIR[1], "faction": "fauna", "health": 520.0, "speed": 4.0, "damage": 12.0,
		"attack_range": 26.0, "preferred_range": 14.0, "attack_cooldown": 2.0, "projectile": "fireball",
		"fly_height": 4.5, "radius": 1.6, "height": 3.4, "cost": 140.0, "gold": 40.0, "weight": 0.0,
		"control_resist": 60.0, "mass": 3.0, "color": Color(0.62, 0.8, 1.0), "model": "models/wisp.glb",
		"stats": {"size_pct": 260.0}, "attack_sound": "wisp_shot", "death_sound": "wisp_death",
		"boss": {"mini": true, "health_per_player": 0.7, "health_per_difficulty": 1.0, "health_difficulty_power": 1.5,
			"phases": [{"below": 1.0, "attacks": ["salt_glare"]}]}})


# --- Server -------------------------------------------------------------------------------------------------------

## The seal and the plates of the level that has just begun, if it is this planet's.
static func _build(world: World, planet: String) -> void:
	if not world.is_server or world.level == null or str(world.level_info().get("planet", "")) != planet:
		return
	if _find(world, SEAL) >= 0 or _find(world, OPENED) >= 0:
		return
	var courts := sites(world.level.layout, COURT_TAG)
	var plates := sites(world.level.layout, PLATE_TAG)
	if courts.is_empty() or plates.size() < 2:
		push_warning("[salt] no court or no two plates on this level: nothing is sealed")
		return
	var linger := linger_of(plates[0], plates[1])
	var ids: Array[int] = []
	for at: Vector3 in [plates[0], plates[1]]:
		var p := _ground(world, at)
		_clear(world, p, CLEAR_PLATE)
		ids.append(world.entities.spawn(PLATE, p,
			{"state": {"held": false, "until": 0.0, "linger": linger, "open": false}}))
	var court := _ground(world, courts[0])
	_clear(world, court, CLEAR_SEAL)
	var seal := world.entities.spawn(SEAL, court)
	if seal >= 0:
		world.entities.info(seal).memory.plates = ids


## Where on a level the pieces with a tag stand.
static func sites(layout: LevelGenerator.Layout, tag: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pl: Dictionary in layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if piece != null and piece.has_tag(tag):
			out.append(Vector3(pl.center.x, 0.0, pl.center.z))
	return out


static func linger_of(a: Vector3, b: Vector3) -> float:
	return roundf(Vector2(a.x - b.x, a.z - b.z).length() / LINGER_SPEED + LINGER_SPARE)


static func _ground(world: World, at: Vector3) -> Vector3:
	return Vector3(at.x, world.level.height_at(at.x, at.z), at.z)


static func _find(world: World, def_id: String) -> int:
	for e: Dictionary in world.entities.list.values():
		if e.def == def_id:
			return e.id
	return -1


## Moves whatever the level put down (chests and the like) out from under the work or a plate.
static func _clear(world: World, at: Vector3, reach: float) -> void:
	for o: Dictionary in world.objects.list.values():
		var away := Vector2(o.pos.x - at.x, o.pos.z - at.z)
		if away.length() >= reach:
			continue
		var way := away.normalized() if away.length() > 0.1 else Vector2(0.7071, 0.7071)
		var to := Vector2(at.x, at.z) + way * (reach + 1.5)
		world.objects.move(o.id, Vector3(to.x, world.level.height_at(to.x, to.y), to.y), 0.0)


static func stood_on(world: World, at: Vector3) -> bool:
	for p: Player in world.players.values():
		if p.alive and absf(p.position.y - at.y) < 1.6 \
				and Vector2(p.position.x - at.x, p.position.z - at.z).length() < PLATE_REACH:
			return true
	return false


## The shut seal's own tick: the plates go down and come up, and with both down it opens.
static func _watch(world: World, e: Dictionary) -> void:
	var time := world.run_time
	var down := 0
	var ids: Array = e.memory.get("plates", [])
	for id: int in ids:
		var plate: Dictionary = world.entities.info(id)
		if plate.is_empty():
			return
		var held := stood_on(world, plate.position)
		var state: Dictionary = plate.state.duplicate()
		if held != bool(state.held):
			state.held = held
			if not held:
				state.until = time + float(state.linger)
			world.entities.set_state(id, state)
		if held or time < float(state.until):
			down += 1
	if down >= 2:
		_open(world, e)


static func _open(world: World, e: Dictionary) -> void:
	var ids: Array = e.memory.get("plates", [])
	for id: int in ids:
		var state: Dictionary = world.entities.info(id).state.duplicate()
		state.open = true
		world.entities.set_state(id, state)
	var at: Vector3 = e.position
	world.entities.remove(e.id)
	var opened := world.entities.spawn(OPENED, at, {"state": {"at": world.run_time}})
	# What is left to do on this level: the pair to call, then their fights to outlive.
	var level := world.level.get_instance_id()
	world.after(RISE, func() -> void:
		var open: Dictionary = world.entities.info(opened)
		if open.is_empty() or world.level == null or world.level.get_instance_id() != level:
			return
		var fights: Array[int] = []
		for i in PAIR.size():
			var from := at + Vector3(2.6 if i == 0 else -2.6, 0.0, 0.0)
			var fight := world.boss_fight.call_boss(PAIR[i], from, {"group": "salt_pair", "warning": false, "music": ""})
			if fight >= 0:
				fights.append(fight)
		open.memory.fights = fights
		if fights.is_empty():
			_reward(world, at))


## A fight is over: with the last of the pair's the hoard is there.
static func _fallen(world: World, fight: int) -> void:
	var opened := _find(world, OPENED)
	if opened < 0:
		return
	var memory: Dictionary = world.entities.info(opened).memory
	var fights: Array = memory.get("fights", [])
	if fight not in fights:
		return
	fights.erase(fight)
	if fights.is_empty():
		_reward(world, world.entities.info(opened).position)


static func _reward(world: World, at: Vector3) -> void:
	world.objects.add(HOARD, _ground(world, at))
