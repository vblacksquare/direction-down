extends TrailerShot
## The way off: the ship's gun opens over the zone, they run in, they are gone, and the planet burns.

const BASE := Vector2(-120.0, -180.0)


func _init() -> void:
	preroll = 1.5
	length = 17.0


func begin(w: World) -> void:
	for i in 4:
		place(w, ["VOLT", "KORA", "ASH", "MIRA"][i], BASE + Vector2(23.0 + absf(i - 1.5) * 1.6, 12.0 + (i - 1.5) * 2.6))
	crowd(w, {"spider": 260, "golem": 10}, BASE + Vector2(30.0, 15.0), 9.0, 42.0, 0.45, 2.6)
	w.boss_fight.stage = "dead"  # the zone opens where the boss was called
	w.evacuation.start(w.boss_view.point() if w.boss_view else on_ground(w, BASE), {"charge": 1.5, "time": 5.0, "poison_time": 1.0, "burn": 24.0})


func direct(w: World, t: float) -> void:
	if w.evacuation.stage == "open" and t > 0.8:
		var p := who(w, "ASH")
		w.evacuation.try_leave(p)


func speed(t: float) -> float:
	return curve([[0.0, 1.0], [8.0, 1.0], [8.6, 0.55], [length, 0.55]], t)


func input(p: Player, t: float, delta: float) -> Array:
	var to := BASE + Vector2([1.5, -1.5][p.peer_id % 2], [2.0, -2.0, 0.0][p.peer_id % 3])
	var here := Vector2(p.position.x, p.position.z)
	if here.distance_to(to) > 2.0:
		return run_to(p, to, delta)
	var out := fight(p, t, delta)
	return out


func film(w: World, t: float, delta: float) -> void:
	var mid := on_ground(w, BASE)
	if int(t * 60.0) % 60 == 0:
		print("[evac] %.0f %s" % [t, w.evacuation_view.state.stage])
	if t < 3.0:
		var p := ease_to("ash", who(w, "ASH").render_cur, delta, 7.0)
		aim(p + Vector3(-4.5, 1.2, -5.0), p + Vector3(1.0, 1.2, 1.0), 62.0)
	elif t < 6.0:
		var k := (t - 3.0) / 3.0
		aim(mid + Vector3(14.0, lerpf(1.0, 2.0, k), lerpf(8.0, 4.0, k)), mid + Vector3(0.0, lerpf(3.0, 14.0, k), 0.0), 66.0)
	else:
		var k := (t - 6.0) / (length - 6.0)
		aim(mid + Vector3(lerpf(46.0, 62.0, k), lerpf(9.0, 24.0, k), lerpf(-13.0, -20.0, k)), mid + Vector3(0.0, 9.0, 0.0), 62.0)
	sway(t, 0.005)
