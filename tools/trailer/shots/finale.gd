extends TrailerShot
## The squad walks off towards the gate and the planet; the camera stays behind and rises. The title goes over it.

const HOME := Vector2(-76.0, 33.5)
const GATE := Vector2(-112.0, 47.0)


func _init() -> void:
	preroll = 2.0
	length = 11.0


func begin(w: World) -> void:
	var way := (GATE - HOME).normalized()
	for i in 4:
		place(w, ["VOLT", "KORA", "ASH", "MIRA"][i], HOME + way.orthogonal() * (i - 1.5) * 3.2 - way * absf(i - 1.5) * 1.2)


func input(p: Player, t: float, _delta: float) -> Array:
	return frame(p, Vector2(0.0, -0.4 if t > -0.6 else 0.0), yaw_of(GATE - HOME), 0.0)


func film(w: World, t: float, _delta: float) -> void:
	var way := (GATE - HOME).normalized()
	var k := smoothstep(0.0, 1.0, t / length)
	var from := HOME - way * lerpf(6.0, 10.0, k)
	var at := on_ground(w, from, lerpf(1.0, 6.5, k))
	aim(at, on_ground(w, GATE, lerpf(7.0, 24.0, k)), 60.0)
	sway(t, 0.003)
