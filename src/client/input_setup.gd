class_name InputSetup
## Default key bindings, registered in code (abilities, weapons included: see AbilityBinds).
## Rebinding UI and saving to user:// come later.


static func apply() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("interact", KEY_E)
	_key("pause", KEY_P)
	_key("toggle_mouse", KEY_ESCAPE)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


static func _key(action: String, code: Key) -> void:
	_ensure(action)
	var e := InputEventKey.new()
	e.physical_keycode = code
	InputMap.action_add_event(action, e)
