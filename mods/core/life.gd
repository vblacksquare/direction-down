extends RefCounted
## The harmless life of the game's planets (LifeDef): small muted things that keep away from trouble, and fewer of
## them as the run goes on. Models: tools/blender/build_life.py.

const DIR := "res://mods/core/models/life/"


static func register(api: ModApi) -> void:
	api.ambient_life({"id": "shellback", "kind": LifeDef.CRAWLER, "model": DIR + "shellback.glb", "count": 12,
		"group": Vector2i(2, 4), "places": ["open", "growth", "ruins"], "speed": 0.5, "flee": 6.0, "fades": 0.85})
	api.ambient_life({"id": "hopper", "kind": LifeDef.CRAWLER, "model": DIR + "hopper.glb", "count": 6,
		"group": Vector2i(1, 3), "places": ["open", "growth"], "not_weather": ["storm"], "speed": 1.0, "flee": 10.0,
		"hop": 0.22, "fades": 0.95})
	api.ambient_life({"id": "duskmoth", "kind": LifeDef.FLYER, "model": DIR + "moth.glb", "count": 10,
		"group": Vector2i(2, 4), "places": ["growth", "water"], "not_weather": ["rain", "storm"], "speed": 0.7,
		"flee": 5.0, "height": Vector2(0.5, 1.8), "fades": 1.0})
	api.ambient_life({"id": "farwing", "kind": LifeDef.FLOCK, "model": DIR + "farwing.glb", "count": 21,
		"group": Vector2i(5, 9), "not_weather": ["storm"], "speed": 8.0, "height": Vector2(28.0, 50.0),
		"size": Vector2(0.9, 1.5), "fades": 0.75})
	api.ambient_life({"id": "spores", "kind": LifeDef.SWARM, "model": DIR + "mote.glb", "count": 90,
		"places": ["growth", "open"], "not_weather": ["storm"], "speed": 0.25, "glow": 0.35,
		"rise": 1.4, "height": Vector2(0.2, 1.4), "size": Vector2(0.6, 1.4), "fades": 0.6})
	api.ambient_life({"id": "midges", "kind": LifeDef.SWARM, "model": DIR + "mote.glb", "count": 48,
		"places": ["water"], "not_weather": ["rain", "storm"], "speed": 1.6, "color": Color(0.14, 0.14, 0.16),
		"height": Vector2(0.4, 1.4), "size": Vector2(0.5, 0.8), "fades": 0.8})
	api.ambient_life({"id": "leaves", "kind": LifeDef.DRIFT, "model": DIR + "leaf.glb", "count": 36,
		"not_weather": ["rain"], "speed": 1.0, "height": Vector2(0.0, 7.0), "size": Vector2(0.8, 1.3), "fades": 0.4})
	api.ambient_life({"id": "ash", "kind": LifeDef.DRIFT, "model": DIR + "ash.glb", "count": 120,
		"not_weather": ["rain"], "speed": 0.55, "height": Vector2(0.0, 9.0), "fades": -0.8})
