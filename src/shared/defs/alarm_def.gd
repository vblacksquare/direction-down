class_name AlarmDef
extends RefCounted
## The planet raising an alarm: at a difficulty, once a run, the director starts buying enemies of the factions it
## wakes (EnemyDef.faction) and buys others more or less often. Server: Alarms; clients: AlarmView.

var id := ""
## The alarm goes up when difficulty reaches this (times the rule "alarm_difficulty_scale").
var difficulty := 2.0
## Factions held back until this alarm: the director does not buy their enemies before.
var factions: Array = []
## Faction -> how many times as often the director picks its enemies from now on.
var weights: Dictionary = {}
## Enemy id -> how many come at once as it goes up, for one player; `per_player` adds that share of it for each
## further one. They are paid for out of the director's credits.
var squad: Dictionary = {}
var per_player := 0.5
## What the HUD says (a translation key), the sound over the map, the colour of the flares and of the mark by the
## difficulty, and how many flares rise over the map.
var message_key := ""
var sound := ""
var color := Color(1.0, 0.5, 0.15)
var flares := 9
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	difficulty = float(d.get("difficulty", difficulty))
	factions = d.get("factions", factions)
	weights = d.get("weights", weights)
	squad = d.get("squad", squad)
	per_player = float(d.get("per_player", per_player))
	message_key = str(d.get("message_key", "ALARM_" + id.to_upper()))
	sound = str(d.get("sound", sound))
	color = d.get("color", color)
	flares = int(d.get("flares", flares))
	mod_id = p_mod_id
