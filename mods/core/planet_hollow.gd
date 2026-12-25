extends RefCounted
## A planet of the base game, the Hollow: caves under the skin of a living planet. No sky; the way leads down, and the
## boss waits at the bottom. Its plan of halls and galleries under the vault is hollow_plan.gd.

const HollowPlan := preload("hollow_plan.gd")

const ID := "hollow"
const DIR := "level/hollow"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": HollowPlan.MAP_BLOCKS, "ring_blocks": HollowPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## Dark and close: what light there is comes from the roof's two holes and from the walls; the far end of a hall fades
## into a cold haze, against which whatever moves is seen.
const AIR := {
	"ambient_color": Color(0.34, 0.42, 0.55),
	"ambient_energy": 1.0,
	"sun_pitch": -74.0,
	"sun_energy": 0.7,
	"sun_color": Color(0.7, 0.8, 1.0),
	"fog_color": Color(0.07, 0.1, 0.15),
	"fog_begin": 6.0,
	"fog_end": 170.0,
	"fog_curve": 0.7,
	"fog_max": 0.96,
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"grass_amount": 0.0,
}


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1, "atmosphere": AIR, "rules": RULES, "common_pieces": false,
		"generator": HollowPlan.generate, "generator_threaded": true, "weather": {"clear": 1.0}})
