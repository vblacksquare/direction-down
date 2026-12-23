class_name SpawnSight
## Server: whether an enemy appearing at a point would appear before somebody's eyes. A point is out of
## sight when, for every living player, it is outside the cone they look into or behind the level (a wall, a
## rise, a prop). Half that cone is the rule "enemy_spawn_view_angle": by default 70 degrees, wider than half the
## screen at the largest field of view of the settings (16:9), as the camera also sits behind the player. The director prefers such points (World.pick_enemy_spawn_point).

## Where a player looks from: a little over the head, as the camera does.
const EYE := Vector3(0.0, 2.0, 0.0)


## True when no living player sees `point` and none of them is closer to it, on the level, than `min_distance`.
static func hidden(world: World, point: Vector3, min_distance: float) -> bool:
	var space := world.get_world_3d().direct_space_state
	var view_cos := cos(deg_to_rad(Dials.of("enemy_spawn_view_angle")))
	for p: Player in world.players.values():
		if not p.alive:
			continue
		var to := Vector2(point.x - p.position.x, point.z - p.position.z)
		if to.length() < min_distance:
			return false
		var look := PlayerMotor.aim_dir(p.yaw, 0.0)
		if to.normalized().dot(Vector2(look.x, look.z)) < view_cos:
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(p.position + EYE, point, 1)).is_empty():
			return false
	return true
