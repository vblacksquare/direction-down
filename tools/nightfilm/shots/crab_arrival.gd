extends "res://tools/nightfilm/base.gd"
## The second boss comes out of the ground in the storm (its arrival used to freeze the game).

const CALL := 0.2


func _init() -> void:
	preroll = 3.0
	length = 9.0
	weather = "storm"


var _called := false


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	w.director.enabled = false
	place(w, NAVIJ, Vector2(c.x - 2.0, c.z - 9.0))
	place(w, HEX, Vector2(c.x + 4.0, c.z - 8.0))
	place(w, RUDA, Vector2(c.x - 9.0, c.z - 7.0))
	place(w, SPARE, Vector2(c.x + 7.0, c.z - 10.0))


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	if t >= CALL and not _called:
		_called = true
		w.boss_fight.activate({"kind": "none", "id": 0})
	var fight := w.boss_fight
	if fight.stage == "fight" and w.enemy_attacks.carriers.has(fight.slot):
		w.enemy_attacks.carriers[fight.slot].wait = 1000.0


func input(p: Player, t: float, delta: float) -> Array:
	var c := p.world.boss_view.point() if not p.world.is_server else p.world.boss_fight.point()
	return watch(p, c + Vector3.UP * (1.0 if t < 1.5 else 5.0), delta, 2.0)


func film(w: World, t: float, _delta: float) -> void:
	var c := w.boss_view.point()
	var eye: Vector3 = curve([[0.0, c + Vector3(-6.0, 1.2, -15.0)], [3.0, c + Vector3(-6.0, 1.3, -16.0)],
		[length, c + Vector3(-5.0, 2.0, -20.0)]], t)
	var look: Vector3 = curve([[0.0, c + Vector3(0.0, 2.0, 0.0)], [3.0, c + Vector3(0.0, 4.0, 0.0)],
		[6.0, c + Vector3(0.0, 6.0, 0.0)], [length, c + Vector3(0.0, 6.0, 0.0)]], t)
	aim(eye, look, curve([[0.0, 52.0], [3.0, 56.0], [length, 60.0]], t))
	sway(t, 0.004)
