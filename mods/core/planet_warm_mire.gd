extends RefCounted
## A planet of the base game, the Warm Mire: a steaming bog, warm like something asleep, where lights lead off the path.
## Its firm paths are laid over the generator's level by warm_mire_land.gd.

const Land := preload("warm_mire_land.gd")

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
	"fill_ratio": 0.35,
	"structure_min": 6,
	"structure_max": 8,
	"structure_spacing": 62.0,
	"mega_min": 1,
	"mega_max": 2,
	"mega_spacing": 130.0,
	"giant_prefixes": ["wm_snag_great"],
	"giant_min": 3,
	"giant_max": 4,
	"giant_spacing": 85.0,
	"scene_count": 170,
	"scene_spacing": 20.0,
	"scene_clear": 15.0,
	"vista_count": 14,
}


static func register(api: ModApi) -> void:
	# Out of the journey until the orchestrator puts it on the route.
	api.planet({"id": ID, "journey_order": -1, "rules": RULES, "common_pieces": false, "tide": TIDE,
		"shape": Land.shape})
