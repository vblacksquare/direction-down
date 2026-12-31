extends Control
## Toll's debt on the screen: ten tombstones at the bottom in the middle, one for each tenth of his full health that he is
## owed, with the number after them. They empty as he is healed and as the debt burns down. The debt has no chip among
## the effects: these are its sign.

const Toll := preload("toll.gd")

const SIZE := Vector2(215.0, 24.0)
## From the bottom of the screen to the top of the row, above the words that come up there.
const RISE := 100.0
const STONES := 10
const ROW := 175.0
const BONE := Color(0.86, 0.82, 0.70)
const DARK := Color(0.12, 0.13, 0.14, 0.92)
const CROSS := Color(0.16, 0.42, 0.45)

var _owed := 0
var _full := 100.0


## Client, "hud.update": the part is added when there is first a debt to show.
static func update(ctx: Dictionary) -> void:
	var p: Player = ctx.player
	var hud: Hud = (ctx.world as World).hud
	if hud == null:
		return
	_hide_chip(hud, p)
	var owed := Toll.owed_to(p) if p.alive else 0
	var there: bool = hud.part_names().has("toll_debt")
	if not there and owed <= 0:
		return
	if not there:
		var bar: Control = new()
		hud.add("toll_debt", bar)
		bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		bar.offset_left = -SIZE.x * 0.5 + 6.0
		bar.offset_right = bar.offset_left + SIZE.x
		bar.offset_top = -RISE
		bar.offset_bottom = SIZE.y - RISE
	(hud.part("toll_debt").control as Control).call("show_debt", owed, float(p.stats["max_health"]))


## The effects are shown anew every frame just before this; the debt is taken out of what they show.
static func _hide_chip(hud: Hud, p: Player) -> void:
	var e := Effects.index_of("toll_debt")
	if p.effects.has(e):
		var others := p.effects.duplicate()
		others.erase(e)
		hud.part("effects").control.call("update", others)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_debt(owed: int, full: float) -> void:
	visible = owed > 0
	if owed != _owed or full != _full:
		_owed = owed
		_full = maxf(full, 1.0)
		queue_redraw()


func _draw() -> void:
	var filled := clampf(_owed / _full, 0.0, 1.0) * STONES
	var step := ROW / STONES
	var wide := step - 5.0
	for i in STONES:
		var x := i * step + 2.0
		var part := clampf(filled - i, 0.0, 1.0)
		_stone(x, wide, 2.0, UiStyle.ink)
		_stone(x, wide, 0.0, DARK)
		if part >= 1.0:
			_stone(x, wide, 0.0, BONE)
			draw_line(Vector2(x + wide * 0.5, 7.0), Vector2(x + wide * 0.5, 17.0), CROSS, 2.0)
			draw_line(Vector2(x + wide * 0.2, 10.0), Vector2(x + wide * 0.8, 10.0), CROSS, 2.0)
		elif part > 0.0:
			# A stone rises out of the ground as its tenth is run up.
			var tall := (12.0 + wide * 0.5) * part
			draw_rect(Rect2(x, 21.0 - tall, wide, tall), BONE)
	var font := HudStyle.display()
	var at := Vector2(ROW + 8.0, 18.0)
	draw_string_outline(font, at, str(_owed), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, UiStyle.ink)
	draw_string(font, at, str(_owed), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BONE)


func _stone(x: float, wide: float, grow: float, color: Color) -> void:
	draw_circle(Vector2(x + wide * 0.5, 9.0), wide * 0.5 + grow, color)
	draw_rect(Rect2(x - grow, 9.0, wide + grow * 2.0, 12.0 + grow), color)
