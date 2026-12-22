class_name PackDef
extends RefCounted
## A pack of cards: a set of items with one theme (ItemDef.pack). Every pack has cards of several
## rarities; what a card's rarity means is the same in all packs (RarityDef).

var id := ""
var name_key := ""
## Its chance against the other packs when a chest gives an item (0: chests never give it).
var weight := 100.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "PACK_" + id.to_upper()))
	weight = maxf(float(d.get("weight", weight)), 0.0)
	mod_id = p_mod_id
