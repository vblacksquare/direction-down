extends RefCounted
## The Well of the Hollow (planet_hollow.gd): a pit in the floor of one hall with a faint gold light at its bottom, a
## chest that holds a legendary or an epic card, even odds. Whoever jumps down cannot climb back. A pack wakes below
## them; once it is dead, steps of stone come out of the wall. The server alone runs it; the chest is a map object and
## the steps are solids of the level, so everybody is told and a late joiner sees them.

const CHEST := "hw_well_chest"
## Who lives below: so many of each, and so many more of the first for each player.
const PACK := {"spider": 5, "golem": 2, "wisp": 2}
const PACK_PER_PLAYER := 2
## The steps open by themselves this long after the pack woke, should one of it be lost somewhere.
const PATIENCE := 120.0
## A step is this high and this wide, metres.
const RISE := 1.2
const STEP_WIDE := 2.7


static func register(api: ModApi, planet: String) -> void:
	var well := _Well.new()
	well.planet = planet
	api.map_object({"id": CHEST, "name_key": "OBJECT_HW_WELL_CHEST_NAME", "planets": [planet], "count": 1,
		"placement": _at_the_bottom, "model": "models/chest.glb", "mark": "", "bot": false, "sound": "chest_open",
		"body_size": Vector3(1.3, 1.05, 0.9), "scale": 1.25, "color": Color(0.36, 0.13, 0.13),
		"trim": Color(0.62, 0.5, 0.22), "rarity": "red", "rarities": {"epic": 50.0, "red": 50.0}, "roll_tier": "rare",
		"glow": Color(1.0, 0.76, 0.24), "lamp": Vector3(0.0, 1.6, 0.0), "lamp_reach": 7.0})
	api.on("run.tick", func(ctx: Dictionary) -> void: well.tick(ctx.world))


static func _at_the_bottom(level: Level, _rng: RandomNumberGenerator) -> Variant:
	var notes := level.layout.notes
	if not notes.has("well"):
		return null
	var at: Vector2 = notes.well
	return Vector3(at.x, level.height_at(at.x, at.y), at.y)


class _Well:
	extends RefCounted
	const Well := preload("hollow_well.gd")
	var planet := ""
	## The level all below is about.
	var _level := 0
	## The pack, [slot, generation]; when it woke (below 0: it sleeps); whether the steps are out.
	var _pack: Array = []
	var _woke := -1.0
	var _open := false
	var _looked := 0

	func tick(world: World) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet or world.level == null \
				or not world.level.layout.notes.has("well"):
			return
		if world.level.get_instance_id() != _level:
			_level = world.level.get_instance_id()
			_pack.clear()
			_woke = -1.0
			_open = false
		if _open or int(world.run_time * 2.0) == _looked:
			return
		_looked = int(world.run_time * 2.0)
		if _woke < 0.0:
			if _somebody_below(world):
				_wake(world)
		elif world.run_time - _woke > Well.PATIENCE or not _alive(world):
			_climb_out(world)

	func _somebody_below(world: World) -> bool:
		var notes := world.level.layout.notes
		var middle: Vector2 = notes.well
		for p: Player in world.players.values():
			if p.alive and p.position.y < float(notes.well_top) - 4.0 \
					and Vector2(p.position.x, p.position.z).distance_to(middle) < float(notes.well_radius) + 1.0:
				return true
		return false

	func _wake(world: World) -> void:
		_woke = world.run_time
		var notes := world.level.layout.notes
		var middle: Vector2 = notes.well
		var kinds: Array[String] = []
		for id: String in Well.PACK:
			for i in int(Well.PACK[id]):
				kinds.append(id)
		for i in Well.PACK_PER_PLAYER * world.players.size():
			kinds.append(Well.PACK.keys()[0])
		for i in kinds.size():
			var at := middle + Vector2.from_angle(TAU * i / kinds.size()) * (float(notes.well_radius) - 2.0)
			var slot := world.director.put(kinds[i], Vector3(at.x, float(notes.well_bottom) + 0.2, at.y))
			if slot >= 0:
				_pack.append([slot, world.enemies.gen[slot]])
		_tell(world, "HW_WELL_WAKES")

	func _alive(world: World) -> bool:
		var e := world.enemies
		for who: Array in _pack:
			if who[0] < e.size and e.alive[who[0]] == 1 and e.gen[who[0]] == who[1]:
				return true
		return false

	## Steps round the wall, each a jump above the one before.
	func _climb_out(world: World) -> void:
		_open = true
		var notes := world.level.layout.notes
		var middle: Vector2 = notes.well
		var bottom := float(notes.well_bottom)
		var out := float(notes.well_radius) - Well.STEP_WIDE * 0.5
		var count := ceili((float(notes.well_top) - bottom) / Well.RISE)
		for k in count:
			var angle := k * Well.STEP_WIDE / out
			var at := middle + Vector2.from_angle(angle) * out
			var high := (k + 1) * Well.RISE
			world.solids.add({"center": Vector3(at.x, bottom + high * 0.5, at.y),
				"size": Vector3(Well.STEP_WIDE, high, Well.STEP_WIDE), "yaw": -angle, "color": Color(0.13, 0.135, 0.15)})
		_tell(world, "HW_WELL_STEPS")

	func _tell(world: World, key: String) -> void:
		for peer: int in world.players:
			world.push_event(["msg", peer, key])
