extends RefCounted
## A planet of the base game, the Frozen Reach: a planet that did not die but stopped, ice over everything the ancients
## left. Its pieces, textures, scatter and far scenery are in level/frozen_reach (tools/blender/frozen_blocks.py; the
## drawn ground and stone by tools/textures/frozen_reach.py); the land is the generator's, then laid over by frozen_geography.gd: dunes, lakes of ice between
## banks with a few passes, long walls of black rock.

const PlanetLook := preload("planet_look.gd")
const Geography := preload("frozen_geography.gd")
const View := preload("frozen_view.gd")
const Chest := preload("frozen_chest.gd")
const Air := preload("frozen_air.gd")

const ID := "frozen_reach"
const DIR := "level/frozen_reach"

## Wide and open: few buildings, far apart, and the land itself between them, raised and sunk. No water or craters: the
## lakes and the river are ice (frozen_geography.gd).
const RULES := {
	"structure_min": 9,
	"structure_max": 12,
	"structure_spacing": 52.0,
	"mega_min": 4,
	"mega_max": 4,
	"mega_spacing": 105.0,
	"biggest_max": 6,
	"scene_count": 150,
	"scene_spacing": 26.0,
	"vista_count": 12,
	"vista_spacing": 75.0,
	"water_min": 0,
	"water_max": 0,
	"giant_prefixes": ["fr_spire_"],
	"giant_min": 3,
	"giant_max": 4,
	"giant_spacing": 90.0,
	"macro_amplitude": 1.3,
	"macro_wavelength": 140.0,
	"relief": true,
	"relief_flat_chance": 0.0,
	"relief_scale": 1.4,
	"relief_stretch": 1.1,
	"highland_share": 0.34,
	"highland_height": 8.5,
	"highland_height_spread": 0.12,
	"highland_wander": 30.0,
	"highland_run_min": 18.0,
	"highland_run_max": 42.0,
	"highland_ramp_run": 46.0,
	"highland_ramp_width": 50.0,
	"highland_ramp_spacing": 86.0,
	"river": false,
	"crater_min": 0,
	"crater_max": 0,
}

## The air the Plains have, colder: a pale overcast of steel and grey-white snow, shade only a little bluer than the
## light, and the low sun left as one dull thread of red on the rim of the sky.
const AIR := {
	"fog_color": Color(0.45, 0.5, 0.59),
	"fog_end": 2300.0,
	"fog_curve": 0.36,
	"fog_max": 0.85,
	"fog_color_lost": Color(0.2, 0.23, 0.3),
	"mist_color": Color(0.62, 0.67, 0.75),
	"mist_density": 0.012,
	"mist_height": 9.0,
	"mist_falloff": 0.3,
	"mist_air": 0.0004,
	"border_color": Color(0.6, 0.65, 0.73),
	"sun_pitch": -28.0,
	"sun_yaw": 48.0,
	"sun_color": Color(0.93, 0.92, 0.94),
	"sun_energy": 1.26,
	"ambient_energy": 2.3,
	"shadow_opacity": 0.46,
	"fill_energy": 0.34,
	"fill_color": Color(0.62, 0.71, 0.9),
	"fill_pitch": -52.0,
	"exposure": 0.95,
	"saturation": 0.82,
	"contrast": 1.07,
	"tint": Color(0.96, 0.98, 1.02),
	"sky_zenith": Color(0.17, 0.23, 0.33),
	"sky_horizon": Color(0.5, 0.545, 0.62),
	"sky_ground": Color(0.3, 0.34, 0.41),
	"sky_cloud": Color(0.34, 0.39, 0.49),
	"sky_sun": Color(0.93, 0.9, 0.9),
	"cloud_cover": 0.62,
	"sky_glow": Color(0.52, 0.19, 0.18, 0.95),
	"sky_glow_height": 0.09,
	"sky_glow_toward": 1.0,
	"planet_radius": 0.22,
	"planet_dark": Color(0.16, 0.19, 0.27),
	"planet_light": Color(0.62, 0.65, 0.72),
	"planet_land": Color(0.38, 0.4, 0.48),
	"planet_air": Color(0.55, 0.62, 0.78),
	"rock_color": Color(0.34, 0.37, 0.44),
	"structure_color": Color(0.34, 0.37, 0.44),
	"meadow_green": Color(0.38, 0.415, 0.47),
	"meadow_moss": Color(0.28, 0.33, 0.41),
	"meadow_dry": Color(0.5, 0.515, 0.55),
	"soil_color": Color(0.21, 0.23, 0.27),
	"grass_amount": 0.8,
	"cloud_depth": 0.55,
	"clump_depth": 0.0,
	"paving_stone": Color(0.95, 0.96, 1.02),
	"paving_dust": 0.2,
	"paving_joints": 0.62,
	"paving_grey": 0.0,
	"paving_reach": 0.0,
}

## The drawn snow and the ancients' courses with rime in them (tools/textures/frozen_reach.py).
const GROUND := {"detail": 0.9, "colourful": 0.75}
const STONES := {
	"native_stone": {"tint": Color(1.15, 1.15, 1.15), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0},
	"rock": {"detail": 0.65, "normal_strength": 0.3, "colourful": 1.0},
	"rock_brown": {"detail": 0.65, "normal_strength": 0.3, "colourful": 1.0},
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
	var rules := RULES.duplicate(true)
	# The raised land of every run is of this planet's own shape.
	rules.highland_shapes = {"banks": {"weight": 1.0, "field": Geography.high}}
	api.planet({"id": ID, "journey_order": 320, "atmosphere": AIR, "rules": rules, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista",
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA, "weather": WEATHER,
		"shape": Geography.shape, "picture": "pictures/frozen_reach.webp"})
	PlanetLook.register(api, ID, GROUND, STONES)
	View.register(api, ID)
	Chest.register(api, ID)
	Air.register(api, ID)
