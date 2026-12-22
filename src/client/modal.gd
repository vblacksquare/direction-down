class_name Modal
extends Control
## Full-screen page over the menu, on a slab of ink from top to bottom: a title, a scrolling body and a row of buttons.

const WIDTH := 760.0

var body: VBoxContainer
var buttons: HBoxContainer


## `width`: of the page's content. Without `scrolls` the body is as high as the page, for pages that scroll in parts.
func build(title_key: String, width: float = WIDTH, scrolls: bool = true) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := UiTheme.backdrop(0.86)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slab := InkPanel.make(Vector4.ZERO, Vector2(60, 60), 21, Vector4(0, 30, 0, 30))
	slab.rough = 5.0
	add_child(slab)
	slab.set_anchors_preset(Control.PRESET_VCENTER_WIDE)
	slab.anchor_top = 0.0
	slab.anchor_bottom = 1.0
	slab.anchor_left = 0.5
	slab.anchor_right = 0.5
	slab.offset_left = -width * 0.5 - 110.0
	slab.offset_right = width * 0.5 + 110.0
	slab.offset_top = 0.0
	slab.offset_bottom = 0.0
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(width, 0)
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	column.add_child(UiTheme.heading(tr(title_key), 46))
	column.add_child(UiTheme.rule())

	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	if scrolls:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(scroll)
		scroll.add_child(body)
	else:
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(body)

	column.add_child(UiTheme.rule())
	buttons = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)


func add_text(text: String, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = color
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
	return label


func add_button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = tr(key).to_upper()
	b.custom_minimum_size = Vector2(180, 42)
	b.pressed.connect(action)
	if key.ends_with("_BACK") or key.ends_with("_CLOSE") or key.ends_with("_CANCEL"):
		b.set_meta(Sfx.CLICK_META, "ui_back")
	buttons.add_child(b)
	return b


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
