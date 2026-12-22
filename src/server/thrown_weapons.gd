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
## Clients get a "throw" event at launch and a "stick" event where it landed (ThrownView).

## How far along the aim a target is looked for, metres.
const AIM_RANGE := 70.0
## The shortest and longest way back, seconds.
const RETURN_MIN := 0.15
const RETURN_MAX := 1.2

var world: World
## Peer id -> Flight.
var flights: Dictionary = {}


class Flight:
	var ability := ""
	var def: ProjectileDef
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var age := 0.0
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
	flights[p.peer_id] = f
	world.push_event(["throw", p.peer_id, ProjectileMotion.type_table().find(f.def), f.pos, f.vel])


## The low arc that reaches the target, or straight at it if it is out of reach.
static func launch_velocity(from: Vector3, to: Vector3, def: ProjectileDef) -> Vector3:
	var v := ProjectileMotion.aim(from, to, def.speed, def.gravity)
	return v if v != Vector3.ZERO else from.direction_to(to) * def.speed


## Where a flight from one point to the next runs into the level, or null.
static func wall(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Variant:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return null if hit.is_empty() else hit.position


## Under the ground or out of the world. Not the height map: it is solid right down from the top of an arch, and
## a weapon thrown under one flies on.
static func _buried(level: Level, p: Vector3) -> bool:
	return absf(p.x) > level.outer_half or absf(p.z) > level.outer_half or p.y < level.layout.terrain_at(p.x, p.z)


func clear() -> void:
	flights.clear()


func step(dt: float) -> void:
	for peer: int in flights.keys():
		var p: Player = world.players.get(peer)
		var f: Flight = flights[peer]
		# The dead and those without the weapon any more have nothing to get back.
		if p == null or not p.alive or not p.ability_state.has(f.ability):
			flights.erase(peer)
		else:
			_fly(p, f, dt)


func _fly(p: Player, f: Flight, dt: float) -> void:
	f.age += dt
	var from := f.pos
	var moved := ProjectileMotion.advance(f.pos, f.vel, f.def.gravity, dt)
	f.pos = moved[0]
	f.vel = moved[1]
	var stop: Variant = wall(world.get_world_3d().direct_space_state, from, f.pos)
	if stop == null and _buried(world.level, f.pos):
		stop = f.pos
	if stop != null:
		f.pos = stop
	world.objects.strike_ray(p, from, f.pos)
	var dir := f.vel.normalized()
	for met: Array in _bodies(p, f, from, f.pos):
		var body: Dictionary = met[1]
		f.met[world.encode_ref(body)] = true
		var hit: Dictionary = f.on_hit.call(body, dir)
		if flights.get(p.peer_id) != f:
			return  # the hit ended the run
		if not hit.is_empty() and not hit.evaded and not hit.killed:
			_stick(p, f, from + dir * float(met[0]), dir, body)
			return
	if stop != null:
		_stick(p, f, f.pos, dir, {"kind": "none", "id": 0})
	elif f.age >= f.def.life:
		_stick(p, f, f.pos, dir, {"kind": "none", "id": 0}, 0.0)  # nothing to stick in up there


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
	world.push_event(["stick", p.peer_id, at, dir, world.encode_ref(body), stuck, back])


## Seconds the way back takes from this far, at attack speed 1.
static func return_time(distance: float, def: ProjectileDef) -> float:
	return clampf(distance / def.return_speed, RETURN_MIN, RETURN_MAX)
