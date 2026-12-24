extends "res://tools/nightfilm/base.gd"
## Her beam of blood from the air into a crowd.

const HOME := Vector2(-24.0, -20.0)
const WAY := Vector2(0.98, -0.2)


func _init() -> void:
	preroll = 3.0
	length = 4.5
	weather = "clear"


func begin(w: World) -> void:
	away(w, [SPARE, NAVIJ, HEX])
	place(w, RUDA, HOME)
	crowd(w, {"spider": 22, "golem": 5}, HOME, 14.0, 22.0, WAY.angle(), 0.55)


func input(p: Player, t: float, delta: float) -> Array:
	if p.player_name != RUDA:
		return frame(p)
	var up := t > -2.4 and t < -2.0
	var buttons := NetConst.BTN_JUMP_HELD if up else 0
	if up and t < -2.35:
		buttons |= NetConst.BTN_JUMP
	var sweep := WAY.rotated(curve([[0.0, -0.22], [length, 0.2]], t))
	var at := HOME + sweep * 16.0
	var see := turn(p, on_ground(p.world, at, 0.6), delta, 6.0)
	var move := Vector2(0.25, 0.0) if t > 1.0 else Vector2.ZERO
	return frame(p, move, see.x, see.y, buttons, [ability("artery")] if t > 0.5 else [])


func film(w: World, t: float, delta: float) -> void:
	var her := drawn(w, RUDA)
	var ahead := Vector3(WAY.x, 0.0, WAY.y)
	var side := Vector3(-WAY.y, 0.0, WAY.x)
	var follow := ease_to("her", her, delta, 6.0) if t > -0.5 else her
	var eye: Vector3 = follow - ahead * float(curve([[0.0, 1.2], [length, 2.4]], t)) \
		+ side * float(curve([[0.0, 4.4], [length, 3.0]], t)) + Vector3.UP * float(curve([[0.0, 0.5], [length, 1.5]], t))
	aim(eye, follow + ahead * 5.0 + Vector3.UP * 0.1, 55.0)
	sway(t, 0.003)
