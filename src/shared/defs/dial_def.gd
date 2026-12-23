class_name DialDef
extends RefCounted
## A dial: a number everybody in the match goes by (Dials). 1 is the ordinary game, 2 twice as much of it. One with a
## "default" is a rule instead: a plain value, which sources replace rather than multiply.

var id := ""
## What it does, for the console: a translation key.
var desc_key := ""
var min_value := 0.0
var max_value := 10.0
var mod_id := ""
var rule := false
var default_value := 1.0


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	desc_key = str(d.get("desc_key", "DIAL_" + id.to_upper()))
	min_value = float(d.get("min", min_value))
	max_value = float(d.get("max", max_value))
	rule = d.has("default")
	default_value = float(d.get("default", default_value))
	mod_id = p_mod_id
