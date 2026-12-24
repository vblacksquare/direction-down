extends "res://tools/nightfilm/base.gd"
## The Quiet Plains under the low sun: the party walks past the ruins, long shadows, the ringed world over them.

const AT := Vector2(16.0, 21.0)
const WAY := Vector2(0.83, 0.56)


func _init() -> void:
	preroll = 4.0
	length = 6.0
	weather = "clear"


func begin(w: World) -> void:
	var side := WAY.orthogonal()
	var from := AT - WAY * 9.0 + side * 6.0
	place(w, NAVIJ, from)
	place(w, HEX, from + side * 3.2 - WAY * 1.4)
	place(w, RUDA, from - side * 2.6 - WAY * 0.6)
	place(w, SPARE, from + side * 1.4 - WAY * 3.0)


func input(p: Player, t: float, delta: float) -> Array:
	var at := Vector2(p.position.x, p.position.z)
	if t < -0.8:
		return frame(p, Vector2.ZERO, yaw_of(WAY), 0.0)
	return go(p, at + WAY * 20.0, delta, 0.42)


func film(w: World, t: float, _delta: float) -> void:
	var side := WAY.orthogonal()
	var lead := drawn(w, NAVIJ)
	var party := Vector2(lead.x, lead.z)
	var eye := party - WAY * float(curve([[0.0, 8.0], [length, 9.5]], t)) - side * 1.8
	var look := party + WAY * 9.0 + side * 1.0
	eye = Vector2(ease_to("eye", Vector3(eye.x, 0.0, eye.y), _delta, 3.0).x, ease_to("eye_z", Vector3(eye.y, 0.0, 0.0), _delta, 3.0).x)
	aim(ground(w, eye.x, eye.y, curve([[0.0, 1.0], [length, 2.4]], t)), ground(w, look.x, look.y, 2.6), 58.0)
	sway(t, 0.0025)
