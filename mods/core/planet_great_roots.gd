extends RefCounted
## A planet of the base game, the Great Roots: a green forest of giant roots, the one root of everything alive come up
## to the light. Its layout is roots_plan.gd (lanes, clearings, the roots and the mother root), its roots, veins and
## light roots_view.gd, the hollow and its knots roots_heart.gd. Pieces, textures, scatter and far scenery are in
## level/great_roots (tools/blender/root_blocks.py).

const PlanetLook := preload("planet_look.gd")
const RootsPlan := preload("roots_plan.gd")
const RootsView := preload("roots_view.gd")
const RootsHeart := preload("roots_heart.gd")

const ID := "great_roots"
const DIR := "level/great_roots"

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": RootsPlan.MAP_BLOCKS, "ring_blocks": RootsPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## A forest under a pale cold sky: warm grey-brown wood, quiet green leaves, a cold haze that thins the far trunks.
## The shade is lit (its own colour, and some of the sun let into the shadows), so nothing on the ground is lost.
const AIR := {
	"fog_color": Color(0.5, 0.57, 0.61),
	"fog_end": 950.0,
	"fog_curve": 0.62,
	"fog_max": 0.92,
	"fog_color_lost": Color(0.1, 0.14, 0.17),
	"mist_color": Color(0.7, 0.76, 0.78),
	"mist_density": 0.008,
	"mist_height": 14.0,
	"mist_falloff": 0.3,
	"border_color": Color(0.54, 0.61, 0.64),
	"sun_pitch": -46.0,
	"sun_yaw": 48.0,
	"sun_color": Color(0.95, 0.94, 0.9),
	"sun_energy": 1.9,
	"ambient_color": Color(0.58, 0.66, 0.7, 1.0),
	"ambient_energy": 1.15,
	"shadow_opacity": 0.72,
	"fill_energy": 0.35,
	"fill_color": Color(0.7, 0.66, 0.6),
	"exposure": 1.0,
	"saturation": 0.86,
	"contrast": 1.02,
	"tint": Color(0.99, 1.0, 1.0),
	"sky_zenith": Color(0.27, 0.38, 0.49),
	"sky_horizon": Color(0.6, 0.7, 0.74),
	"sky_ground": Color(0.3, 0.32, 0.3),
	"sky_cloud": Color(0.7, 0.75, 0.77),
	"sky_sun": Color(0.94, 0.95, 0.96),
	"cloud_cover": 0.6,
	"low_mist": 0.2,
	"low_mist_top": 1.3,
	"low_mist_color": Color(0.45, 0.52, 0.54),
	"planet_radius": 0.2,
	"water_color": Color(0.05, 0.09, 0.09),
	"water_clarity": 0.5,
	"water_waves": 0.15,
	"water_foam": 0.0,
	"water_flow": 0.0,
	"rock_color": Color(0.27, 0.23, 0.18),
	"structure_color": Color(0.27, 0.26, 0.23),
	"meadow_green": Color(0.2, 0.275, 0.155),
	"meadow_moss": Color(0.15, 0.235, 0.13),
	"meadow_dry": Color(0.3, 0.3, 0.18),
	"soil_color": Color(0.2, 0.17, 0.12),
	"grass_amount": 0.8,
	"cloud_depth": 0.55,
	# The slabs of the first planet's old road are no part of this forest.
	"paving_reach": 0.5,
}

## The drawn floor of the forest and the ancients' courses under their moss (tools/textures/great_roots.py).
const GROUND := {"detail": 1.0, "colourful": 0.55}
const STONES := {
	"native_stone": {"tint": Color(1.08, 1.09, 1.08), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0},
	"rock": {"detail": 0.8, "normal_strength": 0.3, "colourful": 1.0},
	"rock_brown": {"detail": 0.8, "normal_strength": 0.3, "colourful": 1.0},
}

## Who lives among the roots: mostly the spiders that run up their sides; the rest come as the run grows harder.
const FAUNA := {"spider": 1.0, "wisp": 0.18, "golem": 0.1}
## What is heard and what moves: a closed damp forest, none of the first planet's open meadow.
const AMBIENCE := ["planet", "growth", "insects", "height", "border", "underwater", "roots_groan", "beast", "collapse",
	"stone"]
const LIFE := ["shellback", "duskmoth", "spores", "leaves", "root_motes"]


static func register(api: ModApi) -> void:
	# A green planet: one of the two a run may begin on.
	api.planet({"id": ID, "green": true, "journey_order": 340, "rules": RULES, "common_pieces": false, "atmosphere": AIR,
		"blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista",
		"generator": RootsPlan.generate, "generator_threaded": true, "picture": "pictures/great_roots.webp",
		"fauna": FAUNA, "ambience": AMBIENCE, "ambient_life": LIFE,
		"weather": {"clear": 4.0, "rain": 3.0, "storm": 0.5}})
	PlanetLook.register(api, ID, GROUND, STONES)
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
		"count": 70, "places": ["open", "growth", "ruins"], "speed": 0.2, "color": Color(0.55, 0.85, 1.0), "glow": 0.4,
		"rise": 2.2, "height": Vector2(0.4, 4.0), "size": Vector2(0.4, 0.9), "fades": 0.9, "planets": [ID]})


## The moods: the forest as it is, its mornings full of mist, and the dim hour when only the veins are bright. All cold,
## and none of them so dark that a beast on the ground is lost.
static func _moods(api: ModApi) -> void:
	api.planet_mood({"id": "roots_shade", "planet": ID})
	api.planet_mood({"id": "roots_mist", "planet": ID, "weather": {"clear": 6.0, "rain": 2.0},
		"air": {"low_mist": 0.52, "low_mist_top": 1.7, "low_mist_color": Color(0.58, 0.64, 0.64), "sun_pitch": -24.0,
			"sun_yaw": 24.0, "sun_color": Color(1.0, 0.93, 0.83), "sun_energy": 1.6, "ambient_energy": 1.2,
			"fog_color": Color(0.63, 0.68, 0.68), "fog_end": 620.0, "mist_color": Color(0.78, 0.8, 0.79),
			"mist_density": 0.016, "mist_height": 24.0, "sky_zenith": Color(0.44, 0.53, 0.6),
			"sky_horizon": Color(0.78, 0.8, 0.78), "sky_cloud": Color(0.82, 0.83, 0.82), "cloud_cover": 0.45,
			"border_color": Color(0.66, 0.71, 0.71)}})
	api.planet_mood({"id": "roots_dusk", "planet": ID, "weather": {"clear": 3.0, "rain": 4.0, "storm": 1.0},
		"air": {"sun_pitch": -54.0, "sun_yaw": 70.0, "sun_color": Color(0.62, 0.76, 1.0), "sun_energy": 1.6,
			"ambient_color": Color(0.46, 0.56, 0.72, 1.0), "ambient_energy": 1.45, "fill_energy": 0.65,
			"fill_color": Color(0.4, 0.56, 0.78), "fog_color": Color(0.2, 0.3, 0.4), "fog_end": 800.0,
			"mist_color": Color(0.36, 0.5, 0.62), "low_mist_color": Color(0.24, 0.34, 0.45),
			"sky_zenith": Color(0.08, 0.14, 0.24), "sky_horizon": Color(0.3, 0.43, 0.55), "sky_cloud": Color(0.3, 0.42, 0.55),
			"sky_sun": Color(0.5, 0.66, 0.9), "cloud_cover": 0.75, "border_color": Color(0.17, 0.26, 0.36),
			"saturation": 0.74}})
