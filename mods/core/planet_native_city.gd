extends RefCounted
## The third planet of the base game: the last city of the natives, the one place where somebody still lives. Its
## pieces, scatter and far scenery are in level/native_city (tools/blender/city_blocks.py), its plan of streets,
## terraces and canals is city_plan.gd, the watchtowers that sweep the streets with light are city_watch.gd and the
## windows that go dark one after another are city_lights.gd.

const PlanetLook := preload("planet_look.gd")
const CityPlan := preload("city_plan.gd")
const CityWatch := preload("city_watch.gd")
const CityLights := preload("city_lights.gd")
const Trees := preload("tree_dress.gd")

const ID := "native_city"
const DIR := "level/native_city"
## Who waits under the great square.
const BOSS := "guardian"
## The natives' army is here from the first minute: its alarm is up (army.gd), and guards are already posted on the
## square's side of the city when the ship comes down, that far from the landing.
const ALARM := "natives"
const GARRISON: Array[String] = ["army_bulwark", "army_bulwark", "army_mortar", "army_herald", "army_bulwark", "army_mortar"]
const GARRISON_RADIUS := Vector2(55.0, 110.0)

## The land is the plan's own: no relief, craters or river of the generator.
const RULES := {"map_blocks": CityPlan.MAP_BLOCKS, "ring_blocks": CityPlan.RING_BLOCKS, "relief": false,
	"macro_amplitude": 0.0, "river": false, "crater_min": 0, "crater_max": 0}

## A cold dusk: a low pale sun, a deep blue sky going violet at the edge, blue haze between the houses, so that
## every warm window is seen.
const AIR := {
	"fog_color": Color(0.27, 0.3, 0.42),
	"fog_end": 1500.0,
	"fog_max": 0.9,
	"fog_color_lost": Color(0.08, 0.08, 0.14),
	"mist_color": Color(0.55, 0.6, 0.78),
	"mist_density": 0.014,
	"mist_height": 9.0,
	"mist_falloff": 0.4,
	"border_color": Color(0.32, 0.34, 0.47),
	"sun_pitch": -19.0,
	"sun_yaw": -52.0,
	"sun_color": Color(0.7, 0.76, 1.0),
	"sun_energy": 1.7,
	"ambient_energy": 6.5,
	# The night is deep but nothing in it is black: stone, edges and a dark enemy read in the shade of the low sun.
	"shadow_opacity": 0.57,
	"fill_energy": 1.3,
	"fill_color": Color(0.46, 0.55, 0.92),
	"fill_pitch": -52.0,
	"exposure": 1.04,
	"saturation": 0.95,
	"contrast": 1.0,
	"tint": Color(0.95, 0.97, 1.05),
	"sky_zenith": Color(0.045, 0.06, 0.15),
	"sky_horizon": Color(0.38, 0.37, 0.52),
	"sky_ground": Color(0.22, 0.25, 0.4),
	"sky_cloud": Color(0.19, 0.2, 0.33),
	"sky_sun": Color(0.42, 0.44, 0.64),
	"cloud_cover": 0.5,
	"planet_radius": 0.21,
	"planet_dark": Color(0.04, 0.045, 0.09),
	"planet_light": Color(0.5, 0.55, 0.74),
	"planet_land": Color(0.26, 0.28, 0.42),
	"planet_air": Color(0.42, 0.46, 0.72),
	"rock_color": Color(0.27, 0.28, 0.33),
	"structure_color": Color(0.21, 0.22, 0.27),
	"meadow_green": Color(0.2, 0.215, 0.255),
	"meadow_moss": Color(0.15, 0.175, 0.205),
	"meadow_dry": Color(0.27, 0.27, 0.31),
	"soil_color": Color(0.135, 0.135, 0.16),
	"grass_amount": 0.0,
	# Ash and salt, or wet streets: no cloud shadows to read as frost, and the stone as dusty as the ground.
	"cloud_depth": 0.0,
	"clump_depth": 0.0,
	"paving_stone": Color(1.08, 1.08, 1.08),
	"paving_dust": 0.5,
	"paving_joints": 0.38,
	"paving_grey": 0.0,
	"paving_reach": 0.0,
}

## The drawn earth and dry grass of the city and its stone in courses (tools/textures/native_city.py): lighter than the
## bare dark blocks, and still dim enough for every warm window to be seen. Little grows on top of the stone, so the
## worn flags of the streets show.
const GROUND := {"detail": 0.8, "colourful": 0.3, "slab_detail": 0.6}
const STONES := {
	"native_stone": {"tint": Color(1.0, 1.01, 1.05), "detail": 0.85, "normal_strength": 0.5, "colourful": 1.0, "moss": 0.15},
	"rock": {"detail": 0.7, "normal_strength": 0.3, "colourful": 1.0},
}

## A few of their beasts, kept in the yards: the army does the rest.
const FAUNA := {"spider": 0.33, "golem": 0.045, "wisp": 0.06}

const AMBIENCE := ["planet", "city_night", "city_bell", "city_beast", "ruins", "height", "underwater", "border",
	"stone", "collapse", "howl", "metal"]
const LIFE := ["duskmoth", "farwing", "city_motes", "ash"]


## The courtyard trees: old warm wood and quiet dark leaves under the night.
const TREES := {
	"bark": {"tint": Vector3(1.2, 1.04, 0.9), "moss_amount": 0.35},
	"leaf": {"leaf_dark": Color(0.13, 0.17, 0.12), "leaf_mid": Color(0.27, 0.32, 0.19), "leaf_lit": Color(0.46, 0.49, 0.27)},
}


static func register(api: ModApi) -> void:
	_sounds(api)
	api.planet({"id": ID, "atmosphere": AIR, "rules": RULES, "common_pieces": false, "blocks": DIR,
		"textures": DIR + "/textures", "scatter": DIR + "/scatter", "vista": DIR + "/vista", "generator": CityPlan.generate, "generator_threaded": true, "merge_pieces": true,
		"journey_order": 200, "picture": "pictures/last_city.webp",
		"ambience": AMBIENCE, "ambient_life": LIFE, "fauna": FAUNA, "boss": BOSS,
		"weather": {"clear": 3.0, "rain": 2.0}})
	PlanetLook.register(api, ID, GROUND, STONES)
	_surroundings(api)
	CityWatch.register(api, ID)
	CityLights.register(api, ID)
	Trees.register(api, ID, TREES)
	# The garrison: posted as soon as the ship is down, in a run gone on with as well (a save holds no enemies).
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_arrive(api, ctx.world))
	api.on("level.changed", func(ctx: Dictionary) -> void: _arrive(api, ctx.world))


static func _sounds(api: ModApi) -> void:
	api.sound({"id": "amb_city", "files": ["sounds/ambience/amb_city_loop.ogg"], "volume_db": -15.0, "loop": true,
		"bus": "Ambience", "pitch_random": 0.0, "volume_random_db": 0.0})
	api.sound({"id": "call_city_bell", "files": ["sounds/ambience/call_city_bell_01.ogg",
		"sounds/ambience/call_city_bell_02.ogg", "sounds/ambience/call_city_bell_03.ogg"], "volume_db": -7.0, "bus": "Ambience", "pitch_random": 0.01,
		"volume_random_db": 1.0, "max_voices": 1})
	# A light put out near by: a shutter, a latch, a voice that stops.
	api.sound({"id": "call_city_window", "files": ["sounds/ambience/call_window_01.ogg",
		"sounds/ambience/call_window_02.ogg", "sounds/ambience/call_window_03.ogg"], "volume_db": -9.5,
		"bus": "Ambience", "pitch_random": 0.04, "volume_random_db": 1.5, "max_voices": 1})


## The city's own layers and life.
static func _surroundings(api: ModApi) -> void:
	api.ambience({"id": "city_night", "sound": "amb_city", "places": ["open", "ruins"], "planets": [ID]})
	api.ambience({"id": "city_bell", "kind": AmbienceDef.CALL, "sound": "call_city_bell",
		"places": ["open", "ruins", "height", "border"], "weight": 2.5, "cooldown": 55.0,
		"distance": Vector2(170.0, 230.0), "height": Vector2(20.0, 45.0), "planets": [ID]})
	api.ambience({"id": "city_window", "kind": AmbienceDef.CALL, "sound": "call_city_window",
		"places": ["open", "ruins"], "weight": 2.0, "cooldown": 35.0, "distance": Vector2(12.0, 28.0),
		"height": Vector2(1.0, 6.0), "planets": [ID]})
	api.ambience({"id": "city_beast", "kind": AmbienceDef.CALL, "sound": "call_beast", "places": ["open", "height"],
		"weight": 0.6, "cooldown": 90.0, "distance": Vector2(60.0, 120.0), "height": Vector2(0.0, 8.0), "fades": 1.0,
		"planets": [ID]})
	# Sparks of the hearths, drifting up between the houses; they go with the city's life.
	api.ambient_life({"id": "city_motes", "kind": LifeDef.SWARM, "model": "res://mods/core/models/life/mote.glb",
		"count": 60, "places": ["ruins"], "speed": 0.5, "color": Color(1.0, 0.7, 0.38), "height": Vector2(1.0, 6.0),
		"size": Vector2(0.35, 0.7), "fades": 1.0, "planets": [ID]})


## On the server, when a level of this planet begins.
static func _arrive(api: ModApi, world: World) -> void:
	if str(world.level_info().get("planet", "")) != ID:
		return
	# The city is awake already: the army is let in without the horn and the signal flares.
	world.director.alarms.raise(ALARM, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = world.run_seed ^ 0x47415252
	var toward: Vector2 = world.level.target_rect.get_center()
	for i in GARRISON.size():
		# In pairs, on the streets between the landing and the square.
		var far := rng.randf_range(GARRISON_RADIUS.x, GARRISON_RADIUS.y)
		var aim := toward.normalized().rotated(rng.randf_range(-1.1, 1.1) + (i / 2 - 1) * 0.5) * far
		var street := 40.0 * roundf((aim.x + 20.0) / 40.0) - 20.0
		var at := Vector2(street + rng.randf_range(-2.0, 2.0), aim.y + rng.randf_range(-3.0, 3.0))
		world.director.put(GARRISON[i], Vector3(at.x, world.level.height_at(at.x, at.y) + 0.1, at.y))
