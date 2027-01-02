class_name LaidBody
extends RefCounted
## One that lies stretched out on the ground (EnemyWorld.lay): a ball `thick` in radius drawn out from `from` to `to`.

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
