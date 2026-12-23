class_name WeatherDef
extends RefCounted
## A kind of weather (ModApi.weather): how it changes the air of the planet, what falls from the sky, what it leaves on the
## ground, its lightning and its sound. Pure data; clients draw it (WeatherView), WeatherClock says when it comes.

## What may fall. Each drop is drawn by the graphics card (precipitation.gdshader).
const FALL := {
	"count": 8000,               # drops round the camera at once, at the full "particle amount"
	"color": Color(0.7, 0.78, 0.88, 0.42),
	"vary": 0.2,                 # how far they differ in brightness, 0 to 1
	"width": 0.014,              # metres
	"length": 0.7,               # metres along the fall; as wide as long is a flake, which tumbles
	"speed": 17.0,               # metres a second, down
	"wind": 3.0,                 # metres a second, along the wind
	"sway": 0.0,                 # metres a flake drifts from side to side
	"splashes": 0,               # rings and drops where it meets the ground, at once
	"embers": 0.0,               # share of the flakes that glow
	"ember_color": Color(1.0, 0.36, 0.08),
}
const AIR_NOT_SCALED := ["sun_pitch", "sun_yaw"]

var id := ""
## Its chance against the others; a planet has chances of its own in PlanetDef.weather.
var weight := 1.0
## If a level begins with it and its weather changes, it does so after this many seconds, between these two.
var min_time := 100.0
var max_time := 200.0
## LevelAtmosphere.DEFAULTS key -> what the planet's own value is multiplied by: a number, or a Color channel by channel.
var air: Dictionary = {}
## FALL key -> value; empty: nothing falls.
var fall: Dictionary = {}
## How wet the ground gets, 0 to 1.
var wet := 0.0
## How much of the ground what falls comes to cover, 0 to 1, and its colour (ash, snow).
var cover := 0.0
var cover_color := Color(0.3, 0.3, 0.32)
## How much harder than usual the grass is blown about.
var wind := 1.0
## Seconds between two strokes of lightning on average; 0: none.
var lightning := 0.0
## A looping sound (SoundDef id), heard everywhere, and the one of the thunder.
var sound := ""
var thunder_sound := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	weight = maxf(float(d.get("weight", weight)), 0.0)
	min_time = maxf(float(d.get("min_time", min_time)), WeatherClock.CHANGE * 2.0)
	max_time = maxf(float(d.get("max_time", maxf(max_time, min_time))), min_time)
	air = d.get("air", {})
	var own: Dictionary = d.get("fall", {})
	fall = {} if own.is_empty() else FALL.merged(own, true)
	wet = clampf(float(d.get("wet", wet)), 0.0, 1.0)
	cover = clampf(float(d.get("cover", cover)), 0.0, 1.0)
	cover_color = d.get("cover_color", cover_color)
	wind = maxf(float(d.get("wind", wind)), 0.0)
	lightning = maxf(float(d.get("lightning", lightning)), 0.0)
	sound = str(d.get("sound", ""))
	thunder_sound = str(d.get("thunder_sound", ""))
	mod_id = p_mod_id


## The air of a planet (LevelAtmosphere fields) in this weather.
func over(planet_air: Dictionary) -> Dictionary:
	var out := planet_air.duplicate()
	for key: String in air:
		if not fits(key, air[key]):
			continue
		if air[key] is Color:
			var c: Color = planet_air[key] * air[key]
			c.a = planet_air[key].a
			out[key] = c
		elif planet_air[key] is Color:
			var k := float(air[key])
			var c: Color = planet_air[key]
			out[key] = Color(c.r * k, c.g * k, c.b * k, c.a)
		else:
			out[key] = planet_air[key] * float(air[key])
	return out


static func fits(key: String, value: Variant) -> bool:
	if not LevelAtmosphere.DEFAULTS.has(key) or key in AIR_NOT_SCALED:
		return false
	return value is float or value is int or value is Color and LevelAtmosphere.DEFAULTS[key] is Color
