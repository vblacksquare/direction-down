extends "res://tools/nightfilm/base.gd"
## The great square: a low hump of paving with two belfries and chains. Navij walks up to it.


func _init() -> void:
	preroll = 3.0
	length = 4.5
	weather = "clear"
	run_time = 40.0


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	away(w, [SPARE, HEX, RUDA])
	place(w, NAVIJ, Vector2(c.x + 3.0, c.z + 14.0))


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != NAVIJ:
		return frame(p)
	var c := p.world.boss_view.point()
	return go(p, Vector2(c.x + 2.0, c.z + 11.5), delta, 0.3 if t > -0.4 else 0.0, 0.1)


func film(w: World, t: float, _delta: float) -> void:
	var c := w.boss_view.point()
	dolly(t, [c + Vector3(7.0, 1.3, 22.0), c + Vector3(0.0, 3.6, 0.0), 50.0],
		[c + Vector3(5.0, 1.5, 17.0), c + Vector3(0.0, 4.4, 0.0), 47.0])
