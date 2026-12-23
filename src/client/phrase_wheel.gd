class_name PhraseWheel
extends Control
## The wheel of quick phrases: held open with its key (action "phrase_wheel": T, D-pad left), the mouse or the
## right stick points at a phrase, letting the key go says it (or the next press, Settings.toggle_wheel). The mouse wheel and d-pad up and down turn the
## pages, the right button and B put it away. The last place of the first page opens the chat to type. The match goes on.

const ACTION := "phrase_wheel"
const PAGE := 8
const RADIUS := 170.0
## How far the mouse is moved to point, and how far it can lead.
const MOUSE_DEAD := 30.0
const MOUSE_REACH := 90.0

var view: ChatView
## [PhraseDef or null], null is the place that opens the chat.
var entries: Array = []
var page := 0
var pointed := -1
var _open := false
var _mouse := Vector2.ZERO


static func phrases() -> Array:
	var out: Array = Content.phrases.values()
	out.sort_custom(func(a: PhraseDef, b: PhraseDef) -> bool: return a.order < b.order)
	return out


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func is_open() -> bool:
	return _open


func open() -> void:
	entries = phrases()
	entries.insert(mini(PAGE - 1, entries.size()), null)
	page = 0
	pointed = -1
	_mouse = Vector2.ZERO
	_open = true
	visible = true
	Gamepad.camera_held = true
	queue_redraw()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	Gamepad.camera_held = false


## Whether the keys are the hero's now: in the match, with no menu or window over it.
func _playing() -> bool:
	var world := ModMessages.world
	return view.chat != null and ChatView.enabled() and not view.is_open() and world != null and world.local_player != null \
		and not world.loading_level and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Gamepad.controls_hero())


## Lets the key go: says what is pointed at.
func choose() -> void:
	if not _open:
		return
	var at := pointed
	close()
	if at < 0 or at >= entries.size():
		return
	if entries[at] == null:
		view.open()
	else:
		view.say_phrase((entries[at] as PhraseDef).id)


func _process(_delta: float) -> void:
	if not InputMap.has_action(ACTION):
		return
	if not _playing():
		close()
		return
	if not _open:
		if Gamepad.just_pressed(ACTION):
			open()
		return
	# Held: letting go says it. Switched (Settings.toggle_wheel): the next press does.
	if Gamepad.just_pressed(ACTION) if Settings.values.toggle_wheel else not Gamepad.pressed(ACTION):
		choose()
		return
	var stick := Gamepad.stick(true) if Gamepad.active else Vector2.ZERO
	if stick.length() > PadWheel.DEAD:
		point(stick)
	elif _mouse.length() > MOUSE_DEAD:
		point(_mouse)
	queue_redraw()


## Points at the place a direction leads to.
func point(direction: Vector2) -> void:
	var at := page * PAGE + PadWheel.sector(direction)
	pointed = at if at < entries.size() else -1


func turn(step: int) -> void:
	page = posmod(page + step, maxi(ceili(float(entries.size()) / PAGE), 1))
	pointed = -1
	_mouse = Vector2.ZERO
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	var step := 0
	if event is InputEventMouseMotion:
		# The camera stands still meanwhile: the mouse points.
		_mouse = (_mouse + event.relative).limit_length(MOUSE_REACH)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			step = -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		else:
			return
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		Gamepad.take(event)
		if event.button_index == JOY_BUTTON_B:
			close()
		else:
			step = -1 if event.button_index == JOY_BUTTON_DPAD_UP else 1
	else:
		return
	get_viewport().set_input_as_handled()
	if step != 0:
		turn(step)


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c, RADIUS + 62.0, Color(UiStyle.ink, 0.72))
	draw_circle(c, RADIUS - 56.0, Color(UiStyle.ink, 0.6))
	for k in PAGE:
		var i := page * PAGE + k
		if i >= entries.size():
			continue
		var at := c + Vector2.UP.rotated(TAU * k / PAGE) * RADIUS
		var lit := i == pointed
		var rect := Rect2(at - Vector2(70, 17), Vector2(140, 34))
		draw_rect(rect, UiStyle.spirit if lit else Color(UiStyle.raised, 0.92))
		var words := tr("CHAT_WRITE") if entries[i] == null else tr((entries[i] as PhraseDef).text_key)
		HudWidgets.centered(self, rect, words, 14, UiStyle.ink if lit else UiStyle.bone)
	if entries.size() > PAGE:
		HudWidgets.centered(self, Rect2(c + Vector2(-60, -10), Vector2(120, 20)),
			"%d / %d" % [page + 1, ceili(float(entries.size()) / PAGE)], 16, UiStyle.text_dim)
