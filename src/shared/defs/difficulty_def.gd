class_name DifficultyDef
extends RefCounted
## How hard a run is, chosen in the lobby or in server.cfg: the dials and rules it turns (RunOptions). Exactly one is
## played at a time; "hard" turns nothing.
## The lobby writes each as an order: its name, under it the text `<name_key>_MOTTO` and across it the stamp
## `<name_key>_STAMP`, both left out when the key has no text (since API 1.36).

var id := ""
var name_key := ""
## What it changes, with the numbers.
var desc_key := ""
## Where it stands in the list, easiest first.
var order := 100
## The colour of its card in the lobby.
var color := Color("#7aa7e8")
## The sign on its card: "wave", "diamond", "chevrons", "skull", "note", "seal", "hourglass", "torn", or the name of an icon in its
## mod's icons folder.
var symbol := "diamond"
## Since API 1.36. The order one does not come back from: a black card with a mourning band.
var grave := false
## Dial id -> value (Dials).
var dials: Dictionary = {}
## Rule id -> value (Dials.RULES).
var rules: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "DIFFICULTY_" + id.to_upper()))
	desc_key = str(d.get("desc_key", name_key + "_DESC"))
	order = int(d.get("order", order))
	color = d.get("color", color)
	symbol = str(d.get("symbol", symbol))
	grave = bool(d.get("grave", false))
	dials = d.get("dials", {})
	rules = d.get("rules", {})
	mod_id = p_mod_id
