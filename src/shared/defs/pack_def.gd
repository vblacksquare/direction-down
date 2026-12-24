class_name PackDef
extends RefCounted
## A pack of cards: a set of items with one theme (ItemDef.pack). Every pack has cards of several
## rarities; what a card's rarity means is the same in all packs (RarityDef).

var id := ""
var name_key := ""
## What the pack is about, shown in the item browser; may have no text.
var desc_key := ""
## Its accent in the item browser.
var color := Color("#ebe5d6")
## Its chance against the other packs when a chest gives an item (0: chests never give it).
var weight := 100.0
## Always in the game: neither a server (RunOptions.packs_off) nor a player (Player.packs_off) can leave it out.
var always := false
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "PACK_" + id.to_upper()))
	desc_key = str(d.get("desc_key", "PACK_" + id.to_upper() + "_DESC"))
	color = d.get("color", color)
	always = bool(d.get("always", always))
	weight = maxf(float(d.get("weight", weight)), 0.0)
	mod_id = p_mod_id


## Whether the host may leave it out of a run: one that chests give and that is not always there.
func optional() -> bool:
	return not always and weight > 0.0
