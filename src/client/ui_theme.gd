class_name UiTheme
## Look of every menu and panel, in the HUD's style: smoked glass, square corners, thin light edges,
## a narrow font, cyan for focus and the active state. Installed into Godot's default theme at start,
## so all controls get it without overrides of their own.

const ACCENT := Color(0.2, 0.95, 1.0)
const TEXT := Color(1, 1, 1, 0.92)
const TEXT_DIM := Color(1, 1, 1, 0.55)
const GLASS := Color(0.024, 0.04, 0.1, 0.62)
const EDGE := Color(1, 1, 1, 0.18)

static var installed := false


static func install() -> void:
	if installed:
		return
	installed = true
	var t := ThemeDB.get_default_theme()
	t.default_font = HudStyle.font(400)
	t.default_font_size = 17

	for type in ["Label", "LineEdit", "Button", "CheckButton", "CheckBox", "OptionButton", "TooltipLabel"]:
		t.set_font("font", type, HudStyle.font(600 if type.ends_with("Button") else 400))
	t.set_color("font_color", "Label", TEXT)

	# Buttons: glass with a thin edge; hover brightens, focus and pressed are cyan.
	var normal := _box(GLASS, EDGE)
	var hover := _box(Color(0.1, 0.16, 0.3, 0.7), Color(1, 1, 1, 0.45))
	var pressed := _box(Color(ACCENT, 0.22), ACCENT)
	var disabled := _box(Color(0.02, 0.03, 0.08, 0.4), Color(1, 1, 1, 0.08))
	var focus := _box(Color(0, 0, 0, 0), ACCENT)
	focus.draw_center = false
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.3))
		t.set_font_size("font_size", type, 18)

	# Toggles: no box of their own, a drawn switch.
	var empty := StyleBoxEmpty.new()
	for type in ["CheckButton", "CheckBox"]:
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(s, type, empty)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	t.set_icon("checked", "CheckBox", _square(true))
	t.set_icon("unchecked", "CheckBox", _square(false))

	# Text fields.
	var field := _box(Color(0.01, 0.02, 0.06, 0.7), EDGE)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("read_only", "LineEdit", disabled)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.3))

	# Sliders: a thin track, cyan where it is filled, a square grabber.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var filled := track.duplicate() as StyleBoxFlat
	filled.bg_color = ACCENT
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _rect(12, 16, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", _rect(12, 16, ACCENT))

	# Scroll bars: a hairline.
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(1, 1, 1, 0.06)
	bar.content_margin_left = 3
	bar.content_margin_right = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(1, 1, 1, 0.3)
	var grab_hi := StyleBoxFlat.new()
	grab_hi.bg_color = Color(ACCENT, 0.7)
	t.set_stylebox("scroll", "VScrollBar", bar)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_hi)

	# Panels and tooltips.
	var panel := _box(Color(0.02, 0.03, 0.08, 0.85), EDGE, 14)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "TooltipPanel", _box(Color(0.02, 0.03, 0.08, 0.94), Color(ACCENT, 0.5), 10))
	t.set_color("font_color", "TooltipLabel", TEXT)

	# Rich text: bold and italic faces of the same family.
	t.set_font("normal_font", "RichTextLabel", HudStyle.font(400))
	t.set_font("bold_font", "RichTextLabel", HudStyle.font(700))
	var italic := FontVariation.new()
	italic.base_font = HudStyle.font(400)
	italic.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	t.set_font("italics_font", "RichTextLabel", italic)
	t.set_color("default_color", "RichTextLabel", TEXT)


## A heading in the menu style: upper case, wide spacing, cyan.
static func heading(text: String, size: int = 20) -> Label:
	var l := HudStyle.caption(size, ACCENT, 700)
	l.text = text.to_upper()
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


## Makes a button the main one of its page: filled with the accent colour, dark text.
static func primary(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(Color(ACCENT, 0.85), ACCENT))
	b.add_theme_stylebox_override("hover", _box(ACCENT.lightened(0.35), Color.WHITE))
	b.add_theme_stylebox_override("pressed", _box(ACCENT.darkened(0.2), Color.WHITE))
	b.add_theme_stylebox_override("disabled", _box(Color(ACCENT, 0.25), Color(ACCENT, 0.6)))
	var focus := _box(Color(0, 0, 0, 0), Color.WHITE)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color(0.01, 0.04, 0.08))
	b.add_theme_color_override("font_disabled_color", Color.WHITE)


## A thin line under a heading.
static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.14)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Full-screen smoked glass behind a menu: the scene (or the menu below) blurred and darkened.
static func backdrop(tint: float = 0.55) -> GlassPanel:
	var g := GlassPanel.make(GlassPanel.Fade.NONE, 1.0, Vector4.ZERO).no_line()
	var mat := g.material as ShaderMaterial
	mat.set_shader_parameter("tint", Color(0.02, 0.03, 0.08, tint))
	mat.set_shader_parameter("blur_lod", 3.5)
	g.mouse_filter = Control.MOUSE_FILTER_STOP
	return g


static func _box(bg: Color, edge: Color, margin: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.content_margin_left = 16 if margin == 0 else margin
	s.content_margin_right = 16 if margin == 0 else margin
	s.content_margin_top = 7 if margin == 0 else margin
	s.content_margin_bottom = 7 if margin == 0 else margin
	return s


static func _rect(w: int, h: int, c: Color) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


## A switch: a track with a square knob, cyan and to the right when on.
static func _switch(on: bool) -> ImageTexture:
	var w := 40
	var h := 20
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := Color(ACCENT, 0.35) if on else Color(1, 1, 1, 0.1)
	var edge := ACCENT if on else Color(1, 1, 1, 0.4)
	for y in h:
		for x in w:
			var border := x == 0 or y == 0 or x == w - 1 or y == h - 1
			img.set_pixel(x, y, edge if border else track)
	var kx := w - 17 if on else 3
	for y in range(3, h - 3):
		for x in range(kx, kx + 14):
			img.set_pixel(x, y, Color.WHITE if on else Color(1, 1, 1, 0.6))
	return ImageTexture.create_from_image(img)


static func _square(on: bool) -> ImageTexture:
	var s := 18
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var border := x == 0 or y == 0 or x == s - 1 or y == s - 1
			var inner := x >= 4 and y >= 4 and x < s - 4 and y < s - 4
			img.set_pixel(x, y, (ACCENT if on else Color(1, 1, 1, 0.45)) if border else (ACCENT if on and inner else Color(0, 0, 0, 0)))
	return ImageTexture.create_from_image(img)
