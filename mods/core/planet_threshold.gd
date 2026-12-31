extends RefCounted
## The last stage of the chapter, the Threshold: the station of those who guarded the living planets, hanging over a
## black hole that has been swallowing it for longer than anyone remembers. One still holds it: the boss
## "threshold_holder". Every run that flies on after its fourth planet comes here, and nowhere from here.

const Site := preload("threshold_site.gd")
const Hole := preload("threshold_hole.gd")
const Holder := preload("threshold_holder.gd")
const Air := preload("threshold_air.gd")

const ID := Site.ID
const DIR := "level/threshold"


static func register(api: ModApi) -> void:
	# Out of the draw: the journey comes here by itself, after the planets of a round.
	api.planet({"id": ID, "journey_order": -1, "generator": _blank, "generator_threaded": true,
		"boss": Site.BOSS, "atmosphere": Air.AIR})
	Hole.register(api)
	Holder.register(api)


static func _blank(_run_seed: int, _pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout:
	return LevelGenerator.blank(int(rules.map_blocks), int(rules.ring_blocks))
