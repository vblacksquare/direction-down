class_name ItemDef
extends RefCounted
## A stackable item. Plain stat bonuses go into `stats` (value per copy, linear stacking);
## behaviour (on-hit effects etc.) is added by the owning mod through hooks.
## The same items work on players and on enemies.

## No limit on the copies a player takes (room).
const NO_LIMIT := 1 << 30
## The "unit" of a growing number that is counted, not measured: it is a whole one at every level.
const WHOLE := "#"
const TRIGGERS: Array[String] = ["damage_bonus", "hit", "kill", "ability", "land", "tick", "dying", "hurt", "guard", "loot",
	"heal_bonus", "heal", "afflict"]

var id := ""
var name_key := ""
## A short phrase shown when the item is picked up (the full description is on the character sheet).
var short_key := ""
var desc_key := ""
var lore_key := ""
var rarity := "white"
## How strong one copy is, in units of the balance ruler (docs/balance-units.md); of an inborn item, what it is at its
## first level. Below 0: not said, and Power takes what stands in for it (Power.of_def). It is only shown: no rule of
## the game goes by it.
var power := -1.0
## Which of a hero's abilities its behaviour makes stronger, for the power they are shown with (Power.boosts): kinds of
## Power.kinds or ids of inborn items, each with its share of the behaviour, {"damage": 0.5, "attack": 0.5}; a list
## gives each the whole of it. null: told by its triggers. Its stats need no word here. Only shown, like `power`.
var boosts: Variant = null
## Id of the pack of cards it belongs to (PackDef). Whatever chests or the director give is in one; "" is for
## what only elites and bosses have.
var pack := ""
## stat id -> value added per copy.
var stats: Dictionary = {}
## Stat id -> value added per copy while the owner's mana is full. The bonus follows the mana in a straight line
## (mana_share): nothing at `mana_neutral`, a penalty below it. Players only; not for max_health and max_mana.
var mana_stats: Dictionary = {}
## The share of max mana (0 to 1) at which `mana_stats` give nothing.
var mana_neutral := 0.0
## Stat id -> what each copy after the first adds, for the stats where that is not the same as the first copy's number
## in `stats` or `mana_stats` (gain, mana_gain): {"jump_height": 0.25} of an item that gives a jump of 1.5 metres. A
## stat named only here starts to grow with the second copy.
var growth: Dictionary = {}
## Where what the copies give a stat has an end: {stat: the most gain() of it gets to}, {"jump_height": 6.3}.
var ends: Dictionary = {}
## Stats that are counted, not measured: gain() rounds them down (half a step of one a copy: {"extra_jumps": 0.5}).
var whole: Array = []
## What it takes from its owner in return: {stat: amount}, the same however many copies there are. Counted in `stats`
## besides, and told apart from them at the end of the item's text.
var price: Dictionary = {}
## Numbers of the item's behaviour: name -> [first copy, each further copy, unit, the number it stops at]; the last one
## may be left out, then it has no end. The mod's code reads them with value() and the description shows them through
## {name} in its text, so both always agree.
var values: Dictionary = {}
## The names among `values` that are sums of gold: they stand for the first planet, and the texts show them as they are
## paid on the planet in hand (MapObjects.card_gold), as Trigger.pay pays them: times the pay step.
var gold_values: Array = []
## Status effects the owner's damage leaves on enemies: effect id -> stacks. Only described, in the tips of this item
## and of the owner's abilities that reach enemies (AbilityDef.reach); the mod's code applies them.
var hit_effects: Dictionary = {}
## What the item does, by what sets it off: trigger name -> func(t: ItemTriggers.Trigger). Server only; the names are
## TRIGGERS and the class ItemTriggers says when each is called.
var triggers: Dictionary = {}
## Id of another item whose copies the HUD counts on this one's icon, "" for none: what a passive has gathered so far.
var counts := ""
## Id of the active ability this item grants, or "".
var ability := ""
## Ability id -> how many more charges of it each copy gives an owner who has that ability, without raising its level:
## {"dash": 1} for a second dash in a row.
var charges: Dictionary = {}
## Ids of the telegraphed attacks (EnemyAttackDef) an enemy carrying this item uses; players get nothing from it.
var enemy_attacks: Array = []
## Whether the director may give this item to enemies.
var enemy_allowed := true
## Put away: chests, terminals and the director don't give it and the lists of items leave it out, but it still works for
## whoever has it (a saved run, a character of a mod, the console). A mod brings one back with api.patch, see docs.
var archived := false
## Whether chests may give it. Off for a character's own weapons (CharacterDef.items).
var chest_allowed := true
## Its copies are levels: it is among what a hero chooses from when he gains a level (Experience), if he has it. How the
## inborn abilities grow; a further copy makes their numbers better (`growth`, `values`, AbilityDef.upgrades).
var levels := false
## Id of the inborn item it is another working of (ModApi.variation): a shard of a dead star puts it in that one's place,
## with the levels that one had (Variations). "" for everything else.
var variant_of := ""
## A shard of a dead star: whoever holds a copy may give it, with one of his inborn abilities, for a variation of that
## ability (Variations).
var reforges := false
## Copies of it that every living player is thrown when a boss, not a mini-boss, falls.
var boss_drop := 0
## What `boss_drop` leaves is not thrown from the boss but handed to every player once the party has left the planet
## (Variations). True for a `reforges` item unless it says otherwise.
var aboard := false
## Not shown to the player as an item: not on the HUD's item strip, in the character sheet or as a pickup.
## For what the game gives by itself, like the movement skills, weapons and the elites' own items. Off by default in chests and on enemies.
## One that is in a pack is still shown in the item browser, and in the character sheet apart from the items
## found (Content.inborn_items): that is how the inborn abilities are.
var hidden := false
## Every character starts every run with one copy, whatever its own starting items (CharacterDef.items).
var innate := false
## Whether a player can drop a copy for others (Pickups.can_drop also keeps back starting weapons).
var droppable := true
## The most copies a player can hold, 0 for no limit. Chests, pickups, gifts and World.give_item keep to it; enemies
## and a character's starting items do not.
var max_copies := 0
## CharacterDef ids of the only characters that may take it; empty for anyone. The same ways as max_copies.
var characters: Array = []
## Where a player wears it (MountPoints): point names, the first free one is taken; "knee" means both knees.
## An item without any, or whose places are all taken, is not shown on him.
var mounts: Array = []
## Areas of the player's body and weapon it lets sparks rise from ("leg.L", "blade_edge"; see MountPoints), and
## their colour (transparent: the rarity's).
var particles: Array = []
var particle_color := Color(0, 0, 0, 0)
## func(world: World, info: Dictionary) -> Node3D. Clients, looks only: drawn as this node where it lies and where it
## is worn (`mounts`), in place of the picture and the placeholders (docs/modding.md, "A node of your own").
var view := Callable()
## func(world: World, info: Dictionary) -> Node3D. Clients, looks only: what a hero wears at the item's place (`mounts`),
## before `view`; where the item lies it keeps its picture (docs/modding.md, "Accessories").
var worn_view := Callable()
## The models `worn_view` takes its look from ("res://….glb"), read while a match loads instead of as the first one is
## picked up.
var worn_files: Array = []
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	var key := "ITEM_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	short_key = str(d.get("short_key", key + "_SHORT"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	lore_key = str(d.get("lore_key", key + "_LORE"))
	rarity = str(d.get("rarity", "white"))
	power = float(d.get("power", power))
	boosts = d.get("boosts")
	pack = str(d.get("pack", ""))
	stats = d.get("stats", {})
	mana_stats = d.get("mana_stats", {})
	mana_neutral = clampf(float(d.get("mana_neutral", mana_neutral)), 0.0, 0.99)
	growth = d.get("growth", {})
	ends = d.get("ends", {})
	whole = d.get("whole", [])
	price = d.get("price", {})
	if not price.is_empty():
		var own := stats
		stats = own.duplicate()
		growth = growth.duplicate()
		for stat: String in price:
			growth[stat] = float(growth.get(stat, own.get(stat, 0.0)))
			stats[stat] = float(own.get(stat, 0.0)) + float(price[stat])
	values = read_values(d.get("values", {}))
	gold_values = d.get("gold_values", [])
	hidden = bool(d.get("hidden", false))
	innate = bool(d.get("innate", false))
	droppable = bool(d.get("droppable", true))
	enemy_allowed = bool(d.get("enemy_allowed", not hidden))
	chest_allowed = bool(d.get("chest_allowed", not hidden))
	levels = bool(d.get("levels", false))
	variant_of = FormerIds.today(str(d.get("variant_of", "")))
	reforges = bool(d.get("reforges", false))
	boss_drop = maxi(int(d.get("boss_drop", 0)), 0)
	aboard = bool(d.get("aboard", reforges))
	archived = bool(d.get("archived", false))
	if archived:
		enemy_allowed = false
		chest_allowed = false
		levels = false
	hit_effects = d.get("hit_effects", {})
	triggers = d.get("triggers", {})
	counts = str(d.get("counts", ""))
	ability = str(d.get("ability", ""))
	charges = d.get("charges", charges)
	max_copies = maxi(int(d.get("max_copies", 0)), 0)
	characters = (d.get("characters", []) as Array).map(func(c: Variant) -> String: return FormerIds.hero(str(c)))
	mounts = d.get("mounts", [])
	particles = d.get("particles", [])
	particle_color = d.get("particle_color", particle_color)
	view = d.get("view", view)
	worn_view = d.get("worn_view", worn_view)
	worn_files = d.get("worn_files", worn_files)
	enemy_attacks = d.get("enemy_attacks", [])
	mod_id = p_mod_id


## How many more copies a player of `character` that holds `have` of them may take (characters, max_copies).
func room(character: String, have: int) -> int:
	if not characters.is_empty() and character not in characters:
		return 0
	return maxi(max_copies - have, 0) if max_copies > 0 else NO_LIMIT


## Whether one more copy after `have` makes any number of the item better: a stat or one of its `values` that has not
## reached its end. What its ability gains is the ability's (AbilityDef.grows_at).
func grows_at(have: int) -> bool:
	return plain_stats().any(func(id: String) -> bool: return not is_equal_approx(gain(id, have), gain(id, have + 1))) \
		or mana_stats.keys().any(func(id: String) -> bool: return not is_equal_approx(mana_gain(id, have), mana_gain(id, have + 1))) \
		or values.keys().any(func(id: String) -> bool: return not is_equal_approx(value(id, have), value(id, have + 1)))


## What this many copies add to a stat all the time (`stats` and `growth`).
func gain(stat_id: String, copies: int) -> float:
	var out := _grown(stats, stat_id, copies, growth.has(stat_id) and not mana_stats.has(stat_id))
	if ends.has(stat_id):
		out = minf(out, float(ends[stat_id]))
	return floorf(out + 0.001) if stat_id in whole else out


## What this many copies add to a stat while the owner's mana is full (`mana_stats` and `growth`).
func mana_gain(stat_id: String, copies: int) -> float:
	return _grown(mana_stats, stat_id, copies, growth.has(stat_id))


func _grown(from: Dictionary, stat_id: String, copies: int, apart: bool) -> float:
	if copies <= 0:
		return 0.0
	var one := float(from.get(stat_id, 0.0))
	return one + float(growth[stat_id]) * (copies - 1) if apart else one * copies


## The stats gain() is about: those of `stats`, then those that only `growth` names.
func plain_stats() -> Array:
	if growth.is_empty():
		return stats.keys()
	return stats.keys() + growth.keys().filter(func(id: String) -> bool: return not stats.has(id) and not mana_stats.has(id))


## What part of `mana_stats` the owner gets with this share of his mana left: 1 when full, below 0 under `mana_neutral`.
## An item whose levels move that share has it as a value too, "mana_neutral" (percent): `level` is that of it.
func mana_share(full: float, level: int = 1) -> float:
	var neutral := minf(value("mana_neutral", level) / 100.0, 0.99) if values.has("mana_neutral") else mana_neutral
	return (clampf(full, 0.0, 1.0) - neutral) / (1.0 - neutral)


## A behaviour number for this many copies (linear: the first copy's value plus the per-copy step, up to its end).
func value(name: String, stacks: int) -> float:
	return value_at(values.get(name, [0.0, 0.0, ""]), stacks)


## A mod's {name: [first, each further, unit, end]} (or just a number) with every part filled in; the end only where
## there is one. A whole one (WHOLE) has a fifth part.
static func read_values(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for name: String in raw:
		var v: Variant = raw[name]
		if v is Array and not v.is_empty():
			out[name] = [float(v[0]), float(v[1]) if v.size() > 1 else 0.0, str(v[2]) if v.size() > 2 else ""]
			if v.size() > 3:
				out[name].append(float(v[3]))
			if out[name][2] == WHOLE:
				# Counted, not measured: [.., no unit, its end or none, true].
				out[name] = [out[name][0], out[name][1], "", out[name][3] if v.size() > 3 else INF * signf(out[name][1]), true]
		else:
			out[name] = [float(v), 0.0, ""]
	return out


static func value_at(v: Array, stacks: int) -> float:
	var out: float = v[0] + v[1] * maxi(stacks - 1, 0)
	if v.size() < 4 or v[1] == 0.0:
		return out
	out = minf(out, v[3]) if v[1] > 0.0 else maxf(out, v[3])
	return out if v.size() < 5 else floorf(out + 0.001)
