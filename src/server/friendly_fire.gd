class_name FriendlyFire
## Server: which other players an attack reaches: those the attacker is hostile to (World.hostile), with friendly
## fire on or of another team. The damage itself goes through Combat like any other. All of these return nothing while
## friendly fire is off and nobody is in a team.

## A player's body: a capsule from feet + LOW to feet + HIGH, RADIUS thick (as ProjectileWorld's).
const RADIUS := 0.4
const LOW := 0.4
const HIGH := 1.4


## The living players the attacks of `shooter` reach. The attacks of a hostile enemy or entity find them their own way
## (enemy_shot: all but the ray).
static func _others(world: World, shooter: Dictionary, enemy_shot: bool = false) -> Array[Player]:
	var out: Array[Player] = []
	var kind: String = shooter.get("kind", "none")
	if kind == "none" or (kind == "player" and not world.friendly_fire and not world.teams.active) \
			or (kind in ["enemy", "entity"] and not enemy_shot and not world.teams.active):
		return out
	for p: Player in world.players.values():
		if not p.alive or not world.teams.hostile(shooter, {"kind": "player", "id": p.peer_id}):
			continue
		# Not the one who holds on to the shooter (TeammateHold): their aim goes through them.
		if kind != "player" or not TeammateHold.rides(world.players, p.peer_id, int(shooter.id)):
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


## The nearest player along a ray (that of an enemy or an entity reaches them with friendly fire off too), closer than
## `max_range`: {"body", "distance"}, or an empty dictionary. `dir` has unit length.
static func on_ray(world: World, shooter: Dictionary, origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var best := {}
	for other in _others(world, shooter, true):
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
