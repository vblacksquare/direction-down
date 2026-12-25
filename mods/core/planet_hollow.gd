extends RefCounted
## A planet of the base game, the Hollow: caves under the skin of a living planet. No sky; the way leads down, and the boss waits at the bottom.

const ID := "hollow"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
