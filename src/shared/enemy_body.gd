class_name EnemyBody
## The shape of an enemy's body that shots, rays and blows meet, the same on the server and where a client foresees a hit:
## a ball round its middle, THICK times as wide as the enemy, drawn out up and down in one taller than that ball, so that
## the feet and the head of a boss are hit as its chest is.

const THICK := 1.2


## One that lies stretched out on the ground (EnemyWorld.lay): a ball `thick` in radius drawn out from `from` to `to`.
class Laid extends RefCounted:
	var gen := 0
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var thick := 1.0

	func _init(p_gen: int, p_from: Vector3, p_to: Vector3, p_thick: float) -> void:
		gen = p_gen
		from = p_from
		to = p_to
		thick = p_thick

	func middle() -> Vector3:
		return (from + to) * 0.5

	## The point of its axis nearest to `p`.
	func core(p: Vector3) -> Vector3:
		return Geometry3D.get_closest_point_to_segment(p, from, to)

	## EnemyBody.along for it.
	func along(eye: Vector3, dir: Vector3, far: float, wide: float = 0.0) -> float:
		# The nearest point of the axis to the ray, as a line that begins at the eye.
		var axis := to - from
		var back := eye - from
		var long := axis.length_squared()
		var lean := axis.dot(dir)
		var level := long - lean * lean
		var share := 0.0 if level < 0.0001 * long else clampf((axis.dot(back) - lean * dir.dot(back)) / level, 0.0, 1.0)
		var way := from + axis * share - eye
		var t := way.dot(dir)
		if t < 0.0:
			# Behind the eye there: the end of it that is ahead may still be met.
			way = (to if lean > 0.0 else from) - eye
			t = way.dot(dir)
		var r := thick + wide
		return t if t >= 0.0 and t < far and way.length_squared() - t * t <= r * r else -1.0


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
