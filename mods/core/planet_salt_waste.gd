extends RefCounted
## A planet of the base game, the Salt Waste: the white floor of a sea that is not coming back, with the ancients' works
## standing out of the crust to the waist. Flat to the horizon: everything is seen from far off and there is nowhere to
## hide but the islands of rock and ruin, and the way between two of them is the risk. Now and then a salt gale takes
## the sight away. Its pieces, textures, scatter and far scenery are in level/salt_waste (tools/blender/salt_blocks.py
## and salt_textures.py), its plan is salt_plan.gd's and its sealed work salt_seal.gd's.

const Plan := preload("salt_plan.gd")

const ID := "salt_waste"
const DIR := "level/salt_waste"
const GALE := "salt_gale"
## The gale: the calm before the first and between two, and how long one blows, seconds.
const GALE_FIRST := Vector2(70.0, 120.0)
const GALE_CALM := Vector2(80.0, 140.0)
const GALE_LENGTH := Vector2(22.0, 34.0)

## The ground is flat but for a swell too slight to be seen as one: no river, no craters.
const RULES := {
	"relief": false,
	"macro_amplitude": 0.12,
	"macro_wavelength": 90.0,
	"river": false,
	"crater_min": 0,
	"crater_max": 0,
}

## A low hard sun and blinding pale ground; the shadows stay long and cold.
const AIR := {
	"fog_color": Color(0.64, 0.67, 0.74),
	"fog_end": 3600.0,
	"fog_max": 0.82,
	"fog_color_lost": Color(0.55, 0.58, 0.66),
	"mist_color": Color(0.84, 0.85, 0.88),
	"mist_density": 0.003,
	"mist_height": 7.0,
	"mist_falloff": 0.4,
	"border_color": Color(0.72, 0.74, 0.8),
	"border_density": 0.12,
	"sun_pitch": -13.0,
	"sun_yaw": 48.0,
	"sun_color": Color(1.0, 0.93, 0.83),
	"sun_energy": 2.5,
	"ambient_energy": 1.65,
	"shadow_opacity": 1.0,
	"exposure": 0.95,
	"saturation": 0.82,
	"contrast": 1.08,
	"tint": Color(0.95, 0.98, 1.05),
	"sky_zenith": Color(0.14, 0.22, 0.38),
	"sky_horizon": Color(0.7, 0.71, 0.76),
	"sky_ground": Color(0.56, 0.57, 0.6),
	"sky_cloud": Color(0.66, 0.68, 0.76),
	"sky_sun": Color(1.0, 0.93, 0.8),
	"cloud_cover": 0.22,
	"planet_radius": 0.22,
	"planet_dark": Color(0.3, 0.36, 0.5),
	"planet_light": Color(0.74, 0.75, 0.8),
	"planet_land": Color(0.62, 0.62, 0.68),
	"planet_air": Color(0.6, 0.66, 0.82),
	"rock_color": Color(0.66, 0.66, 0.68),
	"structure_color": Color(0.2, 0.21, 0.25),
	"meadow_green": Color(0.55, 0.555, 0.575),
	"meadow_moss": Color(0.42, 0.44, 0.48),
	"meadow_dry": Color(0.68, 0.67, 0.65),
	"soil_color": Color(0.46, 0.46, 0.48),
	"grass_amount": 0.0,
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"paving_stone": Color(1.12, 1.12, 1.14),
	"paving_dust": 0.55,
	"paving_joints": 0.45,
	"paving_grey": 0.4,
	"paving_reach": 0.0,
}

## Who lives here: what runs in the open and what strikes from far off.
const FAUNA := {"spider": 0.5, "wisp": 0.34, "golem": 0.18}

const AMBIENCE := ["planet", "salt_wind", "salt_creak", "height", "ruins", "border", "stone", "collapse", "howl"]
const LIFE := ["farwing", "salt_dust", "ash"]


static func register(api: ModApi) -> void:
	api.weather({"id": GALE, "weight": 0.0, "min_time": 40.0, "max_time": 60.0, "wind": 2.6, "sound": "amb_height",
		"cover": 0.2, "cover_color": Color(0.78, 0.77, 0.76),
		"air": {"fog_end": 0.06, "fog_max": 1.14, "sun_energy": 0.55, "ambient_energy": 1.15, "mist_density": 4.0,
			"cloud_cover": 3.0, "fog_color": Color(1.06, 1.02, 0.96), "sky_zenith": Color(2.6, 1.9, 1.4),
			"sky_horizon": Color(0.98, 0.96, 0.92), "saturation": 0.85},
		"fall": {"count": 11000, "width": 0.025, "length": 0.34, "speed": 3.0, "wind": 17.0, "sway": 0.25,
			"color": Color(0.96, 0.94, 0.92, 0.75)}})
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": -1, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "generator": Plan.generate,
		"generator_threaded": true, "merge_pieces": true, "ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA,
		"weather": {"clear": 1.0}, "weather_change": 0.0})
	_surroundings(api)
	_gales(api)


## The waste's own layers and life, made of the sounds and models the game has: a wind with nothing to stop it, the
## crust creaking, and salt dust drifting.
static func _surroundings(api: ModApi) -> void:
	api.ambience({"id": "salt_wind", "sound": "amb_height", "places": ["open", "border"], "volume_db": -4.0,
		"fades": -0.3, "planets": [ID]})
	api.ambience({"id": "salt_creak", "kind": AmbienceDef.CALL, "sound": "call_metal", "places": ["ruins"],
		"weight": 0.5, "cooldown": 60.0, "distance": Vector2(30.0, 80.0), "height": Vector2(0.0, 10.0), "planets": [ID]})
	api.ambient_life({"id": "salt_dust", "kind": LifeDef.DRIFT, "model": "res://mods/core/models/life/mote.glb",
		"count": 90, "places": ["open"], "speed": 1.8, "color": Color(0.9, 0.9, 0.92), "height": Vector2(0.1, 1.6),
		"size": Vector2(0.4, 0.8), "fades": -0.2, "planets": [ID]})


## Server: now and then a gale of salt is called over the waste, and let go again.
static func _gales(api: ModApi) -> void:
	# What is awaited: {"level": the instance of the level it is for, "at": run time of the next change, "blowing"}.
	var next := {"level": 0, "at": 0.0, "blowing": false}
	api.on("run.tick", func(ctx: Dictionary) -> void:
		var world: World = ctx.world
		if str(world.level_info().get("planet", "")) != ID or world.level == null:
			return
		var time: float = ctx.time
		if next.level != world.level.get_instance_id():
			next.level = world.level.get_instance_id()
			next.at = time + world.rng.randf_range(GALE_FIRST.x, GALE_FIRST.y)
			next.blowing = false
		if time < next.at:
			return
		if next.blowing:
			world.set_weather("")
			next.at = time + world.rng.randf_range(GALE_CALM.x, GALE_CALM.y)
		elif world.set_weather(GALE):
			next.at = time + world.rng.randf_range(GALE_LENGTH.x, GALE_LENGTH.y)
		else:
			return
		next.blowing = not next.blowing)
