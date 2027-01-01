extends RefCounted
## A planet of the base game, the Barren Fields: the Commission's first settlement, on land another party burned long
## ago. It was sown three times, and what came up was not sown. Its pieces, scatter and far scenery are in
## level/barren_fields (tools/blender/barren_fields_blocks.py), its plan of fields, tracks and farmsteads is
## barren_fields_plan.gd, what the settlers made is painted by barren_fields_look.gd and the sown fields are
## barren_fields_sowing.gd's.

const Plan := preload("barren_fields_plan.gd")
const Ground := preload("barren_fields_ground.gd")
const Look := preload("barren_fields_look.gd")
const Sowing := preload("barren_fields_sowing.gd")
const Round := preload("barren_fields_world.gd")
const Trees := preload("tree_dress.gd")

## No bird and no beast calls here: the wind, the metal, the doors and what stone gives back.
const AMBIENCE := ["planet", "barren_wind", "barren_mast", "barren_door", "stone", "collapse", "howl", "height",
	"underwater", "border"]
const LIFE := ["barren_chaff", "ash"]

const ID := "barren_fields"
const DIR := "level/barren_fields"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": Plan.MAP_BLOCKS, "ring_blocks": Plan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## A low grey day: cloud from edge to edge, a pale sun behind it, dust over brown-black soil. No colour of its own
## but what the settlers brought.
const AIR := {
	"fog_color": Color(0.44, 0.435, 0.425),
	"fog_end": 950.0,
	"fog_max": 0.92,
	"fog_color_lost": Color(0.14, 0.12, 0.11),
	"mist_color": Color(0.52, 0.5, 0.47),
	"mist_density": 0.012,
	"mist_height": 5.0,
	"mist_falloff": 0.45,
	"border_color": Color(0.46, 0.455, 0.44),
	"sun_pitch": -26.0,
	"sun_yaw": 34.0,
	"sun_color": Color(1.0, 0.95, 0.87),
	"sun_energy": 1.65,
	"ambient_energy": 3.9,
	"shadow_opacity": 0.55,
	"fill_energy": 0.5,
	"fill_color": Color(0.66, 0.7, 0.78),
	"fill_pitch": -60.0,
	"exposure": 1.1,
	"saturation": 0.86,
	"contrast": 1.05,
	"tint": Color(1.0, 0.995, 0.985),
	"sky_zenith": Color(0.18, 0.195, 0.22),
	"sky_horizon": Color(0.54, 0.535, 0.52),
	"sky_ground": Color(0.16, 0.135, 0.12),
	"sky_cloud": Color(0.31, 0.315, 0.34),
	"sky_sun": Color(0.98, 0.91, 0.76),
	"cloud_cover": 0.9,
	"planet_radius": 0.001,
	"planet_dark": Color(0.2, 0.19, 0.19),
	"planet_light": Color(0.4, 0.38, 0.36),
	"planet_land": Color(0.3, 0.29, 0.28),
	"planet_air": Color(0.45, 0.42, 0.4),
	"rock_color": Color(0.27, 0.25, 0.23),
	"structure_color": Color(0.2, 0.18, 0.16),
	"meadow_green": Color(0.275, 0.242, 0.201),
	"meadow_moss": Color(0.25, 0.221, 0.186),
	"meadow_dry": Color(0.43, 0.385, 0.305),
	"soil_color": Color(0.19, 0.163, 0.133),
	# Nothing grows: no carpet of grass at all. What is left of the sowings lies with the pebbles (the scatter).
	"grass_amount": 0.0,
	"cloud_depth": 0.14,
	"clump_depth": 0.22,
	"paving_stone": Color(0.9, 0.87, 0.82),
	"paving_dust": 0.85,
	"paving_joints": 0.2,
	"paving_grey": 0.0,
	"paving_reach": 0.0,
}

## What is left alive here: crawlers out of the furrows, now and then something heavier.
const FAUNA := {"spider": 1.0, "golem": 0.16, "wisp": 0.15}


## The burnt trees: dark scorched bark (not so dark that a trunk is a black stroke), the broken wood smoked brown.
const TREES := {
	"bark": {"tint": Vector3(0.82, 0.68, 0.6), "colour_kept": 0.62, "moss_amount": 0.0},
	"end": {"tint": Vector3(0.44, 0.33, 0.25), "colour_kept": 0.85, "moss_amount": 0.0},
}


static func register(api: ModApi) -> void:
	# Out of the journey until the first story chapter is put together.
	api.planet({"id": ID, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "generator": Plan.generate, "generator_threaded": true,
		"merge_pieces": true, "journey_order": 360, "fauna": FAUNA,
		"ambience": AMBIENCE, "ambient_life": LIFE, "picture": "pictures/barren_fields.webp",
		"weather": {"clear": 4.0, "bf_dust": 3.0, "storm": 1.5}})
	Look.register(api, ID)
	Trees.register(api, ID, TREES)
	Sowing.register(api, ID)
	Ground.register(api, ID)
	Round.register(api, ID)
