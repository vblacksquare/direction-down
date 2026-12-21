class_name ProjectileMotion
## Flight of projectiles, the same on server and clients: the server sends only the launch,
## and clients fly the projectile themselves with these functions.


## Projectile types in a stable order, identical wherever the same mods are loaded.
static func type_table() -> Array[ProjectileDef]:
	var out: Array[ProjectileDef] = []
	for def: ProjectileDef in Content.projectiles.values():
		out.append(def)
	return out


## Moves one step. Returns the new [position, velocity].
static func advance(p: Vector3, v: Vector3, gravity: float, dt: float) -> Array:
	var nv := Vector3(v.x, v.y - gravity * dt, v.z)
	return [p + (v + nv) * 0.5 * dt, nv]


## True when the point is inside the ground, a wall or outside the world (the map and the ring round it).
static func blocked(level: Level, p: Vector3) -> bool:
	return absf(p.x) > level.outer_half or absf(p.z) > level.outer_half or p.y <= level.height_at(p.x, p.z)


## Launch velocity from `from` that reaches `to` at `speed` under `gravity`, on the low arc.
## Vector3.ZERO if the target is out of reach.
static func aim(from: Vector3, to: Vector3, speed: float, gravity: float) -> Vector3:
	var d := to - from
	if gravity <= 0.0:
		return d.normalized() * speed if d.length_squared() > 0.0001 else Vector3.ZERO
	var flat := Vector2(d.x, d.z)
	var x := flat.length()
	if x < 0.1:
		return Vector3.ZERO
	var v2 := speed * speed
	var disc := v2 * v2 - gravity * (gravity * x * x + 2.0 * d.y * v2)
	if disc < 0.0:
		return Vector3.ZERO
	var angle := atan((v2 - sqrt(disc)) / (gravity * x))
	var dir := flat / x
	return Vector3(dir.x * cos(angle), sin(angle), dir.y * cos(angle)) * speed
