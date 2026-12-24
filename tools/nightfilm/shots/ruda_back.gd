extends "res://tools/nightfilm/base.gd"
## The same flight from behind: the cloak, the folded hands, the land opening under her.

const FROM := Vector2(-30.0, 18.0)
const WAY := Vector2(0.94, 0.34)


func _init() -> void:
	preroll = 4.0
	length = 4.5
	weather = "clear"


func begin(w: World) -> void:
	away(w, [SPARE, NAVIJ, HEX])
	place(w, RUDA, FROM)


func input(p: Player, t: float, _delta: float) -> Array:
	if p.player_name != RUDA:
		return frame(p)
	var up := t > -2.8 and t < -1.95
	var buttons := NetConst.BTN_JUMP_HELD if up or (t > 1.6 and t < 2.3) else 0
	if up and t < -2.55:
		buttons |= NetConst.BTN_JUMP
	return frame(p, Vector2(0.0, -0.8) if t > -1.8 else Vector2.ZERO, yaw_of(WAY), 0.0, buttons)


func film(w: World, t: float, delta: float) -> void:
	var her := drawn(w, RUDA)
	var ahead := Vector3(WAY.x, 0.0, WAY.y)
	var side := Vector3(-WAY.y, 0.0, WAY.x)
	var follow := ease_to("her", her, delta, 7.0) if t > -1.0 else her
	var eye: Vector3 = follow - ahead * float(curve([[0.0, 2.1], [length, 3.4]], t)) + side * 1.0 \
		+ Vector3.UP * float(curve([[0.0, 0.6], [length, 1.0]], t))
	aim(eye, follow + ahead * 4.0 + Vector3.UP * 1.3, 54.0)
	sway(t, 0.003)
