class_name FriendlyFire
## Server: which other players a player's attack reaches when friendly fire is on. The damage itself goes
## through Combat like any other. All of these return nothing while friendly fire is off.

## A player's body: a capsule from feet + LOW to feet + HIGH, RADIUS thick (as ProjectileWorld's).
const RADIUS := 0.4
const LOW := 0.4
const HIGH := 1.4


## The living players other than `shooter`.
static func _others(world: World, shooter: Dictionary) -> Array[Player]:
	var out: Array[Player] = []
	if not world.friendly_fire or shooter.get("kind") != "player":
		return out
	for p: Player in world.players.values():
		# Not the one who holds on to the shooter (TeammateHold): their aim goes through them.
		if p.alive and p.peer_id != shooter.id and not TeammateHold.rides(world.players, p.peer_id, shooter.id):
			out.append(p)
	return out


static func _living(world: World) -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in world.players.values():
		if p.alive:
			out.append(p)
	return out


## Players in a cone in front of `p`, level: as EnemyWorld.in_cone.
static func in_cone(world: World, p: Player, reach: float, half_angle: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var origin := p.position + Vector3(0.0, 0.9 * p.size_scale(), 0.0)
	var forward := PlayerMotor.aim_dir(p.yaw, 0.0)
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	for other in _others(world, {"kind": "player", "id": p.peer_id}):
		var d := other.position + Vector3(0.0, 0.9 * other.size_scale(), 0.0) - origin
		var dist := d.length()
		if dist > reach + RADIUS * other.size_scale():
			continue
		if dist < 0.8 or Vector3(d.x, 0.0, d.z).normalized().dot(forward) >= cos(deg_to_rad(half_angle)):
			out.append({"kind": "player", "id": other.peer_id})
	return out


## The nearest player along a ray (an enemy's ray reaches them with friendly fire off too), closer than `max_range`: {"body", "distance"}, or an empty dictionary.
## `dir` has unit length.
static func on_ray(world: World, shooter: Dictionary, origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var best := {}
	for other in _living(world) if shooter.get("kind") == "enemy" else _others(world, shooter):
		var size := other.size_scale()
		var near := Geometry3D.get_closest_points_between_segments(origin, origin + dir * max_range,
			other.position + Vector3(0.0, LOW * size, 0.0), other.position + Vector3(0.0, HIGH * size, 0.0))
		var distance := origin.distance_to(near[0])
		if near[0].distance_to(near[1]) <= RADIUS * size and distance < float(best.get("distance", max_range)):
			best = {"body": {"kind": "player", "id": other.peer_id}, "distance": distance}
	return best


## Players within `radius` of a point (a projectile, a splash, a chain of lightning), nearest first.
static func around(world: World, shooter: Dictionary, at: Vector3, radius: float) -> Array[Dictionary]:
	var found: Array = []
	for other in _others(world, shooter):
		var size := other.size_scale()
		var axis := Vector3(other.position.x,
			clampf(at.y, other.position.y + LOW * size, other.position.y + HIGH * size), other.position.z)
		var d := at.distance_to(axis)
		if d <= radius + RADIUS * size:
			found.append([d, other.peer_id])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Dictionary] = []
	for f: Array in found:
		out.append({"kind": "player", "id": f[1]})
	return out
