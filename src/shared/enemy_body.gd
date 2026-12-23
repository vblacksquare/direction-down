class_name EnemyBody
## The shape of an enemy's body that shots, rays and blows meet, the same on the server and where a client foresees a hit:
## a ball round its middle, THICK times as wide as the enemy, drawn out up and down in one taller than that ball, so that
## the feet and the head of a boss are hit as its chest is.

const THICK := 1.2


## The point of its axis nearest to the height `y`: the middle of the ball a blow at that height meets.
static func core(feet: Vector3, height: float, radius: float, y: float) -> Vector3:
	var middle := feet.y + height * 0.5
	var half := maxf(height * 0.5 - radius * THICK, 0.0)
	return Vector3(feet.x, clampf(y, middle - half, middle + half), feet.z)


## How far along a ray (`dir` of length 1) it passes the body, or -1 if it does not or only past `far`. wide: a ray that
## passes the body this close meets it too.
static func along(from: Vector3, dir: Vector3, far: float, feet: Vector3, height: float, radius: float, wide: float = 0.0) -> float:
	var r := radius * THICK + wide
	var half := maxf(height * 0.5 - radius * THICK, 0.0)
	var to := Vector3(feet.x - from.x, feet.y + height * 0.5 - from.y, feet.z - from.z)
	var t := to.dot(dir)
	var around := r + half
	if to.length_squared() - t * t > around * around:
		return -1.0
	if half > 0.0:
		# (Not get_closest_points_between_segments: the ray's end must not cut a body off that lies across it.)
		var level := 1.0 - dir.y * dir.y
		var up := 0.0 if level < 0.0001 else clampf((dir.y * t - to.y) / level, -half, half)
		to.y += up
		t = to.dot(dir)
	return t if t >= 0.0 and t < far and to.length_squared() - t * t <= r * r else -1.0
