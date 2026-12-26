extends RefCounted
## A planet of the base game, the Great Roots: a green forest of giant roots, the one root of everything alive come up
## to the light. Its layout is roots_plan.gd (lanes, clearings, the roots and the mother root), its roots, veins and
## light roots_view.gd, the hollow and its knots roots_heart.gd. Pieces, textures, scatter and far scenery are in
## level/great_roots (tools/blender/root_blocks.py).

const RootsPlan := preload("roots_plan.gd")
const RootsView := preload("roots_view.gd")
const RootsHeart := preload("roots_heart.gd")

const ID := "great_roots"
const DIR := "level/great_roots"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": RootsPlan.MAP_BLOCKS, "ring_blocks": RootsPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## Deep green shade under a cold sky, the light falling steep and pale between the roots.
const AIR := {
	"fog_color": Color(0.17, 0.27, 0.27),
	"fog_end": 1100.0,
	"fog_curve": 0.42,
	"fog_max": 0.93,
	"fog_color_lost": Color(0.05, 0.09, 0.1),
	"mist_color": Color(0.5, 0.68, 0.68),
	"mist_density": 0.011,
	"mist_height": 14.0,
	"mist_falloff": 0.3,
	"border_color": Color(0.22, 0.33, 0.33),
	"sun_pitch": -36.0,
	"sun_yaw": 48.0,
	"sun_color": Color(0.72, 0.87, 1.0),
	"sun_energy": 2.1,
	"ambient_energy": 1.9,
	"fill_energy": 0.25,
	"fill_color": Color(0.34, 0.55, 0.5),
	"exposure": 1.04,
	"saturation": 0.92,
	"contrast": 1.08,
	"tint": Color(0.92, 1.0, 1.02),
	"sky_zenith": Color(0.1, 0.19, 0.27),
	"sky_horizon": Color(0.34, 0.49, 0.49),
	"sky_ground": Color(0.1, 0.16, 0.15),
	"sky_cloud": Color(0.42, 0.56, 0.6),
	"sky_sun": Color(0.76, 0.91, 1.0),
	"cloud_cover": 0.62,
	"low_mist": 0.16,
	"low_mist_top": 1.3,
	"low_mist_color": Color(0.24, 0.36, 0.36),
	"planet_radius": 0.2,
	"rock_color": Color(0.2, 0.25, 0.24),
	"structure_color": Color(0.16, 0.2, 0.2),
	"meadow_green": Color(0.1, 0.23, 0.14),
	"meadow_moss": Color(0.05, 0.15, 0.11),
	"meadow_dry": Color(0.17, 0.22, 0.16),
	"soil_color": Color(0.09, 0.1, 0.09),
	"grass_amount": 0.75,
}

## Who lives among the roots: mostly the spiders that run up their sides; the rest come as the run grows harder.
const FAUNA := {"spider": 1.0, "wisp": 0.45, "golem": 0.3}
## What is heard and what moves: a closed damp forest, none of the first planet's open meadow.
const AMBIENCE := ["planet", "growth", "insects", "height", "border", "underwater", "roots_groan", "beast", "collapse",
	"stone"]
const LIFE := ["shellback", "duskmoth", "spores", "leaves", "root_motes"]


static func register(api: ModApi) -> void:
	# A green planet: one of the two a run may begin on (the field `green` comes with another branch). The orchestrator
	# puts it on the route.
	api.planet({"id": ID, "journey_order": -1, "rules": RULES, "common_pieces": false, "atmosphere": AIR,
		"blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista",
		"generator": RootsPlan.generate, "generator_threaded": true, "picture": "pictures/great_roots.webp",
		"fauna": FAUNA, "ambience": AMBIENCE, "ambient_life": LIFE,
		"weather": {"clear": 4.0, "rain": 3.0, "storm": 0.5}})
	RootsView.register(api, ID)
	RootsHeart.register(api, ID)
	_surroundings(api)
	_moods(api)


## The forest's own calls and life.
static func _surroundings(api: ModApi) -> void:
	# The living wood strains, far off among the trunks.
	api.sound({"id": "call_root_groan", "files": ["sounds/world/root_groan_01.wav", "sounds/world/root_groan_02.wav",
		"sounds/world/root_groan_03.wav"], "volume_db": -9.0, "bus": "Ambience", "pitch_random": 0.06,
		"volume_random_db": 2.0, "max_voices": 1})
	api.ambience({"id": "roots_groan", "kind": AmbienceDef.CALL, "sound": "call_root_groan",
		"places": ["open", "growth", "height", "ruins", "border"], "weight": 1.6, "cooldown": 48.0,
		"distance": Vector2(55.0, 130.0), "height": Vector2(4.0, 40.0), "planets": [ID]})
	# Cold lights that rise out of the ground between the roots.
	api.ambient_life({"id": "root_motes", "kind": LifeDef.SWARM, "model": "res://mods/core/models/life/mote.glb",
		"count": 70, "places": ["open", "growth", "ruins"], "speed": 0.2, "color": Color(0.55, 0.85, 1.0), "glow": 0.8,
		"rise": 2.2, "height": Vector2(0.4, 4.0), "size": Vector2(0.4, 0.9), "fades": 0.9, "planets": [ID]})


## The moods: the forest as it is, its mornings full of mist, and the dim hour when only the veins are bright. All cold,
## and none of them so dark that a beast on the ground is lost.
static func _moods(api: ModApi) -> void:
	api.planet_mood({"id": "roots_shade", "planet": ID})
	api.planet_mood({"id": "roots_mist", "planet": ID, "weather": {"clear": 6.0, "rain": 2.0},
		"air": {"low_mist": 0.58, "low_mist_top": 1.7, "low_mist_color": Color(0.33, 0.47, 0.49), "sun_pitch": -22.0,
			"sun_yaw": 24.0, "sun_color": Color(0.82, 0.92, 1.0), "sun_energy": 1.5, "ambient_energy": 2.2,
			"fog_color": Color(0.3, 0.43, 0.45), "fog_end": 800.0, "mist_color": Color(0.5, 0.66, 0.67),
			"mist_density": 0.019, "mist_height": 24.0, "sky_zenith": Color(0.25, 0.36, 0.44),
			"sky_horizon": Color(0.55, 0.68, 0.68), "sky_cloud": Color(0.58, 0.68, 0.7), "cloud_cover": 0.45,
			"border_color": Color(0.46, 0.58, 0.58)}})
	api.planet_mood({"id": "roots_dusk", "planet": ID, "weather": {"clear": 3.0, "rain": 4.0, "storm": 1.0},
		"air": {"sun_pitch": -54.0, "sun_yaw": 70.0, "sun_color": Color(0.58, 0.75, 1.0), "sun_energy": 1.9,
			"ambient_energy": 3.6, "fill_energy": 0.8, "fill_color": Color(0.36, 0.58, 0.72),
			"fog_color": Color(0.11, 0.21, 0.27), "fog_end": 900.0, "mist_color": Color(0.26, 0.45, 0.53),
			"sky_zenith": Color(0.06, 0.12, 0.2), "sky_horizon": Color(0.2, 0.36, 0.45), "sky_cloud": Color(0.22, 0.36, 0.46),
			"sky_sun": Color(0.4, 0.6, 0.85), "cloud_cover": 0.75, "border_color": Color(0.08, 0.15, 0.2),
			"saturation": 0.86}})
