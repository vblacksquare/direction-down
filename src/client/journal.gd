class_name Journal
## Client: the journal as the profile holds it: the creatures met, what was seen on them, places been to and records
## found. The server says what happens (RunJournal); Profile.add_journal keeps it.

## Records found and not yet shown on the HUD.
static var fresh: Array[String] = []


## Before joining a match: what the server tells goes into the journal.
static func listen() -> void:
	ModMessages.receive("client", RunJournal.MOD, "deeds", _on_deeds)


static func _on_deeds(ctx: Dictionary) -> void:
	if not ctx.data is Array:
		return
	for id: String in Profile.add_journal(ctx.data):
		fresh.append(id)
		Hooks.emit("record.found", {"id": id, "def": Content.records[id]})
	if ctx.world and ctx.world.hud:
		for id in fresh:
			var def: RecordDef = Content.records.get(id)
			if def:
				ctx.world.hud.toast("%s: %s" % [Describe.t("JOURNAL_NEW_RECORD"), Describe.label(def.title_key, id)])
		fresh.clear()


## The records there are, in the order of the story.
static func records() -> Array[RecordDef]:
	var out: Array[RecordDef] = []
	out.assign(_sorted(Content.records))
	return out


static func places() -> Array[PlaceDef]:
	var out: Array[PlaceDef] = []
	out.assign(_sorted(Content.places))
	return out


static func _sorted(defs: Dictionary) -> Array:
	var sorted: Array = []  # [order, place of registration, def]
	for def: Object in defs.values():
		if Unlocks.met(def.get("needs")):
			sorted.append([def.get("order"), sorted.size(), def])
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return sorted.map(func(entry: Array) -> Object: return entry[2])


## How much of the journal the player has met, of all there is: creatures, places and records.
static func found() -> Vector2i:
	var out := Vector2i.ZERO
	for def: EnemyDef in Content.enemies.values():
		out += Vector2i(int(seen(def.id)), 1)
	for planet: Array in planets():
		out += Vector2i(int(did(planet[0])), 1)
	for def: PlaceDef in places():
		out += Vector2i(int(did(def.found_by)), 1)
	for def: RecordDef in records():
		out += Vector2i(int(has_record(def.id)), 1)
	return out


static func did(deed: String) -> bool:
	return Profile.data.journal.deeds.has(deed)


static func has_record(id: String) -> bool:
	return Profile.data.journal.records.has(id)


static func killed(enemy: String) -> int:
	return int(Profile.data.enemies_killed.get(enemy, 0))


static func seen(enemy: String) -> bool:
	return did("seen:" + enemy) or killed(enemy) > 0


## The ids of the items seen on this creature.
static func carried(enemy: String) -> Array[String]:
	var out: Array[String] = []
	var prefix := "carried:%s:" % enemy
	for deed: String in Profile.data.journal.deeds:
		if deed.begins_with(prefix) and Content.items.has(deed.trim_prefix(prefix)):
			out.append(deed.trim_prefix(prefix))
	return out


## Planets as the journal lists them: [deed, name key, description key], the first one first.
static func planets() -> Array:
	var out: Array = [["planet:first", "PLANET_FIRST", "PLANET_FIRST_DESC"]]
	for def: PlanetDef in Content.planets.values():
		out.append(["planet:" + def.id, def.name_key, def.name_key + "_DESC"])
	return out
