class_name PadFocusMark
extends Control
## What a gamepad sees on a menu: a ghostly stroke round the focused control, its hover tip, and at the foot of
## the screen what the buttons do.

const GROW := 4.0

var _control: Control
var _tip: HoverTip
var _plain: PanelContainer
var _plain_text: Label
var _bar: PanelContainer
var _bar_text: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar = PanelContainer.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("panel", InkBox.make(UiStyle.ink, Vector2(14, 4), Vector2(4, 4), 5))
	add_child(_bar)
	_bar_text = HudStyle.label(14, 400, UiStyle.text_dim)
	_bar.add_child(_bar_text)
	_bar.visible = false
	_tip = HoverTip.new()
	add_child(_tip)
	_plain = PanelContainer.new()
	_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plain.theme_type_variation = "TooltipPanel"
	_plain.add_theme_stylebox_override("panel", InkBox.make(UiStyle.ink, Vector2(14, 8), Vector2(4, 4), 5))
	add_child(_plain)
	_plain_text = HudStyle.label(15, 400, UiStyle.text)
	_plain.add_child(_plain_text)
	_plain.visible = false


## Each frame. `screen` null hides it all.
func show_for(screen: Node, control: Control, hints: bool) -> void:
	_control = control
	# A screen with its own word about the buttons (pad_quiet) gets no bar.
	_bar.visible = hints and screen != null and not screen.has_method("pad_quiet")
	if _bar.visible:
		var parts: PackedStringArray = [
			"%s %s" % [PadGlyphs.button(JOY_BUTTON_A), tr("PAD_HINT_ACCEPT")]]
		if screen.has_method("pad_back"):
			parts.append("%s %s" % [PadGlyphs.button(JOY_BUTTON_B), tr("PAD_HINT_BACK")])
		if screen.has_method("pad_tab"):
			parts.append("%s/%s %s" % [PadGlyphs.button(JOY_BUTTON_LEFT_SHOULDER),
				PadGlyphs.button(JOY_BUTTON_RIGHT_SHOULDER), tr("PAD_HINT_TAB")])
		var text := "   ".join(parts)
		if _bar_text.text != text:
			_bar_text.text = text
			_bar.reset_size()
		_bar.position = Vector2(size.x - _bar.size.x - 12.0, size.y - _bar.size.y - 6.0)
	var tip: Dictionary = {}
	var text := ""
	if control != null:
		if control.has_meta(PadNav.TIP):
			tip = (control.get_meta(PadNav.TIP) as Callable).call()
		else:
			text = control.tooltip_text
	if tip.is_empty():
		_tip.point({}, Rect2())
	else:
		_tip.point(tip, control.get_global_rect(), false)
	_plain.visible = text != ""
	if _plain.visible:
		if _plain_text.text != text:
			_plain_text.text = text
			_plain.reset_size()
		var r := control.get_global_rect()
		var at := Vector2(r.position.x, r.end.y + 8.0)
		if at.y + _plain.size.y > size.y:
			at.y = r.position.y - _plain.size.y - 8.0
		_plain.position = Vector2(clampf(at.x, 8.0, maxf(size.x - _plain.size.x - 8.0, 8.0)), at.y)
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_control) or not _control.is_visible_in_tree():
		return
	var r := _control.get_global_rect().grow(GROW)
	# What is scrolled out of its list is not there.
	var at := _control.get_parent()
	while at is Control:
		if at is ScrollContainer:
			r = r.intersection((at as Control).get_global_rect().grow(GROW))
		at = at.get_parent()
	if r.has_area():
		draw_rect(r, UiStyle.spirit, false, 2.0)
