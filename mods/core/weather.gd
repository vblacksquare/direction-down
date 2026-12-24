extends RefCounted
## The weather of the first planet. Clear is the planet's own air, untouched; the rest darken it and keep its cold light.
## Numbers in "air" multiply the planet's (WeatherDef).


static func register(api: ModApi) -> void:
	api.weather({"id": "clear", "weight": 3.0, "min_time": 110.0, "max_time": 200.0})
	api.weather({"id": "rain", "weight": 4.0, "min_time": 120.0, "max_time": 220.0, "wet": 0.8, "wind": 1.25,
		"sound": "amb_rain",
		"air": {"sky_zenith": 0.81, "sky_horizon": 0.84, "sky_cloud": 0.81, "sky_sun": 0.72, "cloud_cover": 1.32,
			"planet_light": 0.75, "planet_land": 0.75, "planet_air": 0.75, "sun_energy": 0.72, "fog_color": 0.84, "fog_end": 0.7,
			"fog_max": 1.03, "mist_density": 1.6, "mist_color": 0.87, "border_color": 0.84, "saturation": 0.95,
			"water_color": 0.86},
		"fall": {"count": 5500, "splashes": 450}})
	api.weather({"id": "storm", "weight": 1.8, "min_time": 90.0, "max_time": 150.0, "wet": 1.0, "wind": 2.1,
		"lightning": 11.0, "sound": "amb_storm", "thunder_sound": "thunder",
		"air": {"sky_zenith": 0.69, "sky_horizon": 0.72, "sky_cloud": 0.68, "sky_sun": 0.6, "cloud_cover": 1.4,
			"planet_light": 0.62, "planet_land": 0.62, "planet_dark": 0.75, "planet_air": 0.62, "sun_energy": 0.62,
			"ambient_energy": 1.1, "fog_color": 0.71, "fog_end": 0.64, "fog_max": 1.05, "mist_density": 1.8, "mist_color": 0.75,
			"border_color": 0.72, "saturation": 0.94, "contrast": 1.03, "water_color": 0.75},
		"fall": {"count": 8000, "length": 0.95, "speed": 21.0, "wind": 7.5, "splashes": 750,
			"color": Color(0.62, 0.72, 0.84, 0.42)}})
	# Ash coming down like snow on a windless day. It comes only where a planet or a mood of one names it.
	api.weather({"id": "ash", "weight": 0.0, "min_time": 200.0, "max_time": 320.0, "wind": 0.35, "cover": 0.62,
		"cover_color": Color(0.15, 0.15, 0.175),
		"air": {"sun_energy": 0.92, "fog_end": 0.85},
		"fall": {"count": 6500, "color": Color(0.8, 0.8, 0.83, 0.75), "vary": 0.3, "width": 0.032, "length": 0.032,
			"speed": 1.1, "wind": 0.35, "sway": 0.7}})
