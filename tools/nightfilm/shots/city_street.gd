extends "res://tools/nightfilm/base.gd"
## The Last City: the three walk down a street under washing, past lit windows and smoke.


func _init() -> void:
	preroll = 4.0
	length = 5.5
	weather = "clear"
	run_time = 20.0


func begin(w: World) -> void:
	away(w, [SPARE])
	place(w, NAVIJ, Vector2(21.5, -20.9))
	place(w, HEX, Vector2(23.5, -18.0))
	place(w, RUDA, Vector2(24.5, -20.4))


func input(p: Player, t: float, delta: float) -> Array:
	if t < -0.6 or p.player_name == SPARE:
		return frame(p, Vector2.ZERO, yaw_of(Vector2.RIGHT), 0.0)
	var lane: float = {NAVIJ: -20.9, HEX: -18.2, RUDA: -20.0}[p.player_name]
	return go(p, Vector2(60.0, lane), delta, 0.34 if p.player_name != HEX else 0.3)


func film(w: World, t: float, _delta: float) -> void:
	# Close behind them: they are what the eye follows down the street.
	dolly(t, [Vector3(18.5, 2.1, -19.2), Vector3(40.0, 2.4, -20.0), 56.0],
		[Vector3(28.0, 2.2, -19.6), Vector3(50.0, 2.9, -20.0), 54.0])
