extends RefCounted
## A planet of the base game, the Frozen Reach: a planet that did not die but stopped, ice over everything the ancients
## left. Its pieces, textures, scatter and far scenery are in level/frozen_reach (tools/blender/frozen_blocks.py and
## frozen_textures.py); the land is the generator's, then laid over by frozen_geography.gd: dunes, lakes of ice between
## banks with a few passes, long walls of black rock.

const Geography := preload("frozen_geography.gd")
const View := preload("frozen_view.gd")
const Chest := preload("frozen_chest.gd")
const Air := preload("frozen_air.gd")

const ID := "frozen_reach"
const DIR := "level/frozen_reach"

## Wide and open: few buildings, far apart, and the walls of the land itself between them. No water, river or craters:
## every lake here is ice.
const RULES := {
	"structure_min": 6,
	"structure_max": 8,
	"structure_spacing": 62.0,
	"mega_min": 1,
	"mega_max": 2,
	"mega_spacing": 130.0,
	"water_min": 0,
	"water_max": 0,
	"giant_prefixes": ["fr_spire_"],
	"giant_min": 3,
	"giant_max": 4,
	"giant_spacing": 90.0,
	"macro_amplitude": 0.7,
	"river": false,
	"crater_min": 0,
	"crater_max": 0,
}

## A low red sun that warms nothing, blue shade, air so clear that the far things stand sharp.
const AIR := {
	"fog_color": Color(0.17, 0.2, 0.38),
	"fog_end": 3400.0,
	"fog_curve": 0.42,
	"fog_max": 0.84,
	"fog_color_lost": Color(0.05, 0.07, 0.15),
	"mist_color": Color(0.46, 0.54, 0.8),
	"mist_density": 0.008,
	"mist_height": 4.0,
	"mist_falloff": 0.5,
	"mist_air": 0.0001,
	"border_color": Color(0.2, 0.25, 0.44),
	"sun_pitch": -9.0,
	"sun_yaw": 48.0,
	"sun_color": Color(1.0, 0.5, 0.34),
	"sun_energy": 2.1,
	"ambient_energy": 2.3,
	"shadow_opacity": 0.92,
	"fill_energy": 0.6,
	"fill_color": Color(0.22, 0.55, 0.95),
	"fill_pitch": -48.0,
	"exposure": 1.04,
	"saturation": 0.96,
	"contrast": 1.08,
	"tint": Color(0.92, 0.99, 1.06),
	"sky_zenith": Color(0.02, 0.045, 0.13),
	"sky_horizon": Color(0.28, 0.24, 0.42),
	"sky_ground": Color(0.07, 0.1, 0.2),
	"sky_cloud": Color(0.17, 0.15, 0.3),
	"sky_sun": Color(1.0, 0.34, 0.2),
	"cloud_cover": 0.26,
	"sky_glow": Color(0.85, 0.2, 0.12, 0.7),
	"sky_glow_height": 0.13,
	"sky_glow_toward": 1.0,
	"planet_radius": 0.22,
	"planet_dark": Color(0.02, 0.035, 0.09),
	"planet_light": Color(0.5, 0.28, 0.3),
	"planet_land": Color(0.26, 0.17, 0.24),
	"planet_air": Color(0.62, 0.3, 0.34),
	"rock_color": Color(0.06, 0.07, 0.11),
	"structure_color": Color(0.11, 0.13, 0.19),
	"meadow_green": Color(0.34, 0.5, 0.66),
	"meadow_moss": Color(0.2, 0.34, 0.52),
	"meadow_dry": Color(0.5, 0.64, 0.76),
	"soil_color": Color(0.12, 0.15, 0.25),
	"grass_amount": 0.0,
	"cloud_depth": 0.25,
	"clump_depth": 0.0,
	"paving_stone": Color(0.55, 0.64, 0.85),
	"paving_dust": 0.92,
	"paving_joints": 0.22,
	"paving_grey": 0.0,
	"paving_reach": 0.0,
}

## Who lives here, of the game's own: what walks, what climbs, what drifts, and what waits under the snow.
const FAUNA := {"golem": 0.15, "wisp": 0.17, "spider": 0.6, "coast_grabber": 0.35}

## What is heard and what moves here (PlanetDef.ambience, ambient_life).
const AMBIENCE := ["planet", "reach_still", "reach_ice", "ruins", "border", "stone"]
const LIFE := ["reach_glint"]
## The odds of its weather, under the mood that keeps the planet's own air.
const WEATHER := {"clear": 3.0, "reach_snow": 4.0, "reach_blizzard": 1.0}


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": 320, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista",
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA, "weather": WEATHER,
		"shape": Geography.shape, "picture": "pictures/frozen_reach.webp"})
	View.register(api, ID)
	Chest.register(api, ID)
	Air.register(api, ID)
