extends RefCounted
## What is round the Barren Fields (planet_barren_fields.gd): its dust wind, the three ways its sky looks, what is
## heard and drifts there, and its two records of the journal. Sounds: tools/sounds/barren_fields.py.

## After the records of the base game (journal.gd numbers its own from 0).
const ORDER := 300


static func register(api: ModApi, planet: String) -> void:
	_weather(api)
	_moods(api, planet)
	_sounds(api, planet)
	# Found on arriving, and on a stone of the ancients read here.
	api.record({"id": "bf_furrow", "found_by": "planet:" + planet, "order": ORDER, "needs": {"planets": [planet]}})
	api.record({"id": "bf_stone_sowing", "found_by": "object:record_stone", "order": ORDER + 1,
		"needs": {"planets": [planet]}})


## The soil itself on the wind: it goes by sideways in streaks and leaves a brown skin on everything. It comes only
## where it is named, which is here.
static func _weather(api: ModApi) -> void:
	api.weather({"id": "bf_dust", "weight": 0.0, "min_time": 100.0, "max_time": 190.0, "wind": 2.2, "cover": 0.34,
		"cover_color": Color(0.17, 0.118, 0.072), "sound": "amb_barren",
		"air": {"sun_energy": 0.8, "fog_end": 0.6, "mist_density": 1.6},
		"fall": {"count": 5500, "color": Color(0.56, 0.42, 0.27, 0.55), "vary": 0.35, "width": 0.022, "length": 0.12,
			"speed": 0.9, "wind": 9.0, "sway": 0.4}})


static func _moods(api: ModApi, planet: String) -> void:
	# The planet as it is: a low grey lid and a pale sun behind it.
	api.planet_mood({"id": "barren_overcast", "planet": planet})
	# A dry wind has lifted the soil: everything further than a field is a brown shape.
	api.planet_mood({"id": "barren_dust", "planet": planet, "weather": {"bf_dust": 5.0, "storm": 1.0, "clear": 1.0},
		"air": {"sun_color": Color(1.0, 0.77, 0.54), "sun_energy": 1.25, "ambient_energy": 3.6, "shadow_opacity": 0.4,
			"fog_color": Color(0.47, 0.35, 0.25), "fog_end": 480.0, "fog_max": 0.96, "mist_color": Color(0.6, 0.47, 0.35),
			"mist_density": 0.03, "border_color": Color(0.42, 0.31, 0.23), "sky_zenith": Color(0.2, 0.16, 0.13),
			"sky_horizon": Color(0.56, 0.42, 0.3), "sky_cloud": Color(0.33, 0.25, 0.19), "sky_sun": Color(0.9, 0.62, 0.38),
			"cloud_cover": 0.98, "tint": Color(1.06, 0.97, 0.88), "saturation": 0.82}})
	# Before night: the sun gets under the lid for a while, and every post throws a shadow across a field.
	api.planet_mood({"id": "barren_evening", "planet": planet, "weather": {"clear": 6.0, "bf_dust": 1.0, "storm": 0.5},
		"air": {"sun_pitch": -8.0, "sun_yaw": 76.0, "sun_color": Color(1.0, 0.72, 0.45), "sun_energy": 2.5,
			"ambient_energy": 2.6, "shadow_opacity": 0.8, "fill_energy": 0.7, "fill_color": Color(0.5, 0.58, 0.78),
			"fill_pitch": -38.0, "fog_color": Color(0.31, 0.26, 0.26), "mist_color": Color(0.58, 0.46, 0.4),
			"border_color": Color(0.33, 0.28, 0.28), "sky_zenith": Color(0.09, 0.1, 0.14),
			"sky_horizon": Color(0.36, 0.3, 0.3), "sky_cloud": Color(0.19, 0.17, 0.19), "sky_sun": Color(1.0, 0.62, 0.3),
			"cloud_cover": 0.86, "sky_glow": Color(0.95, 0.56, 0.24, 0.85), "sky_glow_height": 0.055,
			"sky_glow_toward": 0.7}})


static func _sounds(api: ModApi, planet: String) -> void:
	api.sound({"id": "amb_barren", "files": ["sounds/ambience/amb_barren_loop.wav"], "volume_db": -17.0, "loop": true,
		"bus": "Ambience", "pitch_random": 0.0, "volume_random_db": 0.0})
	api.sound({"id": "call_bf_door", "files": ["sounds/world/bf_door_01.wav", "sounds/world/bf_door_02.wav",
		"sounds/world/bf_door_03.wav"],
		"volume_db": -6.0, "bus": "Ambience", "pitch_random": 0.05, "volume_random_db": 1.5, "max_voices": 1})
	api.ambience({"id": "barren_wind", "sound": "amb_barren", "places": ["open", "ruins", "height", "border"],
		"planets": [planet]})
	# The sheets of the mast working against each other, far up.
	api.ambience({"id": "barren_mast", "kind": AmbienceDef.CALL, "sound": "call_metal", "places": ["open", "ruins"],
		"weight": 1.0, "cooldown": 55.0, "distance": Vector2(50.0, 130.0), "height": Vector2(15.0, 45.0),
		"planets": [planet]})
	# A door nobody shut.
	api.ambience({"id": "barren_door", "kind": AmbienceDef.CALL, "sound": "call_bf_door", "places": ["ruins"],
		"weight": 2.0, "cooldown": 30.0, "distance": Vector2(14.0, 40.0), "height": Vector2(0.5, 3.0),
		"planets": [planet]})
	# Dust and chaff going by with the wind.
	api.ambient_life({"id": "barren_chaff", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/mote.glb",
		"count": 140, "speed": 2.2, "color": Color(0.5, 0.4, 0.27), "height": Vector2(0.0, 5.0),
		"size": Vector2(0.3, 0.8), "not_weather": ["rain"], "planets": [planet]})
