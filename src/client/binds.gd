class_name Binds
## Key bindings shared by InputSetup (game actions) and AbilityBinds (one action per ability):
## one key or mouse button per action, stored in Settings.bindings as text ("key:Space", "mouse:4").

const ABILITY_PREFIX := "ability_"
const MOUSE_NAMES := {"mouse_left": MOUSE_BUTTON_LEFT, "mouse_right": MOUSE_BUTTON_RIGHT,
	"mouse_middle": MOUSE_BUTTON_MIDDLE}


## "key:<key name>", "mouse:<button index>", or "" for none.
static func encode(e: InputEvent) -> String:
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
	return null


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
		return OS.get_keycode_string((e as InputEventKey).physical_keycode)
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


## The action's binding, or null.
static func event_of(action: String) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	var events := InputMap.action_get_events(action)
	return events[0] if not events.is_empty() else null


static func set_event(action: String, e: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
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
