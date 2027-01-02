class_name ModCheck
## Checks what the mods registered, once all of them are loaded, so that a typo shows up in the log
## instead of an effect that silently never happens: hooks nobody declared, items that name a stat,
## rarity or ability nobody registered, characters that start with such items, damage types that don't
## exist, sounds nobody registered, and names without a text.
## Fields a definition doesn't have are caught as it is registered (ModApi).
## Each problem is one line that starts with the id of the mod at fault.

const DAMAGE_TYPES := ["physical", "magical", "pure"]
## A name is suggested when it is at least this similar (String.similarity) to the wrong one.
const SUGGEST := 0.5
## The keys of EnemyDef.boss the game reads. A mod may keep its own there: only what looks like a typo is told.
const BOSS_KEYS := ["phases", "health_per_player", "health_per_difficulty", "health_difficulty_power", "arrival", "beside", "director_rate", "finale",
	"evacuation", "line_key", "arrival_tide", "drops", "planets", "roar", "music", "mini", "sleeps",
	"call", "default", "chains", "nature"]


## subscriptions: [mod id, event] of every api.on().
static func run(subscriptions: Array) -> Array[String]:
	var out: Array[String] = []
	for s: Array in subscriptions:
		if not Hooks.declared.has(s[1]):
			out.append("%s: api.on(\"%s\"): no such hook%s" % [s[0], s[1], hint(s[1], Hooks.declared.keys())])
	var types: Array = DAMAGE_TYPES + Content.damage_types.keys()
	for group: Array in [["projectile", Content.projectiles], ["enemy attack", Content.enemy_attacks]]:
		for def in (group[1] as Dictionary).values():
			if def.damage_type not in types:
				out.append(_unknown(def.mod_id, "%s %s" % [group[0], def.id], "damage type", def.damage_type, types))
	for def: DamageTypeDef in Content.damage_types.values():
		var what := "damage type " + def.id
		if def.defence not in ["armor", "magic", "none"]:
			out.append(_unknown(def.mod_id, what, "defence", def.defence, ["armor", "magic", "none"]))
		if def.resist_stat != "" and not Content.stats.has(def.resist_stat):
			out.append(_unknown(def.mod_id, what, "stat", def.resist_stat, Content.stats.keys()))
	for def: ItemDef in Content.items.values():
		var what := "item " + def.id
		if not Content.rarities.has(def.rarity):
			out.append(_unknown(def.mod_id, what, "rarity", def.rarity, Content.rarities.keys()))
		if def.pack == "" and (def.chest_allowed or def.enemy_allowed):
			out.append("%s: %s is in no pack, so nobody will ever get it" % [def.mod_id, what])
		if def.pack != "" and not Content.packs.has(def.pack):
			out.append(_unknown(def.mod_id, what, "pack", def.pack, Content.packs.keys()))
		for stat: String in def.stats.keys() + def.mana_stats.keys() + def.growth.keys():
			if not Content.stats.has(stat):
				out.append(_unknown(def.mod_id, what, "stat", stat, Content.stats.keys()))
		if def.ability != "" and not Content.abilities.has(def.ability):
			out.append(_unknown(def.mod_id, what, "ability", def.ability, Content.abilities.keys()))
		for id: String in def.charges:
			if not Content.abilities.has(id):
				out.append(_unknown(def.mod_id, what, "ability", id, Content.abilities.keys()))
		for character: Variant in def.characters:
			if not Content.characters.has(character):
				out.append(_unknown(def.mod_id, what, "character", str(character), Content.characters.keys()))
		for trigger: Variant in def.triggers:
			if str(trigger) not in ItemDef.TRIGGERS:
				out.append(_unknown(def.mod_id, what, "trigger", str(trigger), ItemDef.TRIGGERS))
	for group: Array in [["enemy", Content.enemies], ["character", Content.characters]]:
		for def in (group[1] as Dictionary).values():
			for stat: String in def.stats:
				if not Content.stats.has(stat):
					out.append(_unknown(def.mod_id, "%s %s" % [group[0], def.id], "stat", stat, Content.stats.keys()))
	for def: MapObjectDef in Content.map_objects.values():
		if def.currency != "" and not Content.currencies.has(def.currency):
			out.append(_unknown(def.mod_id, "map object " + def.id, "currency", def.currency, Content.currencies.keys()))
	for def: PlanetDef in Content.planets.values():
		for boss: String in def.bosses:
			if not Content.enemies.has(boss):
				out.append(_unknown(def.mod_id, "planet " + def.id, "boss", boss, Content.enemies.keys()))
	for def: CharacterDef in Content.characters.values():
		for item_id: String in def.items:
			if not Content.items.has(item_id):
				out.append(_unknown(def.mod_id, "character " + def.id, "item", item_id, Content.items.keys()))
			elif (Content.items[item_id] as ItemDef).room(def.id, 0) < int(def.items[item_id]):
				out.append("%s: character %s starts with more of %s than its max_copies or characters allow" % [def.mod_id,
					def.id, item_id])
		for stat: String in def.stats:
			if not Content.stats.has(stat):
				out.append(_unknown(def.mod_id, "character " + def.id, "stat", stat, Content.stats.keys()))
	for def: CharacterDef in Content.characters.values():
		out.append_array(_shared_keys(def))
	for def: EliteDef in Content.elites.values():
		for item_id: String in def.items:
			if not Content.items.has(item_id):
				out.append(_unknown(def.mod_id, "elite " + def.id, "item", item_id, Content.items.keys()))
	for def: MapObjectDef in Content.map_objects.values():
		var what := "map object " + def.id
		if def.group != "" and not Content.map_object_groups.has(def.group):
			out.append(_unknown(def.mod_id, what, "group", def.group, Content.map_object_groups.keys()))
		for rarity: String in def.rarities.keys() + ([def.rarity] if def.rarity != "" else []):
			if not Content.rarities.has(rarity):
				out.append(_unknown(def.mod_id, what, "rarity", rarity, Content.rarities.keys()))
		if def.placement is String and def.placement not in ["ground", "high", "mixed"]:
			out.append(_unknown(def.mod_id, what, "placement", def.placement, ["ground", "high", "mixed"]))
	for def: EffectDef in Content.effects.values():
		if def.damage_type not in types:
			out.append(_unknown(def.mod_id, "effect " + def.id, "damage type", def.damage_type, types))
		for stat: String in def.stats:
			if not Content.stats.has(stat):
				out.append(_unknown(def.mod_id, "effect " + def.id, "stat", stat, Content.stats.keys()))
	for def: AbilityDef in Content.abilities.values():
		if def.weapon == null:
			continue
		var what := "weapon of " + def.id
		if def.weapon.kind in ["throwing", "bow"] and not Content.projectiles.has(def.weapon.projectile):
			out.append(_unknown(def.mod_id, what, "projectile", def.weapon.projectile, Content.projectiles.keys()))
		if def.weapon.damage_type not in types:
			out.append(_unknown(def.mod_id, what, "damage type", def.weapon.damage_type, types))
		if def.weapon.charged_sound != "" and not Content.sounds.has(def.weapon.charged_sound):
			out.append(_unknown(def.mod_id, what, "sound", def.weapon.charged_sound, Content.sounds.keys()))
		if def.weapon.loop_sound != "" and not Content.sounds.has(def.weapon.loop_sound):
			out.append(_unknown(def.mod_id, what, "sound", def.weapon.loop_sound, Content.sounds.keys()))
		if def.weapon.mark != "" and not Content.ground_marks.has(def.weapon.mark):
			out.append(_unknown(def.mod_id, what, "ground mark", def.weapon.mark, Content.ground_marks.keys()))
	for group: Array in [["ability", Content.abilities, ["sound"]], ["enemy", Content.enemies, ["attack_sound", "death_sound"]],
			["projectile", Content.projectiles, ["hit_sound"]], ["rarity", Content.rarities, ["pickup_sound"]],
			["map object", Content.map_objects, ["sound", "voice"]], ["effect", Content.effects, ["sound"]],
			["weather", Content.weathers, ["sound", "thunder_sound"]]]:
		for def in (group[1] as Dictionary).values():
			for field: String in group[2]:
				var sound := str(def.get(field))
				if sound != "" and not Content.sounds.has(sound):
					out.append(_unknown(def.mod_id, "%s %s" % [group[0], def.id], "sound", sound, Content.sounds.keys()))
	for def: EnemyDef in Content.enemies.values():
		var sound := str(def.appear.get("sound", ""))
		if sound != "" and not Content.sounds.has(sound):
			out.append(_unknown(def.mod_id, "enemy " + def.id, "sound", sound, Content.sounds.keys()))
		if str(def.appear.get("effect", "")) != "":
			out.append_array(_looks(def.mod_id, "enemy " + def.id, {"appear": def.appear.effect}))
	for group: Array in [["projectile", Content.projectiles, ["mark"]], ["enemy", Content.enemies, ["tracks", "remains"]],
			["enemy attack", Content.enemy_attacks, ["mark"]], ["effect", Content.effects, ["mark"]]]:
		for def in (group[1] as Dictionary).values():
			for field: String in group[2]:
				var mark := str(def.get(field))
				if mark != "" and not Content.ground_marks.has(mark):
					out.append(_unknown(def.mod_id, "%s %s" % [group[0], def.id], "ground mark", mark, Content.ground_marks.keys()))
	for def: EnemyAttackDef in Content.enemy_attacks.values():
		if def.shape == "vines":
			var thrown: EnemyAttackDef = Content.enemy_attacks.get(def.throws)
			if thrown == null:
				out.append(_unknown(def.mod_id, "enemy attack " + def.id, "enemy attack", def.throws, Content.enemy_attacks.keys()))
			elif thrown.shape != "circle":
				out.append("%s: enemy attack %s: throws %s, which is not a circle" % [def.mod_id, def.id, def.throws])
	for def: EnemyAttackDef in Content.enemy_attacks.values():
		if def.shape == "volley" and not Content.projectiles.has(def.projectile):
			out.append(_unknown(def.mod_id, "enemy attack " + def.id, "projectile", def.projectile, Content.projectiles.keys()))
		if def.effect != "" and not Content.effects.has(def.effect):
			out.append(_unknown(def.mod_id, "enemy attack " + def.id, "effect", def.effect, Content.effects.keys()))
	for def: EnemyDef in Content.enemies.values():
		var named: Variant = def.tactics.get("moods") if def.tactics is Dictionary else null
		if named is Dictionary:
			for id: Variant in named:
				if not Content.moods.has(str(id)):
					out.append(_unknown(def.mod_id, "enemy " + def.id, "mood", str(id), Content.moods.keys()))
		for key: Variant in def.boss:
			var meant := "" if str(key) in BOSS_KEYS else hint(str(key), BOSS_KEYS)
			if meant != "":
				out.append("%s: enemy %s: unknown boss key \"%s\"%s" % [def.mod_id, def.id, key, meant])
		if def.boss.has("mini") and not def.boss.mini is bool:
			out.append("%s: enemy %s: \"mini\" of a boss is true or false" % [def.mod_id, def.id])
	for def: EnemyDef in Content.enemies.values():
		var wet := str(def.water.get("effect", ""))
		if wet != "" and not Content.effects.has(wet):
			out.append(_unknown(def.mod_id, "enemy " + def.id, "effect", wet, Content.effects.keys()))
		# Any name is a faction of its own: these are surely meant to be something else.
		if def.side.to_lower() in ["player", "ally", "allies", "hostile", "enemy"] or def.side == "Players":
			out.append("%s: enemy %s: side \"%s\" is a faction of its own; \"players\" fights with them, \"\" against"
				% [def.mod_id, def.id, def.side])
	for def: PlanetDef in Content.planets.values():
		for id: String in def.fauna:
			if not Content.enemies.has(id):
				out.append(_unknown(def.mod_id, "planet " + def.id, "enemy", id, Content.enemies.keys()))
	for planet: String in Content.fauna:
		for id: String in Content.fauna[planet]:
			if not Content.enemies.has(id) and not ContentPatches.is_gone("enemy", id):
				out.append("fauna of planet \"%s\": unknown enemy \"%s\"%s" % [planet, id, hint(id, Content.enemies.keys())])
	for def: AbilityDef in Content.abilities.values():
		var what := "ability " + def.id
		if def.animation != "" and not Content.animations.has(def.animation):
			out.append(_unknown(def.mod_id, what, "animation", def.animation, Content.animations.keys()))
		out.append_array(_looks(def.mod_id, what, def.vfx))
	for def: CharacterDef in Content.characters.values():
		var what := "character " + def.id
		for state: String in def.animations:
			if state not in AnimationDef.states():
				out.append(_unknown(def.mod_id, what, "animation state", state, AnimationDef.states()))
			if not Content.animations.has(str(def.animations[state])):
				out.append(_unknown(def.mod_id, what, "animation", str(def.animations[state]), Content.animations.keys()))
		out.append_array(_looks(def.mod_id, what, def.vfx))
	# The names the game shows; descriptions may be left out.
	for group: Array in [["pack", Content.packs], ["item", Content.items], ["ability", Content.abilities],
			["effect", Content.effects], ["damage type", Content.damage_types], ["currency", Content.currencies],
			["character", Content.characters], ["map object", Content.map_objects], ["elite", Content.elites],
			["entity", Content.entities]]:
		for def in (group[1] as Dictionary).values():
			if String(TranslationServer.translate(def.name_key)) == def.name_key:
				out.append("%s: %s %s has no text %s" % [def.mod_id, group[0], def.id, def.name_key])
	for def: ModSettingDef in ModSettings.defs.values():
		var missing: Array = [def.name_key] + def.choices.map(func(c: Variant) -> String:
			return "%s_%s" % [def.name_key, str(c).to_upper()])
		for key: String in missing:
			if String(TranslationServer.translate(key)) == key:
				out.append("%s: setting %s has no text %s" % [def.mod_id, def.id, key])
	for def: GameModeDef in Content.modes.values():
		for key: String in def.options:
			var option: ModSettingDef = ModSettings.defs.get(key)
			if option == null:
				out.append(_unknown(def.mod_id, "mode " + def.id, "setting", key, ModSettings.defs.keys()))
			elif not option.server or option.type == "key":
				out.append("%s: mode %s: the option %s has to be a setting with \"server\": true and not a key" % [
					def.mod_id, def.id, key])
		if def.friendly_fire != null and not def.friendly_fire is bool:
			out.append("%s: mode %s: \"friendly_fire\" is true, false or left out" % [def.mod_id, def.id])
		for team: Variant in def.teams:
			if not Content.teams.has(str(team)):
				out.append(_unknown(def.mod_id, "mode " + def.id, "team", str(team), Content.teams.keys()))
		if def.team_choice not in ["auto", "pick"]:
			out.append("%s: mode %s: \"team_choice\" is \"auto\" or \"pick\"" % [def.mod_id, def.id])
	for def: TeamDef in Content.teams.values():
		if def.mark != "" and def.mark not in Access.MARKS:
			out.append(_unknown(def.mod_id, "team " + def.id, "mark", def.mark, Array(Access.MARKS)))
	for def: LookDef in Content.looks.values():
		# Where a model hangs: a place of any body, or a mount point of the hero's.
		var points := MountPoints.of(Models.PLAYER)
		if def.point is String and def.point not in ["head", "center", "feet"] and points.named(def.point).is_empty():
			out.append(_unknown(def.mod_id, "look " + def.id, "point", def.point,
				["head", "center", "feet"] + points.points.keys()))
	out.append_array(ModLint.run(subscriptions))
	# A name of something a mod removed is no typo.
	return out.filter(func(line: String) -> bool: return line != "")


## ` (did you mean "x"?)` with the name most similar to the wrong one, or "" if none is close.
static func hint(wrong: String, names: Array) -> String:
	var best := ""
	var best_score := SUGGEST
	for n: Variant in names:
		var score := wrong.similarity(str(n))
		if score >= best_score:
			best = str(n)
			best_score = score
	return " (did you mean \"%s\"?)" % best if best != "" else ""


## Two abilities a character starts with on one key: pressing it fires both, and the HUD names the key twice. Only
## what a mod brought is told of: the game's own characters share a key where they mean to.
static func _shared_keys(who: CharacterDef) -> Array[String]:
	var out: Array[String] = []
	var taken: Dictionary = {}  # bind -> [ability id, mod of the item that grants it]
	var starting: Dictionary = Content.innate_items(who.id)
	starting.merge(who.items)
	for item_id: String in starting:
		var item: ItemDef = Content.items.get(item_id)
		var ability: AbilityDef = Content.abilities.get(item.ability) if item else null
		if ability == null or ability.bind == "":
			continue
		var other: Array = taken.get(ability.bind, [])
		if other.is_empty():
			taken[ability.bind] = [ability.id, item.mod_id]
			continue
		var mod_id := item.mod_id if item.mod_id != "core" else str(other[1])
		if mod_id != "core" and ability.id != other[0]:
			out.append("%s: character %s starts with two abilities on the key %s: %s and %s (the game's own: Q dash)"
				% [mod_id, who.id, ability.bind, other[0], ability.id])
	return out


## Effects a definition names by slot: {"tracer": id}.
static func _looks(mod_id: String, what: String, named: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var known: Array = Fx.BUILTIN + Content.vfx.keys()
	for slot: String in named:
		if str(named[slot]) not in known:
			out.append(_unknown(mod_id, what, "effect look", str(named[slot]), known))
	return out


static func _unknown(mod_id: String, what: String, kind: String, id: String, names: Array) -> String:
	if ContentPatches.is_gone("enemy" if kind == "boss" else kind, id):
		return ""
	return "%s: %s: unknown %s \"%s\"%s%s" % [mod_id, what, kind, id, hint(id, names), ContentPatches.blame(what)]
