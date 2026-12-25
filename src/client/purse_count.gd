class_name PurseCount
extends RefCounted
## One amount of the purse at the top left, gold or a mod's currency: it counts up to what the player has, the number
## jumps, and "+25" stands beside it. Payments that follow each other add up. Money spent is taken at once.

## Seconds to count up to the new amount.
const ROLL := 0.45
## The "+25" stays this long after the last payment, then fades.
const HOLD := 1.8
const FADE := 0.4
## How much larger the number is at the start of a jump.
const JUMP := 0.22
const JUMP_TIME := 0.3

var label: Label
var gain: Label
var _color: Color
## int -> String, the amount as written on the label.
var _format: Callable
var _have := -1
var _shown := 0.0
var _rate := 0.0
var _sum := 0
var _left := 0.0
var _jump := 0.0


## p_label: in a container of its own row; the "+25" is added after it.
func _init(p_label: Label, color: Color, format: Callable) -> void:
	label = p_label
	_color = color
	_format = format
	gain = HudStyle.caption(20, color.lerp(HudStyle.GOLD, 0.5) if color == UiStyle.bone else color)
	gain.name = label.name + "Gain" if label.name != "" else "Gain"
	gain.size_flags_vertical = Control.SIZE_SHRINK_END
	gain.visible = false
	label.add_sibling(gain)
	# A container puts the scale of its children back whenever it sorts them.
	(label.get_parent() as Container).sort_children.connect(_apply_jump)


## Whether a payment is still being shown (the purse does not dim then).
func busy() -> bool:
	return _left > 0.0


## Another player's purse from now on: what differs is no payment.
func forget() -> void:
	_have = -1
	_left = 0.0
	_jump = 0.0


## `amount`: what the player has now; `shown`: whether this purse is on screen at all.
func update(amount: int, delta: float, shown: bool = true) -> void:
	_left = maxf(_left - delta, 0.0)
	_jump = maxf(_jump - delta / JUMP_TIME, 0.0)
	if _have < 0 or amount < _have:
		_shown = amount
	elif amount > _have:
		_sum = (_sum if _left > 0.0 else 0) + amount - _have
		_left = HOLD + FADE
		_jump = 1.0
		_rate = (amount - _shown) / ROLL
	_have = amount
	_shown = move_toward(_shown, amount, _rate * delta)
	label.text = _format.call(int(_shown))
	label.visible = shown
	label.self_modulate = Color.WHITE.lerp(HudStyle.GOLD, _jump) if _color == UiStyle.bone else Color.WHITE
	gain.visible = shown and _left > 0.0
	gain.text = "+%d" % _sum
	gain.modulate.a = clampf(_left / FADE, 0.0, 1.0)
	_apply_jump()


## The number the "+25" says now, 0 when it is not up (for tests).
func gained() -> int:
	return _sum if _left > 0.0 else 0


func _apply_jump() -> void:
	label.pivot_offset = Vector2(0.0, label.size.y * 0.5)
	label.scale = Vector2.ONE * (1.0 + JUMP * _jump)
