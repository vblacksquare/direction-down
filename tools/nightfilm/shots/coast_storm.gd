extends "res://tools/nightfilm/base.gd"
## The Ashen Coast in its black storm: the party walks towards the light on the flats, drowned arches behind it.


func _init() -> void:
	preroll = 4.0
	length = 5.0
	weather = "storm"


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	place(w, NAVIJ, Vector2(c.x - 1.6, c.z - 20.0))
	place(w, HEX, Vector2(c.x + 2.8, c.z - 17.5))
	place(w, RUDA, Vector2(c.x - 4.4, c.z - 17.0))
	place(w, SPARE, Vector2(c.x + 0.8, c.z - 22.5))


func input(p: Player, t: float, delta: float) -> Array:
	var c := p.world.boss_view.point() if not p.world.is_server else p.world.boss_fight.point()
	if t < -0.6:
		return frame(p, Vector2.ZERO, yaw_of(Vector2.DOWN), 0.0)
	return go(p, Vector2(p.position.x, c.z + 10.0), delta, 0.34)


func film(w: World, t: float, delta: float) -> void:
	var c := w.boss_view.point()
	var lead := drawn(w, NAVIJ)
	var z := lead.z - float(curve([[0.0, 6.0], [length, 4.6]], t))
	var eye := ground(w, c.x + 2.0, z, curve([[0.0, 1.0], [length, 1.6]], t))
	eye.z = ease_to("z", Vector3(0.0, 0.0, eye.z), delta, 4.0).z
	aim(eye, ground(w, c.x - 1.0, lead.z + 14.0, 2.6), 56.0)
	sway(t, 0.003)
