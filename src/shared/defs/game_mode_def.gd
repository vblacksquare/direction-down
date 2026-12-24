class_name GameModeDef
extends RefCounted
## A set of rules a match is played by, chosen in the lobby or with --mode=<id>. The fields switch parts of the ordinary
## run off; what the mode does instead are its handlers (`hooks`), which run only while it is played.
##
## The lobby sorts modes into two tabs: the chapters of the story and the trials. Only a trial takes run modifiers
## (ModifierDef), unless a mode says otherwise.

const STORY := "story"
## The base game's trial: the ordinary run with a difficulty and run modifiers.
const TRIAL := "trial"
## The tabs of the lobby, in their order.
const TABS: PackedStringArray = [STORY, TRIAL]

## The mode of this process's match; both sides know it before they build the level.
static var current: GameModeDef

var id := ""
var name_key := ""
var desc_key := ""
## The lobby's tab it is offered on (TABS): "story" shows it as a chapter.
var tab := TRIAL
## Where its card stands on that tab, lowest first.
var order := 100
## Whether it is played with the run modifiers chosen; without, they are kept for the next mode that takes them.
var run_modifiers := true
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
## The picture on its card in the lobby, a file of the mod (.png, .jpg, .webp), wider than high; "" for that of its
## planet, see picture_path().
var picture := ""
## Dial id -> value while this mode is played (Dials).
var dials: Dictionary = {}
## Rule id -> value while this mode is played (Dials.RULES).
var rules: Dictionary = {}
## Settings of mods ("mod.id"; a bare id is this mod's) shown on the lobby's card while this mode is chosen: the host
## changes them, the others see them. Server settings (ModApi.setting) only.
var options: Array = []
## Whether players hurt each other in this mode, whatever the lobby's switch says; null: the switch decides.
var friendly_fire: Variant = null
## Team ids (ModApi.team) the mode is played with, in their order; empty: no teams.
var teams: Array = []
## "auto": the server balances the teams; "pick": each player picks one in the lobby.
var team_choice := "auto"
## Teams stay as they are into the next run; otherwise they are dealt anew.
var keep_teams := false
## Hook -> handler, as for ModApi.on.
var hooks: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", STORY))
	name_key = str(d.get("name_key", "MODE_" + id.to_upper()))
	desc_key = str(d.get("desc_key", name_key + "_DESC"))
	# The story stays a chapter when a mod registers it anew.
	tab = str(d.get("tab", STORY if id == STORY else TRIAL))
	if tab not in TABS:
		tab = TRIAL
	order = int(d.get("order", order))
	run_modifiers = bool(d.get("run_modifiers", tab != STORY))
	lose_when_all_dead = bool(d.get("lose_when_all_dead", true))
	boss = bool(d.get("boss", true))
	records = bool(d.get("records", true))
	director = bool(d.get("director", true))
	journey = bool(d.get("journey", false))
	planet = str(d.get("planet", ""))
	picture = str(d.get("picture", ""))
	dials = d.get("dials", {})
	rules = d.get("rules", {})
	hooks = d.get("hooks", {})
	mod_id = p_mod_id
	friendly_fire = d.get("friendly_fire")
	teams = d.get("teams", []).duplicate() if d.get("teams", []) is Array else []
	team_choice = str(d.get("team_choice", "auto"))
	keep_teams = bool(d.get("keep_teams", false))
	for option: Variant in d.get("options", []):
		options.append(str(option) if "." in str(option) else "%s.%s" % [p_mod_id, option])


## The full path of the picture on its card: its own, else its planet's (the first planet's is the story's own), "" for none.
func picture_path() -> String:
	if picture != "":
		return picture
	if planet != "":
		var place: PlanetDef = Content.planets.get(planet)
		return place.picture if place else ""
	var story: GameModeDef = Content.modes.get(STORY)
	return story.picture if story and story.planet == "" else ""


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


## Whether a run of `mode_id` is played with run modifiers; an unknown one is the story.
static func takes_modifiers(mode_id: String) -> bool:
	var def: GameModeDef = Content.modes.get(mode_id, Content.modes.get(STORY))
	return def == null or def.run_modifiers


## The modes of one tab of the lobby, in the order of their cards.
static func of_tab(wanted: String) -> Array:
	var out: Array = Content.modes.values().filter(func(def: GameModeDef) -> bool: return def.tab == wanted)
	out.sort_custom(func(a: GameModeDef, b: GameModeDef) -> bool:
		return a.order < b.order if a.order != b.order else a.id < b.id)
	return out


static func now() -> GameModeDef:
	if current == null:
		select(STORY)
	return current
