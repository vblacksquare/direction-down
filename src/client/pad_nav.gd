class_name PadNav
extends Node
## Menus with a gamepad. A screen is a node in the group GROUP (every Modal page, the main menu, the character
## choice, the lobby, the in-game menu, the end of a run, the console); the top one, by canvas layer and then by
## place in the tree, takes the gamepad. A screen needs nothing more than its controls: the d-pad and the left
## stick move the focus to the control that lies that way, A presses it, B goes back, LB and RB go from section
## to section, the right stick scrolls. The focus is always somewhere: a screen that rebuilds itself or closes
## its page gets it back where it was.
##
## A screen may have: pad_back(); pad_tab(step); pad_focus() -> Control, where the focus starts;
## pad_look(stick, zoom, delta), the right stick and the triggers, in place of scrolling; pad_reset(), the right
## stick clicked; pad_captures() -> bool, true while it reads the gamepad itself.
##
## A control with the meta TIP (func() -> Dictionary, a HoverTip) or with a tooltip_text shows it while focused.

const GROUP := "focus_screen"
const TIP := "pad_tip"
const STICK_ON := 0.6
const STICK_OFF := 0.4
## A direction held repeats: after this many seconds, then every this many.
const REPEAT_WAIT := 0.45
const REPEAT_EVERY := 0.12
const SCROLL_STEP := 60.0
const SCROLL_SPEED := 900.0
const DIRECTIONS := {JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT}
const KEYS := {"ui_up": Vector2.UP, "ui_down": Vector2.DOWN, "ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT}

var _mark: PadFocusMark
var _keyboard_layer: CanvasLayer
var _screen: Node
## Screen instance id -> [control, its place among the screen's controls].
var _last: Dictionary = {}
var _held := Vector2.ZERO
var _repeat := 0.0
var _stick := Vector2.ZERO
var _scroll_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_mark = PadFocusMark.new()
	layer.add_child(_mark)
	_keyboard_layer = CanvasLayer.new()
	_keyboard_layer.layer = 90
	add_child(_keyboard_layer)
	# The built-in actions move the focus their own way: the gamepad is taken off them.
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_select", "ui_focus_next", "ui_focus_prev"]:
		for e in InputMap.action_get_events(action):
			if Binds.is_pad(e):
				InputMap.action_erase_event(action, e)


## The on-screen keyboard for a text field.
func open_keyboard(field: LineEdit) -> PadKeyboard:
	var keyboard := PadKeyboard.new(field)
	_keyboard_layer.add_child(keyboard)
	return keyboard


## The screen that takes the input now, or null.
func top() -> Node:
	var best: Node = null
	var best_layer := 0
	for node in get_tree().get_nodes_in_group(GROUP):
		var layer: Variant = _layer_of(node)
		if layer == null:
			continue
		if best == null or layer > best_layer or (layer == best_layer and node.is_greater_than(best)):
			best = node
			best_layer = layer
	return best


## The canvas layer a shown screen is on; null when it is not shown.
static func _layer_of(node: Node) -> Variant:
	if node.is_queued_for_deletion() or (node is CanvasItem and not (node as CanvasItem).visible):
		return null
	var layer: Variant = null
	var at := node
	while at != null:
		if at is CanvasLayer:
			if not (at as CanvasLayer).visible:
				return null
			if layer == null:
				layer = (at as CanvasLayer).layer
		elif at is CanvasItem and not (at as CanvasItem).visible:
			return null
		at = at.get_parent()
	return layer if layer != null else 0


## The controls of a screen a gamepad can reach, in tree order; a page open over it keeps its own.
static func focusables(screen: Node) -> Array[Control]:
	var out: Array[Control] = []
	_collect(screen, screen, out)
	return out


static func _collect(node: Node, screen: Node, out: Array[Control]) -> void:
	if node != screen and node.is_in_group(GROUP):
		return
	var c := node as Control
	if c != null:
		if not c.visible:
			return
		if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled):
			out.append(c)
	for child in node.get_children():
		_collect(child, screen, out)


## The arrow keys walk a menu as the d-pad does: the engine's own search goes to what is hidden behind an open
## page and stops short of what is scrolled away. Only the screens outside a match: in one, the screens keep theirs.
func _arrow(event: InputEventKey) -> void:
	for action: String in KEYS:
		if not event.is_action_pressed(action, true, true):
			continue
		var screen := top()
		if not (screen is Modal or screen is MainMenu or screen is CharacterSelect or screen is LobbyScreen):
			return
		var owner := get_viewport().gui_get_focus_owner()
		if (owner is LineEdit and (owner as LineEdit).is_editing()) or owner is TextEdit:
			# Left and right move the caret; a line outside the screen (the chat) keeps the arrows.
			if KEYS[action].x != 0.0 or not screen.is_ancestor_of(owner):
				return
		get_viewport().set_input_as_handled()
		move(KEYS[action])
		return


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		_arrow(event)
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var screen := top()
	if screen == null or (screen.has_method("pad_captures") and screen.pad_captures()):
		_held = Vector2.ZERO
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
		return  # main.gd opens and closes the in-game menu with it
	get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton:
		_button(screen, event)
	else:
		_axis(event)


func _button(screen: Node, event: InputEventJoypadButton) -> void:
	var button := event.button_index
	if event.pressed:
		Gamepad.take(event)
	if DIRECTIONS.has(button):
		if event.pressed:
			_press_direction(DIRECTIONS[button])
		elif _held == DIRECTIONS[button]:
			_held = Vector2.ZERO
		return
	match button:
		JOY_BUTTON_A:
			_accept(screen, event.pressed)
		JOY_BUTTON_B:
			if event.pressed and screen.has_method("pad_back"):
				screen.pad_back()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if event.pressed and screen.has_method("pad_tab"):
				screen.pad_tab(1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1)
		JOY_BUTTON_RIGHT_STICK:
			if event.pressed and screen.has_method("pad_reset"):
				screen.pad_reset()


func _axis(event: InputEventJoypadMotion) -> void:
	if absf(event.axis_value) > Gamepad.AXIS_USED:
		Gamepad.take(event)
	if event.axis == JOY_AXIS_LEFT_X:
		_stick.x = event.axis_value
	elif event.axis == JOY_AXIS_LEFT_Y:
		_stick.y = event.axis_value
	else:
		return
	var dir := Vector2.ZERO
	if _stick.length() > STICK_ON:
		dir = Vector2(signf(_stick.x), 0.0) if absf(_stick.x) > absf(_stick.y) else Vector2(0.0, signf(_stick.y))
	if dir != Vector2.ZERO and dir != _held:
		_press_direction(dir)
	elif dir == Vector2.ZERO and _stick.length() < STICK_OFF:
		_held = Vector2.ZERO


func _press_direction(dir: Vector2) -> void:
	_held = dir
	_repeat = REPEAT_WAIT
	move(dir)


## Moves the focus of the top screen; a slider or a list of choices under it takes left and right itself.
func move(dir: Vector2) -> void:
	var screen := top()
	if screen == null:
		return
	var owner := _focus_of(screen)
	if owner == null:
		_restore(screen)
		return
	if dir.x != 0.0 and owner is Range:
		var range_control := owner as Range
		range_control.value += dir.x * maxf(range_control.step, (range_control.max_value - range_control.min_value) / 20.0)
		return
	if dir.x != 0.0 and owner is OptionButton:
		_cycle(owner as OptionButton, int(dir.x))
		return
	# A screen may say where a side leads where the layout alone would not (Control.focus_neighbor_*).
	var told := owner.get_focus_neighbor(SIDE_LEFT if dir.x < 0.0 else SIDE_RIGHT if dir.x > 0.0
		else SIDE_TOP if dir.y < 0.0 else SIDE_BOTTOM)
	var to := owner.get_node_or_null(told) as Control if not told.is_empty() else null
	if to and to in focusables(screen):
		_focus(to)
		return
	# In a list first to its own end, then out of it: what is scrolled away lies, on paper, under the rest of the
	# page. A list is entered at what shows of it.
	var own := _scroll_of(owner, screen)
	var inside: Array[Control] = []
	var outside: Array[Control] = []
	for c in focusables(screen):
		if c == owner:
			continue
		var list := _scroll_of(c, screen)
		if own and list == own:
			inside.append(c)
		elif list == null or list.get_global_rect().intersects(c.get_global_rect()):
			outside.append(c)
	for controls: Array[Control] in [inside, outside]:
		var rects: Array[Rect2] = []
		for c in controls:
			rects.append(c.get_global_rect())
		var i := neighbour(owner.get_global_rect(), rects, dir)
		if i >= 0:
			_focus(controls[i])
			return
	if dir.y != 0.0 and own:
		own.scroll_vertical += int(dir.y * SCROLL_STEP)


## The rect that lies the way `dir` from `from`: the nearest ahead, one in the same row or column first.
static func neighbour(from: Rect2, rects: Array[Rect2], dir: Vector2) -> int:
	var best := -1
	var best_score := INF
	var across := 1 if dir.x != 0.0 else 0
	var along := 1 - across
	for i in rects.size():
		var r := rects[i]
		var ahead := (r.get_center() - from.get_center()).dot(dir)
		if ahead <= 1.0:
			continue
		var gap := maxf(0.0, maxf(r.position[across] - from.end[across], from.position[across] - r.end[across]))
		var run := maxf(0.0, r.position[along] - from.end[along] if dir[along] > 0.0 else from.position[along] - r.end[along])
		# Sideways keeps to its row. Up and down go to the next row, whichever side of the page its control is on:
		# in a list of settings a switch at the right edge is not beside the slider over it.
		var score := run + gap * (4.0 if across == 1 else 0.4) + ahead * 0.05 \
			+ absf(r.get_center()[across] - from.get_center()[across]) * 0.05
		if score < best_score:
			best = i
			best_score = score
	return best


func _accept(screen: Node, down: bool) -> void:
	var owner := _focus_of(screen)
	if owner == null:
		if down:
			_restore(screen)
		return
	if down:
		_remember(screen, owner)  # where to come back to, should the press open a page or the keyboard
	if owner is OptionButton:
		if down:
			_cycle(owner as OptionButton, 1)
		return
	if owner is LineEdit:
		if down and (owner as LineEdit).editable:
			open_keyboard(owner as LineEdit)
		return
	var e := InputEventAction.new()
	e.action = "ui_accept"
	e.pressed = down
	Input.parse_input_event(e)


## The next choice of a list, without opening its popup.
static func _cycle(list: OptionButton, step: int) -> void:
	if list.disabled:
		return
	var i := list.selected
	for k in list.item_count:
		i = posmod(i + step, list.item_count)
		if not list.is_item_disabled(i) and not list.is_item_separator(i):
			break
	if i != list.selected:
		list.select(i)
		list.item_selected.emit(i)


## The focused control of a screen. One that is off for a moment keeps the focus: a button that waits for the
## server must not hand the next press to its neighbour.
func _focus_of(screen: Node) -> Control:
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or not screen.is_ancestor_of(owner) or not owner.is_visible_in_tree():
		return null
	return owner


func _focus(control: Control) -> void:
	control.grab_focus()
	var scroll := _scroll_of(control, null)
	if scroll:
		scroll.ensure_control_visible(control)


static func _scroll_of(control: Control, screen: Node) -> ScrollContainer:
	var at := control.get_parent()
	while at != null and at != screen:
		if at is ScrollContainer:
			return at
		at = at.get_parent()
	return null


func _remember(screen: Node, owner: Control) -> void:
	_last[screen.get_instance_id()] = [owner, focusables(screen).find(owner)]


## The focus where it was on this screen, else the control now in that place, else the screen's first.
func _restore(screen: Node) -> void:
	var controls := focusables(screen)
	if controls.is_empty():
		return
	var last: Array = _last.get(screen.get_instance_id(), [])
	var target: Control = null
	if not last.is_empty() and is_instance_valid(last[0]) and last[0] in controls:
		target = last[0]
	elif not last.is_empty():
		target = controls[clampi(last[1], 0, controls.size() - 1)]
	else:
		var wanted: Control = screen.pad_focus() if screen.has_method("pad_focus") else null
		target = wanted if wanted in controls else controls[0]
	_focus(target)


func _process(delta: float) -> void:
	var real := minf(MatchClock.real_delta(delta) if Engine.time_scale == 0.0 else delta / Engine.time_scale, 0.1)
	var screen := top()
	if screen != _screen:
		_screen = screen
		_held = Vector2.ZERO
		if screen and Gamepad.active and _last.has(screen.get_instance_id()):
			_restore(screen)
	if screen == null:
		# A control left focused on a hidden page must not be pressed from the match.
		if Gamepad.active:
			var stray := get_viewport().gui_get_focus_owner()
			if stray and not stray.is_visible_in_tree():
				stray.release_focus()
		_mark.show_for(null, null, false)
		return
	var owner := _focus_of(screen)
	if Gamepad.active:
		if owner == null:
			_restore(screen)
			owner = _focus_of(screen)
		if owner != null:
			_remember(screen, owner)
		if _held != Vector2.ZERO:
			_repeat -= real
			if _repeat <= 0.0:
				_repeat = REPEAT_EVERY
				move(_held)
		_look(screen, owner, real)
	_mark.show_for(screen, owner if Gamepad.active else null, Gamepad.active)


## The right stick and the triggers: the screen's own use of them, else they scroll.
func _look(screen: Node, owner: Control, delta: float) -> void:
	var v := Gamepad.shape(Gamepad.stick(true), float(Settings.values.pad_deadzone_right), 1.5)
	var zoom := Input.get_joy_axis(Gamepad.device, JOY_AXIS_TRIGGER_RIGHT) \
		- Input.get_joy_axis(Gamepad.device, JOY_AXIS_TRIGGER_LEFT)
	if screen.has_method("pad_look"):
		screen.pad_look(v, zoom, delta)
		return
	if v.y == 0.0:
		_scroll_left = 0.0
		return
	var scroll := _scroll_of(owner, screen) if owner else null
	if scroll == null:
		scroll = first_scroll(screen)
	if scroll == null:
		return
	_scroll_left += v.y * SCROLL_SPEED * delta
	scroll.scroll_vertical += int(_scroll_left)
	_scroll_left -= int(_scroll_left)


static func first_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer and (node as ScrollContainer).is_visible_in_tree():
		return node
	for child in node.get_children():
		var found := first_scroll(child)
		if found:
			return found
	return null
