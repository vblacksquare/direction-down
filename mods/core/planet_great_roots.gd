extends RefCounted
## A planet of the base game, the Great Roots: a green forest of giant roots, the one root of everything alive come up
## to the light. Its layout is roots_plan.gd (lanes, clearings, the roots and the mother root), its roots, veins and
## light roots_view.gd, the hollow and its knots roots_heart.gd. Pieces, textures, scatter and far scenery are in
## level/great_roots (tools/blender/root_blocks.py).

const RootsPlan := preload("roots_plan.gd")

const ID := "great_roots"
const DIR := "level/great_roots"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": RootsPlan.MAP_BLOCKS, "ring_blocks": RootsPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}


static func register(api: ModApi) -> void:
	# A green planet: one of the two a run may begin on (the field `green` comes with another branch). The orchestrator
	# puts it on the route.
	api.planet({"id": ID, "journey_order": -1, "rules": RULES, "common_pieces": false,
		"generator": RootsPlan.generate, "generator_threaded": true})
