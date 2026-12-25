extends RefCounted
## A planet of the base game, the Frozen Reach: a planet that has stopped, ice over everything the ancients left.

const ID := "frozen_reach"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
