class_name ProjectileWorld
extends RefCounted
## Server-side projectiles, kept in packed arrays like EnemyWorld.
##
## Clients get one "proj" event at launch and fly the projectile themselves (ProjectileMotion),
## then a "pend" event where it stopped. In between only what happens to it: "phit" (it hit and
## flies on), "pback" (it turned back), "pgone" (caught, or lost on the way back) and "ppace" (a field slows it, or no
## longer does). The path itself is never sent:
## a bend that should be seen is drawn by the clients ("projectile.draw"), and what is hit is decided here. A projectile hits the opponents of whoever fired it:
## players for enemies, enemies for players. Invulnerable players (sliding) are flown through.
##
## Every stage of a flight has a hook, see ProjectileHooks.
## Mods and items can fire their own: world.projectiles.spawn("id", owner, from, velocity, damage).

const MAX_COUNT := 512
## Longest distance flown in one collision check, metres (keeps fast shots from tunnelling).
const SUBSTEP := 0.5
## Player hit shape: a capsule from feet + PLAYER_LOW to feet + PLAYER_HIGH, PLAYER_RADIUS thick.
const PLAYER_RADIUS := 0.4
const PLAYER_LOW := 0.4
const PLAYER_HIGH := 1.4
## A returning projectile is caught this near its shooter's middle, metres, and given up after this many seconds.
const CATCH_RADIUS := 0.6
const RETURN_TIME := 10.0
## With this many players' projectiles in the air the enemies are sorted into squares of this side (metres) once a tick,
## so that each looks only round itself; with fewer, looking at them all is cheaper.
const INDEX_FROM := 4
const INDEX_CELL := 4.0
const INDEX_ROW := 8192

## The stats with the radius of a player's field, metres, and with how much slower, %, time runs in it for a shot that
## could hurt him. It keeps its path, so whoever moves is not where it was aimed at any more. And with how much less, %,
## such a shot deals if it ends in the field.
const FIELD := "shot_field"
const FIELD_SLOW := "shot_field_slow"
const FIELD_LESS := "shot_field_less"

var world: World
var defs: Array[ProjectileDef] = []
var type_of: Dictionary = {}
var count := 0
var ptype := PackedInt32Array()
var pid := PackedInt32Array()
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var age := PackedFloat32Array()
var damage := PackedFloat32Array()
## World.encode_ref of the shooter: stays valid (as "none") after it dies.
var owner := PackedInt64Array()
## 1 = fired by a player or an ally (hits enemies), 0 = fired by an enemy (hits players).
var by_player := PackedByteArray()
## The side each was fired for (EnemySides): it does not hurt that side.
var team := PackedInt32Array()
## Of this shot: a "projectile.launch" or "projectile.fly" handler may have changed its type's.
var gravity := PackedFloat32Array()
var life := PackedFloat32Array()
## How many times as big as its type it hits, draws and splashes.
var scale := PackedFloat32Array()
## 1 = on its way back to the shooter.
var returning := PackedByteArray()
## How fast its own time runs: 1, or less in a field.
var pace := PackedFloat32Array()
## Hooks' own notes about each shot, `data` in their context.
var data: Array[Dictionary] = []
## World.encode_ref of the bodies each has hit: it goes through them if it flies on.
var met: Array[Dictionary] = []
## The index each had when `ahead` looked at them, -1 for one fired since.
var place := PackedInt32Array()
## On more than one core: which of them meet nothing this tick.
var ahead: ProjectileAhead
var _next_id := 0
## Square -> the living enemies in it, and EnemyWorld.born when they were sorted (-1: not this tick).
var near: Dictionary = {}
var _indexed := -1
## This tick's fields of the living players: [centre, radius squared, pace, share of the damage].
var _fields: Array = []


func _init(p_world: World) -> void:
	world = p_world
	ahead = ProjectileAhead.new(self)
	defs = ProjectileMotion.type_table()
	for i in defs.size():
		type_of[defs[i].id] = i


## Returns the projectile's network id, or -1 if the type is unknown, the cap is reached or a hook cancelled it.
## `data` is the projectile's own notes for hooks: a "projectile.launch" handler that fires more shots marks them there.
## The game reads six of them: `pierce`, bodies it goes through, `tags`, more tags for Combat.deal ("source"),
## `proc` (1 by default), Combat.deal's: how surely its hits set off items, `knock`, how fast it flings a player it
## hits, m/s: Vector2(on along its flight, up), `splash` and `effect_time`, its radius and the seconds of its effect in
## place of its type's.
func spawn(def_id: String, shooter: Dictionary, from: Vector3, velocity: Vector3, p_damage: float,
		p_data: Dictionary = {}) -> int:
	var t: int = type_of.get(def_id, -1)
	if t < 0:
		push_error("[projectiles] unknown projectile '%s'" % def_id)
		return -1
	if count >= MAX_COUNT:
		return -1
	# Of an attack that went off again by itself (Abilities.repeats); it flies as its owner's like any other.
	if shooter.has("share"):
		p_damage *= float(shooter.share)
		p_data = p_data.merged({"proc": float(p_data.get("proc", 1.0)) * float(shooter.share)}, true)
		shooter = {"kind": shooter.kind, "id": shooter.id}
	var id := _next_id
	_next_id = (_next_id + 1) % 65536
	var def := defs[t]
	var side := world.enemies.sides.team_of(shooter)
	var fired_by_player := side == EnemySides.PLAYERS
	var ctx := ProjectileHooks.context(world, id, def, shooter, fired_by_player, p_data)
	ctx.merge({"position": from, "velocity": velocity, "damage": p_damage, "gravity": def.gravity * Dials.of("gravity"), "life": def.life,
		"size": Dials.of("projectile_size")})
	Hooks.emit("projectile.launch", ctx)
	# The handlers may have fired others meanwhile.
	if ctx.cancel or count >= MAX_COUNT:
		return -1
	ptype.append(t)
	pid.append(id)
	pos.append(ctx.position)
	vel.append(ctx.velocity)
	age.append(0.0)
	damage.append(ctx.damage)
	gravity.append(ctx.gravity)
	life.append(ctx.life)
	scale.append(maxf(float(ctx.size), 0.01))
	owner.append(world.encode_ref(shooter))
	by_player.append(1 if fired_by_player else 0)
	team.append(side)
	returning.append(0)
	pace.append(1.0)
	data.append(ctx.data)
	met.append({})
	place.append(-1)
	count += 1
	world.counters.projectiles += 1
	world.push_event(["proj", id, t, ctx.position, ctx.velocity, ctx.gravity, ctx.life, owner[count - 1],
		scale[count - 1]])
	return id


## Hurts everyone in `radius` whom a projectile of `shooter` could hurt and shows the burst. For hooks: pass
## `ctx.owner` and `ctx.by_player`. With proc 0 it triggers no on-hit items. Returns the bodies it reached.
func explode(shooter: Dictionary, hits_enemies: bool, at: Vector3, radius: float, p_damage: float,
		damage_type: String = "physical", proc: float = 0.0, color: Color = Color(1.0, 0.5, 0.15),
		look: String = "") -> Array[Dictionary]:
	var victims := _in_radius(shooter, at, radius, hits_enemies)
	# look: an effect (Fx) the clients draw it with, in place of the ring.
	world.push_event(["burst", at, radius, color] + ([look] if look != "" else []))
	for v in victims:
		Combat.deal(world, shooter, v, p_damage, damage_type, proc, {"explosion": true})
	return victims


## The ids of the shots in the air within `radius` of a point that could hurt `body`, the nearest first, at most `most`.
func hostile_near(body: Dictionary, at: Vector3, radius: float, most: int = 1) -> Array[int]:
	var side := world.enemies.sides.team_of(body)
	var found: Array[int] = []
	var far := {}
	for i in count:
		var gap := pos[i].distance_squared_to(at)
		if team[i] != side and returning[i] == 0 and gap <= radius * radius:
			found.append(pid[i])
			far[pid[i]] = gap
	found.sort_custom(func(a: int, b: int) -> bool: return far[a] < far[b])
	return found.slice(0, most)


## Whose shot it is, as a body; nobody's if there is no such shot.
func shooter_of(id: int) -> Dictionary:
	var i := pid.find(id)
	return world.decode_ref(owner[i]) if i >= 0 else {"kind": "none", "id": 0}


## A shot's own notes (`data` of spawn); empty if there is no such shot.
func notes_of(id: int) -> Dictionary:
	var i := pid.find(id)
	return data[i] if i >= 0 else {}


## Takes a shot out of the air: it hurts nobody. Returns where it was; Vector3.INF if there is no such shot.
func shoot_down(id: int) -> Vector3:
	var i := pid.find(id)
	if i < 0:
		return Vector3.INF
	var at := pos[i]
	returning[i] = 1  # so that no hook turns it back
	_finish(i, "stopped")
	return at


func clear() -> void:
	_resize(0)


func step(dt: float) -> void:
	dt *= Dials.of("projectile_time")
	if dt <= 0.0:
		return
	var targets := world.alive_player_targets()
	var steered := Hooks.has_handlers("projectile.fly")
	_indexed = -1
	_find_fields(targets)
	if steered:
		ahead.drop()
	else:
		ahead.look(dt, targets)
	var i := 0
	while i < count:
		if _fly(i, dt, targets, steered):
			i += 1


func _find_fields(targets: Array) -> void:
	_fields.clear()
	for t: Array in targets:
		var p: Player = world.players.get(t[0])
		var radius := float(p.stats.get(FIELD, 0.0)) if p else 0.0
		if radius > 0.0:
			_fields.append([p.middle(), radius * radius, 1.0 - float(p.stats.get(FIELD_SLOW, 0.0)) / 100.0,
				1.0 - float(p.stats.get(FIELD_LESS, 0.0)) / 100.0])


## Slows shot `i` down as it comes into a field and lets it go as it leaves; the clients are told only then.
func _feel_fields(i: int) -> void:
	var now := 1.0
	if returning[i] == 0 and team[i] != EnemySides.PLAYERS:
		for field: Array in _fields:
			if pos[i].distance_squared_to(field[0]) <= field[1]:
				now = minf(now, field[2])
	if now != pace[i]:
		pace[i] = now
		world.push_event(["ppace", pid[i], now, pos[i], vel[i]])


## What shot `i` deals if it ends at `at`: less in a field that weakens shots, by the strongest of them.
func _damage_at(i: int, at: Vector3) -> float:
	var share := 1.0
	if returning[i] == 0 and team[i] != EnemySides.PLAYERS:
		for field: Array in _fields:
			if at.distance_squared_to(field[0]) <= field[1]:
				share = minf(share, field[3])
	return damage[i] * share


## Whether index i no longer holds projectile `id`: a handler cleared them all.
func _gone(i: int, id: int) -> bool:
	return i >= count or pid[i] != id


## One tick of one projectile. False if it was removed, so that another one took its index.
func _fly(i: int, dt: float, targets: Array, steered: bool) -> bool:
	var def := defs[ptype[i]]
	var id := pid[i]
	if not _fields.is_empty() or pace[i] != 1.0:
		_feel_fields(i)
		dt *= pace[i]
	age[i] += dt
	if returning[i] == 1:
		var shooter := world.decode_ref(owner[i])
		if not world.ref_alive(shooter):
			return _finish(i, "lost")
		var home := world.ref_pos(shooter)
		if pos[i].distance_to(home) <= CATCH_RADIUS + def.return_speed * dt:
			_catch(i, def)
			return false
		vel[i] = ProjectileMotion.homeward(pos[i], home, def.return_speed)
	if steered:
		var stopped := _steer(i, def, dt)
		if _gone(i, id):
			return true
		if stopped:
			return _finish(i, "stopped")
	var steps := maxi(1, ceili(vel[i].length() * dt / SUBSTEP))
	# The look ahead was at a whole tick.
	if pace[i] == 1.0 and ahead.flies_on(i):
		pos[i] = ahead.at
		vel[i] = ahead.velocity
		steps = 0
	var sdt := dt / maxi(steps, 1)
	for s in steps:
		var from := pos[i]
		var m := ProjectileMotion.advance(from, vel[i], gravity[i], sdt)
		pos[i] = m[0]
		vel[i] = m[1]
		var hit := _body_at(i, pos[i], def.radius * scale[i], targets)
		# On the way back it flies through the level, as thrown weapons do.
		if hit.is_empty() and (returning[i] == 1 or not ProjectileMotion.blocked(world.level, pos[i])):
			continue
		var at := pos[i]
		var ctx := _impact(i, def, from, hit)
		if _gone(i, id):
			return true
		if not ctx.fly_on:
			pos[i] = at
			return _finish(i, "hit", float(ctx.splash), hit)
		world.push_event(["phit", id, pos[i], float(ctx.splash), vel[i]])
	if age[i] >= life[i]:
		return _finish(i, "lost" if returning[i] == 1 else "expired")
	return true


## "projectile.fly": handlers bend the flight. True if one of them ended it.
func _steer(i: int, def: ProjectileDef, dt: float) -> bool:
	var id := pid[i]
	var ctx := _context(i, def)
	ctx.merge({"position": pos[i], "velocity": vel[i], "damage": damage[i], "gravity": gravity[i], "life": life[i],
		"age": age[i], "dt": dt, "stop": false})
	Hooks.emit("projectile.fly", ctx)
	if _gone(i, id):
		return false
	pos[i] = ctx.position
	vel[i] = ctx.velocity
	damage[i] = ctx.damage
	gravity[i] = ctx.gravity
	life[i] = ctx.life
	return ctx.stop


## The flight is over: it turns back or vanishes. True if it flies on (back), false if it was removed.
func _finish(i: int, reason: String, splash: float = 0.0, hit: Dictionary = {}) -> bool:
	var def := defs[ptype[i]]
	var id := pid[i]
	var at := pos[i]
	var ctx := _context(i, def)
	ctx.merge({"reason": reason, "target": hit if not hit.is_empty() else {"kind": "none", "id": 0},
		"position": at, "velocity": vel[i], "damage": _damage_at(i, at), "comes_back": def.comes_back and returning[i] == 0})
	Hooks.emit("projectile.end", ctx)
	if _gone(i, id):
		return true
	if ctx.comes_back and returning[i] == 0 and world.ref_alive(ctx.owner):
		if reason == "hit":
			world.push_event(["phit", id, at, splash, vel[i]])
		returning[i] = 1
		age[i] = 0.0
		life[i] = RETURN_TIME
		gravity[i] = 0.0
		# It may hurt everyone again on the way back, except the one it is in now.
		met[i] = {} if hit.is_empty() else {world.encode_ref(hit): true}
		world.push_event(["pback", id, at])
		return true
	if reason == "lost":
		world.push_event(["pgone", id])
	else:
		world.push_event(["pend", id, at, splash])
	_remove(i)
	return false


## Back with whoever fired it.
func _catch(i: int, def: ProjectileDef) -> void:
	var id := pid[i]
	var ctx := _context(i, def)
	ctx.merge({"position": pos[i], "damage": damage[i]})
	world.push_event(["pgone", id])
	Hooks.emit("projectile.back", ctx)
	if not _gone(i, id):
		_remove(i)


func _context(i: int, def: ProjectileDef) -> Dictionary:
	var ctx := ProjectileHooks.context(world, pid[i], def, world.decode_ref(owner[i]), by_player[i] == 1, data[i])
	ctx.returning = returning[i] == 1
	return ctx


func _body_at(i: int, p: Vector3, r: float, targets: Array) -> Dictionary:
	if world.entities.targetable > 0:
		var entity := _entity_body(i, p, r)
		if not entity.is_empty():
			return entity
	if by_player[i] == 0:
		for t: Array in targets:
			var feet: Vector3 = t[1]
			var size := world.size_of_player(t[0])
			var axis_y := clampf(p.y, feet.y + PLAYER_LOW * size, feet.y + PLAYER_HIGH * size)
			var reach := r + PLAYER_RADIUS * size
			if p.distance_squared_to(Vector3(feet.x, axis_y, feet.z)) <= reach * reach:
				var body := {"kind": "player", "id": t[0]}
				# A minion's shot flies past its own team.
				if not world.ref_invulnerable(body) and not _has_met(i, body) \
						and not (world.teams.active and world.teams.spares(world.decode_ref(owner[i]), body)):
					return body
		return _side_body(i, p, r) if world.enemies.sides.sided > 0 or team[i] > EnemySides.PLAYERS else {}
	if world.friendly_fire or world.teams.active:
		for body in FriendlyFire.around(world, world.decode_ref(owner[i]), p, r):
			if not world.ref_invulnerable(body) and not _has_met(i, body):
				return body
	# Against each body's own size: the boss's centre is metres above its feet. Every projectile asks twice a tick or
	# more, so whoever is too far along x or z for even the widest body is passed over first. Of equally deep bodies
	# the one in the highest slot is hit.
	var enemies := world.enemies
	var best := -1
	var best_gap := 0.0
	var far := r + enemies.max_radius * EnemyBody.THICK + 0.01
	# An ally's shots never stop in allies, a player's only with friendly fire. With teams, another team's are fair game.
	var spare := enemies.sides.allies > 0 and (owner[i] < 0 or not world.friendly_fire or world.teams.active)
	var lying := not enemies.laid.is_empty()
	if lying:
		for e: int in enemies.laid:
			if enemies.alive[e] == 0 or (spare and enemies.sides.side[e] == EnemySides.PLAYERS and _passes(i, e)):
				continue
			var gap := enemies.body_at(e, p).distance_to(p) - r - enemies.thick_of(e)
			if gap <= best_gap and not _has_met(i, {"kind": "enemy", "id": e}):
				best = e
				best_gap = gap
	if count < INDEX_FROM:
		for e in enemies.size:
			if enemies.alive[e] == 0 or (spare and enemies.sides.side[e] == EnemySides.PLAYERS and _passes(i, e)):
				continue
			var q := enemies.pos[e]
			if absf(q.x - p.x) > far or absf(q.z - p.z) > far or (lying and enemies.laid.has(e)):
				continue
			var gap := enemies.core_at(e, p.y).distance_to(p) - r - enemies.radius_of(e) * EnemyBody.THICK
			if gap <= best_gap and not _has_met(i, {"kind": "enemy", "id": e}):
				best = e
				best_gap = gap
	else:
		index_enemies()
		for cz in range(floori((p.z - far) / INDEX_CELL), floori((p.z + far) / INDEX_CELL) + 1):
			for cx in range(floori((p.x - far) / INDEX_CELL), floori((p.x + far) / INDEX_CELL) + 1):
				for e: int in near.get(cz * INDEX_ROW + cx, []):
					if enemies.alive[e] == 0 or (spare and enemies.sides.side[e] == EnemySides.PLAYERS and _passes(i, e)):
						continue
					var q := enemies.pos[e]
					if absf(q.x - p.x) > far or absf(q.z - p.z) > far or (lying and enemies.laid.has(e)):
						continue
					var gap := enemies.core_at(e, p.y).distance_to(p) - r - enemies.radius_of(e) * EnemyBody.THICK
					if (gap < best_gap or (gap == best_gap and e > best)) and not _has_met(i, {"kind": "enemy", "id": e}):
						best = e
						best_gap = gap
	return {} if best < 0 else {"kind": "enemy", "id": best}


## The entity of another side that a shot flies into; a player with friendly fire hits those of the players too.
func _entity_body(i: int, p: Vector3, r: float) -> Dictionary:
	var own := Entities.id_of(owner[i])
	var spare := not (owner[i] > 0 and world.friendly_fire)
	var of_team := world.teams.of_body(world.decode_ref(owner[i]))
	for body in world.entities.around(p, r, team[i], spare, of_team):
		if int(body.id) != own and not _has_met(i, body):
			return body
	return {}


## Whether shot `i` of a player or an ally flies on through ally `e`.
func _passes(i: int, e: int) -> bool:
	if not world.teams.active:
		return true
	var shooter := world.decode_ref(owner[i])
	if Teams.apart(world.teams.of_body(shooter), world.enemies.sides.team_id(e)):
		return false
	return owner[i] < 0 or not world.friendly_fire or world.teams.of_body(shooter) != ""


## The enemy of another side that the shot of one side flies into.
func _side_body(i: int, p: Vector3, r: float) -> Dictionary:
	var enemies := world.enemies
	var sides := enemies.sides
	var among: Variant = sides.slots() if team[i] == EnemySides.HOSTILE else range(enemies.size)
	# The team the shot flies for: the minions of another are of the same side and still foes.
	var of_team := world.teams.of_body(world.decode_ref(owner[i])) if world.teams.active else ""
	for e: int in among:
		if enemies.alive[e] == 1 and (sides.side[e] != team[i] or Teams.apart(of_team, sides.team_id(e))) \
				and enemies.body_at(e, p).distance_to(p) <= r + enemies.thick_of(e) \
				and not _has_met(i, {"kind": "enemy", "id": e}):
			return {"kind": "enemy", "id": e}
	return {}


## Sorts the living enemies into squares, unless that has been done this tick and nobody came since.
func index_enemies() -> void:
	var enemies := world.enemies
	if _indexed == enemies.born:
		return
	_indexed = enemies.born
	near.clear()
	for e in enemies.size:
		if enemies.alive[e] == 0:
			continue
		var q := enemies.pos[e]
		var key := floori(q.z / INDEX_CELL) * INDEX_ROW + floori(q.x / INDEX_CELL)
		var list: Variant = near.get(key)
		if typeof(list) == TYPE_NIL:
			near[key] = [e]
		else:
			(list as Array).append(e)


## Whether it goes on through the body it has just hit: `data.pierce` counts the bodies left to go through.
func _pierces(i: int) -> bool:
	var left := int(data[i].get("pierce", 0))
	if left > 0:
		data[i].pierce = left - 1
	return left > 0


func _has_met(i: int, body: Dictionary) -> bool:
	return not met[i].is_empty() and met[i].has(world.encode_ref(body))


## It touched a body, or the level if `hit` is empty: "projectile.hit", then the damage. Returns the hook's context;
## with `fly_on` the projectile is already where it goes on from.
func _impact(i: int, def: ProjectileDef, from: Vector3, hit: Dictionary) -> Dictionary:
	var id := pid[i]
	var at := pos[i]
	var shooter := world.decode_ref(owner[i])
	var hits_enemies := by_player[i] == 1
	if not hit.is_empty():
		met[i][world.encode_ref(hit)] = true
	var ctx := _context(i, def)
	ctx.merge({"target": hit if not hit.is_empty() else {"kind": "none", "id": 0},
		"position": at, "velocity": vel[i], "damage": _damage_at(i, at), "splash": float(data[i].get("splash", def.splash_radius)) * scale[i],
		"normal": ProjectileMotion.surface_normal(world.level, from, at) if hit.is_empty() \
			else ProjectileHooks.body_normal(world, hit, at, vel[i]),
		"fly_on": returning[i] == 1 or (not hit.is_empty() and _pierces(i))})
	Hooks.emit("projectile.hit", ctx)
	if _gone(i, id):
		return ctx
	vel[i] = ctx.velocity
	# From the ground it goes on from the last free point, else it would be stuck in there.
	pos[i] = from if hit.is_empty() and ctx.position == at else ctx.position
	if ctx.cancel:
		return ctx
	at = ctx.position
	var victims: Array[Dictionary] = []
	if float(ctx.splash) > 0.0:
		victims = _in_radius(shooter, at, float(ctx.splash), hits_enemies)
		# The body it flew into is hurt even if the splash, measured to its feet, would not reach it.
		if not hit.is_empty() and hit not in victims:
			victims.append(hit)
	elif not hit.is_empty():
		victims.append(hit)
	world.counters.projectile_hits += victims.size()
	var tags := {"projectile": def.id}
	tags.merge(data[i].get("tags", {}))
	var knock: Vector2 = data[i].get("knock", Vector2.ZERO)
	if knock != Vector2.ZERO:
		var along := Vector3(vel[i].x, 0.0, vel[i].z)
		tags.knock = along.normalized() * knock.x + Vector3(0.0, knock.y, 0.0)
	for v in victims:
		var res := Combat.deal(world, shooter, v, float(ctx.damage), def.damage_type, float(data[i].get("proc", 1.0)), tags)
		if tags.has("knock") and v.kind == "player" and not res.is_empty() and not res.cancel and not res.evaded and not res.killed:
			(world.players[v.id] as Player).knock(res.tags.get("knock", Vector3.ZERO))
		if def.effect != "" and not res.is_empty() and not res.evaded and not res.killed:
			Effects.apply(world, shooter, v, def.effect, float(data[i].get("effect_time", def.effect_duration)), 1.0, def.effect_stacks)
	return ctx


func _in_radius(shooter: Dictionary, at: Vector3, radius: float, hits_enemies: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world.entities.targetable > 0:
		var spare: bool = not (shooter.get("kind") == "player" and world.friendly_fire)
		out.append_array(world.entities.around(at, radius, world.enemies.sides.team_of(shooter), spare,
			world.teams.of_body(shooter)))
	if hits_enemies:
		var sides_on := world.enemies.sides
		for e in world.enemies.nearest(at, radius, 64, [], world.teams.active):
			if not world.teams.active or not sides_on.spared(e, shooter.id if shooter.kind == "player" else 0) \
					or Teams.apart(world.teams.of_body(shooter), sides_on.team_id(e)):
				out.append({"kind": "enemy", "id": e})
		out.append_array(FriendlyFire.around(world, shooter, at, radius))
		return out
	for t: Array in world.alive_player_targets():
		var feet: Vector3 = t[1]
		var size := world.size_of_player(t[0])
		var axis_y := clampf(at.y, feet.y, feet.y + PLAYER_HIGH * size)
		if at.distance_to(Vector3(feet.x, axis_y, feet.z)) <= radius + PLAYER_RADIUS * size:
			out.append({"kind": "player", "id": t[0]})
	var sides := world.enemies.sides
	if sides.sided > 0 or sides.team_of(shooter) > EnemySides.PLAYERS:
		out.append_array(sides.around(sides.team_of(shooter), at, radius))
	return out


## Swap-remove: order doesn't matter.
func _remove(i: int) -> void:
	var last := count - 1
	if i != last:
		for list: Variant in _columns():
			list[i] = list[last]
	_resize(last)


func _resize(size: int) -> void:
	for list: Variant in _columns():
		list.resize(size)
	count = size


## Every per-projectile array (packed arrays are references inside a Variant: changing these changes the members).
func _columns() -> Array:
	return [ptype, pid, pos, vel, age, damage, gravity, life, scale, owner, by_player, team, returning, pace, data, met, place]
