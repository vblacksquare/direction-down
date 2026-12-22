class_name UiTheme
## Look of every menu and panel, in the HUD's style (see Ink): no frames, slabs of ink with torn edges, a heavy
## leaning face for headings and buttons. What the mouse is on turns to bone with ink text; the focus is a
## ghostly stroke under it. Installed into Godot's default theme at start, so all controls get it without
## overrides of their own.

const TEXT := Ink.BONE
const TEXT_DIM := Color(Ink.BONE, 0.6)
## A slab on top of a slab: fields, buttons, cards.
const RAISED := Color("#1c1e25")

static var installed := false


static func install() -> void:
	if installed:
		return
	installed = true
	var t := ThemeDB.get_default_theme()
	t.default_font = HudStyle.font(400)
	t.default_font_size = 17

	for type in ["Label", "LineEdit", "TooltipLabel", "CheckButton", "CheckBox"]:
		t.set_font("font", type, HudStyle.font(400))
	t.set_color("font_color", "Label", TEXT)

	var pad := Vector2(18, 6)
	var lean := Vector2(6, 6)
	var focus := InkBox.line(Ink.SPIRIT, pad)
	for type in ["Button", "OptionButton"]:
		t.set_font("font", type, HudStyle.display())
		t.set_font_size("font_size", type, 22)
		t.set_stylebox("normal", type, InkBox.make(RAISED, pad, lean, 1))
		t.set_stylebox("hover", type, InkBox.make(Ink.BONE, pad, lean, 1))
		t.set_stylebox("pressed", type, InkBox.make(Ink.SPIRIT, pad, lean, 1))
		t.set_stylebox("hover_pressed", type, InkBox.make(Ink.SPIRIT, pad, lean, 1))
		t.set_stylebox("disabled", type, InkBox.make(Color(RAISED, 0.5), pad, lean, 1))
		t.set_stylebox("focus", type, focus)
		_font_colors(t, type, TEXT, Ink.INK)
		t.set_color("font_disabled_color", type, Color(TEXT, 0.3))

	# Toggles: no box of their own, a drawn switch.
	for type in ["CheckButton", "CheckBox"]:
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(s, type, StyleBoxEmpty.new())
		t.set_stylebox("focus", type, InkBox.line(Ink.SPIRIT, Vector2.ZERO))
		_font_colors(t, type, TEXT, TEXT)
	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	t.set_icon("checked", "CheckBox", _square(true))
	t.set_icon("unchecked", "CheckBox", _square(false))

	# Text fields.
	t.set_stylebox("normal", "LineEdit", InkBox.make(RAISED, Vector2(12, 6), Vector2.ZERO, 2))
	t.set_stylebox("focus", "LineEdit", InkBox.line(Ink.SPIRIT, Vector2(12, 6)))
	t.set_stylebox("read_only", "LineEdit", InkBox.make(Color(RAISED, 0.5), Vector2(12, 6), Vector2.ZERO, 2))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	t.set_color("caret_color", "LineEdit", Ink.SPIRIT)
	t.set_color("selection_color", "LineEdit", Color(Ink.SPIRIT, 0.3))

	# Sliders: a stroke, bone where it is filled.
	t.set_stylebox("slider", "HSlider", InkBox.make(HudStyle.TRACK, Vector2(0, 4), Vector2.ZERO, 3))
	t.set_stylebox("grabber_area", "HSlider", InkBox.make(Ink.BONE, Vector2(0, 4), Vector2.ZERO, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", InkBox.make(Ink.BONE, Vector2(0, 4), Vector2.ZERO, 3))
	t.set_icon("grabber", "HSlider", _grabber(Ink.BONE))
	t.set_icon("grabber_highlight", "HSlider", _grabber(Ink.SPIRIT))

	t.set_stylebox("scroll", "VScrollBar", InkBox.make(Color(TEXT, 0.08), Vector2(3, 0)))
	t.set_stylebox("grabber", "VScrollBar", InkBox.make(Color(TEXT, 0.45), Vector2(3, 0)))
	t.set_stylebox("grabber_highlight", "VScrollBar", InkBox.make(TEXT, Vector2(3, 0)))
	t.set_stylebox("grabber_pressed", "VScrollBar", InkBox.make(TEXT, Vector2(3, 0)))

	# Panels and tooltips.
	t.set_stylebox("panel", "PanelContainer", InkBox.make(Ink.INK, Vector2(28, 20), Vector2(14, 0), 4))
	t.set_stylebox("panel", "TooltipPanel", InkBox.make(Ink.INK, Vector2(14, 8), Vector2(4, 4), 5))
	t.set_color("font_color", "TooltipLabel", TEXT)

	# Rich text: bold and italic faces of the same family.
	t.set_font("normal_font", "RichTextLabel", HudStyle.font(400))
	t.set_font("bold_font", "RichTextLabel", HudStyle.font(700))
	var italic := FontVariation.new()
	italic.base_font = HudStyle.font(400)
	italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	t.set_font("italics_font", "RichTextLabel", italic)
	t.set_color("default_color", "RichTextLabel", TEXT)


## A heading: upper case, the display face.
static func heading(text: String, size: int = 24) -> Label:
	var l := HudStyle.caption(size)
	l.text = text.to_upper()
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


## Makes a button the main one of its page: a slab of bone, ink text.
static func primary(b: Button) -> void:
	var pad := Vector2(18, 6)
	var lean := Vector2(8, 10)
	b.add_theme_stylebox_override("normal", InkBox.make(Ink.BONE, pad, lean, 6))
	b.add_theme_stylebox_override("hover", InkBox.make(Ink.SPIRIT, pad, lean, 6))
	b.add_theme_stylebox_override("pressed", InkBox.make(Ink.SPIRIT, pad, lean, 6))
	b.add_theme_stylebox_override("disabled", InkBox.make(Color(Ink.SPIRIT, 0.3), pad, lean, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Ink.INK)
	b.add_theme_color_override("font_disabled_color", TEXT)


## An entry of a menu's list: only large text until the mouse is on it.
static func entry(b: Button, size: int = 30) -> void:
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var pad := InkBox.make(Ink.BONE, Vector2(18, 0))
	for side in 4:
		(b.get_theme_stylebox("normal") as StyleBox).set_content_margin(side, pad.get_content_margin(side))
	b.add_theme_font_size_override("font_size", size)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT


## A button that holds labels of its own: stays dark, so they stay readable; a stroke marks the chosen one.
static func card(b: Button) -> void:
	for state in ["normal", "hover", "disabled", "pressed", "hover_pressed"]:
		var lit: bool = state != "normal" and state != "disabled"
		b.add_theme_stylebox_override(state, InkBox.make(RAISED.lightened(0.08) if lit else RAISED,
			Vector2.ZERO, Vector2(10, 10), 7))


## A brush stroke under a heading.
static func rule() -> InkRule:
	return InkRule.new()


## Darkens the whole screen behind a menu and keeps clicks from reaching it.
static func backdrop(tint: float = 0.55) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(Ink.INK, tint)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r


static func _font_colors(t: Theme, type: String, normal: Color, lit: Color) -> void:
	for state in ["font_color", "font_focus_color"]:
		t.set_color(state, type, normal)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, type, lit)


static func _grabber(c: Color) -> ImageTexture:
	return Ink.texture(Vector2i(14, 22), [[Ink.slab(Vector2(12, 20), Vector2(5, 5), 1.5, 3), Vector2(1, 1), c]])


## A switch: a torn track with a knob, ghostly and to the right when on.
static func _switch(on: bool) -> ImageTexture:
	return Ink.texture(Vector2i(46, 24), [
		[Ink.slab(Vector2(44, 14), Vector2(4, 4), 1.5, 8), Vector2(1, 5), Color(Ink.SPIRIT, 0.35) if on else HudStyle.TRACK],
		[Ink.slab(Vector2(18, 20), Vector2(5, 5), 1.5, 9), Vector2(26 if on else 2, 2), Ink.SPIRIT if on else TEXT_DIM]])


static func _square(on: bool) -> ImageTexture:
	var parts := [[Ink.slab(Vector2(20, 20), Vector2(3, 3), 1.5, 10), Vector2(1, 1), Color(TEXT, 0.25)]]
	if on:
		parts.append([Ink.slab(Vector2(13, 13), Vector2(2, 2), 1.5, 11), Vector2(4.5, 4.5), Ink.SPIRIT])
	return Ink.texture(Vector2i(22, 22), parts)
