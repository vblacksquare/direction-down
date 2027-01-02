extends RefCounted
## A planet of the base game, the Hollow: caves under the skin of a living planet. No sky; the way leads down, and the
## boss waits at the bottom. Its plan of halls and galleries under the vault is hollow_plan.gd, what is seen of its
## rock and light hollow_look.gd, and its pieces are in level/hollow (tools/blender/hollow_blocks.py).

const HollowPlan := preload("hollow_plan.gd")
const HollowLook := preload("hollow_look.gd")
const HollowTeeth := preload("hollow_teeth.gd")
const HollowWell := preload("hollow_well.gd")
const AltarContent := preload("altars.gd")
const Trees := preload("tree_dress.gd")

const ID := "hollow"
const DIR := "level/hollow"
## How far from the ancients' winch their stone of the quarry may stand, metres.
const QUARRY_REACH := 18.0

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": HollowPlan.MAP_BLOCKS, "ring_blocks": HollowPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## Dark and close: what light there is comes from the roof's two holes and from the walls; the far end of a hall fades
## into a cold haze, against which whatever moves is seen.
const AIR := {
	"ambient_color": Color(0.42, 0.455, 0.52),
	"ambient_energy": 1.45,
	"sun_pitch": -74.0,
	"sun_energy": 0.7,
	"sun_color": Color(0.7, 0.8, 1.0),
	"fog_color": Color(0.092, 0.116, 0.138),
	"fog_begin": 14.0,
	"fog_end": 160.0,
	"fog_curve": 0.85,
	"fog_max": 0.96,
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"grass_amount": 0.0,
}


## Who lives in the dark: what climbs the walls, what is stone itself, and what carries its own fire.
const FAUNA := {"spider": 0.34, "golem": 0.073, "wisp": 0.073}
## What is heard and what moves in the cave (PlanetDef.ambience, ambient_life): none of the open air's.
const AMBIENCE := ["hw_deep", "hw_drop", "hw_rubble", "hw_creak", "hw_drops_wet", "border", "underwater"]
const LIFE := ["hw_motes", "hw_dust"]


## The one sapling under the fallen roof: a thin stem and leaves paled by a light that reaches them seldom.
const TREES := {
	"bark": {"tint": Vector3(1.15, 1.08, 0.98), "moss_amount": 0.3},
	"leaf": {"leaf_dark": Color(0.2, 0.27, 0.17), "leaf_mid": Color(0.4, 0.5, 0.29), "leaf_lit": Color(0.65, 0.72, 0.43)},
}


static func register(api: ModApi) -> void:
	_sounds(api)
	_moods(api)
	Trees.register(api, ID, TREES)
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": 300, "atmosphere": AIR, "rules": RULES, "common_pieces": false,
		"blocks": DIR, "merge_pieces": true, "generator": HollowPlan.generate, "generator_threaded": true,
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA, "weather": {"clear": 1.0},
		"picture": "pictures/hollow.webp"})
	HollowLook.register(api, ID)
	HollowTeeth.register(api, ID)
	HollowWell.register(api, ID)
	# The navigator's line is found on the first landing; the quarry's once the ancients' stone there is read.
	api.record({"id": "hollow", "order": 60, "found_by": "planet:" + ID, "needs": {"planets": [ID]}})
	api.record({"id": "hollow_quarry", "order": 61, "found_by": "object:hw_stone", "needs": {"planets": [ID]}})
	# A stone of the ancients as elsewhere, but where they quarried the root.
	api.map_object({"id": "hw_stone", "name_key": "OBJECT_RECORD_STONE_NAME", "planets": [ID], "count": 1,
		"placement": _in_quarry, "model": "models/record_stone.glb", "body_size": Vector3(4.7, 6.5, 3.1),
		"scale": AltarContent.STRUCTURE_SCALE, "upright": true, "obstacle": true, "bot": false, "mark": "dot",
		"sound": "altar_use", "voice": "voice_stone", "glow": Color(0.92, 0.95, 1.0), "color": Color(0.45, 0.45, 0.43),
		"trim": Color(0.6, 0.56, 0.46), "hint": _stone_hint, "report": _stone_report})


## The hum of something very large, the drops, the stones that fall somewhere and the creak of the vault
## (tools/sounds/hollow.py), and what hangs in the air.
static func _sounds(api: ModApi) -> void:
	api.sound({"id": "hw_deep_loop", "files": [DIR + "/sounds/deep_loop.ogg"], "volume_db": -13.0, "loop": true,
		"bus": "Ambience", "pitch_random": 0.0, "volume_random_db": 0.0})
	for call: Array in [["hw_drip", -15.0], ["hw_rubble", -13.0], ["hw_creak", -14.0]]:
		var files: Array = []
		for i in 3:
			files.append("%s/sounds/%s_%02d.ogg" % [DIR, str(call[0]).trim_prefix("hw_"), i + 1])
		api.sound({"id": call[0], "files": files, "volume_db": call[1], "bus": "Ambience", "pitch_random": 0.1,
			"volume_random_db": 3.0, "max_voices": 3})
	api.ambience({"id": "hw_deep", "sound": "hw_deep_loop", "planets": [ID]})
	api.ambience({"id": "hw_drop", "kind": AmbienceDef.CALL, "sound": "hw_drip", "weight": 1.6, "cooldown": 8.0,
		"distance": Vector2(6.0, 30.0), "height": Vector2(0.0, 6.0), "not_weather": ["hw_drips"], "planets": [ID]})
	api.ambience({"id": "hw_drops_wet", "kind": AmbienceDef.CALL, "sound": "hw_drip", "weight": 6.0, "cooldown": 1.2,
		"distance": Vector2(3.0, 24.0), "height": Vector2(0.0, 5.0), "weather": ["hw_drips"], "planets": [ID]})
	api.ambience({"id": "hw_rubble", "kind": AmbienceDef.CALL, "sound": "hw_rubble", "weight": 0.8, "cooldown": 40.0,
		"distance": Vector2(30.0, 90.0), "height": Vector2(2.0, 14.0), "planets": [ID]})
	api.ambience({"id": "hw_creak", "kind": AmbienceDef.CALL, "sound": "hw_creak", "weight": 0.5, "cooldown": 75.0,
		"distance": Vector2(40.0, 120.0), "height": Vector2(10.0, 25.0), "planets": [ID]})
	api.ambient_life({"id": "hw_motes", "kind": LifeDef.SWARM, "model": "res://mods/core/models/life/mote.glb",
		"count": 60, "speed": 0.35, "color": Color(0.5, 0.72, 1.0), "height": Vector2(0.4, 3.5),
		"size": Vector2(0.35, 0.7), "planets": [ID]})
	api.ambient_life({"id": "hw_dust", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/ash.glb",
		"count": 50, "speed": 0.25, "color": Color(0.45, 0.46, 0.5), "height": Vector2(0.2, 5.0),
		"size": Vector2(0.4, 0.8), "planets": [ID]})


## The three ways the cave may be found: beating quietly, sighing warm air from below, or running with water.
static func _moods(api: ModApi) -> void:
	# What rises or drips instead of weather; no planet has it unless it names it.
	api.weather({"id": "hw_updraft", "weight": 0.0, "min_time": 600.0, "max_time": 900.0, "wind": 0.5,
		"fall": {"count": 2600, "color": Color(0.82, 0.68, 0.55, 0.7), "vary": 0.35, "width": 0.028, "length": 0.028,
			"speed": -1.3, "wind": 0.4, "sway": 0.8}})
	api.weather({"id": "hw_drips", "weight": 0.0, "min_time": 600.0, "max_time": 900.0, "wet": 1.0, "wind": 0.1,
		"fall": {"count": 420, "color": Color(0.6, 0.74, 0.9, 0.55), "width": 0.012, "length": 0.34, "speed": 11.0,
			"wind": 0.02}})
	api.planet_mood({"id": "hollow_pulse", "planet": ID})
	api.planet_mood({"id": "hollow_breath", "planet": ID, "weather": {"hw_updraft": 1.0},
		"air": {"ambient_color": Color(0.5, 0.43, 0.38), "fog_color": Color(0.14, 0.112, 0.092), "fog_end": 150.0,
			"sun_color": Color(1.0, 0.82, 0.62)}})
	api.planet_mood({"id": "hollow_damp", "planet": ID, "weather": {"hw_drips": 1.0},
		"air": {"ambient_color": Color(0.3, 0.4, 0.5), "ambient_energy": 1.6, "fog_color": Color(0.075, 0.115, 0.135),
			"fog_end": 140.0, "sun_energy": 0.55}})


static func _in_quarry(level: Level, rng: RandomNumberGenerator) -> Variant:
	var middle := Vector3.INF
	for pl: Dictionary in level.layout.placements:
		if pl.id == "hw_winch":
			middle = pl.center
	var at := level.ground_point(rng, 3.0)
	for i in 400:
		if middle == Vector3.INF or Vector2(at.x - middle.x, at.z - middle.z).length() < QUARRY_REACH:
			break
		at = level.ground_point(rng)
	return at


static func _stone_hint(_world: World, _p: Player, _object: Dictionary) -> String:
	return String(TranslationServer.translate("JOURNAL_STONE_HINT"))


static func _stone_report(_world: World, _p: Player, _object: Dictionary, _result: Dictionary) -> Array:
	return ["JOURNAL_STONE_READ"]
