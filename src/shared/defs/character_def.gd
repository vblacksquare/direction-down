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
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	var key := "CHARACTER_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	items = d.get("items", {})
	mod_id = p_mod_id
