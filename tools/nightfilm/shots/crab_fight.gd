extends "res://tools/nightfilm/base.gd"
## A piece of the fight with it: blows that move the ground, the party answering.


func _init() -> void:
	preroll = 6.0
	length = 6.0
	weather = "storm"


func begin(w: World) -> void:
	var c := w.boss_fight.point()
	var fight := w.boss_fight
	if fight.stage == "idle":
		fight.activate({"kind": "none", "id": 0})
	var from := w.enemies.pos[fight.slot] if fight.stage == "fight" else c
	place(w, NAVIJ, Vector2(from.x - 3.0, from.z - 12.0))
	place(w, HEX, Vector2(from.x + 5.0, from.z - 11.0))
	place(w, RUDA, Vector2(from.x - 9.0, from.z - 8.0))
	place(w, SPARE, Vector2(from.x + 9.0, from.z - 13.0))


func direct(w: World, t: float) -> void:
	spare(w, 1.0)
	var fight := w.boss_fight
	if fight.stage != "fight" or not w.enemy_attacks.carriers.has(fight.slot):
		return
	# Nothing falls before the film does; then it starts at once.
	if t < 0.0:
		w.enemy_attacks.carriers[fight.slot].wait = 1000.0
	elif once("go", t, 0.0):
		w.enemy_attacks.carriers[fight.slot].wait = 0.3


func input(p: Player, t: float, delta: float) -> Array:
	var foe := prey(p)
	if p.character == "mage":
		if foe == Vector3.INF:
			return frame(p)
		var up := t > -0.9 and t < -0.5
		var buttons := NetConst.BTN_JUMP_HELD if up else 0
		if up and t < -0.85:
			buttons |= NetConst.BTN_JUMP
		var see := turn(p, foe, delta)
		return frame(p, Vector2.ZERO, see.x, see.y, buttons, [ability("artery")] if t > 0.3 else [])
	return fight(p, t + 1.0, delta) if t > -1.0 else frame(p)


func film(w: World, t: float, _delta: float) -> void:
	var at: Variant = w.boss_view.boss_position()
	var c: Vector3 = at if at != null else w.boss_view.point()
	var u := along(t)
	var eye := c + Vector3(-12.0, 2.0, -17.0).lerp(Vector3(-5.0, 3.5, -18.0), u)
	eye.y = maxf(eye.y, w.level.height_at(eye.x, eye.z) + 1.5)
	aim(ease_to("eye", eye, _delta, 4.0), ease_to("look", c + Vector3.UP * 3.0, _delta, 4.0), 56.0)
	sway(t, 0.006)
