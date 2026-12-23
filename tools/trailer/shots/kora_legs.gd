extends TrailerShot
## The Walker's legs come down on the slabs right by the camera.

func _init() -> void:
	preroll = 1.0
	length = 4.0


func begin(w: World) -> void:
	place(w, "KORA", Vector2(-88.0, 34.0))
	place(w, "ASH", Vector2(40.0, 30.0))
	place(w, "VOLT", Vector2(44.0, 30.0))
	place(w, "MIRA", Vector2(48.0, 30.0))


func input(p: Player, t: float, _delta: float) -> Array:
	return frame(p, Vector2(0.0, -0.55) if p.player_name == "KORA" and t > -0.4 else Vector2.ZERO, yaw_of(Vector2(-0.35, 1.0)), 0.0)


func film(w: World, t: float, delta: float) -> void:
	var p := who(w, "KORA").render_cur
	var at := on_ground(w, Vector2(-88.3, 41.8), 0.4)
	aim(at, ease_to("look", p + Vector3(0.0, lerpf(0.4, 1.1, t / length), 0.0), delta, 5.0), 58.0)
	sway(t)
