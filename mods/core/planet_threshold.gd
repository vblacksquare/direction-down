extends RefCounted
## The last stage of the chapter, the Threshold: the station of those who guarded the living planets, hanging over a
## black hole that has been swallowing it for longer than anyone remembers. One still holds it: the boss
## "threshold_holder". No ship flies here: the way in is the altar hidden in the fog of an earlier planet
## (void_altar.gd), and nothing follows.

const Site := preload("threshold_site.gd")
const Hole := preload("threshold_hole.gd")
const Holder := preload("threshold_holder.gd")
const Air := preload("threshold_air.gd")
const Plan := preload("threshold_plan.gd")
const Look := preload("threshold_look.gd")
const Sounds := preload("threshold_sounds.gd")

const ID := Site.ID
const DIR := "level/threshold"

## The garrison: what is stone itself, what glows where no light is, and what hunts by ear in the dark.
const FAUNA := {"golem": 0.2, "wisp": 0.2, "spider": 0.5, "hollow_listener": 0.25, "hollow_hanger": 0.2}


static func register(api: ModApi) -> void:
	# Out of the draw and off the ship's way: only the hidden altar leads here.
	api.planet({"id": ID, "journey_order": -1, "journey_end": true, "journey_hidden": true, "rules": Plan.RULES, "common_pieces": false,
		"blocks": DIR, "merge_pieces": true, "generator": Plan.generate, "generator_threaded": true, "fauna": FAUNA,
		"weather": {"clear": 1.0}, "weather_change": 0.0, "boss": Site.BOSS, "atmosphere": Air.AIR,
		"ambience": Sounds.AMBIENCE, "ambient_life": Sounds.LIFE})
	_caches(api)
	Sounds.register(api)
	Look.register(api)
	Hole.register(api)
	Holder.register(api)


## A large chest on each side deck: what a detour off the way is for.
static func _caches(api: ModApi) -> void:
	api.map_object({"id": "threshold_cache", "name_key": "OBJECT_CHEST_LARGE_NAME", "planets": [ID], "count": 6, "placement": _on_a_side_deck,
		"model": "models/chest.glb", "mark": "chest", "sound": "chest_open", "price_curve": true, "cost": 90.0,
		"roll_tier": "large", "rarity": "green", "rarities": {"green": 68.0, "epic": 26.0, "red": 6.0}, "scale": 1.25,
		"body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.15, 0.29, 0.22), "trim": Color(0.44, 0.43, 0.38)})


## The next side deck that has no cache yet; with none left, anywhere.
static func _on_a_side_deck(level: Level, rng: RandomNumberGenerator) -> Variant:
	var spots: Array = level.layout.notes.get("caches", [])
	var taken: int = level.get_meta("threshold_caches", 0)
	if taken >= spots.size():
		return level.ground_point(rng)
	level.set_meta("threshold_caches", taken + 1)
	return spots[taken]
