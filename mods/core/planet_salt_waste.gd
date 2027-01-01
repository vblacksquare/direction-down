extends RefCounted
## A planet of the base game, the Salt Waste: the white floor of a sea that is not coming back, with the ancients' works
## standing out of the crust to the waist. Flat: everything is seen from far off and there is nowhere to hide but the
## islands of rock and ruin, and the way between two of them is the risk. The flat is framed and led through: a giant in
## every quarter of the sky, the cliffs of the dried shore, a dead river bed, brine lakes, old roads and ridges of crust.
## Now and then a salt gale takes the sight away. Its pieces, textures, scatter and far scenery are in level/salt_waste
## (tools/blender/salt_blocks.py; the drawn ground and stone by tools/textures/salt_waste.py, the bone by
## tools/blender/salt_textures.py), its plan is salt_plan.gd's and its sealed work salt_seal.gd's.

const PlanetLook := preload("planet_look.gd")
const Plan := preload("salt_plan.gd")
const Seal := preload("salt_seal.gd")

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

## A low warm sun over pale ground under a sky that goes colder and darker to the horizon, so that everything white
## stands against it; the shadows stay long and blue. The salt is the brightest thing, and it does not blind.
const AIR := {
	"fog_color": Color(0.45, 0.52, 0.66),
	"fog_end": 3600.0,
	"fog_max": 0.82,
	"fog_color_lost": Color(0.4, 0.45, 0.56),
	"mist_color": Color(0.62, 0.67, 0.78),
	"mist_density": 0.003,
	"mist_height": 7.0,
	"mist_falloff": 0.4,
	"border_color": Color(0.5, 0.56, 0.68),
	"border_density": 0.12,
	"sun_pitch": -15.0,
	"sun_yaw": 48.0,
	"sun_color": Color(1.0, 0.86, 0.68),
	"sun_energy": 1.95,
	"ambient_energy": 1.1,
	"shadow_opacity": 0.92,
	"fill_energy": 0.3,
	"fill_color": Color(0.46, 0.58, 0.95),
	"fill_pitch": -38.0,
	"exposure": 0.83,
	"saturation": 1.0,
	"contrast": 1.1,
	"tint": Color(0.96, 0.99, 1.05),
	"sky_zenith": Color(0.04, 0.09, 0.24),
	"sky_horizon": Color(0.48, 0.56, 0.69),
	"sky_ground": Color(0.4, 0.42, 0.48),
	"sky_cloud": Color(0.62, 0.62, 0.7),
	"sky_sun": Color(1.0, 0.86, 0.64),
	"sky_glow": Color(0.95, 0.74, 0.55, 0.5),
	"sky_glow_height": 0.06,
	"sky_glow_toward": 0.85,
	"cloud_cover": 0.22,
	"planet_radius": 0.22,
	"planet_dark": Color(0.2, 0.27, 0.45),
	"planet_light": Color(0.7, 0.72, 0.8),
	"planet_land": Color(0.5, 0.52, 0.62),
	"planet_air": Color(0.5, 0.6, 0.85),
	"rock_color": Color(0.66, 0.64, 0.63),
	"structure_color": Color(0.3, 0.31, 0.36),
	# The crust: warm where it lies dry, blue and grey where the damp is still under it.
	"meadow_green": Color(0.56, 0.58, 0.62),
	"meadow_moss": Color(0.33, 0.41, 0.55),
	"meadow_dry": Color(0.7, 0.655, 0.6),
	"soil_color": Color(0.4, 0.42, 0.47),
	"water_color": Color(0.1, 0.24, 0.3),
	"water_clarity": 0.5,
	"water_waves": 0.15,
	"grass_amount": 0.0,
	"bare_growth": 0.72,
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	# The ancients' own paving lies worn round the landing and their places, pale with the salt over it.
	"paving_reach": 90.0,
	"paving_dust": 0.3,
	"paving_grey": 0.7,
	"paving_stone": Color(0.82, 0.86, 0.9),
}

## The drawn crust of the sea floor and the ancients' courses with salt in them (tools/textures/salt_waste.py).
const GROUND := {"detail": 0.9, "colourful": 0.6}
const STONES := {
	"native_stone": {"tint": Color(1.12, 1.12, 1.12), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0},
	"rock": {"detail": 0.8, "normal_strength": 0.35, "colourful": 1.0},
	"rock_brown": {"detail": 0.8, "normal_strength": 0.35, "colourful": 1.0},
}

## Who lives here: what runs in the open and what strikes from far off.
const FAUNA := {"spider": 0.6, "wisp": 0.113, "golem": 0.06}

const AMBIENCE := ["planet", "salt_wind", "salt_creak", "height", "ruins", "border", "stone", "collapse", "howl"]
const LIFE := ["farwing", "salt_dust", "ash"]


static func register(api: ModApi) -> void:
	api.weather({"id": GALE, "weight": 0.0, "min_time": 40.0, "max_time": 60.0, "wind": 2.6, "sound": "amb_height",
		"cover": 0.2, "cover_color": Color(0.78, 0.77, 0.76),
		"air": {"fog_end": 0.038, "fog_max": 1.19, "sun_energy": 0.55, "ambient_energy": 1.15, "mist_density": 4.0,
			"cloud_cover": 3.0, "fog_color": Color(1.06, 1.02, 0.96), "sky_zenith": Color(6.0, 3.3, 1.6),
			"sky_horizon": Color(0.98, 0.96, 0.92), "saturation": 0.85},
		"fall": {"count": 11000, "width": 0.025, "length": 0.34, "speed": 3.0, "wind": 17.0, "sway": 0.25,
			"color": Color(0.96, 0.94, 0.92, 0.75)}})
	# Out of the journey until it is finished.
	api.planet({"id": ID, "journey_order": 310, "picture": "pictures/salt_waste.webp",
		"atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "generator": Plan.generate,
		"generator_threaded": true, "merge_pieces": true, "ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA,
		"weather": {"clear": 1.0}, "weather_change": 0.0})
	PlanetLook.register(api, ID, GROUND, STONES)
	_surroundings(api)
	_gales(api)
	Seal.register(api, ID)
	_moods(api)
	_records(api)


## Three ways it looks. The gale comes to all of them.
static func _moods(api: ModApi) -> void:
	api.planet_mood({"id": "salt_glare", "planet": ID})
	# Evening: the sun all but on the rim, shadows as long as the eye reaches, the salt gone violet in them.
	api.planet_mood({"id": "salt_evening", "planet": ID,
		"air": {"sun_pitch": -8.0, "sun_yaw": 78.0, "sun_color": Color(1.0, 0.8, 0.62), "sun_energy": 2.7,
			"ambient_energy": 1.9, "fill_energy": 0.5, "fill_color": Color(0.5, 0.58, 0.95), "fill_pitch": -40.0,
			"fog_color": Color(0.5, 0.5, 0.64), "mist_color": Color(0.74, 0.7, 0.76), "border_color": Color(0.5, 0.5, 0.64),
			"sky_zenith": Color(0.05, 0.08, 0.2), "sky_horizon": Color(0.66, 0.54, 0.56), "sky_cloud": Color(0.36, 0.34, 0.5),
			"sky_sun": Color(1.0, 0.72, 0.48), "sky_glow": Color(0.95, 0.68, 0.5, 0.7), "sky_glow_height": 0.07,
			"sky_glow_toward": 0.8, "tint": Color(0.94, 0.96, 1.08),
			# The landing lies in a giant's shadow: the slabs take more of what light there is.
			"paving_stone": Color(1.2, 1.26, 1.34), "paving_dust": 0.45}})
	# Night under the great world: the floor gives its light back, pale and cold, the hollows blue, and the sky is black.
	api.planet_mood({"id": "salt_night", "planet": ID,
		"air": {"sun_pitch": -34.0, "sun_color": Color(0.74, 0.79, 0.9), "sun_energy": 1.15, "ambient_energy": 2.6,
			"fill_energy": 0.35, "fill_color": Color(0.46, 0.56, 0.82), "shadow_opacity": 0.85, "saturation": 0.62,
			"fog_color": Color(0.14, 0.17, 0.24), "mist_color": Color(0.42, 0.47, 0.6), "border_color": Color(0.18, 0.21, 0.29),
			"sky_zenith": Color(0.008, 0.012, 0.028), "sky_horizon": Color(0.17, 0.2, 0.28),
			"sky_ground": Color(0.13, 0.15, 0.2), "sky_cloud": Color(0.07, 0.09, 0.14), "sky_sun": Color(0.34, 0.4, 0.58),
			"sky_glow": Color(0.3, 0.36, 0.5, 0.3),
			"planet_radius": 0.3, "planet_light": Color(0.6, 0.68, 0.82), "planet_dark": Color(0.025, 0.035, 0.065),
			"cloud_cover": 0.1, "exposure": 0.92, "tint": Color(0.95, 0.98, 1.05)}})


## The record found on landing here, and one more for the stones of the ancients (read at any planet's stone, so it
## does not say "this land"). Their order is far past the story's own.
static func _records(api: ModApi) -> void:
	api.record({"id": "salt_sea", "found_by": "planet:" + ID, "order": 300, "needs": {"planets": [ID]}})
	api.record({"id": "stone_salt", "found_by": "object:record_stone", "order": 301, "needs": {"planets": [ID]}})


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
