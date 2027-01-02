extends RefCounted
## A planet of the base game, the Storm Roost: nesting cliffs over a storm, shelves of rock joined by narrow ways.

const TreeDress := preload("tree_dress.gd")
## The wood and leaves of its trees (tree_dress.gd): warm brown bark, wet olive leaves.
const TREES := {"bark": {"tint": Vector3(1.5, 1.18, 0.9), "colour_kept": 0.95, "moss_amount": 0.35, "normal_depth": 1.4},
	"leaf": {"leaf_dark": Color(0.085, 0.105, 0.06), "leaf_mid": Color(0.2, 0.215, 0.105),
		"leaf_lit": Color(0.36, 0.34, 0.17)}}
const Plan := preload("storm_roost_plan.gd")
const RoostSky := preload("storm_roost_sky.gd")
const Clutches := preload("storm_clutches.gd")
const PlanetLook := preload("planet_look.gd")

const ID := "storm_roost"
## The planet's pieces, textures, scatter and far scenery: made by tools/blender/storm_blocks.py, the textures by
## tools/textures/storm_roost.py.
const DIR := "level/storm_roost"
const DIR_RES := "res://mods/core/" + DIR + "/"


## Above a storm that does not end: a cold dark blue-grey, a low pale sun that rarely gets through, wet stone, and the
## floor of cloud far below the shelves (mods/core/storm_roost_sky.gd).
const AIR := {
	"fog_color": Color(0.24, 0.29, 0.38),
	"fog_end": 1500.0,
	"fog_curve": 0.34,
	"fog_max": 0.9,
	"fog_color_lost": Color(0.07, 0.09, 0.14),
	"mist_color": Color(0.5, 0.57, 0.68),
	"mist_density": 0.011,
	"mist_height": 9.0,
	"mist_falloff": 0.35,
	"border_color": Color(0.3, 0.36, 0.46),
	"sun_pitch": -21.0,
	"sun_yaw": 48.0,
	"sun_color": Color(0.88, 0.9, 0.95),
	"sun_energy": 2.4,
	"ambient_energy": 3.1,
	"fill_energy": 1.7,
	"fill_color": Color(0.53, 0.59, 0.72),
	"fill_pitch": -34.0,
	"exposure": 1.14,
	"saturation": 0.78,
	"contrast": 1.03,
	"tint": Color(0.97, 0.99, 1.03),
	"shadow_opacity": 0.82,
	"sky_zenith": Color(0.05, 0.08, 0.15),
	"sky_horizon": Color(0.38, 0.45, 0.57),
	"sky_ground": Color(0.2, 0.25, 0.34),
	"sky_cloud": Color(0.16, 0.2, 0.29),
	"sky_sun": Color(0.8, 0.87, 1.0),
	"cloud_cover": 0.86,
	"sky_front": 0.0,
	"planet_radius": 0.0,
	"rock_color": Color(0.24, 0.25, 0.27),
	"structure_color": Color(0.17, 0.19, 0.24),
	"meadow_green": Color(0.21, 0.24, 0.2),
	"meadow_moss": Color(0.11, 0.16, 0.14),
	"meadow_dry": Color(0.37, 0.32, 0.22),
	"soil_color": Color(0.13, 0.125, 0.12),
	"grass_amount": 0.75,
	"cloud_depth": 0.6,
	"clump_depth": 0.35,
	"low_mist": 0.26,
	"low_mist_top": -4.5,
	"low_mist_color": Color(0.19, 0.24, 0.34),
	"paving_stone": Color(0.82, 0.86, 0.96),
	"paving_dust": 0.55,
	"paving_joints": 0.45,
	"paving_grey": 0.3,
	"paving_reach": 0.0,
}

## The drawn plates, grass and nest litter, and the ancients' courses with lichen (tools/textures/storm_roost.py).
const GROUND := {"detail": 0.6, "colourful": 0.3}
const STONES := {
	"native_stone": {"tint": Color(1.08, 1.09, 1.1), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0},
	"rock": {"detail": 0.75, "normal_strength": 0.35},
	"rock_brown": {"detail": 0.75, "normal_strength": 0.35},
}

## Who lives here: the flyers that keep the eggs warm, the spiders in the litter of the nests and a few of stone.
const FAUNA := {"wisp": 0.24, "spider": 1.5, "golem": 0.07}

## What is heard and what moves: wind over the shelves, thunder from under them, stone giving way far off; feathers
## and down on the wind, and nothing of the first planet's meadow.
const AMBIENCE := ["planet", "height", "border", "underwater", "howl", "stone", "collapse", "roost_wind",
	"roost_thunder"]
const LIFE := ["farwing", "roost_feathers", "roost_down"]


static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({
		"id": ID,
		"journey_order": 330,
		"picture": "pictures/storm_roost.webp",
		"atmosphere": AIR,
		"common_pieces": false,
		"blocks": DIR,
		"textures": DIR + "/textures",
		"scatter": DIR + "/scatter",
		"vista": DIR + "/vista",
		"merge_pieces": true,
		"generator": Plan.generate,
		"generator_threaded": true,
		"ambience": AMBIENCE,
		"ambient_life": LIFE,
		"fauna": FAUNA,
		"weather": {"clear": 2.0, "rain": 2.5, "storm": 4.0},
	})
	_records(api)
	_moods(api)
	_surroundings(api)
	# Before the sky: it hands the rock of the pieces to its own shader, with what the planet has given it.
	PlanetLook.register(api, ID, GROUND, STONES)
	RoostSky.register(api, ID)
	TreeDress.register(api, ID, TREES)
	Clutches.register(api, ID)


## The planet as it is, a gap torn low in the storm, and the black heart of it.
static func _moods(api: ModApi) -> void:
	api.planet_mood({"id": "roost_gale", "planet": ID})
	# Under the edge of the cloud a low sun gets in, and the wet rock and the sea below take its light.
	api.planet_mood({"id": "roost_break", "planet": ID, "weather": {"clear": 5.0, "rain": 1.5},
		"air": {"sun_pitch": -9.0, "sun_color": Color(0.96, 0.86, 0.76), "sun_energy": 2.5, "ambient_energy": 2.9,
			# The shade stays as blue as under the storm: only what the low sun touches is warm.
			"fill_color": Color(0.5, 0.59, 0.82), "fill_energy": 1.8, "tint": Color(0.95, 0.98, 1.06),
			"fog_color": Color(0.34, 0.35, 0.43), "mist_color": Color(0.7, 0.66, 0.66), "border_color": Color(0.4, 0.4, 0.48),
			"sky_zenith": Color(0.1, 0.15, 0.27), "sky_horizon": Color(0.6, 0.56, 0.57), "sky_cloud": Color(0.3, 0.3, 0.39),
			"sky_sun": Color(1.0, 0.78, 0.52), "cloud_cover": 0.6, "sky_glow": Color(0.95, 0.78, 0.55, 0.85),
			"sky_glow_height": 0.075, "sky_glow_toward": 0.8, "low_mist_color": Color(0.33, 0.33, 0.42),
			"saturation": 0.86}})
	api.planet_mood({"id": "roost_black", "planet": ID, "weather": {"storm": 6.0, "rain": 2.0},
		"air": {"sun_energy": 1.8, "sun_color": Color(0.64, 0.72, 0.97), "ambient_energy": 4.5, "fill_energy": 1.5,
			"fill_color": Color(0.5, 0.58, 0.82), "fog_color": Color(0.14, 0.17, 0.27), "fog_end": 1300.0,
			"mist_color": Color(0.34, 0.4, 0.56), "border_color": Color(0.18, 0.22, 0.33),
			"sky_zenith": Color(0.01, 0.018, 0.045), "sky_horizon": Color(0.19, 0.23, 0.36),
			"sky_cloud": Color(0.06, 0.08, 0.14), "sky_sun": Color(0.4, 0.46, 0.66), "cloud_cover": 0.97,
			"low_mist_color": Color(0.11, 0.14, 0.23), "saturation": 0.66}})


## The planet's own layers and life, made of the sounds the game has and of its own feathers.
static func _surroundings(api: ModApi) -> void:
	api.ambience({"id": "roost_wind", "sound": "amb_height", "places": ["open", "growth", "ruins", "border"],
		"volume_db": -4.0, "fades": -0.2, "planets": [ID]})
	api.ambience({"id": "roost_thunder", "kind": AmbienceDef.CALL, "sound": "thunder", "weight": 1.3,
		"cooldown": 34.0, "distance": Vector2(140.0, 260.0), "height": Vector2(-30.0, 5.0), "fades": -0.4,
		"planets": [ID]})
	api.ambient_life({"id": "roost_feathers", "kind": LifeDef.DRIFT, "model": DIR_RES + "scatter/feather_a.glb",
		"count": 22, "places": ["any"], "speed": 1.5, "color": Color(1.3, 1.35, 1.5), "size": Vector2(0.45, 0.8),
		"fades": -0.2, "planets": [ID]})
	api.ambient_life({"id": "roost_down", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/mote.glb",
		"count": 80, "places": ["any"], "speed": 1.9, "color": Color(0.72, 0.76, 0.86), "size": Vector2(0.35, 0.75),
		"fades": -0.2, "planets": [ID]})


## A record of the journal for landing here, and one of the ancients for reading their stone on this planet.
static func _records(api: ModApi) -> void:
	api.record({"id": "roost_arrival", "found_by": "planet:" + ID, "order": 340, "needs": {"planets": [ID]}})
	api.record({"id": "roost_stone", "found_by": "core:roost_stone", "order": 341, "needs": {"planets": [ID]}})
	api.on("object.used", func(ctx: Dictionary) -> void:
		if ctx.def_id == "record_stone" and str(ctx.world.stages.info.get("planet", "")) == ID:
			for player: Player in ctx.world.players.values():
				if not player.waiting:
					api.deed(player.peer_id, "core:roost_stone"))
