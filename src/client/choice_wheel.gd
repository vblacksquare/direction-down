class_name ChoiceWheel
extends CanvasLayer
## Owning client: what an ability with choices (AbilityDef.choices) is used as. A short press of its key is the last choice
## again; held, the key opens this wheel, the mouse or the right stick points, letting go uses what is pointed at (or the
## next press does, Settings.toggle_wheel). The right button and B put it away. The match goes on, only the camera stands.

## A key let go sooner than this was pressed, not held, seconds.
const TAP := 0.18
const RADIUS := 120.0
const ICON := 58.0
const PLACE := 46.0
## Over the HUD, as the other wheels.
const LAYER := 8

## The ability whose key is down, "" for none.
var ability := ""
var pointed := 0
var _def: AbilityDef
var _held := 0.0
var _open := false
var _put_away := false
var _mouse := Vector2.ZERO
var _face := Control.new()


func _init() -> void:
	layer = LAYER
	visible = false


func _ready() -> void:
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)


func _exit_tree() -> void:
	close()


func is_open() -> bool:
	return _open


## The ability's key went down; last: the choice a short press takes.
func press(def: AbilityDef, last: int) -> void:
	close()
	_def = def
	ability = def.id
	pointed = clampi(last, 0, def.choices.size() - 1)
	_held = 0.0
	_mouse = Vector2.ZERO
	if Settings.values.toggle_wheel:
		_show()


## Its key is up, or was pressed again with the wheel switched: the choice, and the wheel is gone.
func let_go() -> int:
	var choice := pointed
	close()
	return choice


## Whether a button put the wheel away since this was last asked: that press is no ability's.
func was_put_away() -> bool:
	var was := _put_away
	_put_away = false
	return was


func close() -> void:
	ability = ""
	visible = false
	if _open:
		_open = false
		Gamepad.camera_held = false


func _show() -> void:
	_open = true
	visible = true
	Gamepad.camera_held = true
	_face.queue_redraw()


func _process(delta: float) -> void:
	if ability == "":
		return
	_held += delta
	if not _open:
		if _held >= TAP:
			_show()
		return
	var stick := Gamepad.stick(true) if Gamepad.active else Vector2.ZERO
	if stick.length() > PadWheel.DEAD:
		point(stick)
	elif _mouse.length() > PhraseWheel.MOUSE_DEAD:
		point(_mouse)


## Points at the choice a direction leads to: the first is up, the others follow clockwise.
func point(direction: Vector2) -> void:
	var count := _def.choices.size()
	pointed = posmod(roundi(atan2(direction.x, -direction.y) / (TAU / count)), count)
	_face.queue_redraw()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		_mouse = (_mouse + event.relative).limit_length(PhraseWheel.MOUSE_REACH)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		close()
		_put_away = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		Gamepad.take(event)
		close()
		_put_away = true
	else:
		return
	get_viewport().set_input_as_handled()


func _draw_face() -> void:
	if not _open:
		return
	var c := _face.size * 0.5
	_face.draw_circle(c, RADIUS + PLACE + 18.0, Color(UiStyle.ink, 0.6))
	var count := _def.choices.size()
	for k in count:
		var choice := _def.choices[k]
		var at := c + Vector2.UP.rotated(TAU * k / count) * RADIUS
		var lit := k == pointed
		_face.draw_circle(at, PLACE, UiStyle.spirit if lit else Color(UiStyle.raised, 0.9))
		var tex := HudStyle.icon(_def.mod_id, choice.icon)
		if tex:
			_face.draw_texture_rect(tex, Rect2(at - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)), false,
				Color.WHITE if HudStyle.is_picture(tex) else UiStyle.ink if lit else UiStyle.bone)
		else:
			HudWidgets.centered(_face, Rect2(at - Vector2(30, 14), Vector2(60, 28)), HudStyle.monogram(tr(choice.name_key)), 18,
				UiStyle.ink if lit else UiStyle.bone)
	HudWidgets.centered(_face, Rect2(c - Vector2(70, 14), Vector2(140, 28)), tr(_def.choices[pointed].name_key).to_upper(), 18, UiStyle.bone)
