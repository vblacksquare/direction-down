extends TrailerShot
## A ring of spiders closes in on the spearman; the ghost hand comes out of the ground and holds them all.

const HOME := Vector2(-20.0, 12.0)
const CAST := 1.2


func _init() -> void:
	preroll = 1.5
	length = 5.0


func begin(w: World) -> void:
	place(w, "ASH", HOME)
	place(w, "KORA", HOME + Vector2(70.0, -14.0))
	place(w, "VOLT", HOME + Vector2(76.0, -8.0))
	place(w, "MIRA", HOME + Vector2(76.0, 12.0))
	crowd(w, {"spider": 90, "golem": 5}, HOME, 12.0, 26.0)


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != "ASH":
		return frame(p)
	var see := sight(p, on_ground(p.world, HOME + Vector2(-5.0, 2.0), 0.3))
	if t > CAST + 1.2:
		return fight(p, t, delta)
	return frame(p, Vector2.ZERO, see.x, see.y, 0, [ability("ghost_grasp")] if t > CAST and t < CAST + 0.1 else [])


func speed(t: float) -> float:
	return curve([[0.0, 1.0], [CAST, 0.8], [CAST + 0.3, 0.45], [CAST + 1.2, 0.6], [CAST + 2.0, 1.0]], t)


func film(w: World, t: float, _delta: float) -> void:
	var p := who(w, "ASH").render_cur
	var a: float = curve([[0.0, 0.5], [CAST, 0.7], [length, 1.6]], t)
	var r: float = curve([[0.0, 4.0], [CAST, 5.0], [CAST + 1.0, 17.0], [length, 20.0]], t)
	var h: float = curve([[0.0, 1.0], [CAST, 1.6], [CAST + 1.0, 4.2], [length, 3.4]], t)
	aim(p + Vector3(cos(a) * r, h, sin(a) * r), p + Vector3.UP * float(curve([[0.0, 1.4], [CAST, 1.6], [CAST + 1.0, 4.5], [length, 6.0]], t)), 60.0)
	sway(t)
