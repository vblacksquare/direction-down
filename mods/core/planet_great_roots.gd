extends RefCounted
## A planet of the base game, the Great Roots: a green forest of giant roots, the one root of everything alive come up
## to the light. Its layout is roots_plan.gd (lanes, clearings, the roots and the mother root), its roots, veins and
## light roots_view.gd, the hollow and its knots roots_heart.gd. Pieces, textures, scatter and far scenery are in
## level/great_roots (tools/blender/root_blocks.py).

const RootsPlan := preload("roots_plan.gd")
const RootsView := preload("roots_view.gd")

const ID := "great_roots"
const DIR := "level/great_roots"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": RootsPlan.MAP_BLOCKS, "ring_blocks": RootsPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## Deep green shade under a cold sky, the light falling steep and pale between the roots.
const AIR := {
	"fog_color": Color(0.17, 0.27, 0.27),
	"fog_end": 1100.0,
	"fog_curve": 0.42,
	"fog_max": 0.93,
	"fog_color_lost": Color(0.05, 0.09, 0.1),
	"mist_color": Color(0.5, 0.68, 0.68),
	"mist_density": 0.011,
	"mist_height": 14.0,
	"mist_falloff": 0.3,
	"border_color": Color(0.22, 0.33, 0.33),
	"sun_pitch": -36.0,
	"sun_yaw": 48.0,
	"sun_color": Color(0.72, 0.87, 1.0),
	"sun_energy": 2.1,
	"ambient_energy": 1.9,
	"fill_energy": 0.25,
	"fill_color": Color(0.34, 0.55, 0.5),
	"exposure": 1.04,
	"saturation": 0.92,
	"contrast": 1.08,
	"tint": Color(0.92, 1.0, 1.02),
	"sky_zenith": Color(0.1, 0.19, 0.27),
	"sky_horizon": Color(0.34, 0.49, 0.49),
	"sky_ground": Color(0.1, 0.16, 0.15),
	"sky_cloud": Color(0.42, 0.56, 0.6),
	"sky_sun": Color(0.76, 0.91, 1.0),
	"cloud_cover": 0.62,
	"low_mist": 0.16,
	"low_mist_top": 1.3,
	"low_mist_color": Color(0.24, 0.36, 0.36),
	"planet_radius": 0.2,
	"rock_color": Color(0.2, 0.25, 0.24),
	"structure_color": Color(0.16, 0.2, 0.2),
	"meadow_green": Color(0.1, 0.23, 0.14),
	"meadow_moss": Color(0.05, 0.15, 0.11),
	"meadow_dry": Color(0.17, 0.22, 0.16),
	"soil_color": Color(0.09, 0.1, 0.09),
	"grass_amount": 0.75,
}


static func register(api: ModApi) -> void:
	# A green planet: one of the two a run may begin on (the field `green` comes with another branch). The orchestrator
	# puts it on the route.
	api.planet({"id": ID, "journey_order": -1, "rules": RULES, "common_pieces": false, "atmosphere": AIR,
		"blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "generator": RootsPlan.generate, "generator_threaded": true})
	RootsView.register(api, ID)
