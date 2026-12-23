class_name PlaceDef
extends RefCounted
## A place of the journal beyond the planets (ModApi.place): an altar, a camp, a stone. Listed as a blank line until
## its deed (RunJournal) has happened to the player.

var id := ""
var order := 0
var found_by := ""
var name_key := ""
var desc_key := ""
## Content registry -> ids that must be there, else the place is not in the journal (as AchievementDef.needs).
var needs: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	order = int(d.get("order", 0))
	found_by = str(d.get("found_by", ""))
	name_key = str(d.get("name_key", "PLACE_%s_NAME" % id.to_upper()))
	desc_key = str(d.get("desc_key", "PLACE_%s_DESC" % id.to_upper()))
	needs = d.get("needs", {})
	mod_id = p_mod_id
