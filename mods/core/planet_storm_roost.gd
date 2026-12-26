extends RefCounted
## A planet of the base game, the Storm Roost: nesting cliffs over a storm, shelves of rock joined by narrow ways.

const ID := "storm_roost"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
