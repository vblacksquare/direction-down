extends RefCounted
## What is heard and what drifts on the Threshold: the hum of the pull, old metal and stone groaning far off, a chain
## taking a strain (tools/sounds/threshold_land.py), and the dust that all goes one way, north, into the hole.

const Site := preload("threshold_site.gd")

const DIR := "level/threshold/sounds"
## The planet's own lists (PlanetDef.ambience, ambient_life): no wind of the open air, nothing alive.
const AMBIENCE: Array[String] = ["th_hum", "th_groan", "th_grind", "th_chain"]
const LIFE: Array[String] = ["th_dust", "th_grit"]


static func register(api: ModApi) -> void:
	api.sound({"id": "th_hum_loop", "files": [DIR + "/hum_loop.ogg"], "volume_db": -12.0, "loop": true,
		"bus": "Ambience", "pitch_random": 0.0, "volume_random_db": 0.0})
	for call: Array in [["th_groan", -13.0], ["th_grind", -13.0], ["th_chain", -15.0]]:
		var files: Array = []
		for i in 3:
			files.append("%s/%s_%02d.ogg" % [DIR, str(call[0]).trim_prefix("th_"), i + 1])
		api.sound({"id": call[0], "files": files, "volume_db": call[1], "bus": "Ambience", "pitch_random": 0.08,
			"volume_random_db": 2.0, "max_voices": 2})
	api.ambience({"id": "th_hum", "sound": "th_hum_loop", "planets": [Site.ID], "fades": -0.4})
	api.ambience({"id": "th_groan", "kind": AmbienceDef.CALL, "weight": 1.2, "cooldown": 22.0, "planets": [Site.ID],
		"distance": Vector2(30.0, 90.0), "height": Vector2(-20.0, 4.0), "fades": -0.6})
	api.ambience({"id": "th_grind", "kind": AmbienceDef.CALL, "weight": 0.8, "cooldown": 38.0, "planets": [Site.ID],
		"distance": Vector2(45.0, 120.0), "height": Vector2(-12.0, 14.0), "fades": -0.6})
	api.ambience({"id": "th_chain", "kind": AmbienceDef.CALL, "weight": 0.7, "cooldown": 30.0, "planets": [Site.ID],
		"distance": Vector2(30.0, 100.0), "height": Vector2(4.0, 30.0), "fades": -0.4})
	api.ambient_life({"id": "th_dust", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/ash.glb",
		"count": 110, "speed": 0.9, "way": Vector3(0.0, 0.03, -1.0), "color": Color(0.66, 0.56, 0.48),
		"height": Vector2(0.2, 9.0), "size": Vector2(0.25, 0.7), "fades": -0.4, "planets": [Site.ID]})
	api.ambient_life({"id": "th_grit", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/ash.glb",
		"count": 24, "speed": 3.2, "way": Vector3(0.0, 0.06, -1.0), "color": Color(0.3, 0.27, 0.27),
		"height": Vector2(0.4, 7.0), "size": Vector2(0.5, 1.2), "fades": -0.4, "planets": [Site.ID]})
