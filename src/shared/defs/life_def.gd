class_name LifeDef
extends RefCounted
## A kind of harmless life or small motion round the player (ModApi.ambient_life): creatures that flee, motes among
## the plants, birds far off, leaves on the wind. Pure data; clients draw it (AmbientLife), the server knows nothing.

## Walks or hops on the ground and burrows away from whatever comes near.
const CRAWLER := "crawler"
## Flutters low over the ground and flies off from whatever comes near.
const FLYER := "flyer"
## A cloud of tiny things among the plants (spores, midges).
const SWARM := "swarm"
## Birds circling far away and high up.
const FLOCK := "flock"
## Flakes carried past by the wind (leaves, ash).
const DRIFT := "drift"
const KINDS: Array[String] = [CRAWLER, FLYER, SWARM, FLOCK, DRIFT]

var id := ""
var kind := CRAWLER
## A .glb of one mesh with vertex colours, front at -Z, origin on the ground (fliers: at its centre). "" removes the kind.
var model := ""
## Multiplies the model's vertex colours.
var color := Color.WHITE
## How much of its own light it gives, 0 to 1: keep it low, or it looks like a pickup.
var glow := 0.0
## Scale of each, from and to.
var size := Vector2(0.85, 1.15)
## How many there may be round the player at once, at full quality at the start of a run.
var count := 8
## Crawlers and flyers appear, and flocks fly, in groups of this many, from and to.
var group := Vector2i(1, 3)
## Where: as much of it as there is of any of these places (AmbienceDef.PLACES, "underwater" left out).
var places := PackedStringArray(["any"])
var weather := PackedStringArray()
var not_weather := PackedStringArray()
var planets := PackedStringArray()
var min_difficulty := 0.0
var max_difficulty := INF
## Metres a second (a drift: how hard the wind takes it).
var speed := 0.6
## How near a player or an enemy frightens a crawler or a flyer, metres.
var flee := 6.0
## Crawlers: how high each hop goes, 0 to walk. Others: how high above the ground, from and to.
var hop := 0.0
var height := Vector2(0.3, 1.5)
## Swarms: how far a thing floats up before it starts again from below, metres; 0 stays at its height.
var rise := 0.0
## A drift: which way it is carried (a length of about 1; since API 1.35).
var way := Vector3(0.8, -0.32, 0.45)
## How much of it is gone once the planet is spent, 0 to 1; below 0 that much is missing at first and comes with time.
var fades := 0.8
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	kind = str(d.get("kind", kind))
	model = str(d.get("model", model))
	color = d.get("color", color)
	glow = clampf(float(d.get("glow", glow)), 0.0, 1.0)
	size = d.get("size", size)
	count = maxi(int(d.get("count", count)), 0)
	group = d.get("group", group)
	places = PackedStringArray(d.get("places", places))
	weather = PackedStringArray(d.get("weather", weather))
	not_weather = PackedStringArray(d.get("not_weather", not_weather))
	planets = PackedStringArray(d.get("planets", planets))
	min_difficulty = float(d.get("min_difficulty", min_difficulty))
	max_difficulty = float(d.get("max_difficulty", max_difficulty))
	speed = float(d.get("speed", speed))
	flee = float(d.get("flee", flee))
	hop = float(d.get("hop", hop))
	height = d.get("height", height)
	rise = maxf(float(d.get("rise", rise)), 0.0)
	way = d.get("way", way)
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


## The share of `count` left when the planet is this far spent (0 to 1).
func share(toll: float) -> float:
	if fades >= 0.0:
		return 1.0 - fades * toll
	return lerpf(1.0 + fades, 1.0, toll)


## How much of its places there is: 0 to 1.
func presence(around: Dictionary) -> float:
	var most := 0.0
	for place in places:
		most = maxf(most, 1.0 if place == "any" else float(around.get(place, 0.0)))
	return clampf(most, 0.0, 1.0)
