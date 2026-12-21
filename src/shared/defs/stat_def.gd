class_name StatDef
extends RefCounted
## A numeric stat (health, armor, crit chance...). Items add to stats; caps live here,
## so "no immortality" limits are part of the stat, not of every item.

var id := ""
var name_key := ""
var default_value := 0.0
var min_value := -INF
var max_value := INF
## Shown with a "%" sign in descriptions.
var percent := false
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "STAT_" + id.to_upper()))
	default_value = float(d.get("default", 0.0))
	min_value = float(d.get("min", -INF))
	max_value = float(d.get("max", INF))
	percent = bool(d.get("percent", false))
	mod_id = p_mod_id
