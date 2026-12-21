class_name RarityDef
extends RefCounted
## Item rarity tier. Weight is used by chests that roll "any rarity".

var id := ""
var name_key := ""
var color := Color.WHITE
var weight := 1.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "RARITY_" + id.to_upper()))
	color = d.get("color", Color.WHITE)
	weight = float(d.get("weight", 1.0))
	mod_id = p_mod_id
