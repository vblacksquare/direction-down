class_name TestPad
## A gamepad for tests: events go through Input, as a real pad's do.


## Events reach the game at once instead of with the next frame (headless has none to flush them).
static func plug() -> void:
	Input.use_accumulated_input = false


static func button(index: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = down
	Input.parse_input_event(e)


static func tap(index: JoyButton) -> void:
	button(index, true)
	button(index, false)


static func axis(index: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = index
	e.axis_value = value
	Input.parse_input_event(e)


static func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
