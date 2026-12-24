extends "res://tools/nightfilm/base.gd"
## A piece of the fight with the Guardian: its hammer and its gaze, the party around its feet and Ruda over them.

const BLOWS := [[0.3, "guardian_hammer"], [3.4, "guardian_lash"], [6.0, "guardian_gaze"]]


func _init() -> void:
	preroll = 10.0
	length = 9.0
	weather = "clear"
	run_time = 40.0


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	w.director.enabled = false
	# The film wants them where the lens finds them: no blow of this fight throws a hero out of the frame.
	Dials.set_value("knockback", 0.0, "film")
	w.boss_fight.activate({"kind": "none", "id": 0}, "guardian")
	place(w, NAVIJ, Vector2(c.x - 10.4, c.z + 11.2))
	place(w, HEX, Vector2(c.x + 4.0, c.z + 9.0))
	place(w, RUDA, Vector2(c.x + 7.0, c.z + 11.0))
	place(w, SPARE, Vector2(c.x - 9.0, c.z + 8.0))


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	var fight := w.boss_fight
	if fight.stage != "fight" or not w.enemy_attacks.carriers.has(fight.slot):
		return
	w.enemy_attacks.carriers[fight.slot].wait = 1000.0
	for blow: Array in BLOWS:
		if once(blow[1], t, blow[0]):
			w.enemy_attacks.cast(Content.enemy_attacks[blow[1]], fight.slot, w.enemies.pos[fight.slot])


func input(p: Player, t: float, delta: float) -> Array:
	var foe := prey(p)
	if p.character == "mage":
		if foe == Vector3.INF:
			return frame(p)
		var up := t > -2.0 and t < -1.4
		var buttons := NetConst.BTN_JUMP_HELD if up else 0
		if up and t < -1.9:
			buttons |= NetConst.BTN_JUMP
		var see := turn(p, foe + Vector3.UP * 3.0, delta)
		return frame(p, Vector2.ZERO, see.x, see.y, buttons, [ability("artery")] if t > 0.5 else [])
	if p.player_name == NAVIJ and foe != Vector3.INF:
		# The one the film looks past: he holds his ground in front of the lens and throws.
		var aim_at := turn(p, foe + Vector3.UP * 3.0, delta)
		var thrown: Array = [ability("spear_throw")] if t > -0.5 and fmod(t + 1.0, 2.2) < 0.6 else []
		var reload := NetConst.BTN_RELOAD if fmod(t + 1.0, 2.2) > 1.2 and fmod(t + 1.0, 2.2) < 1.25 else 0
		return frame(p, Vector2.ZERO, aim_at.x, aim_at.y, reload, thrown)
	return fight(p, t + 1.0, delta)


func film(w: World, t: float, delta: float) -> void:
	var at: Variant = w.boss_view.boss_position()
	var c: Vector3 = at if at != null else w.boss_view.point()
	var home := w.boss_view.point()
	# Under it: the camera stands by the square, low, and only its eyes follow the Guardian.
	var eye := home + Vector3(-11.0, 1.9, 21.0).lerp(Vector3(-9.5, 2.2, 18.5), along(t))
	eye.y = maxf(w.level.height_at(eye.x, eye.z) + 1.5, eye.y)
	aim(eye, ease_to("look", c.lerp(home, 0.25) + Vector3.UP * 4.0, delta, 2.5), 62.0)
	sway(t, 0.007)
