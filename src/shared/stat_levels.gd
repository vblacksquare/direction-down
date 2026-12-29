class_name StatLevels
## Which numbers of an inborn item (ItemDef.levels) and of its ability a level raises, one at a time, and at what level
## each of them stands. A hero keeps his copies of the item as ever (the level he is shown) and, beside them, how many of
## those raised one number alone: {item id: {stat: times}} (Player.raised). Every other copy raises all of them, as one
## given by World.give_item or the console does, and every one in a run saved before levels went number by number.
##
## A copy is one point, half of what a card is worth on average: the card of a level comes in a rarity and gives its
## number the points of that rarity (rules "upgrade_<rarity>_points"), so the steps of the numbers are half a level's.
##
## A stat is a name of the ability's `upgrades`, "charges", a stat the item's `growth` raises, or a growing number of the
## item's `values`. One of those that only tells another over again (the same numbers) goes by that one's name.

## The API version from which a mod's inborn items are raised number by number. An older mod's read every number of
## their ability at the number of copies, so a level of theirs goes on raising all of them.
const SINCE := "1.30"
## The API version from which the cards of a mod's inborn items come in rarities. An older mod's steps were written for a
## whole level, so a card of theirs goes on giving one copy.
const RATED_SINCE := "1.32"
## The rarities (RarityDef) such a card comes in, the least first.
const RARITIES: Array[String] = ["white", "green", "epic", "red"]
## More copies than anybody has: what no number of them changes has reached its end.
const FAR := 1000


## Whether a level of this item raises one number of it (else all).
static func splits(def: ItemDef) -> bool:
	return def != null and def.levels and _from(def, SINCE)


## Whether the cards of this item come in rarities (else each gives one copy).
static func rated(def: ItemDef) -> bool:
	return def != null and def.levels and _from(def, RATED_SINCE)


## Whether the item is the game's own, or of a mod written for this API version or a later one.
static func _from(def: ItemDef, api: String) -> bool:
	var mod := Mods.find(def.mod_id)
	return mod == null or mod.builtin or ModRequirements.compare(mod.api, api) >= 0


## The copies a card of this rarity gives; 1 for "", a card without one.
static func points(rarity: String) -> int:
	return maxi(roundi(Dials.of("upgrade_%s_points" % rarity)), 1) if rarity in RARITIES else 1


## The rarity of a card that gives this many copies, "" for none of them.
static func rarity_of(copies: int) -> String:
	for rarity in RARITIES:
		if points(rarity) == copies:
			return rarity
	return ""


## The rarity of the card that made the copies the player has of this item now (Player.last_raised), "" if it was none.
static func last_taken(p: Player, def: ItemDef) -> String:
	var rose: Array = p.last_raised.get(def.id, [])
	if rose.size() < 3 or rose[0] != int(p.items.get(def.id, 0)) or not rated(def):
		return ""
	return rarity_of(rose[2])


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
		# Far on, not at the next copy: a whole one that grows by half a step stands still at first.
		var rises := not is_equal_approx(def.gain(stat_id, FAR), def.gain(stat_id, 1)) if not def.mana_stats.has(stat_id) \
			else not is_equal_approx(def.mana_gain(stat_id, 2), def.mana_gain(stat_id, 1))
		if stat and not stat.flag and rises and stat_id not in out:
			out.append(stat_id)
	for name: String in def.values:
		if float(def.values[name][1]) != 0.0 and stat_of(def, name) == name and name not in out:
			out.append(name)
	return out


## Whether `more` copies after `at` make `stat` better: it has not reached its end.
static func grows(def: ItemDef, stat: String, at: int, more: int = 1) -> bool:
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability:
		if stat == "charges" and ability.charges_per_extra_copy > 0:
			return true
		if ability.upgrades.has(stat) and not is_equal_approx(ability.upgrade(stat, at), ability.upgrade(stat, at + more)):
			return true
	if stat in def.plain_stats() and not is_equal_approx(def.gain(stat, at), def.gain(stat, at + more)):
		return true
	if def.mana_stats.has(stat) and not is_equal_approx(def.mana_gain(stat, at), def.mana_gain(stat, at + more)):
		return true
	return def.values.keys().any(func(name: String) -> bool:
		return stat_of(def, name) == stat and not is_equal_approx(def.value(name, at), def.value(name, at + more)))


## Whether a card of `count` points on `stat`, which stands at `at`, gives all it says: every number of the stat that can
## still grow moves by all of them, none lost past its end or, of a whole one, in rounding down.
static func takes(def: ItemDef, stat: String, at: int, count: int) -> bool:
	var numbers: Array = []
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability and ability.upgrades.has(stat):
		numbers.append(ability.upgrades[stat])
	for name: String in def.values:
		if stat_of(def, name) == stat:
			numbers.append(def.values[name])
	# The end of a stat of the item itself (ItemDef.ends) is kept like that of any number of the same shape.
	if def.ends.has(stat):
		var first := float(def.stats.get(stat, 0.0))
		var shape: Array = [first, float(def.growth.get(stat, first)), "", float(def.ends[stat])]
		if stat in def.whole:
			shape.append(true)
		numbers.append(shape)
	var any := false
	for v: Array in numbers:
		if is_equal_approx(ItemDef.value_at(v, at), ItemDef.value_at(v, at + FAR)):
			continue
		# Past its end a card would lose points: only the least card may, and of a whole number (the fifth entry) the least
		# that gets a step out of it, or the last step could never be reached.
		if v.size() > 3 and count > points(RARITIES[0]) and (v[0] + v[1] * (at + count - 1) - v[3]) * signf(v[1]) > 0.001:
			if not (v.size() > 4 and v[4]) or RARITIES.any(func(rarity: String) -> bool:
					return points(rarity) < count and ItemDef.value_at(v, at + points(rarity)) != ItemDef.value_at(v, at)):
				return false
		if is_equal_approx(ItemDef.value_at(v, at), ItemDef.value_at(v, at + count)):
			return false
		any = true
	# The charges have neither an end nor a rounding; a stat of the item may have both (ItemDef.ends, whole).
	return any or ability != null and stat == "charges" and ability.charges_per_extra_copy > 0 \
		or stat in def.plain_stats() and not is_equal_approx(def.gain(stat, at), def.gain(stat, at + count)) \
		or def.mana_stats.has(stat) and not is_equal_approx(def.mana_gain(stat, at), def.mana_gain(stat, at + count))


## The stats a card of `count` points could raise for a hero with `copies` of the item and `own` raised singly. Of an
## item without rarities: those that one more copy could.
static func open(def: ItemDef, copies: int, own: Dictionary, count: int = 1) -> Array[String]:
	return stats_of(def).filter(func(stat: String) -> bool:
		var at := level(copies, own, stat)
		return takes(def, stat, at, count) if rated(def) else grows(def, stat, at))


## The rarities a card of the item can come in for such a hero, who has room for `room` more copies.
static func rarities(def: ItemDef, copies: int, own: Dictionary, room: int) -> Array[String]:
	return RARITIES.filter(func(rarity: String) -> bool:
		return points(rarity) <= room and not open(def, copies, own, points(rarity)).is_empty())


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
		# Not only the next copy: a whole number that grows by half a step stands still at every other one.
		if grows(to, stat, 1 + int(out.get(stat, 0)), FAR):
			out[stat] = int(out.get(stat, 0)) + 1
			spare -= 1
			passed = 0
		else:
			passed += 1
	return out


## `copies` of an item and those of them that raised one number alone, counted over between a rated item's, two to a
## level, and another's, one to a level: to whole levels if `halve`, else back. Halves are rounded up over the numbers
## together, so that the hero is never worse off, though a half level may pass from one number to another.
## [copies, {stat: times}]
static func recounted(copies: int, own: Dictionary, halve: bool) -> Array:
	var whole := copies - 1
	for n: int in own.values():
		whole -= n
	var raised := {}
	var before := 0
	var gained := 0
	# "": the copies that raise every number.
	for stat: String in [""] + own.keys():
		var n := maxi(whole, 0) if stat == "" else int(own[stat])
		before += n
		var now := ceili(before / 2.0) - gained if halve else n * 2
		gained += now
		if stat != "" and now > 0:
			raised[stat] = now
	return [1 + gained, raised]
