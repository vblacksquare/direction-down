extends RefCounted
## A planet of the base game, the Salt Waste: the white floor of a sea that is not coming back, with the ancients' works standing out of the crust.

const ID := "salt_waste"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
