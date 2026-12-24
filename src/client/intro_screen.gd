class_name IntroScreen
extends Control
## The opening: a few lines over the menu's stage (IntroDef), skipped by any key or button. It runs on the player's
## computer before anything is connected, so it keeps nobody waiting. `finished` fires once, at its end or on a skip.

signal finished

## No opening lasts longer, seconds.
const LONGEST := 20.0
## Seconds of black giving way to the stage before the first line, and after the last one.
const LEAD := 1.4
const TAIL := 0.8
const LINE_COME := 0.9
const LINE_GO := 0.6
## How dark the stage stays behind the lines, and the height of the bars above and below, as a share of the screen's.
const SHADE := 0.45
const BAR := 0.1
## How fast the camera comes closer to the hero: wheel steps a second (MenuStage.zoom).
const APPROACH := 0.22

## Seconds gone.
var time := 0.0
## Seconds it lasts.
var length := 0.0
var line: Label

var _def: IntroDef
var _stage: MenuStage
var _shade: ColorRect
var _done := false
var _at := 0


## Whether the opening plays on its own as the menu first shows: before the first run of this player, unless the settings
## say no. --intro plays it in any case.
static func due() -> bool:
	if Content.intro == null:
		return false
	if Net.has_arg("intro"):
		return true
	return bool(Settings.values.intro) and not Profile.read_only and int(Profile.data.totals.runs) == 0


func _init(p_def: IntroDef = null, p_stage: MenuStage = null) -> void:
	_def = p_def if p_def else IntroDef.new()
	_stage = p_stage
	name = "Intro"
	# Over the menu for the gamepad too: no press may reach the buttons behind it.
	add_to_group(PadNav.GROUP)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var lines_time := 0.0
	for entry: Array in _def.lines:
		lines_time += float(entry[1])
	length = minf(_def.length if _def.length > 0.0 else LEAD + lines_time + TAIL, LONGEST)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = _block(Color(UiStyle.ink, 1.0), 0.0, 1.0)
	_block(Color.BLACK, 0.0, BAR)
	_block(Color.BLACK, 1.0 - BAR, 1.0)
	line = HudStyle.label(30, 400, UiStyle.bone)
	line.name = "Line"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("font_outline_color", Color(UiStyle.ink, 0.8))
	line.add_theme_constant_override("outline_size", 8)
	add_child(line)
	_place(line, 0.12, 0.72, 0.88, 1.0 - BAR)
	var hint := HudStyle.label(14, 400, Color(UiStyle.bone, 0.45))
	hint.text = tr("INTRO_SKIP")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(hint)
	_place(hint, 0.0, 1.0 - BAR, 1.0, 1.0)
	hint.offset_right = -32.0
	if _stage:
		_stage.set_shift(0.0, true)
		_stage.zoom(-100.0)  # from as far as it goes
	if _def.build.is_valid():
		_def.build.call(self)
	_at = Time.get_ticks_usec()
	advance(0.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	# Real time: the loading of the first frame is not part of the show.
	advance(minf((now - _at) / 1e6, 0.1))
	_at = now


## Moves everything on by `delta` seconds.
func advance(delta: float) -> void:
	if _done:
		return
	time += delta
	if _stage and is_instance_valid(_stage):
		_stage.zoom(delta * APPROACH)
	_shade.modulate.a = lerpf(1.0, SHADE, smoothstep(0.0, LEAD * 1.5, time))
	var from := LEAD
	line.text = ""
	for entry: Array in _def.lines:
		var seconds := float(entry[1])
		if time >= from and time < from + seconds:
			line.text = tr(str(entry[0]))
			line.modulate.a = smoothstep(from, from + LINE_COME, time) * (1.0 - smoothstep(from + seconds - LINE_GO, from + seconds, time))
		from += seconds
	# Into black at the very end.
	_shade.modulate.a = maxf(_shade.modulate.a, smoothstep(length - TAIL, length, time))
	if time >= length:
		finish()


## Ends it now.
func finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


## The intro reads the gamepad itself (PadNav), and shows its own line about skipping.
func pad_captures() -> bool:
	return true


func pad_quiet() -> bool:
	return true


## Any key, mouse button or gamepad button skips; moving the mouse or a stick does not.
func _input(event: InputEvent) -> void:
	if _done or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton \
			or event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		finish()


func _block(color: Color, top: float, bottom: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	_place(rect, 0.0, top, 1.0, bottom)
	return rect


## Lays `control` on a share of the screen. The offsets are zeroed last: a new control would otherwise keep its own
## size of nothing, and a line of text would be written a letter a row.
static func _place(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		control.set_offset(side, 0.0)
