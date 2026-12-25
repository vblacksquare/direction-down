class_name Binds
## Bindings shared by InputSetup (game actions) and AbilityBinds (one action per ability): one key or mouse
## button and one gamepad button or stick direction per action. The action of Godot's InputMap holds both events;
## the saved text is in Settings.bindings ("key:Space", "mouse:4") and Settings.pad_bindings ("joy:0", "axis:5:1").

const ABILITY_PREFIX := "ability_"
## Actions that are only read in one place of the game share their gamepad button with others: action -> place.
const PAD_CONTEXT := {"drop_item": "sheet", "sheet_prev": "sheet", "sheet_next": "sheet", "zone_confirm": "zone", "zone_cancel": "zone"}
## Gamepad buttons a definition (AbilityDef.pad, ActionDef.pad) may ask for.
const PAD_NAMES := {"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y,
	"lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER, "l3": JOY_BUTTON_LEFT_STICK,
	"r3": JOY_BUTTON_RIGHT_STICK, "view": JOY_BUTTON_BACK, "dpad_up": JOY_BUTTON_DPAD_UP,
	"dpad_down": JOY_BUTTON_DPAD_DOWN, "dpad_left": JOY_BUTTON_DPAD_LEFT, "dpad_right": JOY_BUTTON_DPAD_RIGHT}
## The arrow keys are drawn, not named in the engine's English.
const ARROWS := {KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓"}
const PAD_TRIGGERS := {"lt": JOY_AXIS_TRIGGER_LEFT, "rt": JOY_AXIS_TRIGGER_RIGHT}
## A stick or trigger pushed this far counts when a binding is chosen.
const PAD_CHOOSE := 0.6
const MOUSE_NAMES := {"mouse_left": MOUSE_BUTTON_LEFT, "mouse_right": MOUSE_BUTTON_RIGHT,
	"mouse_middle": MOUSE_BUTTON_MIDDLE}


## "key:<key name>", "mouse:<button index>", "joy:<button>", "axis:<axis>:<1 or -1>", or "" for none.
static func encode(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return "joy:%d" % (e as InputEventJoypadButton).button_index
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		return "axis:%d:%d" % [m.axis, 1 if m.axis_value >= 0.0 else -1]
	if e is InputEventKey:
		return "key:" + OS.get_keycode_string((e as InputEventKey).physical_keycode)
	if e is InputEventMouseButton:
		return "mouse:%d" % (e as InputEventMouseButton).button_index
	return ""


## The event `encode` made, or null for "" and for anything it can't read.
static func decode(text: String) -> InputEvent:
	if text.begins_with("key:"):
		var code := OS.find_keycode_from_string(text.substr(4))
		if code == KEY_NONE:
			return null
		var k := InputEventKey.new()
		k.physical_keycode = code
		return k
	if text.begins_with("mouse:") and text.substr(6).is_valid_int():
		var m := InputEventMouseButton.new()
		m.button_index = int(text.substr(6)) as MouseButton
		return m if bindable(m) else null
	if text.begins_with("joy:") and text.substr(4).is_valid_int():
		return pad_button(int(text.substr(4)) as JoyButton)
	if text.begins_with("axis:"):
		var parts := text.split(":")
		if parts.size() == 3 and parts[1].is_valid_int() and parts[2].is_valid_int():
			return pad_axis(int(parts[1]) as JoyAxis, signf(float(parts[2])))
	return null


static func is_pad(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion


## Bound events match every gamepad.
static func pad_button(button: JoyButton) -> InputEvent:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e


static func pad_axis(axis: JoyAxis, way: float = 1.0) -> InputEvent:
	var e := InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = 1.0 if way >= 0.0 else -1.0
	return e


## A gamepad button by the name a definition uses ("rt", "y", "dpad_left"...), or null.
static func pad_named(text: String) -> InputEvent:
	if PAD_NAMES.has(text):
		return pad_button(PAD_NAMES[text])
	if PAD_TRIGGERS.has(text):
		return pad_axis(PAD_TRIGGERS[text])
	return null


## Whether a gamepad event may be chosen for an action. Menu (Start) stays the way into the menu.
static func pad_bindable(e: InputEvent) -> bool:
	if e is InputEventJoypadButton:
		return (e as InputEventJoypadButton).button_index not in [JOY_BUTTON_START, JOY_BUTTON_GUIDE]
	if e is InputEventJoypadMotion:
		return absf((e as InputEventJoypadMotion).axis_value) >= PAD_CHOOSE
	return false


## Keys and mouse buttons, but not the wheel: scrolling the settings page must not bind it.
static func bindable(e: InputEvent) -> bool:
	if e is InputEventKey:
		return (e as InputEventKey).physical_keycode != KEY_NONE
	if e is InputEventMouseButton:
		return (e as InputEventMouseButton).button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT,
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
	return false


static func same(a: InputEvent, b: InputEvent) -> bool:
	return a != null and b != null and encode(a) == encode(b)


## What to show for an event: "Space", "ЛКМ", "Мышь 4"; "—" for none.
static func text(e: InputEvent) -> String:
	if e is InputEventKey:
		var code := (e as InputEventKey).physical_keycode
		if code in ARROWS:
			return ARROWS[code]
		# A key that writes a sign is named by the sign ("`"), not by the engine's word for it ("QuoteLeft").
		if code > KEY_SPACE and code < 127:
			return String.chr(code)
		return OS.get_keycode_string(code)
	if e is InputEventMouseButton:
		match (e as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return String(TranslationServer.translate("MOUSE_LEFT"))
			MOUSE_BUTTON_RIGHT:
				return String(TranslationServer.translate("MOUSE_RIGHT"))
			MOUSE_BUTTON_MIDDLE:
				return String(TranslationServer.translate("MOUSE_MIDDLE"))
			# The side buttons, as players number them.
			MOUSE_BUTTON_XBUTTON1:
				return String(TranslationServer.translate("MOUSE_BUTTON")) % 4
			MOUSE_BUTTON_XBUTTON2:
				return String(TranslationServer.translate("MOUSE_BUTTON")) % 5
	return "—"


## The action's key or mouse button, or null.
static func event_of(action: String) -> InputEvent:
	return _event(action, false)


## The action's gamepad button or stick direction, or null.
static func pad_of(action: String) -> InputEvent:
	return _event(action, true)


static func _event(action: String, pad: bool) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for e in InputMap.action_get_events(action):
		if is_pad(e) == pad:
			return e
	return null


## Gives the action its key or mouse button; the gamepad one stays.
static func set_event(action: String, e: InputEvent) -> void:
	_set_event(action, e, false)


## The same for the gamepad.
static func set_pad(action: String, e: InputEvent) -> void:
	_set_event(action, e, true)


static func _set_event(action: String, e: InputEvent, pad: bool) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for old in InputMap.action_get_events(action):
		if is_pad(old) == pad:
			InputMap.action_erase_event(action, old)
	if e != null:
		InputMap.action_add_event(action, e)


## Every action a player may rebind: the game's (InputSetup) and the abilities met so far.
static func rebindable() -> Array[String]:
	var out: Array[String] = InputSetup.rebindable()
	out.append_array(AbilityBinds.actions())
	return out


## The rebindable action that has this key or button, or "".
static func action_with(e: InputEvent) -> String:
	for action in rebindable():
		if same(event_of(action), e):
			return action
	return ""


## The action of `context` (see PAD_CONTEXT) that has this gamepad button, or "".
static func pad_with(e: InputEvent, context: String = "") -> String:
	for action in rebindable():
		if PAD_CONTEXT.get(action, "") == context and same(pad_of(action), e):
			return action
	return ""


## Binds the gamepad button `e` (null: none) to `action` and saves it, swapping like rebind(); returns the action
## that had it, or "".
static func rebind_pad(action: String, e: InputEvent) -> String:
	var old := pad_of(action)
	var other := pad_with(e, PAD_CONTEXT.get(action, "")) if e != null else ""
	if other == action:
		return ""
	set_pad(action, e)
	Settings.pad_bindings[action] = encode(e)
	if other != "":
		set_pad(other, old)
		Settings.pad_bindings[other] = encode(old)
	Settings.save()
	return other


## Whether the gamepad reaches the action through the ability wheel when it has no button of its own.
static func on_wheel(action: String) -> bool:
	return action.begins_with(ABILITY_PREFIX) or action.begins_with(ActionDef.PREFIX)


## What a hint shows for the action: the key, or, once a gamepad was used last, the gamepad's button.
static func hint(action: String) -> String:
	if not Gamepad.active:
		return text(event_of(action))
	var e := pad_of(action)
	if e == null and on_wheel(action):
		return PadGlyphs.wheel_text()
	return PadGlyphs.text(e)


## Binds `action` to `e` and saves it. An action that had `e` gets `action`'s old binding, so nothing
## is left without one by accident; returns that action, or "".
static func rebind(action: String, e: InputEvent) -> String:
	var old := event_of(action)
	var other := action_with(e) if e != null else ""
	if other == action:
		return ""
	set_event(action, e)
	Settings.bindings[action] = encode(e)
	if other != "":
		set_event(other, old)
		Settings.bindings[other] = encode(old)
	Settings.save()
	return other


## The name to show for an action: ACTION_<NAME>, an ability's name, or the action itself.
static func action_name(action: String) -> String:
	if action.begins_with(ABILITY_PREFIX):
		var def: AbilityDef = Content.abilities.get(action.substr(ABILITY_PREFIX.length()))
		return String(TranslationServer.translate(def.name_key)) if def else action
	var mod_action: ActionDef = Content.actions.get(action.trim_prefix(ActionDef.PREFIX))
	var key := mod_action.name_key if mod_action and mod_action.action() == action else "ACTION_" + action.to_upper()
	var name := String(TranslationServer.translate(key))
	return action if name == key else name


## A default key (AbilityDef.bind, ActionDef.bind) as an input event: "mouse_left" -> the left button, "Q" -> the Q key, "" -> null.
static func named(text: String) -> InputEvent:
	if MOUSE_NAMES.has(text):
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_NAMES[text]
		return m
	var code := OS.find_keycode_from_string(text) if text != "" else KEY_NONE
	if code == KEY_NONE:
		return null
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e
