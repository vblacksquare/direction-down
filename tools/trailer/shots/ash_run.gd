extends TrailerShot
## The spearman runs from a pack: a leap, a slide, a dash.

const FROM := Vector2(34.0, -26.0)
const WAY := Vector2(-0.97, 0.24)


func _init() -> void:
	preroll = 1.0
	length = 5.0


func begin(w: World) -> void:
	place(w, "ASH", FROM)
	place(w, "KORA", Vector2(40.0, 60.0))
	place(w, "VOLT", Vector2(44.0, 60.0))
	place(w, "MIRA", Vector2(48.0, 60.0))
	for i in 70:
		spawn(w, "spider", FROM - WAY * rng.randf_range(3.5, 20.0) + WAY.orthogonal() * rng.randf_range(-9.0, 9.0))


func input(p: Player, t: float, _delta: float) -> Array:
	if p.player_name != "ASH" or t < -0.9:
		return frame(p)
	var buttons := NetConst.BTN_SPRINT
	if t > 1.2 and t < 1.28:
		buttons |= NetConst.BTN_JUMP
	if t > 1.35 and t < 2.7:
		buttons |= NetConst.BTN_CROUCH
	var pressed: Array = [ability("dash")] if t > 3.1 and t < 3.15 or t > 3.7 and t < 3.75 else []
	return frame(p, Vector2(0.0, -1.0), yaw_of(WAY), 0.0, buttons, pressed)


func film(w: World, t: float, delta: float) -> void:
	var p := ease_to("at", who(w, "ASH").render_cur, delta, 16.0)
	var way := Vector3(WAY.x, 0.0, WAY.y)
	var side := way.cross(Vector3.UP)
	var a: float = curve([[0.0, 0.35], [2.2, 0.8], [length, 1.5]], t)
	aim(p + (way * cos(a) + side * sin(a)) * 4.3 + Vector3.UP * float(curve([[0.0, 1.0], [1.8, 0.7], [length, 1.4]], t)),
		p + Vector3.UP * float(curve([[0.0, 1.0], [1.0, 1.1], [1.6, 1.5], [2.2, 0.9], [length, 1.0]], t)), 60.0)
	sway(t, 0.006)
