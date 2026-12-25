class_name SkinDef
extends RefCounted
## Other colours for a character's model (ModApi.skin): surfaces of the model by their material's name.

var id := ""
## Whose it is, "" for every character.
var character := ""
var name_key := ""
## Surface (material name) -> Color.
var colors: Dictionary = {}
## Surface (material name) -> {shader parameter: value}, for what one colour cannot say: the glow of a surface, the
## uniforms of a textured one (CharacterDef.surfaces).
var surfaces: Dictionary = {}
## The colour of the glowing parts; transparent leaves the game's.
var neon := Color(0, 0, 0, 0)
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = FormerIds.today(str(d.get("id", "")))
	character = FormerIds.hero(str(d.get("character", "")))
	name_key = str(d.get("name_key", "SKIN_%s_NAME" % id.to_upper()))
	colors = FormerIds.keys(d.get("colors", {}))
	surfaces = FormerIds.keys(d.get("surfaces", {}))
	neon = d.get("neon", neon)
	mod_id = p_mod_id


func fits(character_id: String) -> bool:
	return character == "" or character == character_id
