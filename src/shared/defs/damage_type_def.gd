class_name DamageTypeDef
extends RefCounted
## A kind of damage a mod adds beside "physical", "magical" and "pure": what defends against it and how its numbers
## look. Weapons, effects, projectiles and enemy attacks name it as their `damage_type`.

## The flash of a hit of the game's own types.
const FLASH := Color(4.0, 4.0, 4.0)

var id := ""
var name_key := ""
## Of its damage numbers.
var color := Color(0.62, 0.72, 0.95)
## What a body flashes with when it is hit: its own colours are multiplied by it.
var flash := FLASH
## Which of the game's defences works against it: "armor", "magic" or "none".
var defence := "none"
## A stat of the mod's (api.stat): percent of this damage its owner takes less of; "" for none.
var resist_stat := ""
## Like a physical attack it can be evaded.
var evadable := false
## Barriers of this type ("physical" or "magical") soak it first; those of "any" soak it in every case.
var barrier := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "DAMAGE_TYPE_" + id.to_upper()))
	color = d.get("color", color)
	flash = d.get("flash", flash)
	defence = str(d.get("defence", defence))
	resist_stat = str(d.get("resist_stat", ""))
	evadable = bool(d.get("evadable", false))
	barrier = str(d.get("barrier", ""))
	mod_id = p_mod_id
