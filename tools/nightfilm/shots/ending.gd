extends "res://tools/nightfilm/base.gd"
## The way home, as the game plays it: the party votes to go back, sits in the ship and watches the planet go out.


func _init() -> void:
	preroll = 5.0
	length = 26.0
	run_time = 1480.0
	played = true
	weather = "clear"


func begin(w: World) -> void:
	w.director.enabled = false
	var c := w.boss_fight.point()
	w.evacuation.start(c, {"charge": 0.2, "time": 90.0})
	place(w, NAVIJ, Vector2(c.x, c.z + 6.0))
	place(w, HEX, Vector2(c.x - 3.0, c.z + 2.0))
	place(w, RUDA, Vector2(c.x + 3.5, c.z + 1.5))
	place(w, SPARE, Vector2(c.x - 0.5, c.z - 2.5))


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	# HEX asks to leave, then everybody gives the vote to go home.
	if once("wish", t, 0.1):
		w.evacuation.try_leave(who(w, HEX))
	if once("votes", t, 0.8):
		for p: Player in w.players.values():
			w.evacuation.try_leave(p)


func input(p: Player, _t: float, _delta: float) -> Array:
	return frame(p, Vector2.ZERO, p.yaw, -0.05)
