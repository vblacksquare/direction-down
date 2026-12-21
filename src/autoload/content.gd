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
var projectiles: Dictionary = {} # id -> ProjectileDef
var sounds: Dictionary = {}    # id -> SoundDef


func register_stat(def: StatDef) -> void:
	_note_replaced("stat", stats.get(def.id), def)
	stats[def.id] = def


func register_rarity(def: RarityDef) -> void:
	_note_replaced("rarity", rarities.get(def.id), def)
	rarities[def.id] = def


func register_item(def: ItemDef) -> void:
	_note_replaced("item", items.get(def.id), def)
	items[def.id] = def


func register_enemy(def: EnemyDef) -> void:
	_note_replaced("enemy", enemies.get(def.id), def)
	enemies[def.id] = def


func register_effect(def: EffectDef) -> void:
	_note_replaced("effect", effects.get(def.id), def)
	effects[def.id] = def


func register_ability(def: AbilityDef) -> void:
	_note_replaced("ability", abilities.get(def.id), def)
	abilities[def.id] = def


func register_character(def: CharacterDef) -> void:
	_note_replaced("character", characters.get(def.id), def)
	characters[def.id] = def


## The character with this id, or the default one (null when no mod registered any).
func character(id: String) -> CharacterDef:
	if characters.has(id):
		return characters[id]
	return characters.values()[0] if not characters.is_empty() else null


## Replacing another mod's definition is allowed (that is how mods change base content); the log says so,
## which explains a lot when two mods disagree.
func _note_replaced(kind: String, old: Variant, def: Variant) -> void:
	if old != null and old.mod_id != def.mod_id:
		print("[content] %s %s from %s replaced by %s" % [kind, def.id, old.mod_id, def.mod_id])
func register_projectile(def: ProjectileDef) -> void:
	_note_replaced("projectile", projectiles.get(def.id), def)
	projectiles[def.id] = def


func register_sound(def: SoundDef) -> void:
	_note_replaced("sound", sounds.get(def.id), def)
	sounds[def.id] = def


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
	projectiles.clear()
	sounds.clear()
