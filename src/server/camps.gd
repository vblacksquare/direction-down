class_name Camps
extends RefCounted
## Server: the nests and outposts of the level (CampDef). They are planned when the level is (plan), their caches
## stand as map objects from then on, and their guards step onto the map with the first tick of the run.
##
## A camp sleeps until a player comes within `wake` of it or hurts a guard, and sleeps again once nobody is within
## `leash` for a while. A guard that may not fight (the camp sleeps, or it strayed past the leash) is held: it walks
## to its post (EnemyWorld.posts). While the camp fights and its core stands, the core calls reinforcements. When
## all of them are dead the cache opens, and the players are paid.
##
## Where a camp stands comes from its own random numbers (the level's seed), so it does not change what anything
## else draws.
##
## Hooks: "camp.place" (ctx.camp, ctx.position, ctx.cancel), "camp.call" (ctx.squad, ctx.cancel), "camp.cleared".

const PLACE_ATTEMPTS := 80
## Points of the ring that must be open ground, and how far above or below the middle they may lie, metres.
const RING_CHECKS := 8
const RING_RISE := 1.6
## Seconds a camp stays awake with nobody near.
const CALM_AFTER := 5.0
## A guard strayed past the leash fights again once back within this share of it.
const BACK_WITHIN := 0.6
## Camps together put at most this share of the director's enemy limit on the map. Where the guards the players call for
## would not fit, every camp gets fewer; one waits only if not even MIN_GUARDS fit beside the others' core and guards.
const LIMIT_SHARE := 0.34
const MIN_GUARDS := 2
const RETRY := 5.0
## A held guard that cannot get to its post for this long, with no player near, is put there.
const STUCK_AFTER := 10.0
const UNSEEN := 40.0

var world: World
## id is the index: {id, kind, center, cache (object id, -1), members: [{slot, gen, home, core, called, back, stuck,
## woken}], cleared, awake, calm, health, call_in, waves, manned, retry}
var list: Array[Dictionary] = []


func _init(p_world: World) -> void:
	world = p_world


func clear() -> void:
	list.clear()
	world.enemies.posts.clear()


## Places the camps of a new level. After MapObjects.spawn: the caches are map objects.
func plan() -> void:
	clear()
	if not GameModeDef.now().director:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(world.stages.info.seed), "camps"])
	for def: CampDef in Content.camps.values():
		if not stands_here(def):
			continue
		for n in roundi(def.count * Dials.of("camp_count_scale")):
			var spot: Variant = _spot(def, rng)
			if spot == null:
				continue
			var ctx := {"world": world, "camp": def.id, "position": spot, "cancel": false}
			Hooks.emit("camp.place", ctx)
			if not ctx.cancel and Content.camps.has(ctx.camp):
				add(ctx.camp, ctx.position)


## Whether a camp of this kind belongs to the planet of the level (CampDef.planets).
func stands_here(def: CampDef) -> bool:
	if not def.planets.is_empty():
		return (PlanetDef.current.id if PlanetDef.current else "") in def.planets
	var fauna := def.guards.keys().filter(func(id: String) -> bool:
		return Content.enemies.has(id) and Content.enemies[id].faction == Fauna.FACTION)
	return fauna.is_empty() or fauna.any(func(id: String) -> bool:
		return world.director.weight(Content.enemies[id]) > 0.0)


## Adds one camp at a position of the caller's choice. Before the players are sent the level (mods: from
## "camp.place", on the server). Returns its id, -1 for an unknown one.
func add(kind: String, center: Vector3) -> int:
	var def: CampDef = Content.camps.get(kind)
	if def == null:
		push_error("[camps] unknown camp '%s'" % kind)
		return -1
	var camp := {"id": list.size(), "kind": kind, "center": center, "cache": -1, "members": [], "cleared": false,
		"awake": false, "calm": 0.0, "health": 0.0, "call_in": float(def.reinforce.get("first", 4.0)), "waves": 0,
		"manned": false, "retry": 0.0}
	_stock(camp)
	list.append(camp)
	return camp.id


## The map objects were placed anew (the console's refill): the caches stand again.
func stock() -> void:
	for camp: Dictionary in list:
		_stock(camp)


func _stock(camp: Dictionary) -> void:
	var def: CampDef = Content.camps[camp.kind]
	if def.cache == "" or not Content.map_objects.has(def.cache):
		return
	var at: Vector3 = camp.center + Vector3(def.radius * 0.55, 0.0, 0.0)
	at.y = world.level.height_at(at.x, at.z)
	camp.cache = world.objects.add(def.cache, at if world.level.open_ground(at) else camp.center)
	world.objects.list[camp.cache].state = {"camp": camp.id, "open": camp.cleared}


func _spot(def: CampDef, rng: RandomNumberGenerator) -> Variant:
	var level := world.level
	for attempt in PLACE_ATTEMPTS:
		var p: Variant = def.placement.call(level, rng) if def.placement.is_valid() else level.ground_point(rng)
		if p == null or def.placement.is_valid():
			return p
		# Far enough from the boss too: its fight must not wake a camp.
		if Vector2(p.x, p.z).distance_to(level.spawn_rect.get_center()) < def.min_from_start or not level.open_ground(p) \
				or level.target_rect.grow(def.wake).has_point(Vector2(p.x, p.z)):
			continue
		if list.any(func(c: Dictionary) -> bool: return _flat(c.center, p) < def.spacing):
			continue
		if _ring_open(p, def.radius) and Reachability.from_ground(level, p):
			return p
	return null


func _ring_open(center: Vector3, radius: float) -> bool:
	for k in RING_CHECKS:
		var at := center + Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, TAU * k / RING_CHECKS)
		at.y = world.level.height_at(at.x, at.z)
		if absf(at.y - center.y) > RING_RISE or not world.level.open_ground(at):
			return false
	return true


## What clients are sent: [[id, kind, center, cleared], ...].
func pack() -> Array:
	return list.map(func(c: Dictionary) -> Array: return [c.id, c.kind, c.center, c.cleared])


func step(dt: float) -> void:
	var targets := world.alive_player_targets()
	var due: Array[Dictionary] = []
	for camp: Dictionary in list:
		if camp.cleared:
			continue
		if not camp.manned:
			camp.retry -= dt
			if camp.retry <= 0.0:
				due.append(camp)
		else:
			_step_camp(camp, dt, targets)
	if not due.is_empty():
		var garrisons := _garrisons()
		for camp: Dictionary in due:
			_man(camp, garrisons[camp.id])


## How many more the camps may put on the map.
func _room() -> int:
	var room := int(world.director.max_enemies * LIMIT_SHARE)
	for camp: Dictionary in list:
		room -= camp.members.size()
	return room


## Camp id -> the ids of the guards it is to get now, for every camp that has none: as many as the players call for, or
## the same share of them at every camp where that is too many.
func _garrisons() -> Dictionary:
	var wanted := {}
	var room := _room()
	var spare := 0
	for camp: Dictionary in list:
		if camp.cleared or camp.manned:
			continue
		var def: CampDef = Content.camps[camp.kind]
		var more := 1.0 + def.per_player * maxi(world.players.size() - 1, 0)
		var guards := {}
		var total := 0
		for id: String in def.guards:
			guards[id] = roundi(int(def.guards[id]) * more)
			total += guards[id]
		var least := mini(total, MIN_GUARDS)
		wanted[camp.id] = [guards, total, least]
		room -= least + (1 if def.core != "" else 0)
		spare += total - least
	var share := clampf(float(room) / spare, 0.0, 1.0) if spare > 0 else 1.0
	var out := {}
	for id: int in wanted:
		var guards: Dictionary = wanted[id][0]
		var least: int = wanted[id][2]
		out[id] = _cut(guards, least + int((int(wanted[id][1]) - least) * share))
	return out


## `count` of the guards in `guards` (enemy id -> how many), each kind in its proportion.
static func _cut(guards: Dictionary, count: int) -> Array[String]:
	var total := 0
	for id: String in guards:
		total += guards[id]
	var taken := {}
	var left := count
	for id: String in guards:
		taken[id] = guards[id] * count / maxi(total, 1)
		left -= taken[id]
	# What rounding down left over goes to the kinds that lost the most by it, the first named first.
	var rest: Array = guards.keys()
	var order := rest.duplicate()
	rest.sort_custom(func(a: String, b: String) -> bool:
		var lost_a: int = guards[a] * count % maxi(total, 1)
		var lost_b: int = guards[b] * count % maxi(total, 1)
		return lost_a > lost_b if lost_a != lost_b else order.find(a) < order.find(b))
	for id: String in rest.slice(0, left):
		taken[id] += 1
	var out: Array[String] = []
	for id: String in guards:
		for n in taken[id]:
			out.append(id)
	return out


## Puts the core and the guards on the map.
func _man(camp: Dictionary, ids: Array[String]) -> void:
	var def: CampDef = Content.camps[camp.kind]
	if ids.size() + (1 if def.core != "" else 0) > _room():
		camp.retry = RETRY
		return
	if def.core != "":
		_recruit(camp, def.core, camp.center, {"core": true})
	for k in ids.size():
		_recruit(camp, ids[k], _post(camp, def, k, ids.size()), {})
	# With nobody on the map (the limit, a hook) it is not cleared, only still to be manned.
	camp.manned = not camp.members.is_empty()
	camp.retry = RETRY
	camp.health = _health(camp)


func _post(camp: Dictionary, def: CampDef, k: int, total: int) -> Vector3:
	var at: Vector3 = camp.center + Vector3(def.radius * (1.0 if k % 2 == 0 else 0.7), 0.0, 0.0) \
		.rotated(Vector3.UP, TAU * (k + 0.5) / total)
	at.y = world.level.height_at(at.x, at.z)
	return at if world.level.open_ground(at) else camp.center


func _recruit(camp: Dictionary, id: String, at: Vector3, extra: Dictionary) -> void:
	var slot := world.director.put(id, at)
	if slot < 0:
		return
	# A garrison has been waiting here; only those called into a fight come into being before the players.
	if not extra.get("called", false):
		world.enemies.settle(slot)
	var member := {"slot": slot, "gen": world.enemies.gen[slot], "home": at, "core": false, "called": false,
		"back": true, "stuck": 0.0, "woken": false}
	member.merge(extra, true)
	camp.members.append(member)
	world.enemies.posts[slot] = at
	# It looks outwards, at whoever comes.
	var out := at - (camp.center as Vector3)
	if out.length_squared() > 0.25:
		world.enemies.yaw[slot] = atan2(out.x, out.z)


func _health(camp: Dictionary) -> float:
	var sum := 0.0
	for m: Dictionary in camp.members:
		sum += world.enemies.hp[m.slot]
	return sum


func _step_camp(camp: Dictionary, dt: float, targets: Array) -> void:
	var def: CampDef = Content.camps[camp.kind]
	var e := world.enemies
	var lost := false
	for k in range(camp.members.size() - 1, -1, -1):
		var m: Dictionary = camp.members[k]
		# One that went over to the players guards nothing any more.
		if e.alive[m.slot] == 0 or e.gen[m.slot] != m.gen or e.sides.is_ally(m.slot):
			camp.members.remove_at(k)
			lost = true
	if camp.members.is_empty():
		# The fire of the evacuation clears nothing: nobody earned it. It is "over" already in the tick it goes out.
		if world.evacuation.stage not in ["burning", "over"]:
			_cleared(camp, def)
		return

	var near := INF
	for t: Array in targets:
		near = minf(near, _flat(t[1], camp.center))
	var health := _health(camp)
	var hurt: bool = lost or health < camp.health - 0.5
	if near <= def.wake or hurt:
		camp.awake = true
		camp.calm = CALM_AFTER
	elif camp.awake and near > def.leash:
		camp.calm -= dt
		camp.awake = camp.calm > 0.0

	for m: Dictionary in camp.members:
		var i: int = m.slot
		if camp.awake and not m.woken:
			m.woken = true
			world.director.catch_up(i)
		var away := _flat(e.pos[i], camp.center)
		if not camp.awake or away > def.leash:
			m.back = true
		elif away < def.leash * BACK_WITHIN:
			m.back = false
		if not m.back:
			e.posts.erase(i)
			m.stuck = 0.0
			continue
		e.posts[i] = m.home
		if near > UNSEEN and _flat(e.pos[i], m.home) > 3.0:
			m.stuck += dt
			if m.stuck > STUCK_AFTER:
				e.pos[i] = m.home + Vector3(0.0, e.defs[e.etype[i]].fly_height, 0.0)
				m.stuck = 0.0
		else:
			m.stuck = 0.0
	camp.health = _health(camp)
	if camp.awake:
		_call_more(camp, def, dt)


## The core, while it stands, calls more guards to a camp that is fighting.
func _call_more(camp: Dictionary, def: CampDef, dt: float) -> void:
	if def.reinforce.is_empty() or camp.waves >= int(def.reinforce.get("waves", 4)):
		return
	var cores: Array = camp.members.filter(func(m: Dictionary) -> bool: return m.core)
	if cores.is_empty():
		return
	camp.call_in -= dt
	if camp.call_in > 0.0:
		return
	camp.call_in = float(def.reinforce.get("every", 12.0))
	var room: int = int(def.reinforce.get("max", 6)) - camp.members.filter(func(m: Dictionary) -> bool: return m.called).size()
	var squad: Dictionary = (def.reinforce.get("squad", {}) as Dictionary).duplicate()
	var ctx := {"world": world, "id": camp.id, "camp": camp.kind, "squad": squad, "cancel": false}
	Hooks.emit("camp.call", ctx)
	if ctx.cancel or room <= 0:
		return
	var ids: Array[String] = []
	for id: String in ctx.squad:
		for n in int(ctx.squad[id]):
			ids.append(id)
	var before: int = camp.members.size()
	for k in mini(ids.size(), room):
		_recruit(camp, ids[k], _post(camp, def, k + camp.waves * 3, maxi(ids.size(), 3) * 2), {"called": true, "woken": true})
	if camp.members.size() == before:
		return
	camp.waves += 1
	camp.health = _health(camp)
	var at: Vector3 = world.enemies.pos[cores[0].slot]
	if str(def.reinforce.get("sound", "")) != "":
		world.push_event(["bosssfx", def.reinforce.sound, at])
	if str(def.reinforce.get("vfx", "")) != "":
		var args: Dictionary = {"radius": def.radius}.merged(def.reinforce.get("look", {}))
		world.push_event(["vfx", def.reinforce.vfx, at, args])


func _cleared(camp: Dictionary, def: CampDef) -> void:
	camp.cleared = true
	var object: Dictionary = world.objects.list.get(camp.cache, {})
	if not object.is_empty():
		object.state["open"] = true
		world.objects.refresh(object)
	var from: Vector3 = object.pos if not object.is_empty() else camp.center
	var was_from := world.gain_from
	world.gain_from = from
	if def.gold > 0.0:
		world._share_gold(MapObjects.price(def.gold, world.difficulty), from)
	world.push_event(["camp", camp.id])
	print("[server] camp %d (%s) cleared" % [camp.id, camp.kind])
	Hooks.emit("camp.cleared", {"world": world, "id": camp.id, "camp": camp.kind, "position": camp.center})
	world.gain_from = was_from


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
