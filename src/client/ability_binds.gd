class_name AbilityBinds
## Which key activates which ability. Each ability has its own input action, so a rebinding
## screen only has to call bind(). New abilities take the first free default key.

const DEFAULT_KEYS: Array[Key] = [KEY_Q, KEY_F, KEY_C, KEY_V,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]

## ability id -> physical keycode (KEY_NONE when the default keys ran out).
static var keys: Dictionary = {}


static func action(id: String) -> String:
	return "ability_" + id


static func ensure(id: String) -> void:
	if keys.has(id):
		return
	var free := KEY_NONE
	for k in DEFAULT_KEYS:
		if k not in keys.values():
			free = k
			break
	bind(id, free)


static func bind(id: String, code: Key) -> void:
	keys[id] = code
	var a := action(id)
	if not InputMap.has_action(a):
		InputMap.add_action(a)
	InputMap.action_erase_events(a)
	if code != KEY_NONE:
		var e := InputEventKey.new()
		e.physical_keycode = code
		InputMap.action_add_event(a, e)


static func just_pressed(id: String) -> bool:
	ensure(id)
	return Input.is_action_just_pressed(action(id))


static func key_text(id: String) -> String:
	ensure(id)
	return "—" if keys[id] == KEY_NONE else OS.get_keycode_string(keys[id])
