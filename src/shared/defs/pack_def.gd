class_name PackDef
extends RefCounted
## A pack of cards: a set of items with one theme (ItemDef.pack). Every pack has cards of several
## rarities; what a card's rarity means is the same in all packs (RarityDef).

var id := ""
var name_key := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "PACK_" + id.to_upper()))
	mod_id = p_mod_id
