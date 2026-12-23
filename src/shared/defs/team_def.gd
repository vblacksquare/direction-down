class_name TeamDef
extends RefCounted
## A team of players (ModApi.team). A mode lists the teams it is played with (GameModeDef.teams); the server can also
## put a player into any team at any time (World.set_team). Teammates never hurt each other, members of different teams
## always do (World.hostile).

var id := ""
var name_key := ""
var color := Color.WHITE
## The shape that goes with the colour (Access.MARKS), so that teams are not told apart by colour alone; "": one of its
## own, by the order the teams were registered in.
var mark := ""
## Colour blindness kind ("protan", "deutan", "tritan") -> Color to use instead.
var blind_colors: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "TEAM_" + id.to_upper()))
	var value: Variant = d.get("color", Color.WHITE)
	color = value if value is Color else Color.from_string(str(value), Color.WHITE)
	mark = str(d.get("mark", ""))
	blind_colors = d.get("blind_colors", {})
	mod_id = p_mod_id
