class_name InputSetup
## Game actions and their default bindings, registered in code; the player's own bindings from
## Settings replace the defaults (abilities, weapons included: see AbilityBinds; the settings page:
## SettingsMenu).

## Actions the player can't rebind: Esc opens the menu where everything else is rebound, and the mouse buttons that
## choose a place for an ability share theirs with the weapons (ZoneAim).
const FIXED: Array[String] = ["toggle_mouse", ZoneAim.CONFIRM, ZoneAim.CANCEL]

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
	_key("crouch", KEY_CTRL)
	_key("interact", KEY_E)
	_key("reload", KEY_R)
	_key("stat_sheet", KEY_TAB)
	_key("show_cursor", KEY_ALT)
	_key("drop_item", KEY_G)
	_key("pause", KEY_P)
	_key("console", KEY_QUOTELEFT)
	_key("toggle_mouse", KEY_ESCAPE)
	_mouse(ZoneAim.CONFIRM, "mouse_left")
	_mouse(ZoneAim.CANCEL, "mouse_right")
	for action in rebindable():
		if Settings.bindings.has(action):
			Binds.set_event(action, Binds.decode(Settings.bindings[action]))


## The keys of mods; needs the mods loaded. A default key something else has is left to it: the player chooses another.
static func apply_mods() -> void:
	for def: ActionDef in Content.actions.values():
		var a := def.action()
		_ensure(a)
		var e := Binds.named(def.bind)
		defaults[a] = e if e and Binds.action_with(e) in ["", a] else null
		Binds.set_event(a, Binds.decode(Settings.bindings[a]) if Settings.bindings.has(a) else defaults[a])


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


static func _mouse(action: String, button: String) -> void:
	_ensure(action)
	Binds.set_event(action, Binds.named(button))
	defaults[action] = Binds.named(button)


static func _key(action: String, code: Key) -> void:
	_ensure(action)
	var e := InputEventKey.new()
	e.physical_keycode = code
	Binds.set_event(action, e)
	defaults[action] = e
