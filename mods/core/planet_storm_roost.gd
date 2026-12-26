extends RefCounted
## A planet of the base game, the Storm Roost: nesting cliffs over a storm, shelves of rock joined by narrow ways.

const Plan := preload("storm_roost_plan.gd")
const RoostSky := preload("storm_roost_sky.gd")
const Clutches := preload("storm_clutches.gd")

const ID := "storm_roost"
## The planet's pieces, textures, scatter and far scenery, made by tools/blender/storm_blocks.py and storm_textures.py.
const DIR := "level/storm_roost"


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
	"fill_energy": 0.85,
	"fill_color": Color(0.5, 0.57, 0.74),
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

static func register(api: ModApi) -> void:
	# Out of the journey until it is finished.
	api.planet({
		"id": ID,
		"journey_order": -1,
		"atmosphere": AIR,
		"common_pieces": false,
		"blocks": DIR,
		"textures": DIR + "/textures",
		"scatter": DIR + "/scatter",
		"vista": DIR + "/vista",
		"merge_pieces": true,
		"generator": Plan.generate,
		"generator_threaded": true,
	})
	_records(api)
	RoostSky.register(api, ID)
	Clutches.register(api, ID)


## A record of the journal for landing here, and one of the ancients for reading their stone on this planet.
static func _records(api: ModApi) -> void:
	api.record({"id": "roost_arrival", "found_by": "planet:" + ID, "order": 100, "needs": {"planets": [ID]}})
	api.record({"id": "roost_stone", "found_by": "core:roost_stone", "order": 101, "needs": {"planets": [ID]}})
	api.on("object.used", func(ctx: Dictionary) -> void:
		if ctx.def_id == "record_stone" and str(ctx.world.stages.info.get("planet", "")) == ID:
			for player: Player in ctx.world.players.values():
				if not player.waiting:
					api.deed(player.peer_id, "core:roost_stone"))
