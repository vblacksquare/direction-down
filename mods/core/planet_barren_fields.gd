extends RefCounted
## A planet of the base game, the Barren Fields: the Commission's first settlement on burnt land, sown three times, where nothing came up.

const ID := "barren_fields"


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1})
