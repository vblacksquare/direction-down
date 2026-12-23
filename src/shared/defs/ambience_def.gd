class_name AmbienceDef
extends RefCounted
## A layer of the sound of a place (ModApi.ambience): a loop that fades in and out with the listener's surroundings,
## or a call heard now and then from far away. Pure data; clients play it (Soundscape, AmbienceMix).

const LOOP := "loop"
const CALL := "call"
## The places the game tells apart around the listener (AmbiencePlaces). "any" is everywhere. A mod may name a place
## of its own and say how much of it there is in the client hook "ambience.update".
const PLACES: Array[String] = ["any", "open", "growth", "water", "ruins", "height", "underwater", "border", "sea"]

var id := ""
## LOOP or CALL.
var kind := LOOP
## SoundDef id: a looping one for a loop.
var sound := ""
## Where it is heard: it is as loud (a call: as likely) as the most there is of any of these places.
var places := PackedStringArray(["any"])
## Only in these weathers (WeatherDef ids); empty: in any.
var weather := PackedStringArray()
var not_weather := PackedStringArray()
## Only on these planets (PlanetDef ids, "" for the first one); empty: on any. A planet with an `ambience` list of
## its own hears only what is in that list and what names it here.
var planets := PackedStringArray()
## Only while the run's difficulty is between these two.
var min_difficulty := 0.0
var max_difficulty := INF
## On top of the sound's own volume.
var volume_db := 0.0
## A call: its chance against the other calls, and how long before it may be heard again, seconds.
var weight := 1.0
var cooldown := 40.0
## A call: how far from the listener it comes from, and how high above them, metres.
var distance := Vector2(30.0, 80.0)
var height := Vector2(0.0, 6.0)
## How much a fight hushes it, 0 to 1. Calls fall silent by default, loops go on.
var shy := 0.0
## How much of it is gone once the planet is spent, 0 to 1: the living goes, the wind stays. Below 0 it comes out more.
var fades := 0.0
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	kind = str(d.get("kind", kind))
	sound = str(d.get("sound", id))
	places = PackedStringArray(d.get("places", places))
	weather = PackedStringArray(d.get("weather", weather))
	not_weather = PackedStringArray(d.get("not_weather", not_weather))
	planets = PackedStringArray(d.get("planets", planets))
	min_difficulty = float(d.get("min_difficulty", min_difficulty))
	max_difficulty = float(d.get("max_difficulty", max_difficulty))
	volume_db = float(d.get("volume_db", volume_db))
	weight = maxf(float(d.get("weight", weight)), 0.0)
	cooldown = maxf(float(d.get("cooldown", cooldown)), 0.0)
	distance = d.get("distance", distance)
	height = d.get("height", height)
	shy = clampf(float(d.get("shy", 1.0 if kind == CALL else 0.0)), 0.0, 1.0)
	fades = clampf(float(d.get("fades", fades)), -1.0, 1.0)
	mod_id = p_mod_id


## Whether it belongs to this planet ("" the first), weather and difficulty. `own`: the planet's own list, if it has one;
## what names the planet in its `planets` belongs to it too, so a mod can add to such a planet.
func belongs(planet: String, own: Array, weather_id: String, difficulty: float) -> bool:
	if not own.is_empty() and id not in own and planet not in planets:
		return false
	if own.is_empty() and not planets.is_empty() and planet not in planets:
		return false
	if not weather.is_empty() and weather_id not in weather:
		return false
	if weather_id in not_weather:
		return false
	return difficulty >= min_difficulty and difficulty <= max_difficulty


## How much of its places there is: 0 to 1.
func presence(around: Dictionary) -> float:
	var most := 0.0
	for place in places:
		most = maxf(most, 1.0 if place == "any" else float(around.get(place, 0.0)))
	return clampf(most, 0.0, 1.0)
