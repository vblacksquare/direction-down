extends RefCounted
## The weather of the first planet. Clear is the planet's own air, untouched; the rest darken it and keep its cold light.
## Numbers in "air" multiply the planet's (WeatherDef).


static func register(api: ModApi) -> void:
	api.weather({"id": "clear", "weight": 3.0, "min_time": 110.0, "max_time": 200.0})
	api.weather({"id": "rain", "weight": 4.0, "min_time": 120.0, "max_time": 220.0, "wet": 0.8, "wind": 1.25,
		"sound": "amb_rain",
		"air": {"sky_zenith": 0.62, "sky_horizon": 0.68, "sky_cloud": 0.62, "sky_sun": 0.45, "cloud_cover": 1.65,
			"planet_light": 0.5, "planet_land": 0.5, "planet_air": 0.5, "sun_energy": 0.45, "fog_color": 0.68, "fog_end": 0.4,
			"fog_max": 1.06, "mist_density": 2.2, "mist_color": 0.75, "border_color": 0.68, "saturation": 0.9,
			"water_color": 0.72},
		"fall": {"count": 11000, "splashes": 900}})
	api.weather({"id": "storm", "weight": 1.8, "min_time": 90.0, "max_time": 150.0, "wet": 1.0, "wind": 2.1,
		"lightning": 11.0, "sound": "amb_storm", "thunder_sound": "thunder",
		"air": {"sky_zenith": 0.38, "sky_horizon": 0.44, "sky_cloud": 0.36, "sky_sun": 0.2, "cloud_cover": 1.8,
			"planet_light": 0.25, "planet_land": 0.25, "planet_dark": 0.5, "planet_air": 0.25, "sun_energy": 0.24,
			"ambient_energy": 1.1, "fog_color": 0.42, "fog_end": 0.28, "fog_max": 1.1, "mist_density": 2.6, "mist_color": 0.5,
			"border_color": 0.44, "saturation": 0.88, "contrast": 1.03, "water_color": 0.5},
		"fall": {"count": 16000, "length": 0.95, "speed": 21.0, "wind": 7.5, "splashes": 1500,
			"color": Color(0.62, 0.72, 0.84, 0.42)}})
	# Something out there burned down: a dull, colourless day, flakes sinking slowly, here and there one still glowing.
	api.weather({"id": "ash", "weight": 2.2, "min_time": 110.0, "max_time": 190.0, "cover": 0.62,
		"cover_color": Color(0.36, 0.36, 0.38), "wind": 0.6, "sound": "amb_ash",
		"air": {"sky_zenith": Color(0.92, 0.74, 0.6), "sky_horizon": Color(0.76, 0.68, 0.63), "sky_cloud": Color(0.68, 0.62, 0.59),
			"sky_sun": 0.5, "cloud_cover": 1.5, "planet_light": 0.55, "planet_land": 0.55, "planet_air": 0.4, "sun_energy": 0.5,
			"fog_color": Color(0.74, 0.67, 0.62), "fog_end": 0.32, "fog_max": 1.06, "mist_density": 1.8,
			"mist_color": Color(0.72, 0.69, 0.67), "border_color": Color(0.72, 0.67, 0.64), "saturation": 0.72,
			"water_color": Color(0.85, 0.76, 0.72), "water_clarity": 0.8},
		"fall": {"count": 13000, "width": 0.055, "length": 0.055, "vary": 0.55, "speed": 1.1, "wind": 0.9, "sway": 0.45, "embers": 0.03,
			"color": Color(0.46, 0.46, 0.48, 0.9)}})
