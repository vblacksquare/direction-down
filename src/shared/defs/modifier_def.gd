class_name ModifierDef
extends RefCounted
## A twist a run may be played with, any number of them at once, chosen in the lobby or in server.cfg (RunOptions):
## dials and rules it turns, and handlers (`hooks`) that run only while it is on, on the server and on clients alike.

var id := ""
var name_key := ""
## What it does, with the numbers.
var desc_key := ""
## Dial id -> value (Dials).
var dials: Dictionary = {}
## Rule id -> value (Dials.RULES).
var rules: Dictionary = {}
## Rougher land (LevelGenerator.roughen): {"rise": times as high, "often": times as often}; {} leaves it as it is.
var land: Dictionary = {}
## Items whose levels are not offered in such a run, as CharacterDef.no_growth does for a character; by root.
var no_growth: Array = []
## Hook -> handler, as for ModApi.on.
var hooks: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "MODIFIER_" + id.to_upper()))
	desc_key = str(d.get("desc_key", name_key + "_DESC"))
	dials = d.get("dials", {})
	rules = d.get("rules", {})
	land = d.get("land", {})
	no_growth = d.get("no_growth", no_growth)
	hooks = d.get("hooks", {})
	mod_id = p_mod_id
