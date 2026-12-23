class_name PhraseDef
extends RefCounted
## A quick phrase of the chat: what a player says without typing, from the wheel. Only its id goes over the network,
## so everyone reads it in their own language.

var id := ""
## Where it stands on the wheel: from low to high.
var order := 100
var text_key := ""
## Sound id (SoundDef) heard when somebody says it; "" for the chat's usual one.
var sound := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	order = int(d.get("order", 100))
	text_key = str(d.get("text_key", "PHRASE_" + id.to_upper()))
	sound = str(d.get("sound", ""))
	mod_id = p_mod_id
