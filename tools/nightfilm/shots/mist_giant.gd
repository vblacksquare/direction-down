extends "res://tools/nightfilm/base.gd"
## The stone giant on its knees, the blood of the ancients in its hands, under the low mist; Navij walks up to it.


func _init() -> void:
	preroll = 4.0
	length = 5.5
	weather = "clear"


func _giant(w: World) -> Vector3:
	return object(w, "altar_blood")


func begin(w: World) -> void:
	var at := _giant(w)
	away(w, [SPARE, RUDA])
	place(w, NAVIJ, Vector2(at.x + 4.6, at.z - 0.6))
	place(w, HEX, Vector2(at.x - 4.6, at.z + 0.5))
	who(w, NAVIJ).yaw = yaw_of(Vector2(-1.0, 0.05))


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name == NAVIJ:
		return frame(p, Vector2(0.0, -0.22) if t > 0.4 and t < 1.8 else Vector2.ZERO, yaw_of(Vector2(-1.0, 0.05)), -0.05)
	return frame(p, Vector2.ZERO, yaw_of(Vector2(1.0, -0.2)), 0.0)


func film(w: World, t: float, _delta: float) -> void:
	var at := _find(w)
	var a: float = curve([[0.0, 4.66], [length, 5.2]], t)
	var r: float = curve([[0.0, 7.0], [length, 4.8]], t)
	var eye := ground(w, at.x + cos(a) * r, at.z + sin(a) * r, 0.6)
	# Low by the giant's own foot, so that it stands against the sky.
	eye.y = maxf(at.y + float(curve([[0.0, 0.9], [length, 0.8]], t)), eye.y)
	aim(eye, at + Vector3.UP * 1.55, 46.0)
	sway(t, 0.0025)


var _at := Vector3.INF


func _find(w: World) -> Vector3:
	if _at == Vector3.INF:
		_at = _giant(w)
	return _at
