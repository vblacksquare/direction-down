extends TrailerShot
## The spearman stands and looks at the gate.

const HOME := Vector2(-75.0, 33.0)


func _init() -> void:
	preroll = 2.0
	length = 5.0


func begin(w: World) -> void:
	place(w, "ASH", HOME)
	place(w, "KORA", Vector2(40.0, 30.0))
	place(w, "VOLT", Vector2(44.0, 30.0))
	place(w, "MIRA", Vector2(48.0, 30.0))


func input(p: Player, _t: float, _delta: float) -> Array:
	return frame(p, Vector2.ZERO, yaw_of(Vector2(-1.0, 0.35)), 0.05)


func film(w: World, t: float, _delta: float) -> void:
	var p := who(w, "ASH").render_cur
	var a: float = curve([[0.0, 0.05], [length, -0.75]], t)
	aim(p + Vector3(cos(a) * 2.7, 1.05, sin(a) * 2.7), p + Vector3(0.0, 1.5, 0.0) + Vector3(-0.3, lerpf(0.45, 0.1, t / length), 0.25), 48.0)
	sway(t)
