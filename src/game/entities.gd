class_name Entities
extends Node
## Networked things of mods (EntityDef), the node World/Entities: a turret, a payload, a totem, somebody to talk to. The
## server keeps them, moves them and takes their damage; clients get events (appeared, moves, state, health, gone) and
## draw them, late joiners all of it. {"kind": "entity", "id"} is a body reference to one (Combat).
##
## An entity is a dictionary: id, def (EntityDef id), position (its feet), yaw, side, team (EnemySides' number of the
## side), owner (World.encode_ref: a peer id above 0, 0 nobody), health, max_health, state (the mod's, the clients get
## it), memory (the mod's, server only), left (seconds of its lifetime, 0 forever), keep, moving (the way it goes, only
## while it moves).
##
## Hooks (server): "entity.spawned" {world, entity}, "entity.hurt" {world, entity, attacker, amount, type, tags},
## "entity.died" {world, entity, attacker}. Client: "entity.view" (EntityView).

## World.encode_ref of an entity is -(REF_BASE + id): below every enemy's code, and still an int32.
const REF_BASE := 1 << 30
const MAX_STATE := 4096
## Server ticks between two batches of health and facing.
const FLUSH_EVERY := 6

var world: World
## Id -> entity; read it, change it through the methods.
var list: Dictionary = {}
## Those that can be hurt: what enemies and attacks look at.
var targetable := 0
## Those that can be used or are solid: what the rest looks at.
var _solids := 0
var _next := 1
## Id -> {from, to, time, seconds, follow}.
var _moving: Dictionary = {}
## Server: ids whose health or facing may have changed, and what was last sent of each: [health step, yaw].
var _changed: Dictionary = {}
var _sent: Dictionary = {}
var _tick_wait := 0.0
var _flush := 0
var _warned := false


func _init(p_world: World) -> void:
	name = "Entities"
	world = p_world


static func ref(id: int) -> Dictionary:
	return {"kind": "entity", "id": id}


## World.encode_ref of entity `id`, and back (0 for another code).
static func code_of(id: int) -> int:
	return -(REF_BASE + id)


static func id_of(code: int) -> int:
	return -code - REF_BASE if code <= -REF_BASE else 0


static func def_of(entity: Dictionary) -> EntityDef:
	return Content.entities.get(entity.get("def", ""))


## The entity `id`, {} for none. Change it through the methods, except `memory`.
func info(id: int) -> Dictionary:
	return list.get(id, {})


## The ids within `reach` metres of a point (to their side, not their middle), the nearest first. filter(entity) -> bool.
func near(position: Vector3, reach: float, filter: Callable = Callable()) -> Array[int]:
	var found: Array = []
	for e: Dictionary in list.values():
		var away := position.distance_to(e.position) - def_of(e).radius
		if away <= reach and (not filter.is_valid() or filter.call(e)):
			found.append([away, e.id])
	found.sort()
	var out: Array[int] = []
	for f: Array in found:
		out.append(f[1])
	return out


## Server: a new entity of `def_id` at `position` (its feet); its id, -1 if there is no such entity or the rule
## "entity_max" is reached. options: owner (a player's peer id or a body reference), yaw, state, side, health (also its
## most), lifetime.
func spawn(def_id: String, position: Vector3, options: Dictionary = {}) -> int:
	var def: EntityDef = Content.entities.get(def_id)
	if not world.is_server or def == null or not position.is_finite():
		if world.is_server:
			push_warning("[entities] no entity \"%s\" or no place for it" % def_id)
		return -1
	if list.size() >= int(Dials.of("entity_max")):
		if not _warned:
			_warned = true
			push_warning("[entities] no more than %d at once (rule \"entity_max\")" % int(Dials.of("entity_max")))
		return -1
	var owner: Variant = options.get("owner", 0)
	var health := maxf(float(options.get("health", def.health)), 0.0)
	var side := str(options.get("side", def.side))
	var state: Dictionary = options.get("state", {})
	if not _fits(state):
		state = {}
	var e := {"id": _next, "def": def_id, "position": position, "yaw": float(options.get("yaw", 0.0)), "side": side,
		"team": world.enemies.sides.team_named(side), "owner": world.encode_ref(owner) if owner is Dictionary else int(owner),
		"health": health, "max_health": health, "state": state.duplicate(true), "memory": {},
		"left": maxf(float(options.get("lifetime", def.lifetime)), 0.0), "keep": def.keep}
	_next += 1
	_put_in(e, def)
	_sent[e.id] = [_step_of(e), e.yaw]
	for peer: int in world.ready_peers:
		_s_add.rpc_id(peer, _pack(e))
	if def.solid:
		_push_players(e, def)
	Hooks.emit("entity.spawned", {"world": world, "entity": e})
	return e.id


## Server: takes it to `to` in `seconds` (below 0: at EntityDef.speed; 0 or no speed: at once). Along the ground it
## follows the ground.
func move(id: int, to: Vector3, seconds: float = -1.0) -> bool:
	var e: Dictionary = list.get(id, {})
	if not world.is_server or e.is_empty() or not to.is_finite() or not is_finite(seconds):
		return false
	var from: Vector3 = e.position
	if seconds < 0.0:
		var speed := def_of(e).speed
		seconds = from.distance_to(to) / speed if speed > 0.0 else 0.0
	_start_move(e, from, to, seconds)
	for peer: int in world.ready_peers:
		_s_move.rpc_id(peer, id, from, to, seconds)
	return true


## Server: faces it (radians, 0 is -Z).
func turn(id: int, yaw: float) -> bool:
	var e: Dictionary = list.get(id, {})
	if not world.is_server or e.is_empty() or not is_finite(yaw):
		return false
	if e.yaw != yaw:
		e.yaw = yaw
		_changed[id] = true
	return true


## Server: replaces its state (plain values, MAX_STATE bytes); the clients get it.
func set_state(id: int, state: Dictionary) -> bool:
	var e: Dictionary = list.get(id, {})
	if not world.is_server or e.is_empty() or not _fits(state):
		return false
	if e.state != state:
		e.state = state.duplicate(true)
		for peer: int in world.ready_peers:
			_s_state.rpc_id(peer, id, e.state)
	return true


## Server: damage from a script, through Combat.deal; the health it took.
func hurt(id: int, amount: float, attacker: Dictionary = {}, type: String = "pure") -> float:
	var before := float((list.get(id, {}) as Dictionary).get("health", 0.0))
	Combat.deal(world, attacker if not attacker.is_empty() else {"kind": "none", "id": 0}, ref(id), amount, type, 0.0)
	return before - maxf(float((list.get(id, {}) as Dictionary).get("health", 0.0)), 0.0)


## Server: takes it away. reason: told to the clients ("removed", "died", "expired", "level").
func remove(id: int, reason: String = "removed") -> bool:
	if not world.is_server or not list.has(id):
		return false
	_drop(id)
	for peer: int in world.ready_peers:
		_s_remove.rpc_id(peer, id, reason)
	return true


func count() -> int:
	return list.size()


## The bodies in a blow's sweep: within `reach` of `origin` and `half_angle` degrees of the level `forward`.
func in_cone(origin: Vector3, forward: Vector3, reach: float, half_angle: float, team: int,
		spare: bool, players: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ahead := Vector2(forward.x, forward.z).normalized()
	for e: Dictionary in list.values():
		if e.max_health <= 0.0 or e.health <= 0.0 or spares(e, team, spare, players) or gap(e, origin) > reach:
			continue
		var to := Vector2(e.position.x - origin.x, e.position.z - origin.z)
		if to.length() < def_of(e).radius + 0.8 or to.normalized().dot(ahead) >= cos(deg_to_rad(half_angle)):
			out.append(ref(e.id))
	return out


## Those with a `use` the player could reach, as candidates of the interact key (Interact), from their sides.
func offer(p: Player, found: Array) -> void:
	for e: Dictionary in list.values():
		var def := def_of(e)
		if not def.use.is_valid():
			continue
		var reach := def.use_reach + def.radius
		if p.position.distance_squared_to(e.position) > reach * reach:
			continue
		var hint: Variant = def.hint
		if hint is Callable:
			# Only the client words it, and one that answers "" offers nothing there.
			hint = def.name_key if world.is_server else str((hint as Callable).call(world, p, e))
			if hint == "":
				continue
		elif str(hint) == "":
			hint = def.name_key
		found.append({"position": e.position, "reach": reach, "hint": hint, "use": _used.bind(e.id)})


func _used(p_world: World, p: Player, _candidate: Dictionary, id: int) -> void:
	var e: Dictionary = list.get(id, {})
	if not e.is_empty():
		def_of(e).use.call(p_world, p, e)


## Server: a new level (kept ones stay, for carry()) or a new run.
func clear(keep_kept: bool = true) -> void:
	for id: int in list.keys():
		if not (keep_kept and list[id].keep):
			remove(id, "level")
	if list.is_empty():
		_warned = false


## Server: puts the kept ones into the new level, round their owner, else round where the players come in.
func carry() -> void:
	var n := 0
	for e: Dictionary in list.values():
		var p: Player = world.players.get(e.owner)
		var base := p.position if p else world.level.player_spawn_point(world.rng)
		var at := base + Vector3(1.6 + def_of(e).radius, 0.0, 0.0).rotated(Vector3.UP, n * 1.3)
		at.y = world.level.height_at(at.x, at.z)
		if world.level.distance_outside(at) > 0.0 or absf(at.y - base.y) > 1.5:
			at = base
		_moving.erase(e.id)
		e.erase("moving")
		_place(e, at)
		n += 1


## Server: what a peer that looks at the level needs.
func send_to(peer: int) -> void:
	_s_all.rpc_id(peer, list.values().map(_pack))


# --- Damage (server, for World and Combat) ----------------------------------------

## Whether the damage killed it.
func apply_damage(id: int, amount: float) -> bool:
	# A "damage.before" handler may have taken it away.
	var e: Dictionary = list.get(id, {})
	if e.is_empty() or e.max_health <= 0.0:
		return false
	e.health -= amount
	_changed[id] = true
	return e.health <= 0.0


func heal(id: int, amount: float) -> void:
	var e: Dictionary = list[id]
	# Also back from below nothing, in "on_death".
	e.health = minf(maxf(e.health, 0.0) + amount, e.max_health)
	_changed[id] = true


## Combat has dealt it damage.
func struck(id: int, ctx: Dictionary) -> void:
	var e: Dictionary = list.get(id, {})
	if e.is_empty():
		return
	var def := def_of(e)
	var amount: float = ctx.amount - ctx.absorbed
	if def.on_hit.is_valid():
		def.on_hit.call(world, e, {"attacker": ctx.attacker, "amount": amount, "type": ctx.type, "tags": ctx.tags,
			"killed": ctx.killed})
	if Hooks.has_handlers("entity.hurt"):
		Hooks.emit("entity.hurt", {"world": world, "entity": e, "attacker": ctx.attacker, "amount": amount,
			"type": ctx.type, "tags": ctx.tags})


## Its health ran out (World.on_killed).
func died(id: int, attacker: Dictionary) -> void:
	var e: Dictionary = list.get(id, {})
	if e.is_empty() or e.get("dying", false):
		return
	# Nothing strikes it again while the handlers run.
	e["dying"] = true
	var def := def_of(e)
	if def.on_death.is_valid():
		def.on_death.call(world, e, attacker)
	Hooks.emit("entity.died", {"world": world, "entity": e, "attacker": attacker})
	e.erase("dying")
	if list.has(id) and e.health <= 0.0:
		remove(id, "died")


func alive(id: int) -> bool:
	return list.has(id) and not list[id].get("dying", false)


func center_of(id: int) -> Vector3:
	var e: Dictionary = list.get(id, {})
	return Vector3.ZERO if e.is_empty() else (e.position as Vector3) + Vector3(0.0, def_of(e).height * 0.5, 0.0)


## Effects that hurt (EffectDef.hurts) burn on it as on a body; others do not take.
func add_effect(id: int, e: int, time: float, stacks: int, power: float, source: int) -> bool:
	var entity: Dictionary = list.get(id, {})
	var def := Effects.defs()[e]
	if entity.is_empty() or not def.hurts():
		return false
	var held: Dictionary = entity.get_or_add("effects", {})
	if held.is_empty():
		entity["dot"] = Effects.TICK
	var s: Array = held.get(e, [0.0, 0, 0.0, 0])
	if Effects.lasts(def, s[1], s[2], stacks, power):
		s[0] = maxf(s[0], time)
	s[2] = Effects.piled(def, s[1], s[2], stacks, power)
	s[1] += mini(stacks, def.max_stacks - int(s[1]))
	s[3] = source
	held[e] = s
	return true


## [seconds left, stacks, power, source] of effect `e` on it, [] for none.
func effect(id: int, e: int) -> Array:
	return (list.get(id, {}).get("effects", {}) as Dictionary).get(e, [])


# --- Targets (server) -----------------------------------------------------------

## The team of players (Teams) an entity of theirs belongs to: its owner's, "" for none.
func team_id(id: int) -> String:
	var e: Dictionary = list.get(id, {})
	if not world.teams.active or e.is_empty() or e.team != EnemySides.PLAYERS:
		return ""
	if e.owner > 0:
		return world.teams.team_of(e.owner)
	if e.owner <= -REF_BASE:
		return team_id(id_of(e.owner)) if id_of(e.owner) != id else ""
	return world.enemies.sides.team_id(world.enemies.sides.slot_of(e.owner)) if e.owner < 0 and world.enemies else ""


## Whether an attack for the side `team` passes over an entity: one of that side, if `spare`. `players` is the team of
## players it is of: what belongs to another team is never passed over, what belongs to the same one always.
func spares(e: Dictionary, team: int, spare: bool, players: String) -> bool:
	if e.team != team:
		return false
	var theirs := team_id(e.id) if players != "" else ""
	return spare if theirs == "" else theirs == players


## The entities of another side than `team` (or of another team's than `players`) that can be hurt and are there.
func foes(team: int, players: String = "") -> Array:
	var out: Array = []
	if targetable == 0:
		return out
	for e: Dictionary in list.values():
		if not spares(e, team, true, players) and e.max_health > 0.0 and e.health > 0.0:
			out.append(e)
	return out


## The first one a shot of `team` meets along a ray, closer than `max_range`: {"id", "distance"}, or empty. spare,
## players: as in spares().
func on_ray(origin: Vector3, dir: Vector3, max_range: float, team: int, spare: bool, except: int = 0,
		players: String = "") -> Dictionary:
	var best := {}
	var far := max_range
	for e: Dictionary in list.values():
		if e.max_health <= 0.0 or e.health <= 0.0 or e.id == except or spares(e, team, spare, players):
			continue
		var t := ray_distance(e, origin, dir)
		if t >= 0.0 and t <= far:
			best = {"id": e.id, "distance": t}
			far = t
	return best


## Bodies of those that can be hurt within `radius` of a point, the nearest first. spare, players: as in spares().
func around(point: Vector3, radius: float, team: int, spare: bool,
		players: String = "") -> Array[Dictionary]:
	var found: Array = []
	for e: Dictionary in list.values():
		if e.max_health <= 0.0 or e.health <= 0.0 or spares(e, team, spare, players):
			continue
		var away := gap(e, point)
		if away <= radius:
			found.append([away, e.id])
	found.sort()
	var out: Array[Dictionary] = []
	for f: Array in found:
		out.append(ref(f[1]))
	return out


## Metres along the ray to its body, 0 from inside it, -1 for a miss.
static func ray_distance(e: Dictionary, origin: Vector3, dir: Vector3) -> float:
	var def := def_of(e)
	var at: Vector3 = e.position
	var r := def.radius
	var low := at.y
	var high := at.y + def.height
	var from := Vector2(origin.x - at.x, origin.z - at.z)
	var flat := Vector2(dir.x, dir.z)
	# The stretch of the ray inside the round wall, then inside the two ends.
	var first := 0.0
	var last := INF
	var a := flat.length_squared()
	if a > 0.000001:
		var b := from.dot(flat)
		var under := b * b - a * (from.length_squared() - r * r)
		if under < 0.0:
			return -1.0
		first = maxf((-b - sqrt(under)) / a, 0.0)
		last = (-b + sqrt(under)) / a
	elif from.length_squared() > r * r:
		return -1.0
	if absf(dir.y) > 0.000001:
		var t0 := (low - origin.y) / dir.y
		var t1 := (high - origin.y) / dir.y
		first = maxf(first, minf(t0, t1))
		last = minf(last, maxf(t0, t1))
	elif origin.y < low or origin.y > high:
		return -1.0
	return first if first <= last else -1.0


## Metres from a point to its body, 0 inside it.
static func gap(e: Dictionary, point: Vector3) -> float:
	var def := def_of(e)
	var at: Vector3 = e.position
	var flat := maxf(Vector2(point.x - at.x, point.z - at.z).length() - def.radius, 0.0)
	return Vector2(flat, point.y - clampf(point.y, at.y, at.y + def.height)).length()


# --- Time (server) ---------------------------------------------------------------

## A server tick, after the enemies have moved.
func step(delta: float) -> void:
	if list.is_empty():
		return
	_advance(delta)
	_tick_wait += delta
	if world.tick % NetConst.ENEMY_TICK_EVERY == 0:
		var dt := _tick_wait
		_tick_wait = 0.0
		for id: int in list.keys():
			if not list.has(id):
				continue
			var e: Dictionary = list[id]
			if e.left > 0.0:
				e.left -= dt
				if e.left <= 0.0:
					remove(id, "expired")
					continue
			if e.has("effects"):
				_step_effects(e, dt)
				if not list.has(id):
					continue
			var def := def_of(e)
			if def.tick.is_valid():
				def.tick.call(world, e, dt)
		if _solids > 0:
			_push_enemies()
	_flush += 1
	if _flush >= FLUSH_EVERY:
		_flush = 0
		_send_changes()


func _step_effects(e: Dictionary, delta: float) -> void:
	e.dot -= delta
	var tick: bool = e.dot <= 0.0
	if tick:
		e.dot += Effects.TICK
	var held: Dictionary = e.effects
	for k: int in held.keys():
		if not alive(e.id) or not held.has(k):
			return
		var s: Array = held[k]
		if tick:
			Effects.tick_damage(world, s[3], ref(e.id), k, s[1], s[2], Effects.TICK)
		s[0] -= delta
		if s[0] <= 0.0 and alive(e.id):
			held.erase(k)
			Effects.expired(world, ref(e.id), k)
	if held.is_empty():
		e.erase("effects")


## Enemies inside a solid one are put out to its side.
func _push_enemies() -> void:
	var enemies := world.enemies
	for e: Dictionary in list.values():
		var def := def_of(e)
		if not def.solid:
			continue
		var at: Vector3 = e.position
		for i in enemies.nearest(at, def.radius + enemies.max_radius + def.height, 64, [], true):
			var p := enemies.pos[i]
			if p.y >= at.y + def.height or p.y + enemies.height_of(i) <= at.y:
				continue
			var out := Vector2(p.x - at.x, p.z - at.z)
			var least := def.radius + enemies.radius_of(i)
			var away := out.length()
			if away >= least:
				continue
			out = out / away if away > 0.001 else Vector2.from_angle(i * 2.4)
			enemies.pos[i] = Vector3(at.x + out.x * least, p.y, at.z + out.y * least)


func _push_players(e: Dictionary, def: EntityDef) -> void:
	world.solids.make_room((e.position as Vector3) + Vector3(0.0, def.height * 0.5, 0.0),
		Vector3(def.radius * 2.0, def.height, def.radius * 2.0), 0.0, false, true)


func _send_changes() -> void:
	if _changed.is_empty():
		return
	var out: Array = []
	for id: int in _changed:
		if not list.has(id):
			continue
		var e: Dictionary = list[id]
		var step := _step_of(e)
		var sent: Array = _sent.get(id, [-1, 0.0])
		if sent[0] != step or sent[1] != e.yaw:
			_sent[id] = [step, e.yaw]
			out.append([id, e.health, e.yaw])
	_changed.clear()
	if not out.is_empty():
		for peer: int in world.ready_peers:
			_s_update.rpc_id(peer, out)


## Its health in whole hundredths, what a bar shows.
static func _step_of(e: Dictionary) -> int:
	return ceili(clampf(e.health / e.max_health, 0.0, 1.0) * 100.0) if e.max_health > 0.0 else 0


static func _fits(state: Dictionary) -> bool:
	if ModSynced.plain(state) and var_to_bytes(state).size() <= MAX_STATE:
		return true
	push_warning("[entities] a state is plain values of at most %d bytes" % MAX_STATE)
	return false


# --- Both sides -------------------------------------------------------------------

func _put_in(e: Dictionary, def: EntityDef) -> void:
	list[e.id] = e
	if e.max_health > 0.0:
		targetable += 1
	if def.solid:
		_solids += 1
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = def.radius
		cylinder.height = def.height
		shape.shape = cylinder
		shape.position.y = def.height * 0.5
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.add_child(shape)
		body.position = e.position
		add_child(body)
		e["body"] = body


func _drop(id: int) -> void:
	var e: Dictionary = list[id]
	if e.max_health > 0.0:
		targetable -= 1
	if e.has("body"):
		_solids -= 1
		# Out of the space at once: a replay of the same frame must not meet it.
		remove_child(e.body)
		e.body.queue_free()
		e.erase("body")
	if e.has("node"):
		e.node.queue_free()
		e.erase("node")
	list.erase(id)
	_moving.erase(id)
	_changed.erase(id)
	_sent.erase(id)
	if world.is_server:
		world.enemies.sides.forget_code(code_of(id))


func _place(e: Dictionary, at: Vector3) -> void:
	e.position = at
	if e.has("body"):
		e.body.position = at
	if e.has("node"):
		e.node.position = at


func _start_move(e: Dictionary, from: Vector3, to: Vector3, seconds: float) -> void:
	var layout := world.level.layout
	var follow := absf(from.y - layout.terrain_at(from.x, from.z)) < 0.3 and absf(to.y - layout.terrain_at(to.x, to.z)) < 0.3
	_moving[e.id] = {"from": from, "to": to, "time": 0.0, "seconds": maxf(seconds, 0.0), "follow": follow}
	var way := to - from
	e["moving"] = Vector3(way.x, 0.0, way.z).normalized()
	_place(e, from)
	if seconds <= 0.0:
		_advance(0.0)
	_update(e)


func _advance(delta: float) -> void:
	if _moving.is_empty():
		return
	for id: int in _moving.keys():
		var m: Dictionary = _moving[id]
		var e: Dictionary = list[id]
		m.time += delta
		var share := 1.0 if m.seconds <= 0.0 else minf(m.time / m.seconds, 1.0)
		var at: Vector3 = (m.from as Vector3).lerp(m.to, share)
		if share >= 1.0:
			at = m.to
			_moving.erase(id)
			e.erase("moving")
		elif m.follow:
			at.y = world.level.layout.terrain_at(at.x, at.z)
		_place(e, at)
		if share >= 1.0:
			_update(e)


func _update(e: Dictionary) -> void:
	var def := def_of(e)
	if e.has("node") and def.update.is_valid():
		def.update.call(e.node, e)


func _pack(e: Dictionary) -> Array:
	var m: Dictionary = _moving.get(e.id, {})
	return [e.id, e.def, e.position, e.yaw, e.side, e.team, e.owner, e.health, e.max_health, e.state, e.left, e.keep,
		[] if m.is_empty() else [m.to, maxf(m.seconds - m.time, 0.0)]]


# --- Client ----------------------------------------------------------------------

func apply(entries: Array) -> void:
	for id: int in list.keys():
		_drop(id)
	for entry: Array in entries:
		_take_in(entry)


func _take_in(x: Array) -> void:
	if list.has(x[0]):
		_drop(x[0])
	var def: EntityDef = Content.entities.get(x[1])
	if def == null:
		return
	var e := {"id": x[0], "def": x[1], "position": x[2], "yaw": x[3], "side": x[4], "team": x[5], "owner": x[6],
		"health": x[7], "max_health": x[8], "state": x[9], "memory": {}, "left": x[10], "keep": x[11]}
	_put_in(e, def)
	if not world.is_bot:
		var node := EntityView.make(world, def, e)
		add_child(node)
		e["node"] = node
	if not (x[12] as Array).is_empty():
		_start_move(e, e.position, x[12][0], x[12][1])
	else:
		_update(e)


## Client only (a server moves them in step()); the engine turns this on by itself, whatever _init asked for.
func _physics_process(delta: float) -> void:
	if world.is_server or world.paused:
		return
	_advance(delta)
	for e: Dictionary in list.values():
		if e.has("node"):
			e.node.rotation.y = lerp_angle(e.node.rotation.y, e.yaw, minf(delta * 12.0, 1.0))


## In the order and after the delay the snapshots come in (--sim-lag).
func _arrived(action: Callable) -> void:
	if world.net_sim:
		world.net_sim.delay(action)
	else:
		action.call()


@rpc("authority", "reliable")
func _s_all(entries: Array) -> void:
	_arrived(apply.bind(entries))


@rpc("authority", "reliable")
func _s_add(entry: Array) -> void:
	_arrived(_take_in.bind(entry))


@rpc("authority", "reliable")
func _s_remove(id: int, _reason: String) -> void:
	_arrived(func() -> void:
		if list.has(id):
			_drop(id))


@rpc("authority", "reliable")
func _s_move(id: int, from: Vector3, to: Vector3, seconds: float) -> void:
	_arrived(func() -> void:
		if list.has(id):
			_start_move(list[id], from, to, seconds))


@rpc("authority", "reliable")
func _s_state(id: int, state: Dictionary) -> void:
	_arrived(func() -> void:
		if list.has(id):
			list[id].state = state
			_update(list[id]))


@rpc("authority", "reliable")
func _s_update(entries: Array) -> void:
	_arrived(func() -> void:
		for x: Array in entries:
			if not list.has(x[0]):
				continue
			var e: Dictionary = list[x[0]]
			var changed: bool = e.health != x[1]
			e.health = x[1]
			e.yaw = x[2]
			if changed:
				_update(e))
