class_name CharacterDef
extends RefCounted
## A playable character. Everything it can do comes from items (spec section 8): its weapons and
## starting abilities are ordinary items it starts the run with, so a mod adds a character the same way
## it adds items.

var id := ""
var name_key := ""
var desc_key := ""
## item id -> copies the character starts every run with.
var items: Dictionary = {}
## Its colour in the character selection: the card, the pedestal and the light behind it.
var color := Color(0.2, 0.95, 1.0)
## .glb of its own, relative to the mod's folder; "" is the game's hero. Any figure will do, a skinned one with
## clips named like AnimStates' moves; one on the hero's skeleton with his clips also gets his combo, throws and
## casts (Models.HERO_BONES). In metres, standing on its origin, facing -Z.
var model := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	var key := "CHARACTER_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	items = d.get("items", {})
	color = d.get("color", color)
	model = str(d.get("model", model))
	mod_id = p_mod_id
