extends TrailerShot
## The Walker at work on the plain: guns, a rail through a column, the mortar, and the stomp with the rotary guns.

const HOME := Vector2(-20.0, 0.0)


func _init() -> void:
	preroll = 1.5
	length = 11.0


func begin(w: World) -> void:
	place(w, "KORA", HOME)
	place(w, "ASH", Vector2(20.0, 40.0))
	place(w, "VOLT", Vector2(24.0, 44.0))
	place(w, "MIRA", Vector2(24.0, 36.0))
	crowd(w, {"spider": 130, "golem": 10}, HOME, 18.0, 60.0, PI * 0.93, 1.2)


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != "KORA" or t < -0.6:
		return frame(p)
	var foe := prey(p)
	if foe == Vector3.INF:
		return frame(p)
	var see := turn(p, foe, delta, 7.0)
	var pressed: Array = []
	if t < 2.4:
		pressed.append(ability("twin_guns"))
	elif t < 5.0:
		if fmod(t - 2.4, 1.3) < 0.1:
			pressed.append_array([turret("rail"), ability("twin_guns")])
	elif t < 7.0:
		see = turn(p, ahead(p, 20.0), delta, 7.0)
		if fmod(t - 5.0, 0.7) < 0.1:
			pressed.append_array([turret("mortar"), ability("twin_guns")])
	else:
		if t < 7.1:
			pressed.append_array([ability("stomp"), turret("rotary")])
		pressed.append(ability("twin_guns"))
	return frame(p, Vector2(-0.5 if t < 5.0 else 0.0, 0.0), see.x, see.y, 0, pressed)


func ahead(p: Player, far: float) -> Vector3:
	return on_ground(p.world, HOME + Vector2.from_angle(PI * 0.93) * far, 0.3)


func film(w: World, t: float, delta: float) -> void:
	var p := who(w, "KORA")
	var way := Vector3(cos(PI * 0.93), 0.0, sin(PI * 0.93))
	var side := way.cross(Vector3.UP)
	var at := ease_to("at", p.render_cur, delta, 6.0)
	if t < 2.4:
		aim(at - way * 2.6 - side * 3.4 + Vector3.UP * lerpf(0.6, 1.5, t / 2.4), at + way * 6.0 + Vector3.UP * 0.9, 62.0)
	elif t < 5.0:
		aim(at - way * 4.5 + side * 2.2 + Vector3.UP * 2.0, at + way * 14.0 + Vector3.UP * 0.6, 62.0)
	elif t < 7.0:
		aim(at - way * 5.0 - side * 6.0 + Vector3.UP * 5.0, at + way * 14.0 + Vector3.UP * 0.5, 62.0)
	else:
		var a := (t - 7.0) * 0.5
		aim(at + (way * cos(a) + side * sin(a)) * -7.0 + Vector3.UP * 2.6, at + Vector3.UP * 1.0, 62.0)
	sway(t)
