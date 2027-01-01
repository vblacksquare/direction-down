class_name ProjectileMotion
## Flight of projectiles, the same on server and clients: the server sends only the launch,
## and clients fly the projectile themselves with these functions.

## Ground rising faster than this (metres per metre) is a wall to bounce off.
const WALL_SLOPE := 2.0
const NORMAL_STEP := 0.25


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
	return absf(p.x) > level.outer_half or absf(p.z) > level.outer_half or p.y <= level.height_at(p.x, p.z) \
		or (level.has_roofs() and level.in_roof(p)) or (is_instance_valid(level.movers) and level.movers.blocks(p))


## Velocity of a projectile on its way back to `to`.
static func homeward(p: Vector3, to: Vector3, speed: float) -> Vector3:
	return p.direction_to(to) * speed


## Which way the level faces where a flight from the free point `from` to the blocked point `to` ran into it: level
## for a wall, else the slope's normal. For `velocity.bounce(normal)`.
static func surface_normal(level: Level, from: Vector3, to: Vector3) -> Vector3:
	# A roof: hit from below or from above, or from the side, by its edge.
	if level.in_roof(to) and to.y > level.height_at(to.x, to.z) and not level.in_roof(Vector3(to.x, from.y, to.z)):
		return Vector3.DOWN if from.y < to.y else Vector3.UP
	var wall := Vector3.ZERO
	if _is_wall(level, from, Vector3(to.x, from.y, from.z)):
		wall.x = -signf(to.x - from.x)
	if _is_wall(level, from, Vector3(from.x, from.y, to.z)):
		wall.z = -signf(to.z - from.z)
	if wall != Vector3.ZERO:
		return wall.normalized()
	var x := from.x
	var z := from.z
	var e := NORMAL_STEP
	var slope := Vector3(level.height_at(x - e, z) - level.height_at(x + e, z), 2.0 * e,
		level.height_at(x, z - e) - level.height_at(x, z + e)).normalized()
	# At the foot of a wall the samples straddle it: the ground there is flat enough.
	return slope if slope.y > 0.45 else Vector3.UP


static func _is_wall(level: Level, from: Vector3, to: Vector3) -> bool:
	var run := maxf(absf(to.x - from.x), absf(to.z - from.z))
	if run < 0.0001 or not blocked(level, to):
		return false
	return maxf(absf(to.x), absf(to.z)) > level.outer_half \
		or level.height_at(to.x, to.z) - level.height_at(from.x, from.z) > run * WALL_SLOPE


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
