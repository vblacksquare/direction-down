extends RefCounted
## Where the creatures of the later planets live besides their own (creatures.gd): each is at home on one, where it is
## met most, and strays to those that suit it at least a little, by the ground it uses, the weather or its kind. A guest
## weighs well under half of what it does at home, so a planet is still known by its own.
##
## All of them can do without what their home has: the hanger stands folded where there is no vault, the turtle and the
## fisher walk where there is no water, the icebreaker cracks any ground.

## Planet id ("" is the first) -> who strays there and its weight (ModApi.fauna).
const GUESTS := {
	# Mild and green: the small ones of the forest, and what the settlers' fields let out.
	"": {"roots_imp": 0.3, "roots_shaggy": 0.1, "fields_cockerel": 0.1},
	# The tide floods it: whoever knows water, and a digger of dry crust at the top of the beach.
	"ashen_coast": {"mire_turtle": 0.12, "mire_fisher": 0.056, "salt_pincer": 0.13},
	# Ruins (everything weighs little here, as the army holds it): still figures, a stare between the walls.
	"native_city": {"hollow_hanger": 0.03, "hollow_listener": 0.02, "salt_watcher": 0.02, "roots_imp": 0.05},
	# Caves: what creeps among roots, and what needs no light to stand and stare.
	"hollow": {"roots_imp": 0.14, "salt_watcher": 0.04, "mire_turtle": 0.06},
	# A dry open floor: leapers, a crust that cracks like ice, a storm that finds the tallest.
	"salt_waste": {"fields_locust": 0.09, "frozen_hammer": 0.08, "storm_moth": 0.04},
	# Snow over a hard crust: whoever digs in one, and the still ones.
	"frozen_reach": {"salt_pincer": 0.1, "hollow_listener": 0.05, "storm_moth": 0.055},
	# Cold cliffs in the wind.
	"storm_roost": {"frozen_blades": 0.14, "hollow_hanger": 0.1, "fields_cockerel": 0.1, "fields_locust": 0.1},
	# Wet shade, and perhaps the first planet of a run: nobody who strikes from afar.
	"great_roots": {"mire_turtle": 0.12, "hollow_listener": 0.05, "fields_cockerel": 0.1},
	# Roots stand in the bog too, and the sea is not far from its water.
	"warm_mire": {"roots_shaggy": 0.12, "roots_imp": 0.3, "coast_spitter": 0.05},
	# Dug earth: what lives in roots and what lives in crust.
	"barren_fields": {"roots_imp": 0.3, "roots_shaggy": 0.1, "salt_pincer": 0.1, "storm_moth": 0.055},
}


static func register(api: ModApi) -> void:
	for planet: String in GUESTS:
		api.fauna(planet, GUESTS[planet])
