class_name ThreatDef
extends RefCounted
## A stage of threat: what the HUD calls the difficulty from `from` up to the next stage (ModApi.threat). It only
## names and colours it; what grows with difficulty is in the rules (Dials) and the definitions.

var id := ""
var name_key := ""
var color := Color(0.62, 0.74, 0.82)
## The difficulty it begins at.
var from := 1.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "THREAT_" + id.to_upper()))
	color = d.get("color", color)
	from = float(d.get("from", from))
	mod_id = p_mod_id
