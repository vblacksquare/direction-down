class_name StatLevels
## Which numbers of an inborn item (ItemDef.levels) and of its ability a level raises, one at a time, and at what level
## each of them stands. A hero keeps his copies of the item as ever (the level he is shown) and, beside them, how many of
## those raised one number alone: {item id: {stat: times}} (Player.raised). Every other copy raises all of them, as one
## given by World.give_item or the console does, and every one in a run saved before levels went number by number.
##
## A stat is a name of the ability's `upgrades`, "charges", a stat the item's `growth` raises, or a growing number of the
## item's `values`. One of those that only tells another over again (the same numbers) goes by that one's name.

## The API version from which a mod's inborn items are raised number by number. An older mod's read every number of
## their ability at the number of copies, so a level of theirs goes on raising all of them.
const SINCE := "1.30"


## Whether a level of this item raises one number of it (else all).
static func splits(def: ItemDef) -> bool:
	if def == null or not def.levels:
		return false
	var mod := Mods.find(def.mod_id)
	return mod == null or mod.builtin or ModRequirements.compare(mod.api, SINCE) >= 0


## The level of `stat` with `copies` of the item, of which `own` ({stat: times}) raised one stat each. "" for the level
## the hero is shown: all of them.
static func level(copies: int, own: Dictionary, stat: String) -> int:
	if stat == "" or own.is_empty():
		return copies
	var single := 0
	for n: int in own.values():
		single += n
	return clampi(1 + maxi(copies - 1 - single, 0) + int(own.get(stat, 0)), 1, maxi(copies, 1))


## The stat a number of the item's `values` goes by.
static func stat_of(def: ItemDef, value_name: String) -> String:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	var v: Array = def.values.get(value_name, [0.0, 0.0])
	if ability and ability.upgrades.has(value_name) or float(v[1]) == 0.0:
		return value_name
	if ability:
		for name: String in ability.upgrades:
			if ability.upgrades[name] == v:
				return name
	for stat_id: String in def.growth:
		var first := float(def.stats.get(stat_id, def.mana_stats.get(stat_id, 0.0)))
		if is_equal_approx(float(v[0]), first) and is_equal_approx(float(v[1]), float(def.growth[stat_id])):
			return stat_id
	return value_name


## Every stat a copy of the item can raise, in the order they were written.
static func stats_of(def: ItemDef) -> Array[String]:
	var out: Array[String] = []
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		for name: String in ability.upgrades:
			if float(ability.upgrades[name][1]) != 0.0:
				out.append(name)
		if ability.charges_per_extra_copy > 0:
			out.append("charges")
	for stat_id: String in def.plain_stats() + def.mana_stats.keys():
		var stat: StatDef = Content.stats.get(stat_id)
		var rises := not is_equal_approx(def.gain(stat_id, 2), def.gain(stat_id, 1)) if not def.mana_stats.has(stat_id) \
			else not is_equal_approx(def.mana_gain(stat_id, 2), def.mana_gain(stat_id, 1))
		if stat and not stat.flag and rises and stat_id not in out:
			out.append(stat_id)
	for name: String in def.values:
		if float(def.values[name][1]) != 0.0 and stat_of(def, name) == name and name not in out:
			out.append(name)
	return out


## Whether the level after `at` makes `stat` better: it has not reached its end.
static func grows(def: ItemDef, stat: String, at: int) -> bool:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		if stat == "charges" and ability.charges_per_extra_copy > 0:
			return true
		if ability.upgrades.has(stat) and not is_equal_approx(ability.upgrade(stat, at), ability.upgrade(stat, at + 1)):
			return true
	if stat in def.plain_stats() and not is_equal_approx(def.gain(stat, at), def.gain(stat, at + 1)):
		return true
	if def.mana_stats.has(stat) and not is_equal_approx(def.mana_gain(stat, at), def.mana_gain(stat, at + 1)):
		return true
	return def.values.keys().any(func(name: String) -> bool:
		return stat_of(def, name) == stat and not is_equal_approx(def.value(name, at), def.value(name, at + 1)))


## The stats one more level could raise for a hero with `copies` of the item and `own` raised singly.
static func open(def: ItemDef, copies: int, own: Dictionary) -> Array[String]:
	return stats_of(def).filter(func(stat: String) -> bool: return grows(def, stat, level(copies, own, stat)))


## {stat: level} for every stat of the item; {} when all stand at the number of copies.
static func of_item(def: ItemDef, copies: int, raised: Dictionary) -> Dictionary:
	var out := {}
	var own: Dictionary = raised.get(def.id, {})
	if not own.is_empty():
		for stat in stats_of(def):
			out[stat] = level(copies, own, stat)
	return out


## The level of `stat` of an ability, of which the items a body carries make `copies`.
static func of_stat(ability: String, stat: String, copies: int, items: Dictionary, raised: Dictionary) -> int:
	var out := copies
	for item_id: String in raised:
		var def: ItemDef = Content.items.get(item_id)
		if stat != "" and def and def.ability == ability and items.has(item_id):
			out -= int(items[item_id]) - level(int(items[item_id]), raised[item_id], stat)
	return maxi(out, 1)


## {stat: level} of an ability for a hero with these items; {} when all stand at the number of copies.
static func of_ability(def: AbilityDef, items: Dictionary, raised: Dictionary) -> Dictionary:
	var out := {}
	if raised.is_empty():
		return out
	var copies := maxi(int(Abilities.owned(items).get(def.id, 1)), 1)
	for stat: String in def.upgrades.keys() + ["charges"]:
		out[stat] = of_stat(def.id, stat, copies, items, raised)
	return out


## What the levels raised singly on one working of an ability (`own`) become on another, `to`: those of a stat both have
## stay with it, the others are dealt out to the stats of `to` in turn, so that none is lost.
static func carried(own: Dictionary, to: ItemDef) -> Dictionary:
	var out := {}
	if not splits(to):
		return out
	var stats := stats_of(to)
	var spare := 0
	for stat: String in own:
		if stat in stats:
			out[stat] = int(own[stat])
		else:
			spare += int(own[stat])
	var at := 0
	var passed := 0
	while spare > 0 and passed < stats.size():
		var stat := stats[at % stats.size()]
		at += 1
		if grows(to, stat, 1 + int(out.get(stat, 0))):
			out[stat] = int(out.get(stat, 0)) + 1
			spare -= 1
			passed = 0
		else:
			passed += 1
	return out
