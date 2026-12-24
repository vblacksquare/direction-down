extends RefCounted
## The moods of the three planets (PlanetMoodDef): the same ground looks different from run to run. The first of each
## planet is the planet as it is. All keep the cold blue light as the ground note; none is neon, and none hides an
## enemy, a mark on the ground or a thing lying on it.

const COAST := "ashen_coast"
const CITY := "native_city"


static func register(api: ModApi) -> void:
	_plains(api)
	_coast(api)
	_city(api)


static func _plains(api: ModApi) -> void:
	api.planet_mood({"id": "plains_cold_day", "planet": ""})
	# Before evening: the sun stands low and pale gold, everything throws a long shadow.
	api.planet_mood({"id": "plains_low_sun", "planet": "", "weather": {"clear": 6.0, "rain": 2.0, "storm": 0.5},
		"air": {"sun_pitch": -9.5, "sun_yaw": 64.0, "sun_color": Color(0.98, 0.87, 0.68), "sun_energy": 2.8,
			# Long shadows, but none so deep that a hero or a beast is lost in one: a cold light from across the sun.
			"ambient_energy": 2.4, "shadow_opacity": 0.85, "fill_energy": 0.75, "fill_color": Color(0.5, 0.63, 0.96),
			"fill_pitch": -38.0, "fog_color": Color(0.43, 0.47, 0.59), "mist_color": Color(0.76, 0.74, 0.76),
			"sky_zenith": Color(0.15, 0.23, 0.41), "sky_horizon": Color(0.66, 0.62, 0.62), "sky_cloud": Color(0.47, 0.49, 0.62),
			"sky_sun": Color(1.0, 0.77, 0.47), "cloud_cover": 0.45, "sky_glow": Color(0.93, 0.74, 0.5, 0.75),
			"sky_glow_height": 0.09, "sky_glow_toward": 0.75, "cloud_depth": 0.45, "tint": Color(0.92, 0.97, 1.08),
			"meadow_green": Color(0.2, 0.265, 0.235), "meadow_moss": Color(0.16, 0.23, 0.21),
			"meadow_dry": Color(0.31, 0.32, 0.29), "soil_color": Color(0.17, 0.18, 0.2)}})
	# Morning: mist fills the low ground, and only what is tall stands out of it.
	api.planet_mood({"id": "plains_mist", "planet": "", "weather": {"clear": 8.0, "rain": 1.0},
		"air": {"low_mist": 0.93, "low_mist_top": 1.6, "low_mist_color": Color(0.64, 0.69, 0.76), "sun_pitch": -15.0,
			"sun_yaw": 20.0, "sun_color": Color(0.86, 0.9, 1.0), "sun_energy": 1.15, "ambient_energy": 2.1,
			"fog_color": Color(0.6, 0.66, 0.73), "fog_end": 1500.0, "mist_color": Color(0.82, 0.86, 0.9),
			"mist_density": 0.018, "sky_zenith": Color(0.36, 0.46, 0.6), "sky_horizon": Color(0.68, 0.73, 0.78),
			"sky_cloud": Color(0.72, 0.76, 0.8), "cloud_cover": 0.42, "cloud_depth": 0.25, "contrast": 1.0,
			"border_color": Color(0.68, 0.73, 0.79)}})


static func _coast(api: ModApi) -> void:
	api.planet_mood({"id": "coast_overcast", "planet": COAST})
	# A black storm coming in from the sea, with a bright strip under its edge.
	api.planet_mood({"id": "coast_storm", "planet": COAST, "weather": {"storm": 6.0, "rain": 2.0, "clear": 1.0},
		"air": {"sun_energy": 1.7, "sun_color": Color(0.75, 0.81, 0.96), "ambient_energy": 2.7,
			"fog_color": Color(0.22, 0.27, 0.35), "fog_end": 1400.0, "mist_color": Color(0.45, 0.5, 0.6),
			"border_color": Color(0.27, 0.31, 0.4), "sky_zenith": Color(0.02, 0.035, 0.07), "sky_horizon": Color(0.27, 0.31, 0.4),
			"sky_cloud": Color(0.09, 0.11, 0.17), "sky_sun": Color(0.5, 0.56, 0.7), "cloud_cover": 0.95,
			"sky_glow": Color(0.8, 0.86, 0.93, 0.92), "sky_glow_height": 0.062, "sky_glow_toward": 0.85, "sky_front": 0.92,
			"water_color": Color(0.03, 0.08, 0.11), "water_waves": 1.7, "water_foam": 1.5, "saturation": 0.86}})
	# A still, pale day on which the ash comes down like snow.
	api.planet_mood({"id": "coast_ash", "planet": COAST, "weather": {"ash": 1.0},
		"air": {"sun_pitch": -31.0, "sun_color": Color(0.9, 0.9, 0.94), "sun_energy": 1.6, "ambient_energy": 2.2,
			"fog_color": Color(0.48, 0.5, 0.56), "fog_end": 1600.0, "mist_color": Color(0.76, 0.76, 0.78),
			"mist_density": 0.026, "border_color": Color(0.55, 0.57, 0.62), "sky_zenith": Color(0.21, 0.26, 0.37),
			"sky_horizon": Color(0.57, 0.58, 0.63), "sky_cloud": Color(0.48, 0.5, 0.57), "sky_sun": Color(0.92, 0.9, 0.88),
			"cloud_cover": 0.8, "planet_light": Color(0.62, 0.62, 0.68), "contrast": 1.04, "saturation": 0.82,
			"water_waves": 0.2, "water_foam": 0.35, "soil_color": Color(0.23, 0.23, 0.24),
			"meadow_green": Color(0.35, 0.36, 0.37), "meadow_dry": Color(0.47, 0.47, 0.49)}})


static func _city(api: ModApi) -> void:
	api.planet_mood({"id": "city_moon", "planet": CITY})
	# The great moon goes black, a thin red ring round it, and the ground turns cold.
	api.planet_mood({"id": "city_eclipse", "planet": CITY, "weather": {"clear": 4.0, "rain": 1.0},
		"air": {"planet_radius": 0.21, "planet_dark": Color(0.008, 0.008, 0.016), "planet_light": Color(0.016, 0.016, 0.028),
			"planet_land": Color(0.012, 0.012, 0.022), "planet_air": Color(0.06, 0.03, 0.05),
			"planet_ring": Color(0.66, 0.16, 0.11, 0.95), "sun_color": Color(0.52, 0.6, 0.86), "sun_energy": 1.25,
			"ambient_energy": 7.0, "fill_color": Color(0.36, 0.52, 0.94), "fog_color": Color(0.13, 0.18, 0.31),
			"mist_color": Color(0.38, 0.47, 0.72), "border_color": Color(0.18, 0.22, 0.36),
			"sky_zenith": Color(0.016, 0.024, 0.07), "sky_horizon": Color(0.17, 0.21, 0.36), "sky_cloud": Color(0.07, 0.09, 0.18),
			"sky_sun": Color(0.2, 0.24, 0.4), "cloud_cover": 0.34, "tint": Color(0.9, 0.96, 1.08),
			"soil_color": Color(0.11, 0.125, 0.175)}})
	# Fires far off behind the roofs, the smoke over them lit from below.
	api.planet_mood({"id": "city_fires", "planet": CITY, "weather": {"clear": 3.0, "rain": 1.0},
		"air": {"sky_glow": Color(0.86, 0.38, 0.15, 0.9), "sky_glow_height": 0.11, "sky_glow_broken": 1.0,
			"sky_zenith": Color(0.04, 0.05, 0.11), "sky_horizon": Color(0.34, 0.27, 0.36), "sky_cloud": Color(0.27, 0.19, 0.22),
			"cloud_cover": 0.72, "fog_color": Color(0.27, 0.25, 0.36), "mist_color": Color(0.58, 0.52, 0.64),
			"border_color": Color(0.33, 0.29, 0.4), "planet_light": Color(0.36, 0.34, 0.46),
			"planet_land": Color(0.19, 0.18, 0.28), "planet_air": Color(0.45, 0.3, 0.38),
			"sun_color": Color(0.76, 0.72, 0.9), "sun_energy": 1.55}})
