extends TrailerShot
## The Treant climbs out of the ground, and the four take it on.

const BASE := Vector2(-120.0, -180.0)


func _init() -> void:
	preroll = 1.0
	length = 16.0


func begin(w: World) -> void:
	for i in 4:
		place(w, ["VOLT", "KORA", "ASH", "MIRA"][i], BASE + Vector2(15.0 + absf(i - 1.5), (i - 1.5) * 5.0))
	w.boss_fight.activate({"kind": "none", "id": 0})


func direct(w: World, t: float) -> void:
	if t > 13.0 and w.boss_fight.stage == "fight" and w.enemies.hp[w.boss_fight.slot] > 30.0:
		w.enemies.hp[w.boss_fight.slot] = 20.0


func input(p: Player, t: float, delta: float) -> Array:
	return frame(p, Vector2.ZERO, yaw_of(Vector2(-1.0, 0.0)), 0.1) if t < 4.0 else fight(p, t, delta)


func film(w: World, t: float, delta: float) -> void:
	var mid := on_ground(w, BASE)
	var boss := mid
	for s: int in w.enemy_view.cur:
		if w.enemy_view._defs[w.enemy_view.cur[s][1]].id == "treant":
			boss = w.enemy_view.cur[s][2]
	boss = ease_to("boss", boss, delta, 4.0)
	if t < 5.0:
		aim(mid + Vector3(lerpf(11.0, 13.0, t / 5.0), lerpf(0.8, 1.4, t / 5.0), lerpf(-6.0, -2.0, t / 5.0)), boss + Vector3.UP * lerpf(1.5, 5.0, smoothstep(1.0, 4.0, t)), 64.0)
	elif t < 9.5:
		var a := 1.1 + (t - 5.0) * 0.12
		aim(boss + Vector3(cos(a) * 17.0, 3.2, sin(a) * 17.0), boss + Vector3(3.5, 3.2, 0.0), 60.0)
	else:
		var p := ease_to("ash", who(w, "ASH").render_cur, delta, 5.0)
		var back := (p - boss) * Vector3(1.0, 0.0, 1.0)
		back = back.normalized() if back.length() > 0.5 else Vector3.RIGHT
		aim(p + back * 5.0 + back.cross(Vector3.UP) * 2.2 + Vector3.UP * 1.3, boss + Vector3.UP * 4.0, 62.0)
	sway(t, 0.007)
