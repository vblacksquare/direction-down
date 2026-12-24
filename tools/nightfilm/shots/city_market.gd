extends "res://tools/nightfilm/base.gd"
## The market at night: goods on the stalls, awnings, washing; Hex walks between them.


func _init() -> void:
	preroll = 3.0
	length = 4.5
	weather = "clear"
	run_time = 20.0


func begin(w: World) -> void:
	away(w, [SPARE, NAVIJ, RUDA])
	place(w, HEX, Vector2(33.0, -25.0))


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != HEX:
		return frame(p)
	return go(p, Vector2(46.0, -30.0), delta, 0.3 if t > -0.5 else 0.0)


func film(w: World, t: float, _delta: float) -> void:
	dolly(t, [Vector3(33.0, 3.6, -19.0), Vector3(43.0, 0.8, -34.0), 52.0],
		[Vector3(37.5, 2.9, -20.5), Vector3(45.0, 0.9, -35.0), 48.0])
