class_name ThrownWeapons
extends RefCounted
## Server: weapons thrown out of the hand (AbilityDef.thrown), one per player. A weapon flies like a projectile,
## goes through whatever it kills and sticks in the first body that survives it, or in the ground or a wall. It
## stays there for ProjectileDef.stick_time and flies back; the farther from the player it stuck, the longer
## that takes. Attack speed shortens both.
##
## The charge the throw spent comes back when the weapon does. From the moment it sticks that is an ordinary
## recharge time (Abilities.recharge), so the owning client knows as well as the server when it can throw again.
##
## Clients get a "throw" event at launch and a "stick" event where it landed (ThrownView). The hooks are those of every projectile (ProjectileHooks).

## How far along the aim a target is looked for, metres.
const AIM_RANGE := 70.0
## The shortest and longest way back, seconds.
const RETURN_MIN := 0.15
const RETURN_MAX := 1.2
## A weapon that a hook sends on from a wall starts this far off it, metres.
const OFF_WALL := 0.05

var world: World
## Peer id -> Flight.
var flights: Dictionary = {}
## Weapons that landed and are not back in the hand yet: [seconds left, peer id, Flight].
var _away: Array[Array] = []


class Flight:
	var ability := ""
	var def: ProjectileDef
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var age := 0.0
	var gravity := 0.0
	var life := 0.0
	var data: Dictionary = {}
	## World.encode_ref of every body it has already hit.
	var met: Dictionary = {}
	var on_hit := Callable()


func _init(p_world: World) -> void:
	world = p_world


## The player's weapon leaves the hand toward where the player aims now. on_hit(body: Dictionary, dir: Vector3)
## deals the damage and returns Combat.deal's result.
func launch(p: Player, ability_id: String, projectile_id: String, on_hit: Callable) -> void:
	var f := Flight.new()
	f.ability = ability_id
	f.def = Content.projectiles[projectile_id]
	f.on_hit = on_hit
	var me := {"kind": "player", "id": p.peer_id}
	var aim := world.ref_aim(me)
	f.pos = aim.origin
	f.vel = launch_velocity(f.pos, world.shot_ray(me, aim.origin, aim.dir, AIM_RANGE).position, f.def)
	f.gravity = f.def.gravity
	f.life = f.def.life
	var ctx := _context(p, f)
	ctx.merge({"position": f.pos, "velocity": f.vel, "damage": 0.0, "gravity": f.gravity, "life": f.life})
	Hooks.emit("projectile.launch", ctx)
	_bend(f, ctx)
	flights[p.peer_id] = f
	world.push_event(["throw", p.peer_id, ProjectileMotion.type_table().find(f.def), f.pos, f.vel])
	if ctx.cancel:
		# The charge is spent and the owner has drawn the throw: the weapon goes straight back.
		_stick(p, f, f.pos, _dir(f), {"kind": "none", "id": 0}, 0.0)


## The low arc that reaches the target, or straight at it if it is out of reach.
static func launch_velocity(from: Vector3, to: Vector3, def: ProjectileDef) -> Vector3:
	var v := ProjectileMotion.aim(from, to, def.speed, def.gravity)
	return v if v != Vector3.ZERO else from.direction_to(to) * def.speed


## Where a flight from one point to the next runs into the level, or null.
static func wall(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Variant:
	var hit := _wall_hit(space, from, to)
	return null if hit.is_empty() else hit.position


static func _wall_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func clear() -> void:
	flights.clear()
	_away.clear()


func step(dt: float) -> void:
	_bring_back(dt)
	for peer: int in flights.keys():
		var p: Player = world.players.get(peer)
		var f: Flight = flights[peer]
		# The dead and those without the weapon any more have nothing to get back.
		if p == null or not p.alive or not p.ability_state.has(f.ability):
			flights.erase(peer)
		else:
			_fly(p, f, dt)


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
	f.age += dt
	if Hooks.has_handlers("projectile.fly"):
		var ctx := _context(p, f)
		ctx.merge({"position": f.pos, "velocity": f.vel, "damage": 0.0, "gravity": f.gravity, "life": f.life,
			"age": f.age, "dt": dt, "stop": false})
		Hooks.emit("projectile.fly", ctx)
		if flights.get(p.peer_id) != f:
			return
		_bend(f, ctx)
		if ctx.stop:
			_end(p, f, f.pos, _dir(f), {}, "stopped", 0.0)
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
	elif ProjectileMotion.blocked(world.level, f.pos):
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
		if flights.get(p.peer_id) != f:
			return
		var hit: Dictionary = {} if ctx.cancel else f.on_hit.call(body, dir)
		if flights.get(p.peer_id) != f:
			return  # the hit ended the run
		if ctx.fly_on:
			if _deflect(f, ctx, at):
				return
		elif ctx.cancel or not hit.is_empty() and not hit.evaded and not hit.killed:
			_end(p, f, at, dir, body, "hit")
			return
	if stopped:
		var ctx := _touch(p, f, f.pos, {}, normal)
		if flights.get(p.peer_id) != f:
			return
		if not ctx.fly_on:
			_end(p, f, f.pos, dir, {}, "hit")
			return
		_deflect(f, ctx, f.pos)
		f.pos += normal * OFF_WALL
	if f.age >= f.life:
		_end(p, f, f.pos, dir, {}, "expired", 0.0)  # nothing to stick in up there


## "projectile.hit", before the damage: `body` is empty for the level. The ability deals the damage itself.
func _touch(p: Player, f: Flight, at: Vector3, body: Dictionary, normal: Vector3) -> Dictionary:
	var ctx := _context(p, f)
	ctx.merge({"target": body if not body.is_empty() else {"kind": "none", "id": 0}, "position": at,
		"velocity": f.vel, "damage": 0.0, "splash": 0.0, "normal": normal, "fly_on": false})
	return Hooks.emit("projectile.hit", ctx)


## Sends the weapon on from a hit as the handlers wanted. True if they changed its way.
func _deflect(f: Flight, ctx: Dictionary, at: Vector3) -> bool:
	if ctx.velocity == f.vel and ctx.position == at:
		return false
	f.pos = ctx.position
	f.vel = ctx.velocity
	return true


## The flight is over: "projectile.end", then it sticks. A thrown weapon always comes back.
func _end(p: Player, f: Flight, at: Vector3, dir: Vector3, body: Dictionary, reason: String, stay: float = -1.0) -> void:
	var target := body if not body.is_empty() else {"kind": "none", "id": 0}
	var ctx := _context(p, f)
	ctx.merge({"reason": reason, "target": target, "position": at, "velocity": f.vel, "damage": 0.0, "comes_back": true})
	Hooks.emit("projectile.end", ctx)
	if flights.get(p.peer_id) == f:
		_stick(p, f, at, dir, target, stay)


## The bodies on the way from one point to the next not hit yet, nearest first: [metres along the way, body].
func _bodies(p: Player, f: Flight, from: Vector3, to: Vector3) -> Array:
	var out: Array = []
	var enemies := world.enemies
	for e in enemies.size:
		if enemies.alive[e] == 0:
			continue
		var centre := enemies.center_of(e)
		var near := Geometry3D.get_closest_point_to_segment(centre, from, to)
		if near.distance_to(centre) <= f.def.radius + enemies.defs[enemies.etype[e]].radius * 1.2:
			var body := {"kind": "enemy", "id": e}
			if not f.met.has(world.encode_ref(body)):
				out.append([from.distance_to(near), body])
	var me := {"kind": "player", "id": p.peer_id}
	var ally := FriendlyFire.on_ray(world, me, from, from.direction_to(to), from.distance_to(to))
	if not ally.is_empty() and not f.met.has(world.encode_ref(ally.body)) and not world.ref_invulnerable(ally.body):
		out.append([ally.distance, ally.body])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func _stick(p: Player, f: Flight, at: Vector3, dir: Vector3, body: Dictionary, stay: float = -1.0) -> void:
	flights.erase(p.peer_id)
	var speed := p.attack_speed()
	var stuck := (f.def.stick_time if stay < 0.0 else stay) / speed
	var back := return_time(p.position.distance_to(at), f.def) / speed
	var state: Array = p.ability_state[f.ability]
	if state[0] < state[2]:
		state[1] = stuck + back
	_away.append([stuck + back, p.peer_id, f])
	world.push_event(["stick", p.peer_id, at, dir, world.encode_ref(body), stuck, back])


## Seconds the way back takes from this far, at attack speed 1.
static func return_time(distance: float, def: ProjectileDef) -> float:
	return clampf(distance / def.return_speed, RETURN_MIN, RETURN_MAX)
