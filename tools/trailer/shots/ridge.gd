extends TrailerShot
## The four stand side by side; the plain before them starts to move.

const HOME := Vector2(2.0, 22.0)


func _init() -> void:
	preroll = 4.0
	length = 5.0


func begin(w: World) -> void:
	for i in 4:
		place(w, ["VOLT", "KORA", "ASH", "MIRA"][i], HOME + Vector2(absf(i - 1.5) * 0.6, (i - 1.5) * 3.4))
	crowd(w, {"spider": 420, "golem": 30, "wisp": 30, "army_stinger": 12}, HOME, 52.0, 110.0, PI * 0.95, 1.2)


func input(p: Player, t: float, delta: float) -> Array:
	return frame(p, Vector2.ZERO, yaw_of(Vector2(-1.0, 0.15)), 0.0) if t < 4.0 else fight(p, t, delta)


func film(w: World, t: float, _delta: float) -> void:
	var mid := on_ground(w, HOME)
	var k: float = curve([[0.0, 0.0], [length, 1.0]], t)
	aim(mid + Vector3(lerpf(7.5, 9.0, k), lerpf(0.7, 3.6, k), lerpf(-1.5, 0.0, k)), mid + Vector3(-18.0, lerpf(3.6, 1.5, k), 3.5), 60.0)
	sway(t)
