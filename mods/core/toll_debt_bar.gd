extends Control
## Toll's debt on the screen: a stroke under his health, as long against it as what he is owed against his full health,
## with the number beside it. It shrinks as he is healed and as the debt burns down.

const Toll := preload("toll.gd")

const HEIGHT := 9.0
const NUMBER := 46.0
const DEBT := Color(0.72, 0.16, 0.12)

var _owed := 0
var _full := 100.0


## Client, "hud.update": the part is added when there is first a debt to show.
static func update(ctx: Dictionary) -> void:
	var p: Player = ctx.player
	var hud: Hud = (ctx.world as World).hud
	if hud == null:
		return
	var owed := Toll.owed_to(p) if p.alive else 0
	var there: bool = hud.part_names().has("toll_debt")
	if not there and owed <= 0:
		return
	if not there:
		hud.add("toll_debt", new(), "health_bar")
	(hud.part("toll_debt").control as Control).call("show_debt", owed, float(p.stats["max_health"]))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, HEIGHT)


func show_debt(owed: int, full: float) -> void:
	visible = owed > 0
	if owed != _owed or full != _full:
		_owed = owed
		_full = maxf(full, 1.0)
		queue_redraw()


func _draw() -> void:
	var item := get_canvas_item()
	var r := Rect2(0.0, 1.0, size.x - NUMBER, HEIGHT - 2.0)
	Ink.paint_stroke(item, r, UiStyle.track)
	Ink.paint_stroke(item, r, DEBT, 0.0, clampf(_owed / _full, 0.0, 1.0))
	var font := HudStyle.display()
	var at := Vector2(size.x - NUMBER + 6.0, HEIGHT)
	draw_string_outline(font, at, str(_owed), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, UiStyle.ink)
	draw_string(font, at, str(_owed), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, DEBT.lightened(0.35))
