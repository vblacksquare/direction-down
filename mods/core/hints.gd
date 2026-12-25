extends RefCounted
## The game's own hints for a newcomer (HintDef): walking, abilities, chests, the boss point, the sheet.

## The boss point is told of after this much of a run, seconds, or sooner to one who comes near it.
const BOSS_AFTER := 60.0
const BOSS_NEAR := 30.0
const ENEMY_NEAR := 25.0


static func register(api: ModApi) -> void:
	api.hint({"id": "move", "order": 10, "text": _move_text,
		"when": func(_w: World, _p: Player, _s: Dictionary) -> bool: return true, "done": _walked})
	api.hint({"id": "level", "order": 15, "text": _level_text,
		"when": func(w: World, _p: Player, _s: Dictionary) -> bool: return not w.experience.offer.is_empty(),
		"done": _level_chosen})
	api.hint({"id": "abilities", "order": 20, "text": _abilities_text, "when": _enemy_near, "done": _used_ability})
	api.hint({"id": "chest", "order": 30, "text_key": "HINT_CHEST", "actions": ["interact"],
		"when": _at_chest, "done": _opened})
	api.hint({"id": "sheet", "order": 40, "text_key": "HINT_SHEET", "actions": ["stat_sheet"],
		"when": func(_w: World, p: Player, _s: Dictionary) -> bool: return not Content.visible_items(p.items).is_empty(),
		"done": func(w: World, _p: Player, _s: Dictionary) -> bool: return w.hud != null and w.hud.sheet_shown()})
	api.hint({"id": "ping", "order": 45, "text_key": "HINT_PING", "actions": [Pings.ACTION],
		"when": func(w: World, _p: Player, _s: Dictionary) -> bool: return w.players.size() > 1,
		"done": func(_w: World, _p: Player, _s: Dictionary) -> bool: return Gamepad.just_pressed(Pings.ACTION)})
	api.hint({"id": "talk", "order": 47, "text_key": "HINT_TALK", "actions": [PhraseWheel.ACTION, ChatView.ACTION],
		"when": func(w: World, _p: Player, _s: Dictionary) -> bool: return w.players.size() > 1 and ChatView.enabled(),
		"done": func(_w: World, _p: Player, _s: Dictionary) -> bool:
			return Gamepad.just_pressed(PhraseWheel.ACTION) or Gamepad.just_pressed(ChatView.ACTION)})
	api.hint({"id": "boss", "order": 50, "text_key": "HINT_BOSS", "actions": ["interact"],
		"when": _boss_due,
		"done": func(w: World, _p: Player, _s: Dictionary) -> bool: return FirstHints.boss_woken(w)})


static func _move_text(_world: World, p: Player) -> String:
	var walk := ""
	if Gamepad.active:
		walk = String(TranslationServer.translate("PAD_STICK_RIGHT" if Settings.values.pad_swap_sticks else "PAD_STICK_LEFT"))
	else:
		var keys: PackedStringArray = []
		for action: String in ["move_forward", "move_left", "move_back", "move_right"]:
			keys.append(Binds.hint(action))
		walk = " ".join(keys)
	# A run may take the jump away (the modifier no_jump): do not teach what is not there.
	if float(p.stats.get("jump_height", 0.0)) <= 0.0 and float(p.stats.get("extra_jumps", 0.0)) <= 0.0:
		return String(TranslationServer.translate("HINT_MOVE_GROUNDED")) % walk
	return String(TranslationServer.translate("HINT_MOVE")) % [walk, Binds.hint("jump")]


static func _walked(_world: World, p: Player, state: Dictionary) -> bool:
	if not state.has("from"):
		state.from = p.position
		return false
	var from: Vector3 = state.from
	return Vector2(p.position.x - from.x, p.position.z - from.z).length() > 6.0


static func _level_text(_world: World, _p: Player) -> String:
	if Gamepad.active:
		return String(TranslationServer.translate("HINT_LEVEL_PAD")) % PadGlyphs.button(LevelCards.PAD_OPEN)
	return String(TranslationServer.translate("HINT_LEVEL")) % ", ".join(LevelCards.ACTIONS.map(
		func(action: String) -> String: return Binds.hint(action)))


## The first offer it was told of has been chosen from.
static func _level_chosen(world: World, _p: Player, state: Dictionary) -> bool:
	if not state.has("number"):
		state.number = world.experience.number
	return world.experience.offer.is_empty() or world.experience.number != state.number


static func _enemy_near(world: World, p: Player, _state: Dictionary) -> bool:
	return FirstHints.enemy_near(world, p, ENEMY_NEAR)


static func _abilities_text(_world: World, p: Player) -> String:
	var parts: PackedStringArray = []
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		parts.append("%s — %s" % [AbilityBinds.key_text(id), Describe.label(def.name_key, id)])
		if parts.size() == 4:
			break
	return "%s: %s" % [String(TranslationServer.translate("HINT_ABILITIES")), " · ".join(parts)]


static func _used_ability(_world: World, p: Player, _state: Dictionary) -> bool:
	return p.ability_state.keys().any(func(id: String) -> bool:
		AbilityBinds.ensure(id)
		return Gamepad.pressed(AbilityBinds.action(id)) and (Gamepad.active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED))


## Whether an object that costs money is within reach.
static func _at_chest(world: World, p: Player, _state: Dictionary) -> bool:
	var object := world.objects.nearest(p.position)
	return not object.is_empty() and MapObjects.def_of(object).cost > 0.0


## Interact was pressed at one.
static func _opened(world: World, p: Player, state: Dictionary) -> bool:
	return _at_chest(world, p, state) and Gamepad.just_pressed("interact")


static func _boss_due(world: World, p: Player, _state: Dictionary) -> bool:
	return FirstHints.boss_waiting(world) \
		and (world.run_time > BOSS_AFTER or FirstHints.boss_distance(world, p) < BOSS_NEAR)
