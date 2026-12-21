class_name ModBase
extends RefCounted
## Base class of a mod's entry script (mod.json "entry", main.gd by default).
## Override _mod_init() and register content / subscribe to hooks through `api`.

var info: ModInfo
var api: ModApi


func _mod_init() -> void:
	pass
