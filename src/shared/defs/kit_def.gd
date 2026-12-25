class_name KitDef
extends RefCounted
## Another set of starting items for a character (ModApi.kit), picked in the character selection. It replaces
## CharacterDef.items; the inborn abilities of the game stay. A way to play, not a stronger start.

var id := ""
var character := ""
var name_key := ""
var desc_key := ""
## item id -> copies.
var items: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	character = FormerIds.hero(str(d.get("character", "")))
	var key := "KIT_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	items = FormerIds.keys(d.get("items", {}))
	mod_id = p_mod_id
