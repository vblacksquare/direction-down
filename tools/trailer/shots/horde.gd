extends TrailerShot
## Hundreds come over the plain at the four who stand together.

const HOME := Vector2(-8.0, 10.0)


func _init() -> void:
	preroll = 3.0
	length = 5.0


func begin(w: World) -> void:
	place(w, "ASH", HOME + Vector2(-2.0, 0.0))
	place(w, "KORA", HOME + Vector2(-1.0, 3.0))
	place(w, "VOLT", HOME + Vector2(1.0, -3.0))
	place(w, "MIRA", HOME + Vector2(1.5, 5.5))
	crowd(w, {"spider": 300, "golem": 22, "wisp": 26, "army_bulwark": 12, "army_stinger": 10}, HOME, 26.0, 75.0, PI, 1.9)


func input(p: Player, t: float, delta: float) -> Array:
	return fight(p, t, delta)


func film(w: World, t: float, _delta: float) -> void:
	var mid := on_ground(w, HOME)
	aim(mid + Vector3(lerpf(9.0, 7.0, t / length), lerpf(2.2, 3.4, t / length), lerpf(5.0, 1.0, t / length)), mid + Vector3(-20.0, 1.5, 6.0), 60.0)
	sway(t)
