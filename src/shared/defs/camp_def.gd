class_name CampDef
extends RefCounted
## A camp that stands on the map from the start of a level: a nest of the fauna, an outpost of the army, anything a
## mod adds. Guards stay round it and fight who comes near; its core, while it stands, calls more of them; clearing
## the camp opens its cache. Placed and run by Camps (server), marked on the minimap by CampView (clients).

var id := ""
## Translation key of its name.
var name_key := ""
## PlanetDef ids it stands on, "" being the first planet. Empty: wherever its guards of the fauna live (Fauna), and one
## without such guards anywhere.
var planets: Array = []
## How many of them a level gets.
var count := 1
## No camp stands nearer than this to the middle of the map (the players appear there), metres.
var min_from_start := 35.0
## Nor this near to another camp.
var spacing := 35.0
## Enemy id -> how many stand guard. per_player: the share of that added for every player after the first.
var guards: Dictionary = {}
var per_player := 0.5
## Enemy id of the thing in the middle, "" for none. A camp is cleared when it and every guard are dead.
var core := ""
## Guards and the core are spread on a ring of this radius, metres.
var radius := 6.0
## The guards wake when a player comes this near the middle of the camp (or hurts one of them), ...
var wake := 22.0
## ... and never go farther from it than this.
var leash := 32.0
## MapObjectDef id of the locked reward in the camp, "" for none, and the currency (at difficulty 1) shared by the
## living players the moment it is cleared.
var cache := ""
var gold := 0.0
## What the core calls while the camp is fighting: {"every": seconds, "first": seconds before the first call,
## "squad": {enemy id: count}, "max": the most of the called alive at once, "waves": calls at most,
## "sound": "", "vfx": "", "look": {}}. {} calls nobody. look: what the effect is told (color, size, duration).
var reinforce: Dictionary = {}
## Its mark on the minimap: the colour, and "nest" or "outpost" for the shape.
var color := Color(1.0, 0.35, 0.1)
var mark := "nest"
## Translation key of the line everyone reads when it is cleared.
var cleared_key := ""
## Server: func(level: Level, rng: RandomNumberGenerator) -> Variant: where its middle goes (Vector3, or null to
## leave it out). Without one, open ground by the rules above.
var placement: Callable
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "CAMP_" + id.to_upper()))
	count = int(d.get("count", 1))
	planets = d.get("planets", [])
	min_from_start = float(d.get("min_from_start", 35.0))
	spacing = float(d.get("spacing", 35.0))
	guards = d.get("guards", {})
	per_player = float(d.get("per_player", 0.5))
	core = str(d.get("core", ""))
	radius = float(d.get("radius", 6.0))
	wake = float(d.get("wake", 22.0))
	leash = float(d.get("leash", 32.0))
	cache = str(d.get("cache", ""))
	gold = float(d.get("gold", 0.0))
	reinforce = d.get("reinforce", {})
	color = d.get("color", color)
	mark = str(d.get("mark", "nest"))
	cleared_key = str(d.get("cleared_key", "CAMP_%s_CLEARED" % id.to_upper()))
	placement = d.get("placement", Callable())
	mod_id = p_mod_id
