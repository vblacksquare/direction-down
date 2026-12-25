extends RefCounted
## A planet of the base game, the Great Roots: a green forest of giant roots, the one root of everything alive come up to the light.

const ID := "great_roots"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
