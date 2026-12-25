class_name ScenePlayer
extends CanvasLayer
## A cutscene or a dialogue on screen (Scenes): the letterbox, the slab with the speaker's name and the line, the
## choices with the time left for them, "Next" and "Skip", and where the camera is between the steps. It takes the hero's input while it is up.
## With motion in menus off (calm), the camera cuts instead of gliding and the bars are simply there. Its text grows
## with the text size like the rest of the interface.

signal chosen(step: int, choice: String)
signal skip_wanted
## The last step is through.
signal done

const CAPTURE := "_scene"
## Seconds of a glide whose step does not say.
const MOVE := 1.5
## The bars' height, a share of the screen's.
const BAR := 0.11
const BAR_TIME := 0.5
const WIDTH := 880.0
## This many seconds before a choice is taken away its clock turns red.
const HURRY := 5.0

var world: World
var scene_id := 0
var steps: Array = []
var options: Dictionary = {}
## The step on screen, -1 before the first.
var index := -1
var _left := 0.0
var _last := 0
var _bars: Array[ColorRect] = []
var _bar_at := 0.0
var _slab: Control
var _speaker: Label
var _text: Label
var _choices: VBoxContainer
## The time left for a choice that does not wait for ever, a stroke that runs dry.
var _clock: HudWidgets.ThinBar
var _next: Button
var _skip: Button
var _hid_hud := false
## Where the camera glides: from, to (null: not moved yet), when it set off, how long, and the fields of view.
var _from: Variant = null
var _to: Variant = null
var _from_fov := 0.0
var _to_fov := 0.0
var _set_off := 0
var _move := 0.0
var _ease := "in_out"


func _init(p_world: World, p_id: int, p_steps: Array, p_options: Dictionary) -> void:
	world = p_world
	scene_id = p_id
	steps = p_steps
	options = p_options
	name = "Scene"
	layer = 8


func _ready() -> void:
	_build()
	InputCapture.take(CAPTURE, {"move": true, "look": true, "actions": true, "cursor": true})
	if options.hide_hud and world.hud and world.hud.visible:
		world.hud.visible = false
		_hid_hud = true
	_last = Time.get_ticks_msec()
	_go(0)


## Takes the screen away: what the scene took is given back.
func close() -> void:
	InputCapture.release(CAPTURE)
	if _hid_hud and is_instance_valid(world.hud):
		world.hud.visible = true
	_hid_hud = false
	# At once: a scene that follows takes the same name.
	get_parent().remove_child(self)
	queue_free()


## Goes on from a line that waits for the player. A choice has to be picked.
func advance() -> void:
	if index >= 0 and index < steps.size() and not steps[index].has("choices"):
		_go(index + 1)


func choose(choice: String) -> void:
	if index < 0 or index >= steps.size():
		return
	if not steps[index].get("choices", []).any(func(c: Dictionary) -> bool: return c.id == choice):
		return
	chosen.emit(index, choice)
	_go(index + 1)


func skip() -> void:
	if options.skippable:
		_skip.disabled = true
		skip_wanted.emit()


## How many of those watching want to skip.
func show_votes(votes: int, watching: int) -> void:
	_skip.text = (tr("SCENE_SKIP") + ("  %d/%d" % [votes, watching] if watching > 1 else "")).to_upper()


func pad_focus() -> Control:
	return _choices.get_child(0) as Control if _choices.get_child_count() > 0 else _next


## Where the camera is now: {"transform", "fov", "hide_hero"}, or {} while no step has moved it.
func pose(camera: Camera3D) -> Dictionary:
	if _to == null:
		return {}
	if _from == null:
		_from = camera.global_transform
		_from_fov = camera.fov
	var share := 1.0 if _move <= 0.0 else clampf(float(Time.get_ticks_msec() - _set_off) / (_move * 1000.0), 0.0, 1.0)
	share = eased(share, _ease)
	return {"transform": (_from as Transform3D).interpolate_with(_to, share), "fov": lerpf(_from_fov, _to_fov, share),
		"hide_hero": options.hide_hero}


static func eased(share: float, how: String) -> float:
	match how:
		"linear":
			return share
		"in":
			return share * share
		"out":
			return 1.0 - (1.0 - share) * (1.0 - share)
	return smoothstep(0.0, 1.0, share)


func _process(_delta: float) -> void:
	# By the clock: a match held still (World.set_pause) does not hold its own cutscene.
	var now := Time.get_ticks_msec()
	var passed := minf((now - _last) / 1000.0, 0.25)
	_last = now
	_bar_at = 1.0 if not Settings.values.menu_motion else minf(_bar_at + passed / BAR_TIME, 1.0)
	for bar in _bars:
		bar.custom_minimum_size.y = bar.get_parent_area_size().y * BAR * _bar_at
		bar.size.y = bar.custom_minimum_size.y
	_bars[1].position.y = _bars[1].get_parent_area_size().y - _bars[1].size.y
	if _left > 0.0:
		_left -= passed
		if _clock.visible:
			_show_clock()
		if _left <= 0.0:
			_go(index + 1)


func _input(event: InputEvent) -> void:
	# Enter, Space and the gamepad's A press the focused button; the interaction key goes on too.
	if InputMap.has_action("interact") and event.is_action_pressed("interact") and not event.is_echo() \
			and event is InputEventKey:
		get_viewport().set_input_as_handled()
		advance()


func _go(to: int) -> void:
	index = to
	if index >= steps.size():
		set_process(false)
		done.emit()
		return
	var step: Dictionary = steps[index]
	var time := float(step.get("time", 0.0))
	var said := str(step.get("text", ""))
	var choices: Array = step.get("choices", [])
	if step.has("camera"):
		_from = null
		_to = step.camera
		_to_fov = clampf(float(step.get("fov", Settings.values.fov)), 1.0, 179.0)
		_set_off = Time.get_ticks_msec()
		_move = float(step.get("move", time if time > 0.0 else MOVE)) if Settings.values.menu_motion else 0.0
		_ease = str(step.get("ease", "in_out"))
	_left = time
	if time <= 0.0 and said == "" and choices.is_empty():
		_left = maxf(float(step.get("move", MOVE)) if step.has("camera") else 0.0, 0.01)
	_slab.visible = said != "" or not choices.is_empty()
	var speaker := str(step.get("speaker", ""))
	_speaker.visible = speaker != ""
	_speaker.text = tr(speaker).to_upper()
	_text.visible = said != ""
	var line := tr(said)
	var values: Array = step.get("values", []) if step.get("values") is Array else []
	_text.text = line.format(values) if not values.is_empty() else line
	Modal.clear(_choices)
	for choice: Dictionary in choices:
		var button := Button.new()
		button.name = "Choice_" + str(choice.id)
		button.text = tr(choice.text)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(0, 40)
		button.pressed.connect(choose.bind(str(choice.id)))
		_choices.add_child(button)
	_clock.visible = time > 0.0 and not choices.is_empty()
	if _clock.visible:
		_show_clock()
	_next.visible = choices.is_empty() and said != ""
	var focus := pad_focus()
	if focus.is_visible_in_tree():
		focus.grab_focus()


## Red for the last seconds.
func _show_clock() -> void:
	_clock.set_color(Palette.DANGER if _left <= HURRY else UiStyle.spirit)
	_clock.set_ratio(_left / float(steps[index].time))


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_to_group(PadNav.GROUP)
	for i in 2:
		var bar := ColorRect.new()
		bar.name = "Bar%d" % i
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = options.letterbox
		root.add_child(bar)
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_bars.append(bar)
	var bottom := VBoxContainer.new()
	bottom.name = "Bottom"
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom.offset_bottom = -24.0
	var slab := InkPanel.make(Vector4(28, 18, 28, 18), Vector2(12, 12), 41)
	slab.name = "Slab"
	slab.mouse_filter = Control.MOUSE_FILTER_PASS
	slab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var viewport := root.get_viewport_rect().size.x
	slab.custom_minimum_size = Vector2(minf(WIDTH, maxf(viewport - 80.0, 320.0)), 0.0)
	bottom.add_child(slab)
	_slab = slab
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	slab.add_child(column)
	_speaker = HudStyle.caption(28, UiStyle.spirit)
	_speaker.name = "Speaker"
	column.add_child(_speaker)
	_text = HudStyle.label(20, 400, UiStyle.text)
	_text.name = "Text"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_text)
	_clock = HudWidgets.ThinBar.new(UiStyle.spirit, 6)
	_clock.name = "Clock"
	_clock.visible = false
	column.add_child(_clock)
	_choices = VBoxContainer.new()
	_choices.name = "Choices"
	_choices.add_theme_constant_override("separation", 4)
	column.add_child(_choices)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	_next = Button.new()
	_next.name = "Next"
	_next.text = tr("SCENE_NEXT").to_upper()
	_next.custom_minimum_size = Vector2(180, 40)
	_next.pressed.connect(advance)
	row.add_child(_next)
	_skip = Button.new()
	_skip.name = "Skip"
	_skip.text = tr("SCENE_SKIP").to_upper()
	_skip.custom_minimum_size = Vector2(160, 40)
	_skip.visible = options.skippable
	_skip.pressed.connect(skip)
	row.add_child(_skip)
