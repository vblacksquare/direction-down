class_name AbilityBinds
## Which key or mouse button activates which ability. Each ability has its own input action, so a
## rebinding screen only has to call bind(). A new ability takes the key its definition asks for
## (AbilityDef.bind), otherwise the first free default key.

const DEFAULT_KEYS: Array[Key] = [KEY_Q, KEY_F, KEY_C, KEY_V,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
const MOUSE_NAMES := {"mouse_left": MOUSE_BUTTON_LEFT, "mouse_right": MOUSE_BUTTON_RIGHT,
	"mouse_middle": MOUSE_BUTTON_MIDDLE}

## ability id -> physical keycode, or -button for a mouse button (KEY_NONE when nothing was free).
static var keys: Dictionary = {}


static func action(id: String) -> String:
	return "ability_" + id


static func ensure(id: String) -> void:
	if keys.has(id):
		return
	var def: AbilityDef = Content.abilities.get(id)
	# The key the definition asks for is given even when another ability has it: characters' weapons
	# share the mouse buttons (no one has two characters' weapons, unless a mod hands them out).
	var wanted := _code(def.bind) if def else 0
	if wanted != 0:
		bind(id, wanted)
		return
	var free := KEY_NONE
	for k in DEFAULT_KEYS:
		if k not in keys.values():
			free = k
			break
	bind(id, free)


## code: a physical keycode, or -button for a mouse button.
static func bind(id: String, code: int) -> void:
	keys[id] = code
	var a := action(id)
	if not InputMap.has_action(a):
		InputMap.add_action(a)
	InputMap.action_erase_events(a)
	if code > 0:
		var e := InputEventKey.new()
		e.physical_keycode = code as Key
		InputMap.action_add_event(a, e)
	elif code < 0:
		var m := InputEventMouseButton.new()
		m.button_index = -code as MouseButton
		InputMap.action_add_event(a, m)


static func just_pressed(id: String) -> bool:
	ensure(id)
	return Input.is_action_just_pressed(action(id))


static func pressed(id: String) -> bool:
	ensure(id)
	return Input.is_action_pressed(action(id))


static func key_text(id: String) -> String:
	ensure(id)
	var code: int = keys[id]
	if code < 0:
		match -code:
			MOUSE_BUTTON_LEFT:
				return TranslationServer.translate("KEY_MOUSE_LEFT")
			MOUSE_BUTTON_RIGHT:
				return TranslationServer.translate("KEY_MOUSE_RIGHT")
			_:
				return TranslationServer.translate("KEY_MOUSE_MIDDLE")
	return "—" if code == KEY_NONE else OS.get_keycode_string(code as Key)


## "mouse_left" -> -MOUSE_BUTTON_LEFT, "Q" -> KEY_Q, anything else -> 0.
static func _code(text: String) -> int:
	if text == "":
		return 0
	if MOUSE_NAMES.has(text):
		return -int(MOUSE_NAMES[text])
	return OS.find_keycode_from_string(text)
