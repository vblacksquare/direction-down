class_name UiMotion
extends Node
## How the screens outside the fight move and answer: pages come in with a short slide, what the mouse or the focus
## is on grows a little and gives under a press, and the focus moved by keys or a gamepad is heard. All of it is
## quick and never holds up a click. The setting "motion in menus" stills it.
##
## One node at the root of the tree, added by the first screen (ensure_added). It dresses every button of the screens
## it knows (SCREENS) as it enters the tree; a button with the meta "still" is left alone.

## Seconds a page takes to come in, and a button to answer.
const APPEAR := 0.16
const ANSWER := 0.08
const HOVER := 1.035
const ENTRY_HOVER := 1.07
const CARD_HOVER := 1.015
const PRESS := 0.965
## A button wider than this is a row or a card: it grows less.
const WIDE := 330.0
const STILL := "still"

## The last input came from keys or a gamepad: then a new focus is said aloud.
static var keys := false

static var _instance: UiMotion

var _first: Node


## A screen calls this when it is ready.
static func ensure_added(from: Node) -> void:
	if _instance != null and is_instance_valid(_instance):
		_instance._dress_under(from)
		return
	_instance = UiMotion.new()
	_instance.name = "UiMotion"
	_instance._first = from
	from.get_tree().root.add_child.call_deferred(_instance)


## Whether anything moves: not with the setting off, and not without a picture (tests look at where things lie).
static func enabled() -> bool:
	return bool(Settings.values.menu_motion) and DisplayServer.get_name() != "headless"


## Brings `node` in: it fades up and, for a control that lies by its own offsets (not in a container), slides from
## `from`. `delay` staggers the parts of a page.
static func appear(node: Control, from: Vector2 = Vector2.ZERO, delay: float = 0.0, seconds: float = APPEAR) -> void:
	if not enabled() or node == null or not node.is_inside_tree():
		return
	var alpha := node.modulate.a if not node.has_meta("_alpha") else float(node.get_meta("_alpha"))
	node.set_meta("_alpha", alpha)
	if node.has_meta("_tween"):
		(node.get_meta("_tween") as Tween).kill()
	node.modulate.a = 0.0
	var tween := node.create_tween().set_parallel()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_ignore_time_scale(true)
	tween.tween_property(node, "modulate:a", alpha, seconds).set_delay(delay)
	if from != Vector2.ZERO and not node.get_parent() is Container:
		var left := Vector4(node.offset_left, node.offset_top, node.offset_right, node.offset_bottom)
		if node.has_meta("_offsets"):
			left = node.get_meta("_offsets")
		node.set_meta("_offsets", left)
		var move := func(t: float) -> void:
			var off := from * (1.0 - t)
			node.offset_left = left.x + off.x
			node.offset_top = left.y + off.y
			node.offset_right = left.z + off.x
			node.offset_bottom = left.w + off.y
		move.call(0.0)
		tween.tween_method(move, 0.0, 1.0, seconds).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.chain().tween_callback(func() -> void: node.remove_meta("_offsets"))
	node.set_meta("_tween", tween)


## Ends whatever brings `node` in, leaving it where it belongs: for a part that is being hidden.
static func stop(node: Control) -> void:
	if node.has_meta("_tween"):
		(node.get_meta("_tween") as Tween).kill()
		node.remove_meta("_tween")
	if node.has_meta("_offsets"):
		var left: Vector4 = node.get_meta("_offsets")
		node.offset_left = left.x
		node.offset_top = left.y
		node.offset_right = left.z
		node.offset_bottom = left.w
		node.remove_meta("_offsets")
	node.remove_meta("_alpha")


## The children of a list come in one after another.
static func cascade(list: Node, delay: float = 0.0, step: float = 0.018) -> void:
	if not enabled():
		return
	var i := 0
	for child in list.get_children():
		if child is Control and (child as Control).visible:
			appear(child, Vector2.ZERO, delay + step * mini(i, 12))
			i += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_dress)
	if is_instance_valid(_first):
		_dress_under(_first)
	_first = null


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		keys = true
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		keys = false


func _dress_under(node: Node) -> void:
	_dress(node)
	for child in node.get_children():
		_dress_under(child)


func _dress(node: Node) -> void:
	if not node is BaseButton or node.has_meta("_motion") or node.has_meta(STILL) or not _on_screen_of_ours(node):
		return
	var button: BaseButton = node
	button.set_meta("_motion", true)
	button.focus_entered.connect(func() -> void:
		if keys:
			Sfx.play("ui_hover")
		_answer(button))
	for changed: Signal in [button.focus_exited, button.mouse_entered, button.mouse_exited, button.button_down,
			button.button_up]:
		changed.connect(_answer.bind(button))


## The screens outside the fight, by what they are.
static func _on_screen_of_ours(node: Node) -> bool:
	var at := node.get_parent()
	while at != null:
		if at is Modal or at is MainMenu or at is CharacterSelect or at is LobbyScreen:
			return true
		at = at.get_parent()
	return false


## The size a button should have now.
func _answer(button: BaseButton) -> void:
	# A switch and a tick are only as large as their picture: growing them says nothing. An item's card rises itself.
	if button is CheckButton or button is CheckBox or button.has_method("_rise"):
		return
	var to := 1.0
	var entry := button.has_meta("entry")
	if not button.disabled and enabled():
		if not button.toggle_mode and button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			to = PRESS
		elif button.is_hovered() or (button.has_focus() and keys):
			to = ENTRY_HOVER if entry else CARD_HOVER if button.size.x > WIDE else HOVER
	button.pivot_offset = Vector2(0.0, button.size.y * 0.5) if entry else button.size * 0.5
	if button.has_meta("_grow"):
		(button.get_meta("_grow") as Tween).kill()
	if not enabled():
		button.scale = Vector2.ONE
		return
	var tween := button.create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_ignore_time_scale(true)
	tween.tween_property(button, "scale", Vector2(to, to), ANSWER).set_ease(Tween.EASE_OUT)
	button.set_meta("_grow", tween)
