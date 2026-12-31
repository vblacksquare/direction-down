class_name ChoiceCard
extends Button
## One of several choices as a card: its sign and name in its colour, a line under them, and a glow on the chosen one.
## Used by the lobby for the difficulties and by ModePicker for its tabs. A Button, so mouse, keyboard and
## gamepad press it as any other; what is chosen is told to it (`chosen`), not kept by it.

## The signs drawn here; any other name is an icon of the mod that brought the card.
const SIGNS: PackedStringArray = ["wave", "diamond", "chevrons", "skull", "note", "seal", "hourglass",
	"torn"]
const PAD := Vector2(14, 8)
const SIGN_SIZE := 30.0

var color := UiStyle.spirit
var chosen := false:
	set(value):
		if value != chosen:
			chosen = value
			_restyle()

var _title: Label
var _line: Label
var _box: HBoxContainer
var _sign: Control
var _symbol := ""
var _icon: Texture2D
var _pad := PAD.y
## The order one does not come back from (DifficultyDef.grave), and the word stamped across a card.
var _grave := false
var _stamp := ""


## `line` may be empty; `symbol` empty for a card without a sign. `centred`: the name alone, in the middle (a tab).
static func make(title: String, line: String, p_color: Color, symbol: String = "", mod_id: String = "",
		centred: bool = false) -> ChoiceCard:
	var card := ChoiceCard.new()
	card.color = p_color
	card._build(title, line, symbol, mod_id, centred)
	return card


## A card as an order in a list of them: low, the line small under the name. `stamp`: a word stamped across it, ""
## for none; `grave`: a black card with a mourning band, the order one does not come back from.
func order(stamp: String, grave: bool) -> void:
	_stamp = stamp.to_upper()
	_grave = grave
	_pad = 3.0
	_title.add_theme_font_size_override("font_size", 16)
	if _line:
		_line.add_theme_font_size_override("font_size", 11)
	_box.add_theme_constant_override("separation", 8)
	_box.offset_left = 11.0
	_box.offset_right = -6.0
	_box.offset_top = _pad
	_box.offset_bottom = -_pad
	if _sign:
		_sign.custom_minimum_size = Vector2(22, 26)
	_fit()


## The name and the line under it, as written on the card.
func words() -> PackedStringArray:
	return PackedStringArray([_title.text, _line.text if _line else ""])


func _build(title: String, line: String, symbol: String, mod_id: String, centred: bool) -> void:
	# The card draws itself: no boxes of the theme.
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_box = HBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.offset_left = PAD.x
	_box.offset_right = -PAD.x
	_box.offset_top = PAD.y
	_box.offset_bottom = -PAD.y
	_symbol = symbol
	if symbol != "":
		if symbol not in SIGNS:
			_icon = HudStyle.icon(mod_id, symbol)
		_sign = Control.new()
		_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sign.custom_minimum_size = Vector2(SIGN_SIZE, SIGN_SIZE)
		_sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_sign.draw.connect(_draw_sign)
		_box.add_child(_sign)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	_box.add_child(column)
	_title = HudStyle.caption(20)
	_title.text = title.to_upper()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if centred:
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	if line != "":
		_line = HudStyle.label(13, 400, UiStyle.text_dim)
		_line.text = line
		_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(_line)
	# A button does not grow with what is in it: the card asks for the height its words need at its width.
	_box.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_restyle()


func _fit() -> void:
	var tall := _box.get_combined_minimum_size().y + _pad * 2.0
	if not is_equal_approx(custom_minimum_size.y, tall):
		custom_minimum_size.y = tall


func _restyle() -> void:
	if _title == null:
		return
	_title.add_theme_color_override("font_color", UiStyle.bone if chosen else color.lerp(UiStyle.bone, 0.25))
	if _line:
		_line.add_theme_color_override("font_color", UiStyle.text if chosen else UiStyle.text_dim)
	queue_redraw()


func _notification(what: int) -> void:
	# A guest's cards: only the host's choice stays bright.
	if what == NOTIFICATION_DRAW and _box:
		_box.modulate.a = 0.55 if disabled and not chosen else 1.0


func _draw() -> void:
	var item := get_canvas_item()
	var all := Rect2(Vector2.ZERO, size)
	var lit := not disabled and (is_hovered() or has_focus())
	var fill := UiStyle.raised
	if chosen:
		# The glow round the chosen one, then its own tinted slab.
		for i in [4.0, 2.0]:
			Ink.paint_slab(item, all.grow(i), Color(color, 0.14), Vector2.ZERO, 2.5, 41)
		fill = UiStyle.raised.lerp(color, 0.24)
	elif lit:
		fill = UiStyle.raised.lightened(0.08)
	if _grave:
		fill = Color.BLACK.lerp(color, 0.3 if chosen else (0.14 if lit else 0.07))
	Ink.paint_slab(item, all, fill, Vector2.ZERO, 2.0, 41)
	Ink.paint_slab(item, Rect2(0, 2, 5, size.y - 4.0), Color(color, 1.0 if chosen else 0.5), Vector2.ZERO, 1.0, 43)
	if _grave:
		# The mourning band across the far corner, and the red edge under it all.
		draw_line(Vector2(size.x - 30.0, 0.0), Vector2(size.x, 30.0), Color.BLACK, 9.0, true)
		draw_line(Vector2(size.x - 38.0, 0.0), Vector2(size.x, 38.0), Color(color, 0.8), 1.5, true)
		Ink.paint_stroke(item, Rect2(5, size.y - 4.0, size.x - 10.0, 3.0), Color(color, 0.9), 0.0, 1.0, true, 47)
	if _stamp != "":
		_draw_stamp()
	if has_focus():
		Ink.paint_stroke(item, Rect2(6, size.y - 3.0, size.x - 12.0, 5.0), UiStyle.spirit, 0.0, 1.0, true, 45)
	if _sign:
		_sign.queue_redraw()


## A stamp put on by hand: a little askew, in a double frame.
func _draw_stamp() -> void:
	var face := HudStyle.display()
	var text_size := face.get_string_size(_stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var frame := Rect2(-text_size.x * 0.5 - 7.0, -11.0, text_size.x + 14.0, 22.0)
	var tint := Color(color.lightened(0.2), 0.95 if chosen else 0.65)
	draw_set_transform(Vector2(size.x - frame.size.x * 0.5 - 26.0, size.y * 0.5), -0.14)
	draw_rect(frame, tint, false, 2.0)
	draw_rect(frame.grow(-3.0), tint, false, 1.0)
	draw_string(face, Vector2(-text_size.x * 0.5, 5.0), _stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_sign() -> void:
	var at := _sign.size * 0.5
	var r := _sign.custom_minimum_size.x * 0.45
	var tint := color if chosen else Color(color, 0.7)
	if chosen:
		_shape(at, r, Color(color, 0.3), 6.0)
	_shape(at, r, tint, 2.0)


func _shape(at: Vector2, r: float, tint: Color, width: float) -> void:
	match _symbol:
		"wave":
			for row: float in [-0.35, 0.35]:
				var line := PackedVector2Array()
				for i in 17:
					var x := -1.0 + i / 8.0
					line.append(at + Vector2(x * r, row * r + sin(x * PI * 1.5) * r * 0.22))
				_sign.draw_polyline(line, tint, width, true)
		"diamond":
			_sign.draw_polyline(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
				at + Vector2(-r, 0), at + Vector2(0, -r)]), tint, width, true)
			_sign.draw_circle(at, r * 0.18, tint)
		"chevrons":
			for up: float in [-0.55, 0.2]:
				_sign.draw_polyline(PackedVector2Array([at + Vector2(-r * 0.85, (up + 0.6) * r), at + Vector2(0, (up - 0.25) * r),
					at + Vector2(r * 0.85, (up + 0.6) * r)]), tint, width + 0.5, true)
		"note":
			# A folded slip.
			_outline(at, r, [Vector2(-1.0, -0.65), Vector2(1.0, -0.65), Vector2(1.0, 0.65), Vector2(-1.0, 0.65)], tint, width)
			_line_to(at, r, [Vector2(-1.0, -0.65), Vector2(0.0, 0.12), Vector2(1.0, -0.65)], tint, width)
		"seal":
			# A sheet with writing and a wax seal.
			_outline(at, r, [Vector2(-0.75, -1.0), Vector2(0.75, -1.0), Vector2(0.75, 1.0), Vector2(-0.75, 1.0)], tint, width)
			for row: float in [-0.55, -0.15]:
				_line_to(at, r, [Vector2(-0.4, row), Vector2(0.4, row)], tint, width)
			_sign.draw_circle(at + Vector2(0.25, 0.45) * r, r * 0.27, tint)
		"hourglass":
			_outline(at, r, [Vector2(-0.7, -1.0), Vector2(0.7, -1.0), Vector2(-0.7, 1.0), Vector2(0.7, 1.0)], tint, width)
			_sign.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.45, 0.85) * r, at + Vector2(0.45, 0.85) * r,
				at + Vector2(0.0, 0.3) * r]), tint)
		"torn":
			# A sheet torn across: its two halves apart.
			_line_to(at, r, [Vector2(-0.75, -0.15), Vector2(-0.75, -1.0), Vector2(0.75, -1.0), Vector2(0.75, -0.45),
				Vector2(0.25, -0.15), Vector2(-0.2, -0.4), Vector2(-0.75, -0.15)], tint, width)
			_line_to(at, r, [Vector2(-0.75, 0.3), Vector2(-0.2, 0.05), Vector2(0.25, 0.3), Vector2(0.75, 0.0),
				Vector2(0.75, 1.0), Vector2(-0.75, 1.0), Vector2(-0.75, 0.3)], tint, width)
		"skull":
			_sign.draw_arc(at + Vector2(0, -r * 0.12), r * 0.82, 0.0, TAU, 32, tint, width, true)
			_sign.draw_rect(Rect2(at + Vector2(-r * 0.4, r * 0.5), Vector2(r * 0.8, r * 0.45)), tint, false, width)
			for side: float in [-1.0, 1.0]:
				_sign.draw_circle(at + Vector2(side * r * 0.34, -r * 0.12), r * 0.2, tint)
		_:
			if _icon:
				_sign.draw_texture_rect(_icon, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false,
					Color.WHITE if HudStyle.is_picture(_icon) else tint)
			else:
				_sign.draw_arc(at, r * 0.7, 0.0, TAU, 32, tint, width, true)


## A line through `points`, each in units of `r` from `at`.
func _line_to(at: Vector2, r: float, points: Array, tint: Color, width: float) -> void:
	var line := PackedVector2Array()
	for point: Vector2 in points:
		line.append(at + point * r)
	_sign.draw_polyline(line, tint, width, true)


## The same, closed.
func _outline(at: Vector2, r: float, points: Array, tint: Color, width: float) -> void:
	_line_to(at, r, points + [points[0]], tint, width)
