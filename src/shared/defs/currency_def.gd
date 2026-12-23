class_name CurrencyDef
extends RefCounted
## A currency of a mod's beside gold: every player's own. The server pays it out (world.currencies), the HUD, the
## character sheet and the end screen show it, map objects may cost it (MapObjectDef `currency`).

var id := ""
var name_key := ""
## Of its number in the HUD.
var color := Color(0.62, 0.82, 0.9)
## What every player starts a run with.
var start := 0.0
## Whether it goes with the player to the next planet.
var keep := true
## Shown in the HUD even while the player has none.
var always := false
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "CURRENCY_" + id.to_upper()))
	color = d.get("color", color)
	start = maxf(float(d.get("start", 0.0)), 0.0)
	keep = bool(d.get("keep", true))
	always = bool(d.get("always", false))
	mod_id = p_mod_id
