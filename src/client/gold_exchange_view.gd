class_name GoldExchangeView
extends Label
## The HUD's line aboard the ship: the gold left from the planet and the experience it became, which counts up. With no
## flight it waits for the next level to be there.

## Seconds the number counts up, stays and fades.
const COUNTS := 1.5
const STAYS := 6.0
const FADES := 0.8

var _gold := 0
var _xp := 0
## Seconds it has been on screen, -1 with nothing to say.
var _time := -1.0


func _init() -> void:
	add_theme_font_override("font", HudStyle.display())
	add_theme_font_size_override("font_size", 34)
	add_theme_color_override("font_color", UiStyle.gold)
	HudStyle.shadow(self)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_exchange(gold: int, xp: int) -> void:
	_gold = gold
	_xp = xp
	_time = 0.0
	_write(0)


func update(loading: bool, delta: float) -> void:
	if _time < 0.0:
		return
	if loading:
		# Seen from the beginning once the screen is there again.
		_time = 0.0
		visible = false
		return
	_time += delta
	visible = true
	_write(roundi(_xp * minf(_time / COUNTS, 1.0)))
	modulate.a = clampf((STAYS - _time) / FADES, 0.0, 1.0)
	if _time >= STAYS:
		_time = -1.0
		visible = false


func _write(shown: int) -> void:
	text = (tr("HUD_GOLD_TO_XP") % [_gold, shown]).to_upper()
