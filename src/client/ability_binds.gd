class_name AbilityBinds
## Which key or mouse button activates which ability (weapons included). Each ability has its own input
## action ("ability_<id>"), so the settings page rebinds it like any other action (Binds.rebind). An
## ability met for the first time takes its saved binding, or else the key its definition asks for
## (AbilityDef.bind), or else the first default key no other action uses, and keeps it.
##
## On a gamepad an ability takes a button of its own the same way (AbilityDef.pad, or by what it is: the
## primary attack RT, the secondary LT, a movement skill RB, the special Y); one left without a button is on the
## ability wheel (PadWheel). There is no limit on their number.

const DEFAULT_KEYS: Array[Key] = [KEY_Q, KEY_F, KEY_C, KEY_V,
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
## Gamepad buttons an ability takes when the one it asks for is not free.
const DEFAULT_PAD: Array[String] = ["y", "rb", "dpad_left", "dpad_right"]

## Ability ids in the order they were met.
static var order: Array[String] = []


static func action(id: String) -> String:
	return Binds.ABILITY_PREFIX + _root(id)


## A variation (AbilityDef.variant_of) goes by the key of the ability it stands for.
static func _root(id: String) -> String:
	var def: AbilityDef = Content.abilities.get(id)
	return def.root() if def else id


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
	id = _root(id)
	if id in order:
		return
	order.append(id)
	var a := action(id)
	_ensure_pad(id, a)
	if Settings.bindings.has(a):
		Binds.set_event(a, Binds.decode(Settings.bindings[a]))
		return
	# The key the definition asks for is given even when another ability has it: characters' weapons
	# share the mouse buttons (no one has two characters' weapons, unless a mod hands them out). A
	# player who put a game action (jump...) on it keeps it there; the ability gets a default key.
	var def: AbilityDef = Content.abilities.get(id)
	var free: InputEvent = Binds.named(def.bind) if def else null
	if free and not Binds.action_with(free) in ["", a] and not Binds.action_with(free).begins_with(Binds.ABILITY_PREFIX):
		free = null
	if free == null:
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


static func _ensure_pad(id: String, a: String) -> void:
	if Settings.pad_bindings.has(a):
		Binds.set_pad(a, Binds.decode(Settings.pad_bindings[a]))
		return
	var def: AbilityDef = Content.abilities.get(id)
	var chosen: InputEvent = null
	if def:
		# The triggers are shared like the mouse buttons they stand for; the rest must be free.
		var asked := def.pad
		var shares := asked != ""
		if asked == "":
			asked = "rt" if def.bind == "mouse_left" else "lt" if def.bind == "mouse_right" \
				else "rb" if def.movement else "y" if def.special else ""
			shares = asked == "rt" or asked == "lt"
		var e := Binds.pad_named(asked)
		if e and _pad_free(e, shares):
			chosen = e
	if chosen == null:
		for name in DEFAULT_PAD:
			var e := Binds.pad_named(name)
			if _pad_free(e, false):
				chosen = e
				break
	Binds.set_pad(a, chosen)
	Settings.pad_bindings[a] = Binds.encode(chosen)
	Settings.save()


## Free for a new ability: no game or mod action has it, and no ability the player carries now (one of an
## earlier run's character does not take up a button). `shares`: other abilities may have it.
static func _pad_free(e: InputEvent, shares: bool) -> bool:
	for action_name in InputSetup.rebindable():
		if Binds.PAD_CONTEXT.get(action_name, "") == "" and Binds.same(Binds.pad_of(action_name), e):
			return false
	if shares:
		return true
	var mine: Array = (Gamepad.player as Player).ability_state.keys().map(_root) if is_instance_valid(Gamepad.player) else order
	for other: String in order:
		if other in mine and Binds.same(Binds.pad_of(action(other)), e):
			return false
	return true


## Two abilities the hero carries at once must not share a gamepad button: the one met later moves to a free one,
## or onto the wheel. The triggers are shared like the mouse buttons.
static func settle(carried: Array) -> void:
	carried = carried.map(_root)
	var used: Array[String] = []
	for id in order:
		if id not in carried:
			continue
		var e := Binds.pad_of(action(id))
		if e == null or e is InputEventJoypadMotion:
			continue
		if Binds.encode(e) in used:
			e = null
			for name in DEFAULT_PAD:
				var other := Binds.pad_named(name)
				if Binds.encode(other) not in used and _pad_free(other, false):
					e = other
					break
			Binds.set_pad(action(id), e)
			Settings.pad_bindings[action(id)] = Binds.encode(e)
			Settings.save()
		if e != null:
			used.append(Binds.encode(e))


## Default keys again for every ability met, in the order they were met.
static func reset() -> void:
	var ids := order.duplicate()
	for id in ids:
		Binds.set_event(action(id), null)
		Binds.set_pad(action(id), null)
		Settings.bindings.erase(action(id))
		Settings.pad_bindings.erase(action(id))
	order.clear()
	for id in ids:
		ensure(id)


static func just_pressed(id: String) -> bool:
	ensure(id)
	return Gamepad.just_pressed(action(id))


static func pressed(id: String) -> bool:
	ensure(id)
	return Gamepad.pressed(action(id))


static func key_text(id: String) -> String:
	ensure(id)
	return Binds.hint(action(id))


## The key for the small tag under the ability's icon: there is no room there for where the wheel is.
static func tag_text(id: String) -> String:
	ensure(id)
	if Gamepad.active and Binds.pad_of(action(id)) == null:
		return PadGlyphs.WHEEL_TAG
	return Binds.hint(action(id))
