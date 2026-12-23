extends TrailerShot
## Off the gate with one leap into the pack below, and the ground breaks.

const HIGH := 15.0


func _init() -> void:
	preroll = 1.0
	length = 5.0


func begin(w: World) -> void:
	var y := on_ground(w, Vector2(-94.0, 35.0)).y + HIGH
	hang(w, "KORA", Vector3(-80.0, y, 34.0), Vector3(-107.0, y, 34.0))
	place(w, "ASH", Vector2(30.0, 20.0))
	place(w, "VOLT", Vector2(40.0, 28.0))
	place(w, "MIRA", Vector2(40.0, 12.0))
	crowd(w, {"spider": 90, "golem": 4}, Vector2(-82.0, 37.0), 0.0, 13.0)


func input(p: Player, t: float, _delta: float) -> Array:
	if p.player_name != "KORA":
		return frame(p)
	if t < 0.6:
		return frame(p, Vector2(0.0, -1.0), yaw_of(Vector2(-1.0, 0.0)), 0.0)
	var see := sight(p, on_ground(p.world, Vector2(-80.0, 38.0), 0.5))
	var pressed: Array = []
	if t > 0.9 and t < 0.96:
		pressed.append(ability("wall_leap"))
	if t > 1.7 and t < 1.8:
		pressed.append(ability("overrun"))
	if t > 2.6:
		return fight(p, t, _delta)
	return frame(p, Vector2.ZERO, see.x, see.y, 0, pressed)


func speed(t: float) -> float:
	return curve([[0.0, 1.0], [0.9, 0.7], [1.1, 0.35], [1.6, 0.5], [2.0, 0.6], [2.6, 1.0]], t)


func film(w: World, t: float, delta: float) -> void:
	var at := ease_to("at", who(w, "KORA").render_cur, delta, 12.0)
	aim(on_ground(w, Vector2(-73.5, 30.0), lerpf(1.6, 2.6, t / length)), at + Vector3.UP * 0.8, float(curve([[0.0, 22.0], [1.0, 26.0], [1.8, 50.0], [length, 46.0]], t)))
	sway(t, 0.006)
