class_name Power
## How strong something is, in units of the balance ruler (docs/balance-units.md), one of which is a white card. It is
## only shown to the player: no rule of the game goes by it. Every thing counts by itself, so it knows nothing of how
## cards multiply each other.

## What a working of a dead star (ItemDef.variant_of) is worth over the ability it stands in for, unless it says its
## own: the usual gain of one.
const VARIANT_GAIN := 4.5
## What a further copy of an item of levels adds: half a level of one whose cards come in rarities (StatLevels.rated),
## a whole one of the others.
const POINT := 0.5
const LEVEL := 1.0
## So many copies that every number with an end has reached it.
const MANY := 10000


## One copy of an item; of an inborn one, what it is at its first level.
static func of_def(def: ItemDef) -> float:
	if def.power >= 0.0:
		return def.power
	var root: ItemDef = Content.items.get(def.variant_of) if def.variant_of != "" else null
	if root:
		return of_def(root) + VARIANT_GAIN
	# The own items of elites and bosses and whatever else only carries numbers: nobody is told of them.
	if def.hidden and not def.innate and not def.levels and def.ability == "":
		return 0.0
	var rarity: RarityDef = Content.rarities.get(def.rarity)
	return rarity.power if rarity else 1.0


## So many copies of an item. Those past the most there may be, or past the end of its numbers (of an item of levels:
## of every one its cards raise), add nothing, nor does any that a character has no use for (CharacterDef.no_growth).
static func of_item(def: ItemDef, copies: int, character: String = "") -> float:
	if def == null or copies <= 0:
		return 0.0
	var who: CharacterDef = Content.characters.get(character)
	if who and Content.root_of(def.id) in who.no_growth:
		return 0.0
	if def.max_copies > 0:
		copies = mini(copies, def.max_copies)
	if def.levels:
		return of_def(def) + (_useful_levels(def, copies) - 1) * (POINT if StatLevels.rated(def) else LEVEL)
	return of_def(def) * _useful(def, copies)


## The inborn items behind an ability, among those a body carries.
static func of_ability(ability: String, items: Dictionary, character: String = "") -> float:
	var out := 0.0
	for id: String in items:
		var def: ItemDef = Content.items.get(id)
		if def and def.ability == ability:
			out += of_item(def, int(items[id]), character)
	return out


## A whole hero: its body and everything it has, {item id: copies}. An ability is counted by the item that gives it.
static func of_build(character: String, items: Dictionary) -> float:
	var who: CharacterDef = Content.characters.get(character)
	var out := who.power if who else CharacterDef.BODY_POWER
	for id: String in items:
		out += of_item(Content.items.get(id), int(items[id]), character)
	return out


static func of_hero(p: Player) -> float:
	return of_build(p.character, p.items)


## The copy from which no number of a card gets better: the later ones add nothing. All of them for a card without
## numbers that grow, whose copies its behaviour counts by itself.
static func _useful(def: ItemDef, copies: int) -> int:
	var rises := not def.plain_stats().is_empty() or not def.mana_stats.is_empty() \
		or def.values.values().any(func(v: Array) -> bool: return v[1] != 0.0)
	if rises:
		for k in range(1, copies):
			if not _rises_past(def, k):
				return k
	return copies


## The same of an item of levels, going by what its cards raise (StatLevels): the first copy and those that take each
## stat to its end. All of them where a stat has none.
static func _useful_levels(def: ItemDef, copies: int) -> int:
	var stats := StatLevels.stats_of(def)
	if stats.is_empty() or stats.any(func(stat: String) -> bool:
			return StatLevels.grows(def, stat, StatLevels.FAR, StatLevels.FAR)):
		return copies
	var most := 1
	for stat in stats:
		var at := 1
		while most < copies and StatLevels.grows(def, stat, at, StatLevels.FAR):
			at += 1
			most += 1
	return most


static func _rises_past(def: ItemDef, copies: int) -> bool:
	return def.plain_stats().any(func(id: String) -> bool:
			return not is_equal_approx(def.gain(id, copies), def.gain(id, MANY))) \
		or def.mana_stats.keys().any(func(id: String) -> bool:
			return not is_equal_approx(def.mana_gain(id, copies), def.mana_gain(id, MANY))) \
		or def.values.keys().any(func(id: String) -> bool:
			return not is_equal_approx(def.value(id, copies), def.value(id, MANY)))
