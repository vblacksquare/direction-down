class_name Describe
## Texts built from content data, so items, stats and abilities of mods are described like the
## base ones: numbers come from the definitions, translations only add words.


## 10 -> "10", 1.5 -> "1.5", 0.25 -> "0.25".
static func number(v: float) -> String:
	var text := "%.2f" % v
	return text.rstrip("0").rstrip(".") if "." in text else text


## A power (Power) as it is shown: whole without a decimal, else with one.
static func power(v: float) -> String:
	return number(snappedf(v, 0.1))


## "Power: 9 (3 each)" of an item with so many copies, or all it comes to for one that rises by levels; "" for one that
## counts for nothing.
static func power_line(def: ItemDef, copies: int, character: String = "") -> String:
	var all := Power.of_item(def, copies, character)
	if all <= 0.0:
		return ""
	if copies > 1 and not def.levels:
		return t("POWER_EACH") % [power(all), power(Power.of_def(def))]
	return t("POWER") % power(all)


## "Power: 24.5 (16.2 its own, 8.3 from items)" of an inborn item in the hands of who carries `items`; "" for one that
## counts for nothing.
static func grown_line(def: ItemDef, copies: int, items: Dictionary, character: String = "") -> String:
	var own := Power.of_item(def, copies, character)
	var all := Power.of_grown(def, copies, items, character)
	if own <= 0.0:
		return ""
	return t("POWER") % power(all) if is_equal_approx(own, all) \
		else t("POWER_GROWN") % [power(all), power(own), power(all - own)]


## The items that make an inborn one stronger and what each adds, on one line with their names in the colours of their
## rarities; "" for none. The strongest `most` of them by name, the rest, if more than one, in one sum.
static func boosts_line(def: ItemDef, items: Dictionary, most: int = 8) -> String:
	var parts: PackedStringArray = []
	var rest := 0
	var left := 0.0
	var boosts := Power.boosts(def, items)
	for boost: Array in boosts:
		if parts.size() == most and boosts.size() > most + 1:
			rest += 1
			left += float(boost[2])
			continue
		var item: ItemDef = boost[0]
		var called := label(item.name_key, item.id) + (" ×%d" % boost[1] if boost[1] > 1 else "")
		parts.append("[color=#%s]%s[/color] +%s" % [Content.rarity_color(item.rarity).to_html(false), called.replace("[", "[lb]"), power(boost[2])])
	if rest > 0:
		parts.append(t("TIP_BOOSTS_REST") % [rest, power(left)])
	return ", ".join(parts)


## A number with its unit; `unit` is a translation key or plain text.
static func amount(v: float, unit: String, signed: bool = false) -> String:
	var text := number(v) + (t(unit) if unit != "" else "")
	return "+" + text if signed and v > 0.0 else text


## A stat's current value as the character sheet shows it.
static func stat_value(def: StatDef, v: float) -> String:
	if def.flag:
		return t("STAT_YES" if v > 0.0 else "STAT_NO")
	return amount(v, def.unit)


## A stat's name for where there is little room (STAT_<ID>_SHORT), else its usual one.
static func stat_short(def: StatDef) -> String:
	var short_name := t(def.name_key + "_SHORT")
	return short_name if short_name != def.name_key + "_SHORT" else label(def.name_key, def.id)


## The first stat all copies of an item raise together, only the number: "+30%"; "" when it raises none.
static func gain(def: ItemDef, stacks: int) -> String:
	for stat_id: String in def.stats.keys() + def.mana_stats.keys():
		var stat: StatDef = Content.stats.get(stat_id)
		if stat and not stat.flag:
			return amount(def.gain(stat_id, stacks) if def.stats.has(stat_id) else def.mana_gain(stat_id, stacks), stat.unit, true)
	return ""


## Where a stat's value comes from, a line each: what it means, the base value, every item that changes it, what other
## rules add, the effects on the body now (`effects`: Player.effects), its limit.
static func stat_sources(def: StatDef, stats: Dictionary, items: Dictionary, effects: Dictionary,
		raised: Dictionary = {}) -> PackedStringArray:
	var lines: PackedStringArray = []
	var v := float(stats.get(def.id, def.default_value))
	var desc := t(def.name_key + "_DESC")
	if desc != def.name_key + "_DESC":
		lines.append(desc)
	if def.id == "armor":
		lines.append(t("STAT_ARMOR_BLOCKS") % number(snappedf(StatBlock.armor_reduction(v) * 100.0, 0.1)))
	if not def.flag:
		lines.append("%s: %s" % [t("STAT_BASE"), amount(def.default_value, def.unit)])
	var sum := def.default_value
	for item_id: String in items:
		var from: ItemDef = Content.items.get(item_id)
		if from == null or not from.stats.has(def.id) and not from.growth.has(def.id):
			continue
		var stacks := int(items[item_id])
		var gain := from.gain(def.id, StatLevels.level(stacks, raised.get(item_id, {}), def.id))
		if gain == 0.0:
			continue
		sum += gain
		var text := label(from.name_key, item_id) + (" ×%d" % stacks if stacks > 1 else "")
		if not def.flag:
			text += ": " + amount(gain, def.unit, true)
		lines.append("[color=#%s]%s[/color]" % [Content.rarity_color(from.rarity).to_html(false), text])
	for e: int in effects:
		sum += float(Effects.defs()[e].stats.get(def.id, 0.0)) * int(effects[e][1])
	# Mods change stats with World.set_modifier and in the hook "stats.compute" too. At a limit the difference is only what was cut off.
	var limited := v <= def.min_value or v >= def.max_value
	if not def.flag and not limited and not is_equal_approx(sum, v):
		lines.append("%s: %s" % [t("STAT_FROM_OTHER"), amount(v - sum, def.unit, true)])
	for e: int in effects:
		var effect_def := Effects.defs()[e]
		if effect_def.stats.has(def.id):
			var more := float(effect_def.stats[def.id]) * int(effects[e][1])
			lines.append("[color=#%s]%s: %s[/color]" % [effect_def.color.lightened(0.25).to_html(false),
				label(effect_def.name_key, effect_def.id), amount(more, def.unit, true)])
		var change := 0.0
		match def.id:
			"armor": change = effect_def.armor
			"move_speed_pct": change = effect_def.move_speed_pct
			"attack_speed_pct": change = effect_def.attack_speed_pct
		if change != 0.0:
			lines.append("[color=#%s]%s: %s[/color]" % [effect_def.color.lightened(0.25).to_html(false),
				label(effect_def.name_key, effect_def.id), amount(change * int(effects[e][1]), def.unit, true)])
	if not def.flag and def.max_value != INF:
		lines.append(t("STAT_LIMIT") % amount(def.max_value, def.unit))
	return lines


## What a status effect does to a body with this many stacks, a line each; with several also what one of them does.
static func effect(def: EffectDef, stacks: int) -> PackedStringArray:
	var lines: PackedStringArray = []
	var desc := t(def.desc_key)
	if desc != def.desc_key:
		lines.append(desc)
	var each := func(v: float, unit: String) -> String:
		return " " + t("DESC_PER_STACK") % amount(v, unit, true) if stacks > 1 else ""
	if def.stuns:
		lines.append(t("EFFECT_STUNS"))
	if def.damage_per_second > 0.0:
		lines.append(t("EFFECT_DAMAGE") % [amount(def.damage_per_second * stacks, "UNIT_PER_SECOND"),
			t("DAMAGE_TYPE_" + def.damage_type.to_upper())] + each.call(def.damage_per_second, "UNIT_PER_SECOND"))
	if def.damage_percent_per_second > 0.0:
		lines.append(t("EFFECT_DAMAGE_SHARE") % [amount(def.damage_percent_per_second * stacks, "%"),
			t("DAMAGE_TYPE_" + def.damage_type.to_upper())] + each.call(def.damage_percent_per_second, "%"))
	for part: Array in [["EFFECT_MOVE_SPEED", def.move_speed_pct, "%"], ["EFFECT_ATTACK_SPEED", def.attack_speed_pct, "%"],
			["EFFECT_HEALTH_REGEN", def.health_regen_pct, "%"], ["STAT_ARMOR", def.armor, ""],
			["EFFECT_PHYSICAL_RESIST", def.physical_resist, "%"], ["EFFECT_MAGIC_RESIST", def.magic_resist, "%"]]:
		if part[1] != 0.0:
			lines.append("%s: %s" % [t(part[0]), amount(float(part[1]) * stacks, part[2], true)] + each.call(float(part[1]), part[2]))
	for stat_id: String in def.stats:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat and not stat.flag:
			var v := float(def.stats[stat_id])
			lines.append("%s: %s" % [label(stat.name_key, stat_id), amount(v * stacks, stat.unit, true)] + each.call(v, stat.unit))
	return lines


## "Длится 20 с · складывается до 3"
static func effect_length(def: EffectDef) -> String:
	var lasts := t("TIP_LASTS") % amount(def.duration, "UNIT_SECONDS")
	return lasts + " · " + t("TIP_MAX_STACKS") % def.max_stacks if def.max_stacks > 1 else lasts


## {rule_id} in a text: what that rule stands at now.
static func _rule_numbers() -> Dictionary:
	var out := {}
	for id: String in Dials.rules():
		out[id] = number(Dials.of(id))
	return out


## Full item description (BBCode): stat bonuses for `stacks` copies, the behaviour text with its
## numbers, the lore in italics (unless `with_lore` is off). Parts without a translation are left out.
static func item(def: ItemDef, stacks: int, with_lore: bool = true) -> String:
	var lines := item_stats(def, stacks)
	var desc := item_text(def, stacks)
	if desc != "":
		lines.append(desc)
	var lore := item_lore(def)
	if with_lore and lore != "":
		lines.append("[i]%s[/i]" % lore)
	return "\n".join(lines)


## The stat bonuses of an item for `stacks` copies, a line each. by: {stat: level} of an inborn item whose levels
## raised one number alone (StatLevels.of_item); a stat not in it stands at `stacks`. The same in the functions below.
static func item_stats(def: ItemDef, stacks: int, by: Dictionary = {}) -> PackedStringArray:
	var lines: PackedStringArray = []
	for stat_id: String in def.plain_stats():
		var stat: StatDef = Content.stats.get(stat_id)
		var at := int(by.get(stat_id, stacks))
		var given := _told_gain(def, stat_id, at) - float(def.price.get(stat_id, 0.0))
		if stat == null or stat.flag or is_zero_approx(given):
			continue
		var line := "%s %s" % [label(stat.name_key, stat_id), amount(given, stat.unit, true)]
		if at > 1:
			line += " " + t("DESC_PER_COPY") % amount(def.gain(stat_id, at) - def.gain(stat_id, at - 1), stat.unit, true)
		lines.append(line)
	for stat_id: String in def.mana_stats:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat:
			lines.append(t("DESC_FULL_MANA") % [label(stat.name_key, stat_id),
				amount(def.mana_gain(stat_id, int(by.get(stat_id, stacks))), stat.unit, true)])
	return lines


## What an item gives to a stat, as a line tells it: the slide's own speed is in its text, so only what was raised above it.
static func _told_gain(def: ItemDef, stat_id: String, copies: int) -> float:
	var own := float(def.stats.get(stat_id, 0.0)) if stat_id == "slide_speed" and def.stats.has("slide") else 0.0
	return def.gain(stat_id, copies) - own if copies > 0 else 0.0


## What an item does beyond its stats, with its numbers; "" when it says nothing.
static func item_text(def: ItemDef, stacks: int, by: Dictionary = {}) -> String:
	var desc := t(def.desc_key)
	# A number that levels have brought down to nothing may change the whole text: ITEM_<ID>_DESC_NO_<NAME>.
	for name: String in def.values:
		var key := "ITEM_%s_DESC_NO_%s" % [def.id.to_upper(), name.to_upper()]
		var at := int(by.get(StatLevels.stat_of(def, name), stacks))
		if float(def.values[name][0]) != 0.0 and is_zero_approx(def.value(name, at)) and t(key) != key:
			desc = t(key)
	var parts: PackedStringArray = []
	if desc != def.desc_key:
		parts.append(desc.format(_numbers(def, stacks, by)).format(_rule_numbers()))
	# A number that levels raise from nothing has a sentence of its own, told once there is something to tell:
	# ITEM_<ID>_WITH_<NAME>, else that of the item it is a variation of, else WITH_<NAME>.
	for name: String in def.values:
		if float(def.values[name][0]) != 0.0:
			continue
		var key := "ITEM_%s_WITH_%s" % [def.id.to_upper(), name.to_upper()]
		if t(key) == key:
			key = "ITEM_%s_WITH_%s" % [Content.root_of(def.id).to_upper(), name.to_upper()]
		if t(key) == key:
			key = "WITH_" + name.to_upper()
		var at := int(by.get(StatLevels.stat_of(def, name), stacks))
		if t(key) != key and def.value(name, at) != 0.0:
			parts.append(t(key).format(_numbers(def, stacks, by)))
	if not def.price.is_empty():
		parts.append(price(def))
	return " ".join(parts)


## What an item takes in return for what it gives (ItemDef.price): "Взамен: броня −10."
static func price(def: ItemDef) -> String:
	var parts: PackedStringArray = []
	for stat_id: String in def.price:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat:
			parts.append("%s %s" % [label(stat.name_key, stat_id), amount(float(def.price[stat_id]), stat.unit, true)])
	return t("DESC_PRICE") % ", ".join(parts)


static func item_lore(def: ItemDef) -> String:
	var lore := t(def.lore_key)
	return lore if lore != def.lore_key else ""


## What an item just picked up does, as plain text: its short phrase, then what this copy raised and by how much,
## and with more copies than one what all of them give. The numbers come from the definition, so no item lacks
## them. Without both, the first line of the full description. Of a further copy of an inborn item: what it has raised;
## hero: the stats of who took it (ability_upgrades). by, stat and copies: see risen.
static func short(def: ItemDef, stacks: int, hero: Dictionary = {}, by: Dictionary = {}, stat: String = "",
		copies: int = 1) -> String:
	var lines: PackedStringArray = []
	if def.levels and stacks > 1:
		return risen(def, stacks, hero, by, stat, copies)
	var text := t(def.short_key)
	if text != def.short_key:
		lines.append(text.format(_numbers(def, stacks)))
	var gains := gained(def, stacks)
	if gains != "":
		lines.append(gains)
	if lines.is_empty():
		return plain(item(def, stacks).split("\n")[0])
	return "\n".join(lines)


## A text without its BBCode.
static func plain(text: String) -> String:
	return RegEx.create_from_string("\\[[^\\]]*\\]").sub(text, "", true)


## "Бонус урона +10% (всего +30%)" for each stat one more copy raises, on one line.
static func gained(def: ItemDef, stacks: int) -> String:
	var parts: PackedStringArray = []
	for stat_id: String in def.plain_stats():
		var stat: StatDef = Content.stats.get(stat_id)
		var more := _told_gain(def, stat_id, stacks) - _told_gain(def, stat_id, stacks - 1)
		if stat == null or stat.flag or more == 0.0:
			continue
		var part := "%s %s" % [label(stat.name_key, stat_id), amount(more, stat.unit, true)]
		if stacks > 1:
			part += " " + t("DESC_TOTAL") % amount(def.gain(stat_id, stacks), stat.unit, true)
		parts.append(part)
	return " · ".join(parts)


static func _numbers(def: ItemDef, stacks: int, by: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	for name: String in def.values:
		out[name] = value_text(def, name, stacks if by.is_empty() else int(by.get(StatLevels.stat_of(def, name), stacks)))
	return out


## A sum of gold as this planet pays it, any other number as it is.
static func _shown(def: ItemDef, name: String, v: float) -> float:
	return MapObjects.card_gold(v) if name in def.gold_values else v


## A behaviour number of an item for `stacks` copies, followed by its growth per copy if it grows. What an inborn item
## gains has lines of its own (skill_upgrades).
static func value_text(def: ItemDef, name: String, stacks: int) -> String:
	var v: Array = def.values[name]
	var text := amount(_shown(def, name, def.value(name, stacks)), v[2])
	if v[1] != 0.0 and not def.levels:
		text += " " + t("DESC_PER_COPY") % amount(_shown(def, name, v[1]), v[2], true)
	return text


## Ability line: cost, cooldown and charges for `stacks` copies of the items that grant it, then its numbers.
static func ability(def: AbilityDef, stacks: int) -> String:
	if def.weapon:
		return weapon(def, stacks)
	var parts: PackedStringArray = [t("DESC_ABILITY") % [number(def.at("mana_cost", stacks, def.mana_cost)),
		amount(Abilities.cooldown_of(def, {}, stacks), "UNIT_SECONDS"), def.max_charges(stacks)]]
	parts.append_array(fact_parts(def, 1.0, stacks))
	return " · ".join(parts)


## How many times its own damage a blow of this hero deals: the "damage_pct" stat and the dial, as Combat.deal has
## them. `hero`: Player.stats; empty (no run: the menu) for the damage as it is.
static func damage_mult(hero: Dictionary) -> float:
	if hero.is_empty():
		return 1.0
	return maxf(1.0 + float(hero.get("damage_pct", 0.0)) / 100.0, 0.0) * Dials.of("player_damage")


static func _damage(v: float, mult: float) -> String:
	return number(snappedf(v * mult, 0.1))


## The numbers of an ability for `stacks` copies, a line each. Its mana and its cooldown are told apart from them.
## mult: see damage_mult. rounds: the hero's stat "extra_rounds". more: see Abilities.more_charges.
static func ability_stats(def: AbilityDef, stacks: int, mult: float = 1.0, rounds: int = 0, more: int = 0,
		by: Dictionary = {}) -> PackedStringArray:
	var lines: PackedStringArray = []
	var parts := weapon_parts(def, stacks, mult, rounds, more, by) if def.weapon else PackedStringArray()
	parts.append_array(fact_parts(def, mult, stacks, by))
	if rounds > 0 and def.extra_round() == "repeat":
		parts.append(t("WEAPON_REPEATS") % [mini(rounds, Abilities.MAX_REPEATS), amount(Abilities.REPEAT_SHARE * 100.0, "%")])
	for part in parts:
		lines.append(part[0].to_upper() + part.substr(1))
	var charges := def.max_charges(int(by.get("charges", stacks)), 0, more)
	if def.weapon == null and charges > 1:
		lines.append("%s: %d" % [t("UPGRADE_CHARGES"), charges])
	return lines


## AbilityDef.facts, each as words with its number at this level.
static func fact_parts(def: AbilityDef, mult: float = 1.0, at_level: int = 1, by: Dictionary = {}) -> PackedStringArray:
	var parts: PackedStringArray = []
	for fact in def.facts:
		var name := str(fact.name)
		var v := def.at(name, int(by.get(name, at_level)), float(fact.value))
		if v == 0.0 and def.upgrades.has(name):
			continue  # what no level has raised yet is not told
		var text := _damage(v, mult) if bool(fact.get("damage", name == "damage")) else number(snappedf(v, 0.01))
		var unit := str(fact.get("unit", ""))
		if unit != "":
			text += t(unit)
		if int(fact.get("count", 1)) > 1:
			text = "%d×%s" % [int(fact.count), text]
		var own := "ABILITY_%s_%s" % [def.id.to_upper(), name.to_upper()]
		var words := label(own, label("FACT_" + name.to_upper(), name + " %s"))
		parts.append(words % text if "%s" in words else "%s %s" % [words, text])
	return parts


## A weapon's line: its class, damage and what that class is played with.
static func weapon(def: AbilityDef, stacks: int) -> String:
	var parts := weapon_parts(def, stacks)
	parts.append_array(fact_parts(def, 1.0, stacks))
	var cost := def.at("mana_cost", stacks, def.mana_cost)
	if cost > 0.0:
		var beam := def.weapon.kind == "beam"
		parts.append(t("WEAPON_MANA_SECOND" if beam else "WEAPON_MANA") % number(cost / (def.weapon.interval if beam else 1.0)))
	return " · ".join(parts)


static func weapon_parts(def: AbilityDef, stacks: int, mult: float = 1.0, rounds: int = 0, more: int = 0,
		by: Dictionary = {}) -> PackedStringArray:
	var w := def.weapon
	var sec := func(v: float) -> String: return amount(v, "UNIT_SECONDS")
	var parts: PackedStringArray = [t("WEAPON_CLASS_" + w.kind.to_upper())]
	# What the wielder's own stats add to it, in a second for a beam.
	var times := 1.0 / w.interval if w.kind == "beam" else 1.0
	var own := def.at("damage", int(by.get("damage", stacks)), w.damage)
	var far := amount(def.weapon_reach(int(by.get("reach", stacks))), "UNIT_METRES")
	var scaled := ""
	for stat_id: String in w.scaling:
		var stat: StatDef = Content.stats.get(stat_id)
		var per := float(w.scaling[stat_id])
		# Levels of "mana_share" raise what the weapon takes of the stats, in proportion.
		if def.upgrades.has("mana_share"):
			per *= def.upgrade("mana_share", int(by.get("mana_share", stacks))) / def.upgrade("mana_share", 1)
		scaled += " " + t("WEAPON_SCALING") % [_damage(per * times * 100.0, mult),
			label(stat.name_key, stat_id) if stat else stat_id]
	match w.kind:
		"shotgun":
			parts.append(t("WEAPON_DAMAGE") % (_damage(own, mult) + ("×%d" % w.pellets if w.pellets > 1 else "") + scaled))
		"bow":
			# The weakest shot to the fully drawn one.
			parts.append(t("WEAPON_DAMAGE") % (_damage(own * w.min_power, mult) + "–" + _damage(own, mult) + scaled))
		"beam":
			# It pulses many times a second: what it deals in one is what matters.
			parts.append(t("WEAPON_DAMAGE_SECOND") % (_damage(own * times, mult) + scaled))
		_:
			parts.append(t("WEAPON_DAMAGE") % (_damage(own, mult) + scaled))
	if w.magazine > 0:
		parts.append(t("WEAPON_MAGAZINE") % def.max_charges(int(by.get("charges", stacks)), rounds, more))
	match w.kind:
		"throwing":
			parts.append(t("WEAPON_DRAW") % sec.call(w.draw_time))
			parts.append(t("WEAPON_THROW") % sec.call(w.throw_time))
			if w.charge_time > 0.0:
				parts.append(t("WEAPON_THROW_CHARGE") % [sec.call(def.charge_at(int(by.get("charge_time", stacks)))),
					number(w.charge_speed)])
		"shotgun":
			parts.append(t("WEAPON_INTERVAL") % sec.call(w.interval))
			parts.append(t("FACT_RANGE") % far)
		"bow":
			parts.append(t("WEAPON_CHARGE") % sec.call(w.charge_time))
			parts.append(t("WEAPON_INTERVAL") % sec.call(w.interval))
			if w.pierce > 0:
				parts.append(t("WEAPON_PIERCE") % w.pierce)
		"beam":
			parts.append(t("FACT_RANGE") % far)
			if w.ramp_damage != 1.0:
				parts.append(t("WEAPON_RAMP") % [number(w.ramp_damage), sec.call(w.ramp_time)])
			if w.heat_time > 0.0:
				parts.append(t("WEAPON_HEAT") % sec.call(w.heat_time))
				parts.append(t("WEAPON_COOL") % sec.call(w.cool_time))
	var flies: ProjectileDef = Content.projectiles.get(w.projectile)
	if flies:
		parts.append(t("WEAPON_SPEED") % amount(flies.speed, "UNIT_METRES_PER_SECOND"))
	if w.magazine > 0:
		parts.append(t("WEAPON_RELOAD_ONE" if w.reload_single else "WEAPON_RELOAD") % sec.call(def.reload_at(int(by.get("reload", stacks)))))
	return parts


static func level(n: int) -> String:
	return t("HUD_LEVEL") % n


## What the next level of an ability improves and by how much, a line each: its `upgrades`, its charges and the
## stats of the innate items that grant it. Empty when a level changes nothing. hero: the stats of who has it, for the
## damage and the cooldown with their bonuses; empty for them as they are. raised: Player.raised.
static func ability_upgrades(def: AbilityDef, items: Dictionary, hero: Dictionary = {},
		raised: Dictionary = {}) -> PackedStringArray:
	var now := maxi(int(Abilities.owned(items).get(def.id, 1)), 1)
	var by := StatLevels.of_ability(def, items, raised)
	var lines := _upgrade_lines(_ability_growth(def, now, [0, 1], hero, by))
	for item_id: String in items:
		var granting: ItemDef = Content.items.get(item_id)
		if granting and granting.hidden and granting.ability == def.id:
			lines.append_array(skill_upgrades(granting, int(items[item_id]), StatLevels.of_item(granting, int(items[item_id]), raised)))
	return lines


## The same for what works by itself (jump, slide): the stats and the numbers each further copy of its item raises.
static func skill_upgrades(def: ItemDef, stacks: int, by: Dictionary = {}) -> PackedStringArray:
	return _upgrade_lines(_item_growth(def, stacks, [0, 1], by))


## What the last copies of an inborn item have raised, on one line: "Урон 60 → 72 · Перезарядка 3 → 2.8 с". stacks: the
## copies with them; copies: how many came at once. by: the levels as they are now; stat: the one they raised, "" if they
## raised them all.
static func risen(def: ItemDef, stacks: int, hero: Dictionary = {}, by: Dictionary = {}, stat: String = "",
		copies: int = 1) -> String:
	return _one_line(def, stacks, [-copies, 0], hero, by, stat)


## The same before it is taken: what `copies` more would raise for who has `stacks` of them, `stat` alone or all.
static func rise(def: ItemDef, stacks: int, hero: Dictionary = {}, by: Dictionary = {}, stat: String = "",
		copies: int = 1) -> String:
	return _one_line(def, stacks, [0, copies], hero, by, stat)


static func _one_line(def: ItemDef, stacks: int, step: Array, hero: Dictionary, by: Dictionary, stat: String) -> String:
	var grown: Array = []
	var ability_def: AbilityDef = Content.abilities.get(def.ability)
	if ability_def:
		grown.append_array(_ability_growth(ability_def, stacks, step, hero, by, stat))
	grown.append_array(_item_growth(def, stacks, step, by, stat))
	var parts: PackedStringArray = []
	for g: Array in grown:
		parts.append("%s %s" % [g[0], ("%s → %s" % [number(g[1]), amount(g[2], g[3])]).replace(" ", "\u00a0")])
	return " · ".join(parts)


## What an ability has more of a level on: [name, then, now, unit] each. A stat stands at by[stat], else at `at`;
## `step`: the two levels compared, counted from there. only: that stat alone, "" for all.
static func _ability_growth(def: AbilityDef, at: int, step: Array, hero: Dictionary, by: Dictionary,
		only: String = "") -> Array:
	var out: Array = []
	var blows := ["damage"]
	for fact in def.facts:
		if bool(fact.get("damage", false)):
			blows.append(str(fact.name))
	for name: String in def.upgrades:
		if only != "" and name != only:
			continue
		var from := int(by.get(name, at)) + int(step[0])
		var to := int(by.get(name, at)) + int(step[1])
		var was := def.upgrade(name, from)
		var is_now := def.upgrade(name, to)
		if name == "cooldown":
			was = Abilities.cooldown_of(def, hero, from)
			is_now = Abilities.cooldown_of(def, hero, to)
		elif name == "mana_cost":
			# A beam's pulse says nothing here either.
			var times := 1.0 / def.weapon.interval if def.weapon and def.weapon.kind == "beam" else 1.0
			was = Abilities.cost_of(def, hero, from) * times
			is_now = Abilities.cost_of(def, hero, to) * times
		elif name == "charge_time" and def.weapon:
			was = def.charge_at(from)
			is_now = def.charge_at(to)
		elif name in blows:
			# A beam's pulse says nothing: what it deals in a second does, as in its own line.
			var times := damage_mult(hero) * (1.0 / def.weapon.interval if name == "damage" and def.weapon and def.weapon.kind == "beam" else 1.0)
			was = snappedf(was * times, 0.1)
			is_now = snappedf(is_now * times, 0.1)
		if not is_equal_approx(was, is_now):
			var own := "ABILITY_%s_UP_%s" % [def.id.to_upper(), name.to_upper()]
			out.append([label(own, label("UPGRADE_" + name.to_upper(), name)), was, is_now, def.upgrades[name][2]])
	if only in ["", "charges"]:
		var held := int(by.get("charges", at))
		var before := def.max_charges(held + int(step[0]))
		var after := def.max_charges(held + int(step[1]))
		if before != after:
			out.append([t("UPGRADE_CHARGES"), before, after, ""])
	return out


## The same for the copies of an item: its stats, those that follow the mana as they are when it is full, and the numbers
## of its behaviour. Those of an item that grants an ability are the ability's to tell, but for its own.
static func _item_growth(def: ItemDef, at: int, step: Array, by: Dictionary, only: String = "") -> Array:
	var out: Array = []
	for stat_id: String in def.plain_stats():
		var stat: StatDef = Content.stats.get(stat_id)
		if stat and not stat.flag and only in ["", stat_id]:
			var held := int(by.get(stat_id, at))
			# A number of `values` named after the stat tells the whole of it, what a body has without the item too.
			var whole := def.levels and def.values.has(stat_id)
			# A line of levels may call the stat otherwise: UPGRADE_STAT_<ID>.
			out.append([label("UPGRADE_STAT_" + stat_id.to_upper(), label(stat.name_key, stat_id)),
				def.value(stat_id, held + int(step[0])) if whole else def.gain(stat_id, held + int(step[0])),
				def.value(stat_id, held + int(step[1])) if whole else def.gain(stat_id, held + int(step[1])), stat.unit])
	for stat_id: String in def.mana_stats:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat and only in ["", stat_id]:
			var held := int(by.get(stat_id, at))
			out.append([label(stat.name_key, stat_id), def.mana_gain(stat_id, held + int(step[0])),
				def.mana_gain(stat_id, held + int(step[1])), stat.unit])
	var ability_def: AbilityDef = Content.abilities.get(def.ability)
	if def.hidden or only != "":
		for name: String in def.values:
			var stat := StatLevels.stat_of(def, name)
			if only != "" and stat != only or ability_def and (only == "" or ability_def.upgrades.has(name)):
				continue
			var own := "ITEM_%s_UP_%s" % [def.id.to_upper(), name.to_upper()]
			# One without a name is a number that a stat above has told already.
			if only != "" and not out.is_empty():
				continue
			if only != "" or t(own) != own or t("UPGRADE_" + name.to_upper()) != "UPGRADE_" + name.to_upper():
				var held := int(by.get(stat, at))
				out.append([label(own, label("UPGRADE_" + name.to_upper(), name)),
					_shown(def, name, def.value(name, held + int(step[0]))),
					_shown(def, name, def.value(name, held + int(step[1]))), def.values[name][2]])
	return out.filter(func(g: Array) -> bool: return not is_equal_approx(g[1], g[2]))


## "Урон: 50 → 55 (+5 за уровень)" for each.
static func _upgrade_lines(grown: Array) -> PackedStringArray:
	var lines: PackedStringArray = []
	for g: Array in grown:
		lines.append("%s: %s → %s %s" % [g[0], amount(g[1], g[3]), amount(g[2], g[3]),
			t("DESC_PER_LEVEL") % amount(g[2] - g[1], g[3], true)])
	return lines


## The translation of `key`, or `fallback` (an id) when there is none.
static func label(key: String, fallback: String) -> String:
	var text := t(key)
	return fallback if text == key else text


## An enemy's name, an elite's with its epithet in front: "Трусливый Шкребунок". `elite` may be null.
## An epithet may have a form for each gender, "masculine|feminine|neuter"; the text <enemy's name key>_GENDER
## ("m", "f" or "n", masculine without one) says which the enemy takes.
static func enemy_name(enemy: EnemyDef, elite: EliteDef) -> String:
	var name := label(enemy.name_key, enemy.id)
	if elite == null:
		return name
	var forms := label(elite.name_key, elite.id).split("|")
	var form := maxi(["m", "f", "n"].find(t(enemy.name_key + "_GENDER")), 0)
	return "%s %s" % [forms[form] if form < forms.size() else forms[0], name]


## tr() for static code: TranslationServer.translate() gives a StringName.
static func t(key: String) -> String:
	return String(TranslationServer.translate(key))
