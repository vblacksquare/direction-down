class_name ToggleCard
extends PanelContainer
## A choice of a picker as a card: a press anywhere on it turns its switch. It is tinted while on, brighter under the
## mouse, and underlined while the switch has the focus.

## Under this width of a page the cards stand in one column.
const TWO_COLUMNS := 760.0

var check: CheckButton

var _hovered := false


## The cards of a picker: two in a row where the page is wide enough (arrange()).
static func grid() -> GridContainer:
	var out := GridContainer.new()
	out.columns = 2
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_theme_constant_override("h_separation", 8)
	out.add_theme_constant_override("v_separation", 8)
	return out


static func arrange(cards: GridContainer, page_width: float) -> void:
	cards.columns = 2 if page_width - 80.0 >= TWO_COLUMNS else 1


## `content`: what the card says; `switch`: its CheckButton, placed at the card's right.
static func make(content: Control, switch: CheckButton) -> ToggleCard:
	var card := ToggleCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.check = switch
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(content)
	switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(switch)
	card.mouse_entered.connect(card._hover.bind(true))
	card.mouse_exited.connect(card._hover.bind(false))
	for changed: Signal in [switch.focus_entered, switch.focus_exited]:
		changed.connect(card.restyle)
	switch.toggled.connect(func(_on: bool) -> void: card.restyle())
	card.restyle()
	return card


func restyle() -> void:
	var on := check.button_pressed
	var fill := UiStyle.raised.lerp(UiStyle.spirit, 0.13) if on else UiStyle.raised
	if _hovered and not check.disabled:
		fill = fill.lightened(0.07)
	var slab := InkBox.make(fill, Vector2(12, 8), Vector2.ZERO, 33)
	slab.rough = 1.5
	add_theme_stylebox_override("panel", slab)
	queue_redraw()


func _draw() -> void:
	if check.has_focus():
		Ink.paint_stroke(get_canvas_item(), Rect2(6, size.y - 3.0, size.x - 12.0, 5.0), UiStyle.spirit, 0.0, 1.0, true, 45)


func _hover(on: bool) -> void:
	_hovered = on
	restyle()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT or click.pressed or check.disabled:
		return
	if Rect2(Vector2.ZERO, size).has_point(click.position):
		Sfx.play("ui_click")
		check.button_pressed = not check.button_pressed
