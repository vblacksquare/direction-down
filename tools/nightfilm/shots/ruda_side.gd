extends "res://tools/nightfilm/base.gd"
## Ruda in flight, her hands folded behind her back, seen from the side.

const FROM := Vector2(-22.0, -6.0)
const WAY := Vector2(0.97, 0.24)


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
	var up := t > -2.6 and t < -2.2
	var buttons := NetConst.BTN_JUMP_HELD if up else 0
	if up and t < -2.55:
		buttons |= NetConst.BTN_JUMP
	return frame(p, Vector2(0.0, -0.8) if t > -1.8 else Vector2.ZERO, yaw_of(WAY), 0.0, buttons)


func film(w: World, t: float, delta: float) -> void:
	var her := drawn(w, RUDA)
	var side := Vector3(-WAY.y, 0.0, WAY.x)
	var ahead := Vector3(WAY.x, 0.0, WAY.y)
	var follow := ease_to("her", her, delta, 7.0) if t > -1.0 else her
	var eye: Vector3 = follow + side * float(curve([[0.0, 4.2], [length, 3.3]], t)) \
		+ ahead * float(curve([[0.0, 1.4], [length, -0.4]], t)) + Vector3.UP * 0.45
	aim(eye, follow + Vector3.UP * 1.0 + ahead * 0.3, 44.0)
	sway(t, 0.003)
