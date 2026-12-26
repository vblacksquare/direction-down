class_name InputSetup
## Game actions and their default bindings, registered in code; the player's own bindings from
## Settings replace the defaults (abilities, weapons included: see AbilityBinds; the settings page:
## SettingsMenu).

## Actions the player can't rebind: Esc opens the menu where everything else is rebound, and the mouse buttons that
## choose a place for an ability share theirs with the weapons (ZoneAim).
const FIXED: Array[String] = ["toggle_mouse", ZoneAim.CONFIRM, ZoneAim.CANCEL]

## Actions in the order they were registered, and their default bindings: keys and mouse buttons, gamepad.
static var actions: Array[String] = []
static var defaults: Dictionary = {}
static var pad_defaults: Dictionary = {}
## The gamepad defaults (Binds.pad_named; the movement is the left stick). The console needs a keyboard and the
## free cursor a mouse (the character sheet does its job), so they have none.
const PAD := {"jump": "a", "crouch": "b", "interact": "x", "sprint": "l3", "reload": "r3", "stat_sheet": "view",
	"drop_item": "x", "sheet_prev": "lb", "sheet_next": "rb", "pause": "dpad_up", "ping": "dpad_right",
	"phrase_wheel": "dpad_left", "zone_confirm": "rt", "zone_cancel": "lt", "pad_wheel": "lb"}
const MOVES := {"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0]}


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
	_key("sheet_prev", KEY_LEFT)
	_key("sheet_next", KEY_RIGHT)
	_key(LevelCards.ACTIONS[0], KEY_1)
	_key(LevelCards.ACTIONS[1], KEY_2)
	_key(LevelCards.ACTIONS[2], KEY_3)
	_key(LevelCards.DECLINE, KEY_4)
	_key("pause", KEY_P)
	_key("console", KEY_QUOTELEFT)
	_key(ChatView.ACTION, KEY_ENTER)
	_key(PhraseWheel.ACTION, KEY_T)
	_key("toggle_mouse", KEY_ESCAPE)
	_mouse(Pings.ACTION, "mouse_middle")
	_mouse(ZoneAim.CONFIRM, "mouse_left")
	_mouse(ZoneAim.CANCEL, "mouse_right")
	_ensure(PadWheel.ACTION)
	defaults[PadWheel.ACTION] = null
	for action in actions:
		if action.begins_with(ActionDef.PREFIX):
			continue  # apply_mods()
		pad_defaults[action] = _pad_default(action)
		Binds.set_pad(action, pad_defaults[action])
	for action in rebindable():
		if Settings.bindings.has(action):
			Binds.set_event(action, Binds.decode(Settings.bindings[action]))
		if Settings.pad_bindings.has(action):
			Binds.set_pad(action, Binds.decode(Settings.pad_bindings[action]))
	apply_dead_zones()


static func _pad_default(action: String) -> InputEvent:
	if MOVES.has(action):
		var axis: int = MOVES[action][0]
		if Settings.values.pad_swap_sticks:
			axis += JOY_AXIS_RIGHT_X - JOY_AXIS_LEFT_X
		return Binds.pad_axis(axis as JoyAxis, MOVES[action][1])
	if action == "toggle_mouse":
		return Binds.pad_button(JOY_BUTTON_START)
	return Binds.pad_named(PAD.get(action, ""))


## The southpaw setting changed: the movement the player has not rebound goes to the other stick.
static func apply_sticks() -> void:
	for action: String in MOVES:
		pad_defaults[action] = _pad_default(action)
		if not Settings.pad_bindings.has(action):
			Binds.set_pad(action, pad_defaults[action])


## The left stick's dead zone is the one of the movement actions, so the walk grows from nothing at its rim.
static func apply_dead_zones() -> void:
	for action: String in MOVES:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, float(Settings.values.pad_deadzone_left))


## The keys of mods; needs the mods loaded. A default key something else has is left to it: the player chooses another.
static func apply_mods() -> void:
	for def: ActionDef in Content.actions.values():
		var a := def.action()
		_ensure(a)
		var e := Binds.named(def.bind)
		defaults[a] = e if e and Binds.action_with(e) in ["", a] else null
		Binds.set_event(a, Binds.decode(Settings.bindings[a]) if Settings.bindings.has(a) else defaults[a])
		# A button of its own if it asks for a free one, else one of the d-pad's; without one it is on the wheel.
		var pad: InputEvent = null
		for name: String in [def.pad, "dpad_down", "dpad_left", "dpad_right"]:
			var candidate := Binds.pad_named(name)
			if candidate and Binds.pad_with(candidate) in ["", a]:
				pad = candidate
				break
		pad_defaults[a] = pad
		Binds.set_pad(a, Binds.decode(Settings.pad_bindings[a]) if Settings.pad_bindings.has(a) else pad)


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
		Binds.set_pad(action, pad_defaults.get(action))
		Settings.pad_bindings.erase(action)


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
