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
## Stat id -> what the character has of its own, on top of the stat's default: {"max_health": 30, "armor": -2}.
var stats: Dictionary = {}
## Its colour in the character selection: the card, the pedestal and the light behind it.
var color := Color(0.2, 0.95, 1.0)
## .glb of its own, relative to the mod's folder; "" is the game's hero. Any figure will do, a skinned one with
## clips named like AnimStates' moves; one on the hero's skeleton with his clips also gets his combo, throws and
## casts (Models.HERO_BONES). In metres, standing on its origin, facing -Z.
var model := ""
## Animations of its own, state -> AnimationDef id; they stand before those registered for every character.
var animations: Dictionary = {}
## Effects of its own, the game's effect id -> the one drawn for this character: {"dash_trail": "my_trail"}. For
## what a player of it does: "tracer", "impact", "shockwave", "ghost_lightning", "dash_trail".
var vfx: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	var key := "CHARACTER_" + id.to_upper()
	name_key = str(d.get("name_key", key + "_NAME"))
	desc_key = str(d.get("desc_key", key + "_DESC"))
	items = d.get("items", {})
	stats = d.get("stats", {})
	color = d.get("color", color)
	model = str(d.get("model", model))
	animations = d.get("animations", animations)
	vfx = d.get("vfx", vfx)
	mod_id = p_mod_id
