class_name MenuTile
extends MarginContainer
## The face of a quiet button of the main menu: an ink picture, the button's own text and one line of what the game
## knows about it. It lies over the button, which keeps its text and its signals for whoever looks for them.

var button: Button
## A line under the name ("9 / 23"), and how much of it is done (0..1, below zero: no bar).
var icon: MenuIcon
var name_label: Label
var fact_label: Label
var _bar: Bar
var _column: BoxContainer
var _words: VBoxContainer


class Bar extends Control:
	var done := -1.0:
		set(value):
			done = value
			visible = value >= 0.0
			queue_redraw()

	func _draw() -> void:
		Ink.paint_stroke(get_canvas_item(), Rect2(Vector2.ZERO, size), UiStyle.track, 0.0, 1.0, false, 4)
		Ink.paint_stroke(get_canvas_item(), Rect2(Vector2.ZERO, size), UiStyle.spirit, 0.0, done, false, 4)


## Puts a face on `b`; the button's own text stays where it is, too small and clear to be seen.
static func dress(b: Button) -> MenuTile:
	var tile := MenuTile.new()
	tile.button = b
	tile.name = "Face"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.unentry(b)
	b.set_meta("tile", tile)
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 1)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(state, Color.TRANSPARENT)
	var seed_of := hash(String(b.name)) % 97
	var lit := InkBox.make(UiStyle.raised.lerp(UiStyle.spirit, 0.26), Vector2.ZERO, Vector2(6, 6), seed_of)
	lit.rough = 1.5
	for state: String in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
		var box := InkBox.make(UiStyle.raised, Vector2.ZERO, Vector2(6, 6), seed_of)
		box.rough = 1.5
		b.add_theme_stylebox_override(state, box if state in ["normal", "disabled"] else lit)
	b.add_theme_stylebox_override("focus", InkBox.line(UiStyle.spirit, Vector2.ZERO))
	b.add_child(tile)
	tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tile._build()
	b.draw.connect(tile._follow)
	return tile


func _build() -> void:
	_column = BoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_column)
	icon = MenuIcon.new(String(button.name))
	_column.add_child(icon)
	_words = VBoxContainer.new()
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.alignment = BoxContainer.ALIGNMENT_CENTER
	_words.add_theme_constant_override("separation", -2)
	_column.add_child(_words)
	name_label = HudStyle.label(16, 800, UiStyle.bone)
	name_label.add_theme_constant_override("shadow_outline_size", 0)
	_words.add_child(name_label)
	fact_label = HudStyle.label(13, 400, UiStyle.text_dim)
	fact_label.add_theme_constant_override("shadow_outline_size", 0)
	_words.add_child(fact_label)
	_bar = Bar.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = Vector2(0, 4)
	_bar.done = -1.0
	_words.add_child(_bar)
	_follow()


## The name is the button's, whoever changed it.
func _follow() -> void:
	if name_label.text != button.text:
		name_label.text = button.text


func tell(text: String, done: float = -1.0) -> void:
	fact_label.text = text
	_bar.done = done


## `upright`: the picture over the name, else beside it. `sizes`: [picture, name, fact, margin].
func shape(upright: bool, sizes: Array) -> void:
	_column.vertical = upright
	_column.add_theme_constant_override("separation", 1 if upright else 8)
	icon.custom_minimum_size = Vector2.ONE * float(sizes[0])
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if upright else Control.SIZE_SHRINK_BEGIN
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_words.size_flags_horizontal = Control.SIZE_FILL if upright else Control.SIZE_EXPAND_FILL
	var align := HORIZONTAL_ALIGNMENT_CENTER if upright else HORIZONTAL_ALIGNMENT_LEFT
	for label: Label in [name_label, fact_label]:
		label.horizontal_alignment = align
	TextScale.set_size(name_label, sizes[1])
	TextScale.set_size(fact_label, sizes[2])
	var margin: int = sizes[3]
	for side: String in ["margin_left", "margin_right"]:
		add_theme_constant_override(side, 6)
	add_theme_constant_override("margin_top", margin)
	add_theme_constant_override("margin_bottom", margin + 3)


## How wide the name wants to be.
func name_width() -> float:
	var font := name_label.get_theme_font("font")
	return font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")).x
