class_name ItemDef
extends RefCounted
## A stackable item. Plain stat bonuses go into `stats` (value per copy, linear stacking);
## behaviour (on-hit effects etc.) is added by the owning mod through hooks.
## The same items work on players and on enemies.

## No limit on the copies a player takes (room).
const NO_LIMIT := 1 << 30
const TRIGGERS: Array[String] = ["damage_bonus", "hit", "kill", "ability", "land", "tick", "dying", "hurt", "guard", "loot",
	"heal_bonus", "heal", "afflict"]

var id := ""
var name_key := ""
## A short phrase shown when the item is picked up (the full description is on the character sheet).
var short_key := ""
var desc_key := ""
var lore_key := ""
var rarity := "white"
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
## Numbers of the item's behaviour: name -> [first copy, each further copy, unit]. The mod's code reads
## them with value() and the description shows them through {name} in its text, so both always agree.
var values: Dictionary = {}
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
## Ids of the telegraphed attacks (EnemyAttackDef) an enemy carrying this item uses; players get nothing from it.
var enemy_attacks: Array = []
## Whether the director may give this item to enemies.
var enemy_allowed := true
## Put away: chests, terminals and the director don't give it and the lists of items leave it out, but it still works for
## whoever has it (a saved run, a character of a mod, the console). A mod brings one back with api.patch, see docs.
var archived := false
## Whether chests may give it. Off for a character's own weapons (CharacterDef.items).
var chest_allowed := true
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
	pack = str(d.get("pack", ""))
	stats = d.get("stats", {})
	mana_stats = d.get("mana_stats", {})
	mana_neutral = clampf(float(d.get("mana_neutral", mana_neutral)), 0.0, 0.99)
	values = read_values(d.get("values", {}))
	hidden = bool(d.get("hidden", false))
	innate = bool(d.get("innate", false))
	droppable = bool(d.get("droppable", true))
	enemy_allowed = bool(d.get("enemy_allowed", not hidden))
	chest_allowed = bool(d.get("chest_allowed", not hidden))
	archived = bool(d.get("archived", false))
	if archived:
		enemy_allowed = false
		chest_allowed = false
	hit_effects = d.get("hit_effects", {})
	triggers = d.get("triggers", {})
	counts = str(d.get("counts", ""))
	ability = str(d.get("ability", ""))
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


## What part of `mana_stats` the owner gets with this share of his mana left: 1 when full, below 0 under `mana_neutral`.
func mana_share(full: float) -> float:
	return (clampf(full, 0.0, 1.0) - mana_neutral) / (1.0 - mana_neutral)


## A behaviour number for this many copies (linear: the first copy's value plus the per-copy step).
func value(name: String, stacks: int) -> float:
	return value_at(values.get(name, [0.0, 0.0, ""]), stacks)


## A mod's {name: [first, each further, unit]} (or just a number) with every part filled in.
static func read_values(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for name: String in raw:
		var v: Variant = raw[name]
		if v is Array and not v.is_empty():
			out[name] = [float(v[0]), float(v[1]) if v.size() > 1 else 0.0, str(v[2]) if v.size() > 2 else ""]
		else:
			out[name] = [float(v), 0.0, ""]
	return out


static func value_at(v: Array, stacks: int) -> float:
	return v[0] + v[1] * maxi(stacks - 1, 0)
