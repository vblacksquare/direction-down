extends TrailerShot
## The Walker runs straight up the gate, the planet behind.

const HIGH := 20.0


func _init() -> void:
	preroll = 0.8
	length = 3.0


func begin(w: World) -> void:
	var y := on_ground(w, Vector2(-94.0, 45.0)).y + HIGH
	hang(w, "KORA", Vector3(-80.0, y, 56.5), Vector3(-107.0, y, 56.5))
	place(w, "ASH", Vector2(-20.0, 20.0))
	place(w, "VOLT", Vector2(-10.0, 28.0))
	place(w, "MIRA", Vector2(-10.0, 12.0))


func input(p: Player, _t: float, _delta: float) -> Array:
	if p.player_name != "KORA":
		return frame(p)
	return frame(p, Vector2(0.0, -1.0), yaw_of(Vector2(-1.0, 0.0)), 0.0, NetConst.BTN_SPRINT)


func film(w: World, t: float, delta: float) -> void:
	var at := who(w, "KORA").render_cur
	var k: float = curve([[0.0, 0.0], [length, 1.0]], t)
	aim(ease_to("eye", at + Vector3(4.2, -2.6, -3.6).lerp(Vector3(4.0, 0.8, -4.6), k), delta, 5.0), ease_to("look", at + Vector3(0.0, 1.0, 0.4), delta, 9.0), 62.0)
	sway(t)
