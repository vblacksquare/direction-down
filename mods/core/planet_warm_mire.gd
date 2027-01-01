extends RefCounted
## A planet of the base game, the Warm Mire: a steaming bog, warm like something asleep, where lights lead off the path.
## Its firm paths are laid over the generator's level by warm_mire_land.gd.

const Land := preload("warm_mire_land.gd")
const Dress := preload("warm_mire_dress.gd")
const Lights := preload("warm_mire_lights.gd")
const PlanetLook := preload("planet_look.gd")

const ID := "warm_mire"
const DIR := "level/warm_mire"

## The bog is a sea that never moves: it holds whoever stands in it, and nothing to open is ever put in it.
const TIDE := {"low": Land.LEVEL, "high": Land.LEVEL, "slow": 0.6, "full_depth": 0.45, "first": Vector2(1.0e9, 1.0e9)}

## One storey of flat land for the water to lie on: no swells, relief, river or craters of the generator.
const RULES := {
	"relief": false,
	"macro_amplitude": 0.0,
	"river": false,
	"crater_min": 0,
	"crater_max": 0,
	"water_min": 0,
	"water_max": 0,
	"fill_ratio": 0.38,
	"structure_min": 6,
	"structure_max": 8,
	"structure_spacing": 62.0,
	"mega_min": 2,
	"mega_max": 2,
	"mega_spacing": 130.0,
	"giant_prefixes": ["wm_giant_", "wm_snag_great"],
	# Four in the map and up to two in the ring round it, of five great things. The generator may deal one of them
	# twice: the land takes the second away (warm_mire_land.gd).
	"giant_min": 4,
	"giant_max": 4,
	"giant_spacing": 85.0,
	"scene_count": 170,
	"scene_spacing": 20.0,
	"scene_clear": 15.0,
	"vista_count": 10,
}


## Warm and tired: a grey-green dusk under a warm rim, dark water, the steam lying on it. Sight is short along the ground and long
## over the steam.
const AIR := {
	"fog_color": Color(0.39, 0.42, 0.37),
	"fog_end": 850.0,
	"fog_max": 0.9,
	"fog_color_lost": Color(0.16, 0.18, 0.16),
	"mist_color": Color(0.58, 0.63, 0.57),
	"mist_density": 0.012,
	"mist_height": 7.0,
	"mist_falloff": 0.45,
	"low_mist": 0.24,
	"low_mist_top": 0.7,
	"low_mist_color": Color(0.34, 0.38, 0.33),
	"border_color": Color(0.41, 0.44, 0.39),
	"sun_pitch": -18.0,
	"sun_yaw": 40.0,
	"sun_color": Color(0.95, 0.87, 0.74),
	"sun_energy": 1.7,
	"ambient_energy": 2.5,
	"shadow_opacity": 0.62,
	"fill_energy": 2.2,
	"fill_color": Color(0.5, 0.63, 0.7),
	"saturation": 0.78,
	"contrast": 1.04,
	"tint": Color(0.98, 1.0, 0.98),
	"sky_zenith": Color(0.13, 0.17, 0.19),
	"sky_horizon": Color(0.57, 0.52, 0.39),
	"sky_ground": Color(0.2, 0.21, 0.17),
	"sky_cloud": Color(0.3, 0.33, 0.3),
	"sky_sun": Color(1.0, 0.72, 0.38),
	"sky_glow": Color(0.86, 0.6, 0.28, 0.55),
	"sky_glow_height": 0.07,
	"cloud_cover": 0.62,
	"planet_radius": 0.2,
	"planet_dark": Color(0.07, 0.08, 0.075),
	"planet_light": Color(0.45, 0.43, 0.33),
	"planet_land": Color(0.24, 0.23, 0.17),
	"planet_air": Color(0.62, 0.56, 0.38),
	"water_color": Color(0.022, 0.027, 0.023),
	"water_clarity": 0.3,
	"water_waves": 0.2,
	"water_foam": 0.0,
	"water_flow": 0.0,
	"rock_color": Color(0.18, 0.19, 0.16),
	"structure_color": Color(0.15, 0.155, 0.135),
	"meadow_green": Color(0.23, 0.31, 0.23),
	"meadow_moss": Color(0.23, 0.27, 0.19),
	"meadow_dry": Color(0.4, 0.39, 0.28),
	"soil_color": Color(0.17, 0.16, 0.125),
	"grass_amount": 0.75,
	"cloud_depth": 0.25,
	# None of the paving the game lays round a landing and along the roads: it has sunk within a hand of the eye. The
	# bog has its own old stones (warm_mire_dress.gd).
	"paving_reach": 0.1,
	"paving_stone": Color(0.58, 0.6, 0.55),
	"paving_dust": 0.92,
	"paving_grey": 0.2,
}

## The drawn peat, sedge and silt, and the ancients' courses damp with moss (tools/textures/warm_mire.py).
const GROUND := {"detail": 0.58, "colourful": 0.85}
const STONES := {
	"native_stone": {"tint": Color(1.08, 1.08, 1.06), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0},
	"rock": {"detail": 0.8, "normal_strength": 0.3, "colourful": 1.0},
	"rock_brown": {"detail": 0.8, "normal_strength": 0.3, "colourful": 1.0},
}

## What the steam hides: what leaps, what drags under, what crawls. No wisp: a light in this bog is something else.
const FAUNA := {"spider": 0.6, "golem": 0.1, "coast_hopper": 0.7, "coast_grabber": 0.5}

const AMBIENCE := ["planet", "water", "insects", "growth", "ruins", "height", "underwater", "border", "surfacing", "bird",
	"stone", "howl", "beast", "mire_breath", "mire_bubbles"]
const LIFE := ["mire_midges", "mire_motes", "duskmoth", "farwing"]


static func register(api: ModApi) -> void:
	# Out of the journey until the orchestrator puts it on the route.
	api.planet({"id": ID, "journey_order": 350, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "tide": TIDE,
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA,
		"weather": {"clear": 4.0, "rain": 3.0, "storm": 0.7}, "shape": Land.shape,
		"picture": "pictures/warm_mire.webp"})
	api.level_blocks(DIR + "/scenes", ID)
	PlanetLook.register(api, ID, GROUND, STONES)
	_surroundings(api)
	api.on("level.dressed", Dress.dress)
	Lights.register(api, ID)
	_moods(api)
	_records(api)


static func _moods(api: ModApi) -> void:
	# The planet as it is: a grey-green dusk, warm along the rim.
	api.planet_mood({"id": "mire_dusk", "planet": ID})
	# A pale morning: the steam stands thick, and only what is tall stands out of it.
	api.planet_mood({"id": "mire_pale", "planet": ID, "weather": {"clear": 4.0, "rain": 3.0},
		"air": {"low_mist": 0.3, "low_mist_top": 1.0, "low_mist_color": Color(0.42, 0.44, 0.38),
			"fog_color": Color(0.44, 0.46, 0.42), "mist_color": Color(0.62, 0.64, 0.58), "mist_density": 0.015,
			"border_color": Color(0.53, 0.55, 0.5), "sun_pitch": -18.0, "sun_color": Color(0.87, 0.89, 0.86),
			"sun_energy": 1.35, "ambient_energy": 2.3, "sky_zenith": Color(0.22, 0.25, 0.25),
			"sky_horizon": Color(0.62, 0.63, 0.56), "sky_cloud": Color(0.51, 0.53, 0.48),
			"sky_glow": Color(0.75, 0.72, 0.55, 0.35), "cloud_cover": 0.75, "saturation": 0.72,
			"tint": Color(0.97, 1.0, 0.98), "water_color": Color(0.035, 0.04, 0.03)}})
	# The last of the light: dull rose along the rim over a slate bog, and the lights are seen from far.
	api.planet_mood({"id": "mire_ember", "planet": ID, "weather": {"clear": 6.0, "storm": 1.0},
		"air": {"sun_pitch": -8.0, "sun_color": Color(0.98, 0.74, 0.58), "sun_energy": 1.6, "ambient_energy": 3.6,
			"fog_color": Color(0.32, 0.27, 0.25), "mist_color": Color(0.47, 0.41, 0.38), "low_mist": 0.26,
			"low_mist_color": Color(0.3, 0.27, 0.26), "border_color": Color(0.33, 0.27, 0.24),
			"sky_zenith": Color(0.1, 0.11, 0.15), "sky_horizon": Color(0.5, 0.35, 0.27),
			"sky_cloud": Color(0.24, 0.21, 0.22), "sky_sun": Color(1.0, 0.6, 0.36),
			"sky_glow": Color(0.86, 0.45, 0.24, 0.6), "cloud_cover": 0.5, "fill_color": Color(0.45, 0.54, 0.72),
			"fill_energy": 1.5, "saturation": 0.72, "tint": Color(1.0, 0.98, 0.98),
			"water_color": Color(0.028, 0.022, 0.018)}})


## One record found on arriving, and one the stone of the ancients gives after the story's own.
static func _records(api: ModApi) -> void:
	api.record({"id": "warm_water", "found_by": "planet:" + ID, "order": 300, "needs": {"planets": [ID]}})
	api.record({"id": "stone_mire_lights", "found_by": "object:record_stone", "order": 301,
		"needs": {"planets": [ID]}})


static func _surroundings(api: ModApi) -> void:
	# The bog breathes out, and bubbles come up through it.
	api.sound({"id": "call_mire_breath", "files": [DIR + "/sounds/breath_01.wav", DIR + "/sounds/breath_02.wav",
		DIR + "/sounds/breath_03.wav"],
		"volume_db": -8.0, "bus": "Ambience", "pitch_random": 0.08, "volume_random_db": 2.0, "max_voices": 1})
	api.sound({"id": "call_mire_bubbles", "files": [DIR + "/sounds/bubbles_01.wav", DIR + "/sounds/bubbles_02.wav",
		DIR + "/sounds/bubbles_03.wav"], "volume_db": -14.0, "bus": "Ambience", "pitch_random": 0.15,
		"volume_random_db": 3.0, "max_voices": 2})
	api.ambience({"id": "mire_breath", "kind": AmbienceDef.CALL, "sound": "call_mire_breath", "weight": 0.8,
		"cooldown": 42.0, "distance": Vector2(30.0, 90.0), "height": Vector2(-2.0, 0.0), "planets": [ID]})
	api.ambience({"id": "mire_bubbles", "kind": AmbienceDef.CALL, "sound": "call_mire_bubbles", "places": ["water"],
		"weight": 2.2, "cooldown": 9.0, "distance": Vector2(5.0, 16.0), "height": Vector2(-1.0, 0.0), "planets": [ID]})
	api.ambient_life({"id": "mire_midges", "kind": LifeDef.SWARM, "model": "res://mods/core/models/life/mote.glb",
		"count": 70, "places": ["water", "growth"], "not_weather": ["rain", "storm"], "speed": 1.4,
		"color": Color(0.1, 0.08, 0.05), "height": Vector2(0.3, 1.6), "size": Vector2(0.4, 0.8), "fades": 0.8,
		"planets": [ID]})
	# What the bog breathes out: slow warm motes going up.
	api.ambient_life({"id": "mire_motes", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/mote.glb",
		"count": 60, "speed": 0.3, "color": Color(0.62, 0.52, 0.3), "height": Vector2(0.1, 2.2),
		"size": Vector2(0.4, 0.9), "rise": 0.5, "planets": [ID]})
