class_name ItemDef
extends RefCounted
## A stackable item. Plain stat bonuses go into `stats` (value per copy, linear stacking);
## behaviour (on-hit effects etc.) is added by the owning mod through hooks.
## The same items work on players and on enemies.

var id := ""
var name_key := ""
var desc_key := ""
var lore_key := ""
var rarity := "white"
## stat id -> value added per copy.
var stats: Dictionary = {}
## Id of the active ability this item grants, or "".
var ability := ""
## Whether the director may give this item to enemies.
var enemy_allowed := true
## Whether chests may give it. Off for a character's own weapons (CharacterDef.items).
var chest_allowed := true
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	var key := "ITEM_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	lore_key = str(d.get("lore_key", key + "_LORE"))
	rarity = str(d.get("rarity", "white"))
	stats = d.get("stats", {})
	enemy_allowed = bool(d.get("enemy_allowed", true))
	chest_allowed = bool(d.get("chest_allowed", true))
	ability = str(d.get("ability", ""))
	mod_id = p_mod_id
