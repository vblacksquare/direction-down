extends "res://tools/nightfilm/base.gd"
## One of the small structures of the ancients at a person's height: Navij comes up to it in the evening light.

const FROM := Vector2(3.6, 2.2)


func _init() -> void:
	preroll = 4.0
	length = 4.5
	weather = "clear"


func _spot(w: World) -> Vector3:
	return object(w, "altar_chance", Vector3(-67.0, 0.0, 36.0))


func begin(w: World) -> void:
	var at := _spot(w)
	away(w, [SPARE, RUDA, HEX])
	place(w, NAVIJ, Vector2(at.x, at.z) + FROM * 1.9)


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != NAVIJ:
		return frame(p)
	var way := -FROM.normalized()
	return frame(p, Vector2(0.0, -0.4) if t > -0.2 and t < 1.6 else Vector2.ZERO, yaw_of(way), 0.0)


var _at := Vector3.INF


func film(w: World, t: float, _delta: float) -> void:
	if _at == Vector3.INF:
		_at = _spot(w)
	dolly(t, [_at + Vector3(0.0, 1.9, 6.0), _at + Vector3(1.2, 1.4, 0.0), 46.0],
		[_at + Vector3(1.4, 1.6, 4.6), _at + Vector3(0.9, 1.4, 0.0), 44.0])
