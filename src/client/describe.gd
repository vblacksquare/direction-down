class_name Describe
## Texts built from content data, so items, stats and abilities of mods are described like the
## base ones: numbers come from the definitions, translations only add words.


## 10 -> "10", 1.5 -> "1.5", 0.25 -> "0.25".
static func number(v: float) -> String:
	var text := "%.2f" % v
	return text.rstrip("0").rstrip(".") if "." in text else text


## A number with its unit; `unit` is a translation key or plain text.
static func amount(v: float, unit: String, signed: bool = false) -> String:
	var text := number(v) + (t(unit) if unit != "" else "")
	return "+" + text if signed and v > 0.0 else text


## A stat's current value as the character sheet shows it.
static func stat_value(def: StatDef, v: float) -> String:
	if def.flag:
		return t("STAT_YES" if v > 0.0 else "STAT_NO")
	return amount(v, def.unit)


## Full item description (BBCode): stat bonuses for `stacks` copies, the behaviour text with its
## numbers, the lore in italics. Parts without a translation are left out.
static func item(def: ItemDef, stacks: int) -> String:
	var lines: PackedStringArray = []
	for stat_id: String in def.stats:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat == null or stat.flag:
			continue
		var per_copy := float(def.stats[stat_id])
		var line := "%s %s" % [label(stat.name_key, stat_id), amount(per_copy * stacks, stat.unit, true)]
		if stacks > 1:
			line += " " + t("DESC_PER_COPY") % amount(per_copy, stat.unit, true)
		lines.append(line)
	var desc := t(def.desc_key)
	if desc != def.desc_key:
		lines.append(desc.format(_numbers(def, stacks)))
	var lore := t(def.lore_key)
	if lore != def.lore_key:
		lines.append("[i]%s[/i]" % lore)
	return "\n".join(lines)


## What an item just picked up does, as plain text: its short phrase, then what this copy raised and by how much,
## and with more copies than one what all of them give. The numbers come from the definition, so no item lacks
## them. Without both, the first line of the full description.
static func short(def: ItemDef, stacks: int) -> String:
	var lines: PackedStringArray = []
	var text := t(def.short_key)
	if text != def.short_key:
		lines.append(text.format(_numbers(def, stacks)))
	var gains := gained(def, stacks)
	if gains != "":
		lines.append(gains)
	if lines.is_empty():
		return RegEx.create_from_string("\\[[^\\]]*\\]").sub(item(def, stacks).split("\n")[0], "", true)
	return "\n".join(lines)


## "Бонус урона +10% (всего +30%)" for each stat one more copy raises, on one line.
static func gained(def: ItemDef, stacks: int) -> String:
	var parts: PackedStringArray = []
	for stat_id: String in def.stats:
		var stat: StatDef = Content.stats.get(stat_id)
		if stat == null or stat.flag:
			continue
		var per_copy := float(def.stats[stat_id])
		var part := "%s %s" % [label(stat.name_key, stat_id), amount(per_copy, stat.unit, true)]
		if stacks > 1:
			part += " " + t("DESC_TOTAL") % amount(per_copy * stacks, stat.unit, true)
		parts.append(part)
	return " · ".join(parts)


static func _numbers(def: ItemDef, stacks: int) -> Dictionary:
	var out: Dictionary = {}
	for name: String in def.values:
		out[name] = value_text(def, name, stacks)
	return out


## A behaviour number of an item for `stacks` copies, followed by its growth per copy if it grows.
static func value_text(def: ItemDef, name: String, stacks: int) -> String:
	var v: Array = def.values[name]
	var text := amount(def.value(name, stacks), v[2])
	if v[1] != 0.0:
		text += " " + t("DESC_PER_COPY") % amount(v[1], v[2], true)
	return text


## Ability line: cost, cooldown and charges for `stacks` copies of the items that grant it.
static func ability(def: AbilityDef, stacks: int) -> String:
	return t("DESC_ABILITY") % [number(def.mana_cost),
		amount(def.cooldown, "UNIT_SECONDS"), def.max_charges(stacks)]


## The translation of `key`, or `fallback` (an id) when there is none.
static func label(key: String, fallback: String) -> String:
	var text := t(key)
	return fallback if text == key else text


## tr() for static code: TranslationServer.translate() gives a StringName.
static func t(key: String) -> String:
	return String(TranslationServer.translate(key))
