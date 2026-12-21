class_name AbilityBinds
## Which key activates which ability. Each ability has its own input action ("ability_<id>"), so the
## settings page rebinds it like any other action (Binds.rebind). An ability met for the first time
## takes its saved binding, or else the first default key no other action uses, and keeps it.

const DEFAULT_KEYS: Array[Key] = [KEY_Q, KEY_F, KEY_C, KEY_V,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]

## Ability ids in the order they were met.
static var order: Array[String] = []


static func action(id: String) -> String:
	return Binds.ABILITY_PREFIX + id


## Input actions of the abilities met so far.
static func actions() -> Array[String]:
	var out: Array[String] = []
	for id in order:
		out.append(action(id))
	return out


## Abilities with a saved binding (met in earlier runs) get their actions now, so the settings page
## lists them before they are met again. Needs the mods loaded.
static func load_saved() -> void:
	for a: String in Settings.bindings:
		if a.begins_with(Binds.ABILITY_PREFIX):
			var id := a.substr(Binds.ABILITY_PREFIX.length())
			if Content.abilities.has(id):
				ensure(id)


static func ensure(id: String) -> void:
	if id in order:
		return
	order.append(id)
	var a := action(id)
	if Settings.bindings.has(a):
		Binds.set_event(a, Binds.decode(Settings.bindings[a]))
		return
	var free: InputEvent = null
	for k in DEFAULT_KEYS:
		var e := InputEventKey.new()
		e.physical_keycode = k
		if Binds.action_with(e) == "":
			free = e
			break
	Binds.set_event(a, free)
	# Saved at once, so the ability keeps this key whatever order abilities come in next time.
	Settings.bindings[a] = Binds.encode(free)
	Settings.save()


## Default keys again for every ability met, in the order they were met.
static func reset() -> void:
	var ids := order.duplicate()
	for id in ids:
		Binds.set_event(action(id), null)
		Settings.bindings.erase(action(id))
	order.clear()
	for id in ids:
		ensure(id)


static func just_pressed(id: String) -> bool:
	ensure(id)
	return Input.is_action_just_pressed(action(id))


static func key_text(id: String) -> String:
	ensure(id)
	return Binds.text(Binds.event_of(action(id)))
