extends Node
## Registry of all game content. Base content (mod "core") and user mods register here the same way.
## Ids are plain Strings; a later registration with the same id replaces the earlier one,
## which is how a mod lower in the load order overrides content.

var stats: Dictionary = {}     # id -> StatDef
var rarities: Dictionary = {}  # id -> RarityDef
var items: Dictionary = {}     # id -> ItemDef
var enemies: Dictionary = {}   # id -> EnemyDef
var effects: Dictionary = {}   # id -> EffectDef
var abilities: Dictionary = {} # id -> AbilityDef
var characters: Dictionary = {} # id -> CharacterDef, the first registered is the default


func register_stat(def: StatDef) -> void:
	stats[def.id] = def


func register_rarity(def: RarityDef) -> void:
	rarities[def.id] = def


func register_item(def: ItemDef) -> void:
	items[def.id] = def


func register_enemy(def: EnemyDef) -> void:
	enemies[def.id] = def


func register_effect(def: EffectDef) -> void:
	effects[def.id] = def


func register_ability(def: AbilityDef) -> void:
	abilities[def.id] = def


func register_character(def: CharacterDef) -> void:
	characters[def.id] = def


## The character with this id, or the default one (null when no mod registered any).
func character(id: String) -> CharacterDef:
	if characters.has(id):
		return characters[id]
	return characters.values()[0] if not characters.is_empty() else null


func items_of_rarity(rarity: String) -> Array:
	var out: Array = []
	for def: ItemDef in items.values():
		if def.rarity == rarity:
			out.append(def)
	return out


func rarity_color(rarity: String) -> Color:
	var def: RarityDef = rarities.get(rarity)
	return def.color if def else Color.WHITE


func clear() -> void:
	stats.clear()
	rarities.clear()
	items.clear()
	enemies.clear()
	effects.clear()
	abilities.clear()
	characters.clear()
