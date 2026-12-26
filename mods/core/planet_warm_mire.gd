extends RefCounted
## A planet of the base game, the Warm Mire: a steaming bog with lights that lead off the path.

const ID := "warm_mire"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
