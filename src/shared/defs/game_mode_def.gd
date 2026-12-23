class_name GameModeDef
extends RefCounted
## A set of rules a match is played by, chosen in the lobby or with --mode=<id>. The fields switch parts of the ordinary
## run off; what the mode does instead are its handlers (`hooks`), which run only while it is played.

const STORY := "story"

## The mode of this process's match; both sides know it before they build the level.
static var current: GameModeDef

var id := ""
var name_key := ""
var desc_key := ""
## The run is lost once nobody is alive.
var lose_when_all_dead := true
## The boss point stands on the target site.
var boss := true
## Whether its runs count in the player's profile and statistics.
var records := true
## The director spawns enemies.
var director := true
## After an evacuation the run goes on to the next planet (Journey) instead of ending.
var journey := false
## PlanetDef id its runs begin on, "" for the first planet.
var planet := ""
## Dial id -> value while this mode is played (Dials).
var dials: Dictionary = {}
## Rule id -> value while this mode is played (Dials.RULES).
var rules: Dictionary = {}
## Hook -> handler, as for ModApi.on.
var hooks: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", STORY))
	name_key = str(d.get("name_key", "MODE_" + id.to_upper()))
	desc_key = str(d.get("desc_key", name_key + "_DESC"))
	lose_when_all_dead = bool(d.get("lose_when_all_dead", true))
	boss = bool(d.get("boss", true))
	records = bool(d.get("records", true))
	director = bool(d.get("director", true))
	journey = bool(d.get("journey", false))
	planet = str(d.get("planet", ""))
	dials = d.get("dials", {})
	rules = d.get("rules", {})
	hooks = d.get("hooks", {})
	mod_id = p_mod_id


## Makes `mode_id` the mode being played; an unknown one is the story.
static func select(mode_id: String) -> void:
	current = Content.modes.get(mode_id, Content.modes.get(STORY))
	if current == null:
		current = GameModeDef.new()
	var known := Dials.limits()
	var own := {}
	for id: String in current.dials:
		if known.has(id):
			own[id] = float(current.dials[id])
	Dials.set_all(own, "mode")
	var known_rules := Dials.rules()
	var ruled := {}
	for id: String in current.rules:
		if known_rules.has(id):
			ruled[id] = float(current.rules[id])
	Dials.set_all_rules(ruled, "mode")


static func now() -> GameModeDef:
	if current == null:
		select(STORY)
	return current
