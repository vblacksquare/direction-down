class_name InputSetup
## Game actions and their default bindings, registered in code; the player's own bindings from
## Settings replace the defaults (abilities: see AbilityBinds, the settings page: SettingsMenu).

## Actions the player can't rebind: Esc opens the menu where everything else is rebound.
const FIXED: Array[String] = ["toggle_mouse"]

## Actions in the order they were registered, and their default bindings.
static var actions: Array[String] = []
static var defaults: Dictionary = {}


static func apply() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("interact", KEY_E)
	_key("stat_sheet", KEY_TAB)
	_key("pause", KEY_P)
	_key("toggle_mouse", KEY_ESCAPE)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("knife", MOUSE_BUTTON_RIGHT)
	for action in rebindable():
		if Settings.bindings.has(action):
			Binds.set_event(action, Binds.decode(Settings.bindings[action]))


static func rebindable() -> Array[String]:
	var out: Array[String] = []
	for action in actions:
		if action not in FIXED:
			out.append(action)
	return out


## Back to the default bindings; forgets the saved ones.
static func reset() -> void:
	for action in rebindable():
		Binds.set_event(action, defaults[action])
		Settings.bindings.erase(action)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if action not in actions:
		actions.append(action)


static func _key(action: String, code: Key) -> void:
	_ensure(action)
	var e := InputEventKey.new()
	e.physical_keycode = code
	Binds.set_event(action, e)
	defaults[action] = e


static func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	Binds.set_event(action, e)
	defaults[action] = e
