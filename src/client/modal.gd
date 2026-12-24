class_name Modal
extends Control
## A page over the menu, on a slab of ink: a title, a scrolling body and a row of buttons. A full page runs from the
## top to the bottom; a compact one (a question, an error) is only as high as what it says. It slides in, takes the
## keyboard's focus and gives it back to what had it, and Esc presses its button that leaves.
##
## A screen under a page may have cover(on: bool), to step back while the page is over it.

const WIDTH := 760.0
## Height of a canvas under which the title and the margins are smaller.
const LOW := 560.0
## What the column takes besides the list: margins, title, rules and buttons.
const CHROME := 230.0
## The least height of a compact page's list: a list lower than this does not read as one.
const LEAST_LIST := 96.0

var body: VBoxContainer
var buttons: HBoxContainer
## The content's column, the slab under it and the width they were built for.
var _fitted: Array = []
var _content: VBoxContainer
var _heading: Label
var _foot: VBoxContainer
var _opener: Control


func _init() -> void:
	add_to_group(PadNav.GROUP)


func _fit() -> void:
	var column: Control = _fitted[0]
	var slab: Control = _fitted[1]
	var wide := minf(_fitted[2], size.x - 80.0)
	if wide > 0.0:
		column.custom_minimum_size.x = wide
		var side := minf(110.0, (size.x - wide) * 0.5)
		if slab is MarginContainer and slab.get_parent() is CenterContainer:
			slab.add_theme_constant_override("margin_left", int(side))
			slab.add_theme_constant_override("margin_right", int(side))
		else:
			slab.offset_left = -wide * 0.5 - side
			slab.offset_right = -slab.offset_left
	if _heading:
		TextScale.set_size(_heading, 34 if size.y > 0.0 and size.y < LOW else 46)
	_fit_body()


## A compact page's list is as high as what is in it, while the canvas has room.
func _fit_body() -> void:
	if not body or not body.get_parent() is ScrollContainer:
		return
	var scroll := body.get_parent() as ScrollContainer
	if scroll.size_flags_vertical & Control.SIZE_EXPAND:
		return
	scroll.custom_minimum_size.y = clampf(body.get_combined_minimum_size().y, LEAST_LIST, maxf(size.y - CHROME, LEAST_LIST))


## Gamepad B: the page's own button that leaves it, if it has one now.
func pad_back() -> void:
	var back := _back_button()
	if back:
		back.pressed.emit()


func _back_button() -> Button:
	if buttons == null:
		return null
	for b: Node in buttons.get_children():
		if b is Button and b.get_meta(Sfx.CLICK_META, "") == "ui_back" and (b as Button).visible \
				and not (b as Button).disabled:
			return b
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_visible_in_tree() and _back_button():
		get_viewport().set_input_as_handled()
		pad_back()


## `width`: of the page's content. Without `scrolls` the body is as high as the page, for pages that scroll in parts.
## `compact`: a small dialog in the middle of the screen.
func build(title_key: String, width: float = WIDTH, scrolls: bool = true, compact: bool = false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UiMotion.ensure_added(self)
	_foot = null  # a page may be built anew
	var bg := UiTheme.backdrop(0.72 if compact else 0.84)
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slab: InkPanel
	var frame: Control  # what slides in
	var column := VBoxContainer.new()
	_content = column
	column.custom_minimum_size = Vector2(width, 0)
	column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 12)
	if compact:
		var centre := CenterContainer.new()
		add_child(centre)
		centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slab = InkPanel.make(Vector4(110, 28, 110, 28), Vector2(0, 40), 21)
		slab.rough = 5.0
		slab.mouse_filter = Control.MOUSE_FILTER_STOP
		centre.add_child(slab)
		slab.add_child(column)
		frame = centre
	else:
		slab = InkPanel.make(Vector4.ZERO, Vector2(60, 60), 21, Vector4(0, 30, 0, 30))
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
			var low := get_viewport_rect().size.y < LOW
			margin.add_theme_constant_override("margin_" + side, 16 if low and side in ["top", "bottom"] else 32)
		add_child(margin)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_child(column)
		frame = margin
	# A small canvas (a small window, a large interface) takes some of the width away. A method, not a lambda:
	# the page may be freed before the deferred call.
	_fitted = [column, slab, width]
	if not resized.is_connected(_fit):
		resized.connect(_fit)
	_fit.call_deferred()

	_heading = UiTheme.heading(tr(title_key), 46)
	column.add_child(_heading)
	column.add_child(UiTheme.rule())

	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	if scrolls:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_FILL if compact else Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		column.add_child(scroll)
		scroll.add_child(body)
		if compact:
			body.minimum_size_changed.connect(_fit_body)
	else:
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(body)

	column.add_child(UiTheme.rule())
	buttons = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)

	UiMotion.appear(bg, Vector2.ZERO, 0.0, 0.12)
	UiMotion.appear(frame, Vector2(0, 24))
	if not compact:
		UiMotion.appear(slab, Vector2(0, 24))
	_cover()


## A part under the list that stays where it is while the list scrolls.
func footer() -> VBoxContainer:
	if _foot == null:
		_foot = VBoxContainer.new()
		_foot.name = "Footer"
		_foot.add_theme_constant_override("separation", 6)
		_content.add_child(_foot)
		_content.move_child(_foot, buttons.get_index() - 1)
	return _foot


## A column beside the list, to its left; the list stays where `body.get_parent()` says.
func sidebar(width: float) -> VBoxContainer:
	var scroll := body.get_parent() as ScrollContainer
	var row := HBoxContainer.new()
	row.name = "Split"
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	var at := scroll.get_index()
	_content.remove_child(scroll)
	var side := VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size.x = width
	side.add_theme_constant_override("separation", 2)
	row.add_child(side)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(scroll)
	_content.add_child(row)
	_content.move_child(row, at)
	return side


## The screen under the page steps back, and the focus goes to the page and later back to what had it.
func _cover() -> void:
	_take_focus.call_deferred()
	# A page built anew (rebuild) covers the screen already.
	if tree_exiting.is_connected(_uncover):
		return
	Sfx.play("ui_open")
	_opener = get_viewport().gui_get_focus_owner()
	var under := get_parent()
	if under and under.has_method("cover"):
		under.cover(true)
	tree_exiting.connect(_uncover)


func _uncover() -> void:
	var under := get_parent()
	if under and under.has_method("cover") and not under.is_queued_for_deletion():
		under.cover(false)
	var owner := get_viewport().gui_get_focus_owner()
	if _opener and is_instance_valid(_opener) and (owner == null or is_ancestor_of(owner)):
		Modal._give_back.call_deferred(_opener)


## Where the keyboard starts on a new page, unless the page has said so itself.
func _take_focus() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_visible_in_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner and is_ancestor_of(owner):
		return
	var target: Control = call("pad_focus") if has_method("pad_focus") else null
	if target == null or not target.is_visible_in_tree():
		var all := PadNav.focusables(self)
		var inside := all.filter(func(c: Control) -> bool: return body.is_ancestor_of(c))
		target = inside[0] if not inside.is_empty() else all[0] if not all.is_empty() else null
	if target:
		target.grab_focus()


static func _give_back(to: Variant) -> void:
	if is_instance_valid(to) and (to as Control).is_inside_tree() and (to as Control).is_visible_in_tree():
		(to as Control).grab_focus()


## Gamepad LB and RB on pages with sections (the children of the body with the meta "section"): to the heading
## before or after, and its first control.
func jump_section(step: int) -> void:
	var scroll := body.get_parent() as ScrollContainer
	var marks: Array = body.get_children().filter(func(c: Node) -> bool:
		return c.has_meta("section") and (c as Control).visible)
	if scroll == null or marks.is_empty():
		return
	var focused := get_viewport().gui_get_focus_owner()
	var at := float(scroll.scroll_vertical)
	if focused and body.is_ancestor_of(focused):
		at = focused.global_position.y - body.global_position.y
	var current := -1
	for i in marks.size():
		if (marks[i] as Control).position.y <= at + 1.0:
			current = i
	var mark: Control = marks[clampi(current + step, 0, marks.size() - 1)]
	scroll.scroll_vertical = int(mark.position.y)
	for c in PadNav.focusables(self):
		if body.is_ancestor_of(c) and c.global_position.y >= mark.global_position.y:
			c.grab_focus()
			return


## The page's frame anew, for a change of language: what build() made goes, the body and the buttons come back empty.
func rebuild(title_key: String, width: float = WIDTH, scrolls: bool = true) -> void:
	clear(self)
	build(title_key, width, scrolls)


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
