class_name ThrownWeapons
extends RefCounted
## Server: what players throw with a throwing weapon (WeaponDef). It flies like a projectile, goes through whatever
## it kills and sticks in the first body that survives it, or in the ground or a wall. It stays there until its
## owner reloads: toward the end of the reload (WeaponDef.recall_at) everything thrown flies back, from the air as well.
##
## Nothing here decides when the player can throw again: the magazine and its times are WeaponDef's, which the owning
## client runs too.
##
## Clients get a "throw" event at launch, a "pierce" event for every body it hits and flies on from, and a "stick"
## event where it landed (ThrownView); the way back they see from the reload itself.
## The hooks are those of every projectile (ProjectileHooks).

## How far along the aim a target is looked for, metres.
const AIM_RANGE := 70.0
## A weapon that a hook sends on from a wall starts this far off it, metres.
const OFF_WALL := 0.05
## From a player's middle to where a hit on them is shown, metres.
const PLAYER_RADIUS := 0.35

var world: World
## Peer id -> Array of Flight: in the air, and stuck somewhere.
var flights: Dictionary = {}
var landed: Dictionary = {}
## On the way back into the hand: [seconds left, peer id, Flight].
var _away: Array[Array] = []


class Flight:
	var ability := ""
	var def: ProjectileDef
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var age := 0.0
	var gravity := 0.0
	var life := 0.0
	## How many times as big as its type.
	var size := 1.0
	var data: Dictionary = {}
	## World.encode_ref of every body it has already hit.
	var met: Dictionary = {}
	var on_hit := Callable()


func _init(p_world: World) -> void:
	world = p_world


## The player's weapon leaves the hand toward where the player aims now. on_hit(body: Dictionary, dir: Vector3)
## deals the damage and returns Combat.deal's result. charge: of the throw, 0 to 1 (WeaponDef.charge_time).
func launch(p: Player, ability_id: String, projectile_id: String, on_hit: Callable, charge: float = 0.0) -> void:
	var f := Flight.new()
	f.ability = ability_id
	f.def = Content.projectiles[projectile_id]
	f.on_hit = on_hit
	var me := {"kind": "player", "id": p.peer_id}
	var aim := world.ref_aim(me)
	f.pos = aim.origin
	f.vel = launch_velocity(f.pos, world.shot_ray(me, aim.origin, aim.dir, AIM_RANGE).position, f.def,
		f.def.speed * (Content.abilities[ability_id] as AbilityDef).weapon.speed_mult(charge))
	f.gravity = f.def.gravity * Dials.of("gravity")
	f.size = Dials.of("projectile_size")
	f.life = f.def.life
	var ctx := _context(p, f)
	ctx.merge({"position": f.pos, "velocity": f.vel, "damage": 0.0, "gravity": f.gravity, "life": f.life,
		"size": f.size})
	Hooks.emit("projectile.launch", ctx)
	_bend(f, ctx)
	f.size = maxf(float(ctx.size), 0.01)
	if ctx.cancel:
		# The owner has drawn the throw already: it is taken out of the air and is back in the magazine.
		var state: Array = p.ability_state.get(ability_id, [])
		if not state.is_empty():
			state[WeaponDef.ROUNDS] = mini(int(state[WeaponDef.ROUNDS]) + 1, int(state[WeaponDef.TOP]))
			state[WeaponDef.RELOAD] = 0.0
		world.push_event(["unthrow", p.peer_id, f.pos])
		return
	_of(flights, p.peer_id).append(f)
	world.push_event(["throw", p.peer_id, ProjectileMotion.type_table().find(f.def), f.pos, f.vel, charge, f.size])


## The low arc that reaches the target, or straight at it if it is out of reach.
## speed: 0 for the projectile's own.
static func launch_velocity(from: Vector3, to: Vector3, def: ProjectileDef, speed: float = 0.0) -> Vector3:
	speed = speed if speed > 0.0 else def.speed
	var v := ProjectileMotion.aim(from, to, speed, def.gravity * Dials.of("gravity"))
	return v if v != Vector3.ZERO else from.direction_to(to) * speed


## Where a flight from one point to the next runs into the level, or null.
static func wall(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Variant:
	var hit := _wall_hit(space, from, to)
	return null if hit.is_empty() else hit.position


## Under the ground or out of the world. Not the height map: it is solid right down from the top of an arch, and
## a weapon thrown under one flies on.
static func _buried(level: Level, p: Vector3) -> bool:
	return absf(p.x) > level.outer_half or absf(p.z) > level.outer_half or p.y < level.layout.terrain_at(p.x, p.z)


static func _wall_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func clear() -> void:
	flights.clear()
	landed.clear()
	_away.clear()


## Whether something this player threw is flying or stuck somewhere.
func out(peer: int) -> bool:
	return not (flights.get(peer, []) as Array).is_empty() or not (landed.get(peer, []) as Array).is_empty()


static func _of(lists: Dictionary, peer: int) -> Array:
	if not lists.has(peer):
		lists[peer] = []
	return lists[peer]


func step(dt: float) -> void:
	_bring_back(dt)
	for peer: int in landed.keys():
		_recall(peer, landed)
	for peer: int in flights.keys():
		_recall(peer, flights)
		for f: Flight in (flights.get(peer, []) as Array).duplicate():
			if _flying(peer, f):
				_fly(world.players[peer], f, dt)


func _flying(peer: int, f: Flight) -> bool:
	return flights.has(peer) and f in flights[peer]


## Sends what the player threw back if the reload is about to end.
func _recall(peer: int, lists: Dictionary) -> void:
	var p: Player = world.players.get(peer)
	for f: Flight in (lists[peer] as Array).duplicate():
		# The dead and those without the weapon any more have nothing to get back.
		if p == null or not p.alive or not p.ability_state.has(f.ability):
			(lists[peer] as Array).erase(f)
			continue
		var s: Array = p.ability_state[f.ability]
		var left := float(s[WeaponDef.RELOAD])
		var def: AbilityDef = Content.abilities[f.ability]
		var recall := def.weapon.recall_at(def.reload_at(p.level_of(f.ability, "reload")))
		# With the magazine full already only what lies somewhere is still missing.
		if left > recall or (left <= 0.0 and (lists == flights or int(s[WeaponDef.ROUNDS]) < int(s[WeaponDef.TOP]))):
			continue
		if lists == flights:
			_finish(p, f, f.pos, {}, "recalled")
			if not _flying(peer, f):
				return  # a handler cleared them
		(lists[peer] as Array).erase(f)
		_away.append([left / p.attack_speed() / maxf(p.time_rate(), 0.01), peer, f])
	if lists.has(peer) and (lists[peer] as Array).is_empty():
		lists.erase(peer)


## "projectile.back" for the weapons that are in the hand again.
func _bring_back(dt: float) -> void:
	var back: Array[Array] = []
	for i in range(_away.size() - 1, -1, -1):
		_away[i][0] -= dt
		if _away[i][0] <= 0.0:
			back.push_front(_away[i])
			_away.remove_at(i)
	for entry in back:
		var p: Player = world.players.get(entry[1])
		if p and p.alive:
			var ctx := _context(p, entry[2])
			ctx.merge({"position": world.ref_pos(ctx.owner), "damage": 0.0}, true)
			ctx.returning = true
			Hooks.emit("projectile.back", ctx)


func _context(p: Player, f: Flight) -> Dictionary:
	return ProjectileHooks.context(world, -1, f.def, {"kind": "player", "id": p.peer_id}, true, f.data)


## Takes over what a handler made of the flight.
func _bend(f: Flight, ctx: Dictionary) -> void:
	f.pos = ctx.position
	f.vel = ctx.velocity
	f.gravity = ctx.gravity
	f.life = ctx.life


static func _dir(f: Flight) -> Vector3:
	return f.vel.normalized() if f.vel.length_squared() > 0.0001 else Vector3.DOWN


func _fly(p: Player, f: Flight, dt: float) -> void:
	dt *= Dials.of("projectile_time")
	if dt <= 0.0:
		return
	f.age += dt
	if Hooks.has_handlers("projectile.fly"):
		var ctx := _context(p, f)
		ctx.merge({"position": f.pos, "velocity": f.vel, "damage": 0.0, "gravity": f.gravity, "life": f.life,
			"age": f.age, "dt": dt, "stop": false})
		Hooks.emit("projectile.fly", ctx)
		if not _flying(p.peer_id, f):
			return
		_bend(f, ctx)
		if ctx.stop:
			_end(p, f, f.pos, _dir(f), {}, "stopped")
			return
	_move(p, f, dt)


func _move(p: Player, f: Flight, dt: float) -> void:
	var from := f.pos
	var moved := ProjectileMotion.advance(f.pos, f.vel, f.gravity, dt)
	f.pos = moved[0]
	f.vel = moved[1]
	var wall_hit := _wall_hit(world.get_world_3d().direct_space_state, from, f.pos)
	var normal := Vector3.UP
	var stopped := true
	if not wall_hit.is_empty():
		f.pos = wall_hit.position
		normal = wall_hit.normal
	elif _buried(world.level, f.pos):
		normal = ProjectileMotion.surface_normal(world.level, from, f.pos)
	else:
		stopped = false
	world.objects.strike_ray(p, from, f.pos)
	var dir := _dir(f)
	for met: Array in _bodies(p, f, from, f.pos):
		var body: Dictionary = met[1]
		f.met[world.encode_ref(body)] = true
		var at := from + dir * float(met[0])
		var ctx := _touch(p, f, at, body, ProjectileHooks.body_normal(world, body, at, f.vel))
		if not _flying(p.peer_id, f):
			return
		var skin := at - dir * _radius(body)  # asked before the hit: a kill gives up the enemy's slot
		var hit: Dictionary = {} if ctx.cancel else f.on_hit.call(body, dir)
		if not _flying(p.peer_id, f):
			return  # the hit ended the run
		if not hit.is_empty() and not hit.evaded and (hit.killed or ctx.fly_on):
			world.push_event(["pierce", p.peer_id, skin, dir])
		if ctx.fly_on:
			if _deflect(f, ctx, at):
				return
		elif ctx.cancel or not hit.is_empty() and not hit.evaded and not hit.killed:
			_end(p, f, at, dir, body, "hit")
			return
	if stopped:
		var ctx := _touch(p, f, f.pos, {}, normal)
		if not _flying(p.peer_id, f):
			return
		if not ctx.fly_on:
			_end(p, f, f.pos, dir, {}, "hit")
			return
		_deflect(f, ctx, f.pos)
		f.pos += normal * OFF_WALL
	if f.age >= f.life:
		_end(p, f, f.pos, dir, {}, "expired")


## "projectile.hit", before the damage: `body` is empty for the level. The ability deals the damage itself.
func _touch(p: Player, f: Flight, at: Vector3, body: Dictionary, normal: Vector3) -> Dictionary:
	var ctx := _context(p, f)
	ctx.merge({"target": body if not body.is_empty() else {"kind": "none", "id": 0}, "position": at,
		"velocity": f.vel, "damage": 0.0, "splash": 0.0, "normal": normal, "fly_on": false})
	return Hooks.emit("projectile.hit", ctx)


## How far a body's surface is from its middle, metres.
func _radius(body: Dictionary) -> float:
	match body.kind:
		"enemy":
			return world.enemies.radius_of(body.id)
		"entity":
			var entity := world.entities.info(body.id)
			return 0.0 if entity.is_empty() else Entities.def_of(entity).radius
	return PLAYER_RADIUS * world.size_of_player(body.id)


## Sends the weapon on from a hit as the handlers wanted. True if they changed its way.
func _deflect(f: Flight, ctx: Dictionary, at: Vector3) -> bool:
	if ctx.velocity == f.vel and ctx.position == at:
		return false
	f.pos = ctx.position
	f.vel = ctx.velocity
	return true


## The flight is over: "projectile.end", then it sticks, or falls to the ground if nothing stopped it.
func _end(p: Player, f: Flight, at: Vector3, dir: Vector3, body: Dictionary, reason: String) -> void:
	var target := _finish(p, f, at, body, reason)
	if not _flying(p.peer_id, f):
		return
	(flights[p.peer_id] as Array).erase(f)
	if (flights[p.peer_id] as Array).is_empty():
		flights.erase(p.peer_id)
	_of(landed, p.peer_id).append(f)
	world.push_event(["stick", p.peer_id, at, dir, world.encode_ref(target), reason != "hit"])


## "projectile.end". Returns the body it ended in as the hook got it.
func _finish(p: Player, f: Flight, at: Vector3, body: Dictionary, reason: String) -> Dictionary:
	var target := body if not body.is_empty() else {"kind": "none", "id": 0}
	var ctx := _context(p, f)
	ctx.merge({"reason": reason, "target": target, "position": at, "velocity": f.vel, "damage": 0.0, "comes_back": true})
	Hooks.emit("projectile.end", ctx)
	return target


## The bodies on the way from one point to the next not hit yet, nearest first: [metres along the way, body].
func _bodies(p: Player, f: Flight, from: Vector3, to: Vector3) -> Array:
	var out: Array = []
	var enemies := world.enemies
	for e in enemies.size:
		if enemies.alive[e] == 0 or enemies.sides.spared(e, p.peer_id):
			continue
		var middle := enemies.center_of(e)
		var core := enemies.core_at(e, Geometry3D.get_closest_point_to_segment(middle, from, to).y)
		var near := Geometry3D.get_closest_point_to_segment(core, from, to)
		if near.distance_to(core) <= f.def.radius * f.size + enemies.radius_of(e) * EnemyBody.THICK:
			var body := {"kind": "enemy", "id": e}
			if not f.met.has(world.encode_ref(body)):
				out.append([from.distance_to(near), body])
	for e: Dictionary in world.entities.list.values():
		if e.max_health <= 0.0 or e.health <= 0.0 or world.entities.spares(e, EnemySides.PLAYERS,
				not world.friendly_fire, world.teams.team_of(p.peer_id)):
			continue
		var along := Entities.ray_distance(e, from, from.direction_to(to))
		var body := Entities.ref(e.id)
		if along >= 0.0 and along <= from.distance_to(to) + f.def.radius * f.size and not f.met.has(world.encode_ref(body)):
			out.append([along, body])
	var me := {"kind": "player", "id": p.peer_id}
	var ally := FriendlyFire.on_ray(world, me, from, from.direction_to(to), from.distance_to(to))
	if not ally.is_empty() and not f.met.has(world.encode_ref(ally.body)) and not world.ref_invulnerable(ally.body):
		out.append([ally.distance, ally.body])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out
