extends TrailerShot
## Lightning from the ghost hand, from one spider to the next.

const HOME := Vector2(-6.0, -8.0)


func _init() -> void:
	preroll = 1.5
	length = 4.0


func begin(w: World) -> void:
	place(w, "ASH", HOME)
	place(w, "KORA", Vector2(40.0, 60.0))
	place(w, "VOLT", Vector2(44.0, 60.0))
	place(w, "MIRA", Vector2(48.0, 60.0))
	crowd(w, {"spider": 80}, HOME, 8.0, 24.0, PI * 0.94, 1.3)


func input(p: Player, t: float, delta: float) -> Array:
	var foe := prey(p)
	if p.player_name != "ASH" or foe == Vector3.INF:
		return frame(p)
	var see := turn(p, foe, delta, 12.0)
	return frame(p, Vector2(0.0, 0.35), see.x, see.y, 0, [ability("hand_bolt")] if t > 0.0 else [])


func film(w: World, t: float, delta: float) -> void:
	var p := ease_to("at", who(w, "ASH").render_cur, delta, 8.0)
	aim(p + Vector3(lerpf(1.3, 2.0, t / length), 1.4, lerpf(-2.2, -1.4, t / length)), p + Vector3(-5.0, 0.9, 1.2), 62.0)
	sway(t, 0.006)
