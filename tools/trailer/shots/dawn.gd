extends TrailerShot
## Nobody: the river, the gate, the planet behind it.

func _init() -> void:
	preroll = 1.0
	length = 7.0


func begin(w: World) -> void:
	for name: String in ["ASH", "KORA", "VOLT", "MIRA"]:
		place(w, name, Vector2(20.0, -10.0))


func film(w: World, t: float, _delta: float) -> void:
	var k := t / length
	var at := Vector2(-32.0, 20.0).lerp(Vector2(-66.0, 30.0), k)
	var water := on_ground(w, Vector2(-40.0, 22.0)).y
	aim(Vector3(at.x, water + lerpf(2.4, 1.5, smoothstep(0.0, 0.7, k)), at.y), on_ground(w, Vector2(-112.0, 47.0), lerpf(16.0, 26.0, k)), 62.0)
	sway(t, 0.003)
