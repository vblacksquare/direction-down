extends "res://tools/nightfilm/base.gd"
## The sea of blood opens under a horde, and one fire lights all of it.

const HOME := Vector2(34.0, -18.0)
const CAST := 0.3
const LIGHT := 3.4


func _init() -> void:
	preroll = 2.5
	length = 8.0
	weather = "clear"


func begin(w: World) -> void:
	away(w, [SPARE, NAVIJ, HEX])
	place(w, RUDA, HOME)
	crowd(w, {"spider": 60, "golem": 6}, HOME, 7.0, 17.0)


func input(p: Player, t: float, _delta: float) -> Array:
	if p.player_name != RUDA:
		return frame(p)
	var up := t > -2.0 and t < -1.05
	var buttons := NetConst.BTN_JUMP_HELD if up else 0
	if up and t < -1.95:
		buttons |= NetConst.BTN_JUMP
	var pressed: Array = []
	if t > CAST and t < CAST + 0.1:
		pressed.append(ability("blood_sea"))
	if (t > LIGHT and t < LIGHT + 0.1) or (t > LIGHT + 3.0 and t < LIGHT + 3.1):
		pressed.append(ability("ignition"))
	return frame(p, Vector2.ZERO, yaw_of(Vector2(0.0, 1.0)), -0.35, buttons, pressed)


func film(w: World, t: float, _delta: float) -> void:
	var her := drawn(w, RUDA)
	var a: float = curve([[0.0, 1.25], [length, 2.05]], t)
	var r: float = curve([[0.0, 7.0], [2.0, 13.0], [LIGHT, 15.0], [length, 19.0]], t)
	var h: float = curve([[0.0, -0.8], [2.0, 2.0], [LIGHT, 3.2], [length, 5.0]], t)
	aim(her + Vector3(cos(a) * r, h, sin(a) * r), her + Vector3.UP * float(curve([[0.0, 0.8], [LIGHT, -1.2], [length, -2.0]], t)), 60.0)
	sway(t, 0.003)


func speed(t: float) -> float:
	return curve([[0.0, 1.0], [LIGHT - 0.3, 1.0], [LIGHT + 0.1, 0.55], [LIGHT + 1.0, 0.7], [LIGHT + 2.0, 1.0]], t)
