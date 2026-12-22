class_name RarityDef
extends RefCounted
## Item rarity tier. The weight is how often the director gives enemies an item of this rarity; chests have
## weights of their own (MapObjectDef.rarities).

var id := ""
var name_key := ""
var color := Color.WHITE
var weight := 1.0
## Sound id (SoundDef) the player hears picking up an item of this rarity; "" for none.
var pickup_sound := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "RARITY_" + id.to_upper()))
	color = d.get("color", Color.WHITE)
	weight = float(d.get("weight", 1.0))
	pickup_sound = str(d.get("pickup_sound", pickup_sound))
	mod_id = p_mod_id
