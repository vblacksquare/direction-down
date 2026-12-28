class_name RarityDef
extends RefCounted
## Item rarity tier. The weight is how often the director gives enemies an item of this rarity; chests have
## weights of their own (MapObjectDef.rarities).

var id := ""
var name_key := ""
var color := Color.WHITE
var weight := 1.0
## The power (ItemDef.power) of an item of this rarity that does not say its own, in units of the balance ruler.
var power := 1.0
## Sound id (SoundDef) the player hears picking up an item of this rarity; "" for none.
var pickup_sound := ""
## The chat tells everyone when a player takes a card of this rarity.
var announce := false
## A shape (Access.MARKS) that tells this rarity apart without its colour.
var mark := "square"
## The colour for players with colour blindness: "protan", "deutan", "tritan" -> Color; `color` where there is none.
var blind_colors: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "RARITY_" + id.to_upper()))
	announce = bool(d.get("announce", false))
	color = d.get("color", Color.WHITE)
	weight = float(d.get("weight", 1.0))
	power = float(d.get("power", power))
	pickup_sound = str(d.get("pickup_sound", pickup_sound))
	mark = str(d.get("mark", mark))
	blind_colors = d.get("blind_colors", blind_colors)
	mod_id = p_mod_id
