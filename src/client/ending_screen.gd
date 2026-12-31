class_name EndingScreen
extends Control
## The end of a run before its results (EndingDef): a few lines over a picture, skipped by any key or button. It is this
## player's alone: the others, the vote for the next run and the server go on. `finished` fires once, at its end or on a
## skip; the picture behind it stays on.

signal finished

## No ending lasts longer, seconds.
const LONGEST := 30.0
## The least and the most the game's own two pictures take; a mod's `length` says otherwise.
const SHIP_TAKES := Vector2(12.0, 18.0)
const HOLD_TAKES := Vector2(12.0, 24.0)
const WORLD_TAKES := Vector2(4.5, 6.0)
## Seconds until the first line: aboard the ship after the old picture has gone dark and the new one come up.
const SHIP_LEAD := 2.6
const WORLD_LEAD := 1.5
const TAIL := 0.6
const LINE_COME := 0.9
const LINE_GO := 0.7
## Aboard the ship: the old picture goes dark in the first of these, and the compartment comes up in the second.
const DARKENS := 0.7
const BRIGHTENS := 1.8
## The height of the bars above and below, as a share of the screen's, and seconds they take to slide in.
const BAR := 0.1
const BARS_COME := 1.0
## A press in the first moment is the fight's still, not a wish to skip.
const DEAF := 0.5

var def: EndingDef
## Facts of the run (EndingDef).
var facts: Dictionary
## Seconds gone, and seconds it lasts.
var time := 0.0
var length := 0.0
var line: Label
## EndingShip or EndingWorld behind it, null with no picture of the game's.
var picture: Node3D
## [[words, seconds]].
var said: Array = []
## The lines the facts choose, as translation keys, to be worded again in another language: [[key, seconds]].
var _keys: Array = []
## func() -> bool: the presses are somebody else's (a menu or the console is open over it).
var held := Callable()
var _curtain: ColorRect
var _bars: Array[ColorRect] = []
var _hint: Label
var _done := false


func _init(p_def: EndingDef = null, p_facts: Dictionary = {}) -> void:
	def = p_def if p_def else EndingDef.new()
	facts = p_facts
	name = "Ending"
	add_to_group(PadNav.GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keys = def.said(facts)
	_word()
	var total := 0.0
	for entry: Array in _keys:
		total += float(entry[1])
	length = def.length
	if length <= 0.0:
		var takes := SHIP_TAKES if def.picture == "ship" else HOLD_TAKES if def.picture == "hold" else WORLD_TAKES
		length = clampf(_lead() + total + TAIL, takes.x, takes.y)
	length = minf(length, LONGEST)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain = _block(Color(Ink.INK, 1.0), 0.0, 1.0)
	_curtain.color.a = 0.0
	_bars = [_block(Color.BLACK, 0.0, 0.0), _block(Color.BLACK, 1.0, 1.0)]
	line = HudStyle.label(30, 400, UiStyle.bone)
	line.name = "Line"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("font_outline_color", Color(UiStyle.ink, 0.85))
	line.add_theme_constant_override("outline_size", 9)
	add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.anchor_top = 0.74
	line.anchor_bottom = 1.0 - BAR
	line.anchor_left = 0.1
	line.anchor_right = 0.9
	_hint = HudStyle.label(18, 400, Color(UiStyle.bone, 0.75))  # as the intro's
	_hint.text = tr("INTRO_SKIP")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint.anchor_top = 1.0 - BAR
	_hint.offset_right = -32.0
	Relang.watch(self, _retext)
	advance(0.0)


## Words the lines in the language of the moment.
func _word() -> void:
	said = _keys.map(func(entry: Array) -> Array:
		return [EndingDef.worded(tr(str(entry[0])), facts), float(entry[1])])


func _retext() -> void:
	_word()
	_hint.text = tr("INTRO_SKIP")
	advance(0.0)


## Moves everything on by `delta` seconds.
func advance(delta: float) -> void:
	if _done:
		return
	time += delta
	var bar := BAR * smoothstep(0.0, BARS_COME, time)
	_bars[0].anchor_bottom = bar
	_bars[1].anchor_top = 1.0 - bar
	_curtain.color.a = curtain_at(time) if _another_place() else 0.0
	_hint.modulate.a = smoothstep(DEAF, DEAF + 1.0, time)
	var from := _lead()
	line.text = ""
	for entry: Array in said:
		var seconds := float(entry[1])
		if time >= from and time < from + seconds:
			line.text = entry[0]
			line.modulate.a = smoothstep(from, from + LINE_COME, time) \
				* (1.0 - smoothstep(from + seconds - LINE_GO, from + seconds, time))
		from += seconds
	if time >= length:
		finish()


## How dark the screen is between the old picture and the ship's, `at` seconds in.
static func curtain_at(at: float) -> float:
	return smoothstep(0.0, DARKENS, at) * (1.0 - smoothstep(DARKENS + 0.15, DARKENS + 0.15 + BRIGHTENS, at))


## Ends it now.
func finish() -> void:
	if _done:
		return
	_done = true
	visible = false
	finished.emit()
	queue_free()


func pad_captures() -> bool:
	return not _done


func pad_quiet() -> bool:
	return true


## Any key, mouse button, touch or gamepad button skips; moving the mouse or a stick does not.
func _input(event: InputEvent) -> void:
	if _done or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton
			or event is InputEventScreenTouch):
		return
	# Somebody typing to the others, or in a menu over it, is not skipping.
	if (held.is_valid() and held.call()) or (event is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit):
		return
	get_viewport().set_input_as_handled()
	if time >= DEAF:
		finish()


func _lead() -> float:
	return SHIP_LEAD if _another_place() else WORLD_LEAD


## The picture is of somewhere else than the fight was looked at from: the screen goes dark between the two.
func _another_place() -> bool:
	return def.picture in ["ship", "hold"]


func _block(color: Color, top: float, bottom: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.anchor_top = top
	rect.anchor_bottom = bottom
	return rect
