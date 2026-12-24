extends "res://tools/nightfilm/base.gd"
## The hump wakes: the Guardian rises from under the square, in front of the whole party.

const CALL := 0.3


func _init() -> void:
	preroll = 3.0
	length = 11.0
	weather = "clear"
	run_time = 40.0


var _called := false


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	w.director.enabled = false
	# Ten metres and more ahead of the lens, spread across the frame: nobody stands in front of it.
	place(w, NAVIJ, Vector2(c.x - 8.7, c.z + 15.8))
	place(w, HEX, Vector2(c.x - 2.3, c.z + 17.2))
	place(w, RUDA, Vector2(c.x + 3.4, c.z + 16.2))
	place(w, SPARE, Vector2(c.x - 11.8, c.z + 11.4))


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	if t >= CALL and not _called:
		_called = true
		w.boss_fight.activate({"kind": "none", "id": 0}, "guardian")
	var fight := w.boss_fight
	if fight.stage == "fight" and w.enemy_attacks.carriers.has(fight.slot):
		w.enemy_attacks.carriers[fight.slot].wait = 1000.0


func input(p: Player, t: float, delta: float) -> Array:
	var c := p.world.boss_view.point()
	return watch(p, c + Vector3.UP * (4.0 if t > 1.0 else 2.0), delta, 2.0)


func film(w: World, t: float, _delta: float) -> void:
	var c := w.boss_view.point()
	var eye: Vector3 = curve([[0.0, c + Vector3(-8.0, 1.7, 21.0)], [3.0, c + Vector3(-9.0, 1.8, 23.0)],
		[7.0, c + Vector3(-10.0, 2.0, 26.0)], [length, c + Vector3(-11.0, 2.2, 27.0)]], t)
	var look: Vector3 = curve([[0.0, c + Vector3(0.0, 3.5, 0.0)], [3.0, c + Vector3(0.0, 5.0, 0.0)],
		[7.0, c + Vector3(0.0, 8.5, 0.0)], [length, c + Vector3(0.0, 8.5, 0.0)]], t)
	aim(eye, look, curve([[0.0, 52.0], [3.0, 55.0], [7.0, 58.0], [length, 58.0]], t))
	sway(t, 0.004)
