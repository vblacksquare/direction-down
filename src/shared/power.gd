class_name Power
## How strong something is, in units of the balance ruler (docs/balance-units.md), one of which is a white card. It is
## only shown to the player: no rule of the game goes by it. Every thing counts by itself, so it knows nothing of how
## cards multiply each other. An ability is also told with what the cards add to it (of_grown).

## What a working of a dead star (ItemDef.variant_of) is worth over the ability it stands in for, unless it says its
## own: the usual gain of one.
const VARIANT_GAIN := 4.5
## What a further copy of an item of levels adds: half a level of one whose cards come in rarities (StatLevels.rated),
## a whole one of the others.
const POINT := 0.5
const LEVEL := 1.0
## The stats a card makes abilities stronger with: how much of it is worth one unit, and the kinds of ability (kinds)
## that gain by it.
const STATS := {
	"damage_pct": [10.0, ["damage"]], "crit_chance": [10.0, ["damage"]], "crit_mult": [0.5, ["damage"]],
	"luck": [0.15, ["damage"]], "attack_speed_pct": [10.0, ["attack"]], "cooldown_pct": [-8.0, ["cooldown"]],
	"mana_cost_pct": [-10.0, ["mana"]], "extra_rounds": [0.375, ["primary"]],
	"time_pct": [3.4, ["attack", "cooldown", "speed"]], "move_speed_pct": [14.0, ["speed"]], "move_speed": [0.7, ["speed"]],
	"jump_height": [1.2, ["jump"]], "extra_jumps": [0.8, ["jump"]],
}
## Stats that make no ability stronger: what a card gives of them is taken off the worth of its behaviour.
const BODY_STATS := {"max_health": 25.0, "armor": 4.0, "lifesteal": 8.0, "spell_lifesteal": 8.0, "mana_regen": 0.9,
	"max_mana": 20.0}
## What sets off a behaviour (ItemDef.triggers) -> the kind it makes stronger, for a card that does not say (`boosts`).
const TRIGGERS := {"damage_bonus": "damage", "hit": "damage", "ability": "cast"}
## Numbers of an inborn item that are damage it deals, if they have no unit ("burn" is a share of a burning's).
const BLOWS: Array[String] = ["damage", "wide_damage", "blast", "shot", "burn"]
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


## An ability in the hands of a body that carries `items`: what gives it and what the cards add to that (of_grown).
static func of_ability(ability: String, items: Dictionary, character: String = "") -> float:
	var out := 0.0
	for id: String in items:
		var def: ItemDef = Content.items.get(id)
		if def and def.ability == ability:
			out += of_grown(def, int(items[id]), items, character)
	return out


## An inborn ability or passive in the hands of who carries `items`: by itself at that many copies and what the cards
## among them add (boosts). 0 for one of no use to the character.
static func of_grown(def: ItemDef, copies: int, items: Dictionary, character: String = "") -> float:
	var own := of_item(def, copies, character)
	if own <= 0.0:
		return 0.0
	return boosts(def, items).reduce(func(sum: float, boost: Array) -> float: return sum + float(boost[2]), own)


## The found items that make an inborn one stronger, the strongest first: [[ItemDef, copies, what they add], ...]. A card
## that helps several abilities counts whole for each, so these do not add up to the power of a hero.
static func boosts(def: ItemDef, items: Dictionary) -> Array:
	var out: Array = []
	var gains := kinds(def)
	for id: String in items:
		var item: ItemDef = Content.items.get(id)
		if item == null or item == def or item.levels or item.innate or item.ability != "":
			continue
		var share := _boost_share(item, def, gains)
		var amount := of_item(item, int(items[id])) * share
		if amount > 0.0:
			out.append([item, int(items[id]), amount])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return out


## What an inborn item is to the cards that make abilities stronger (STATS, ItemDef.boosts): "damage" it deals damage,
## "attack" it follows attack speed, "shot" an attack that is not thrown, "cooldown" it follows cooldowns, "cast" a use of it
## is a spell, "movement" a movement skill, "primary" the attack of "extra_rounds", "mana" it costs mana, "paid" the
## same but for weapons, "jump", "speed" what is made of running. Its own id is one too, and that of what it varies.
static func kinds(def: ItemDef) -> Array[String]:
	var out: Array[String] = [def.id]
	if def.variant_of != "":
		out.append(def.variant_of)
	var ability: AbilityDef = Content.abilities.get(def.ability)
	if ability and not ability.damages().is_empty() or BLOWS.any(func(blow: String) -> bool:
			return def.values.has(blow) and (def.values[blow][2] == "" or blow == "burn")):
		out.append("damage")
	if ability == null:
		if def.stats.has("jump_height"):
			out.append("jump")
		if ["sprint", "slide", "surface_walk", "flight"].any(func(stat: String) -> bool: return def.stats.has(stat)):
			out.append("speed")
		return out
	if ability.attack:
		out.append("attack")
		if ability.weapon == null or ability.weapon.kind != "throwing":
			out.append("shot")
	elif ability.weapon == null:
		out.append("cooldown")
		out.append("movement" if ability.movement else "cast")
	if ability.extra_round() != "":
		out.append("primary")
	if ability.mana_cost > 0.0:
		out.append("mana")
		if ability.weapon == null:
			out.append("paid")
	return out


## The share, 0 to 1, of a card's power that goes to an inborn item with these `gains` (kinds): what its stats are worth to
## it, and the rest of the power, which is the card's behaviour, if that is of use to it.
static func _boost_share(item: ItemDef, def: ItemDef, gains: Array[String]) -> float:
	var root := Content.root_of(def.id)
	if def.ability != "" and (item.charges.has(def.ability)
			or Content.items.has(root) and item.charges.has((Content.items[root] as ItemDef).ability)):
		return 1.0
	if item.hidden:
		return 0.0
	var whole := of_def(item)
	if whole <= 0.0:
		return 0.0
	var here := 0.0
	var gained := 0.0
	var all := 0.0
	for stat: String in item.stats:
		var line: Array = STATS.get(stat, [BODY_STATS.get(stat, INF), []])
		var worth := float(item.stats[stat]) / float(line[0])
		all += worth
		gained += maxf(worth, 0.0)
		if line[1].any(func(kind: String) -> bool: return kind in gains):
			here += maxf(worth, 0.0)
	var told := _behaviour(item)
	if told.is_empty():
		# Nothing but stats, or a behaviour that helps no ability: the stats can't be worth more than the card.
		return here / maxf(gained if _only_stats(item) else maxf(gained, whole), 0.01)
	var reached := 0.0
	for kind: String in told:
		if kind in gains:
			reached += float(told[kind])
	return clampf((here + maxf(whole - all, 0.0) * minf(reached, 1.0)) / whole, 0.0, 1.0)


static func _only_stats(item: ItemDef) -> bool:
	return item.triggers.is_empty() and item.values.is_empty() and item.boosts == null


## {kind: share} of a card's behaviour (ItemDef.boosts).
static func _behaviour(item: ItemDef) -> Dictionary:
	if item.boosts is Dictionary:
		return item.boosts
	var out := {}
	if item.boosts is Array:
		for kind: Variant in item.boosts:
			out[str(kind)] = 1.0
	elif item.boosts == null:
		for trigger: String in item.triggers:
			if TRIGGERS.has(trigger):
				out[TRIGGERS[trigger]] = 1.0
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
