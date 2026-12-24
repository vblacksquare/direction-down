class_name SaveContent
## Takes out of a saved run (RunSave) what names content that is not there, so that the run goes on instead of being
## refused: what a mod removed (api.remove), and, when a mod's version differs from the save's (save_from in mod.json),
## anything the new version no longer has. What "run.migrate" renames is renamed before the players are looked at.


## Whether `id` of `kind` is to be taken out: removed by a mod, or, for a save of another version (`lenient`), unknown.
static func dropped(kind: String, id: String, lenient: bool) -> bool:
	return ContentPatches.is_gone(kind, id) or (lenient and not (Content.get(ContentPatches.KINDS[kind]) as Dictionary).has(id))


## Before the level of the save is built: where it is played and how.
static func clean_level(save: Dictionary, lenient: bool) -> void:
	var level: Dictionary = save.level
	if level.planet != "" and dropped("planet", level.planet, lenient):
		_say("planet", level.planet)
		level.planet = ""
	if dropped("mode", level.mode, lenient):
		_say("mode", level.mode)
		level.mode = GameModeDef.STORY
	var options: Dictionary = level.options
	if options.difficulty != RunOptions.NORMAL and dropped("difficulty", options.difficulty, lenient):
		_say("difficulty", options.difficulty)
		options.difficulty = RunOptions.NORMAL
	options.modifiers = options.modifiers.filter(func(id: String) -> bool: return not dropped("modifier", id, lenient))
	# A pack that is gone, or that cannot be left out any more, is no reason to refuse the run.
	options.packs_off = RunOptions.clean(options).packs_off
	save.alarms = save.alarms.filter(func(id: String) -> bool: return not dropped("alarm", id, lenient))


## The players and their records.
static func clean_players(save: Dictionary, lenient: bool) -> void:
	for state: Dictionary in save.players.values():
		if dropped("character", state.character, lenient):
			_say("character", state.character)
			var fallback := Content.character("")
			state.character = fallback.id if fallback else ""
		_items(state.items, lenient)
		state.packs_off = RunOptions.clean(state).packs_off
	for rec: Dictionary in save.stats.values():
		for key: String in ["last_hit", "killer"]:
			var foe: Dictionary = rec[key]
			if foe.is_empty():
				continue
			if dropped("enemy", foe.enemy, lenient):
				rec[key] = {}
				continue
			_items(foe.items, lenient)
			if foe.has("elite") and foe.elite != "" and dropped("elite", foe.elite, lenient):
				foe.erase("elite")
		_items(rec.found, lenient)


## Whether everything the players of a save name is there or was removed by a mod.
static func players_fit(save: Dictionary) -> bool:
	var there := func(kind: String, id: String) -> bool:
		return (Content.get(ContentPatches.KINDS[kind]) as Dictionary).has(id) or ContentPatches.is_gone(kind, id)
	var items := func(held: Dictionary) -> bool:
		return held.keys().all(func(id: String) -> bool: return there.call("item", id))
	for state: Dictionary in save.players.values():
		if not there.call("character", state.character) or not items.call(state.items):
			return false
	for rec: Dictionary in save.stats.values():
		for foe: Dictionary in [rec.last_hit, rec.killer]:
			if not foe.is_empty() and (not there.call("enemy", foe.enemy) or not items.call(foe.items)):
				return false
	return true


static func _items(held: Dictionary, lenient: bool) -> void:
	for id: String in held.keys():
		if dropped("item", id, lenient):
			_say("item", id)
			held.erase(id)


static func _say(kind: String, id: String) -> void:
	print("[server] the saved run had the %s %s, which is not there: left out" % [kind, id])
