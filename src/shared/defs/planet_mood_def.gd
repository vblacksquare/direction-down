class_name PlanetMoodDef
extends RefCounted
## One of the ways a planet may look in a run (ModApi.planet_mood): its light, fog, sky and the tint of its ground, and
## the odds of its weather. The level's seed picks one, so the same planet differs from run to run; the server names it
## in the level's info ("mood"), so that every client and a saved run have the same. Looks and weather only: nothing
## about the layout or about what walks on it changes.

var id := ""
## Texts: its name and a line about it, read on the chart table of the ship (ChartTable). Without a translation the
## mood goes unnamed there and the planet's own line stands.
var name_key := ""
var line_key := ""
## The planet it belongs to: a PlanetDef id, "" the first planet.
var planet := ""
## Its chance against the other moods of the planet; 0 takes it out of the draw (it can still be named).
var weight := 1.0
## LevelAtmosphere.DEFAULTS key -> value, over the planet's own atmosphere.
var air: Dictionary = {}
## WeatherDef id -> its chance under this mood, in place of the planet's; empty: the planet's odds.
var weather: Dictionary = {}
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	planet = str(d.get("planet", ""))
	name_key = str(d.get("name_key", "MOOD_" + id.to_upper()))
	line_key = str(d.get("line_key", name_key + "_LINE"))
	weight = maxf(float(d.get("weight", weight)), 0.0)
	air = d.get("air", {})
	weather = d.get("weather", {})
	mod_id = p_mod_id


## The mood of this id on `planet_id`, null if there is none.
static func named(planet_id: String, mood_id: String) -> PlanetMoodDef:
	var def: PlanetMoodDef = Content.planet_moods.get(mood_id)
	return def if def and def.planet == planet_id else null


## The id of the mood a level of this planet and seed takes, "" if the planet has none. The same for everybody who
## has the same mods.
static func pick(planet_id: String, run_seed: int) -> String:
	var ids := Content.planet_moods.keys()
	ids.sort()  # the same whatever order the mods came in
	var total := 0.0
	for mood_id: String in ids:
		var def: PlanetMoodDef = Content.planet_moods[mood_id]
		if def.planet == planet_id:
			total += def.weight
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "planet_mood"])
	var roll := rng.randf() * total
	for mood_id: String in ids:
		var def: PlanetMoodDef = Content.planet_moods[mood_id]
		if def.planet != planet_id or def.weight <= 0.0:
			continue
		if roll < def.weight:
			return mood_id
		roll -= def.weight
	return ""


## The atmosphere of `planet` (null: the first) under the mood a level's info names, as LevelAtmosphere.complete takes it.
static func air_of(planet_def: PlanetDef, mood_id: String) -> Dictionary:
	var out: Dictionary = (planet_def.atmosphere if planet_def else {}).duplicate()
	var mood := named(planet_def.id if planet_def else "", mood_id)
	if mood:
		out.merge(mood.air, true)
	return out
