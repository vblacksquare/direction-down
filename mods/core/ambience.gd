## The sound of the first planet: the layers of its places and the calls heard now and then (AmbienceDef), with
## their sounds (tools/sounds/ambience.py). The weather's sounds are here too; WeatherFall plays them.

const DIR := "sounds/ambience/"


static func register(api: ModApi) -> void:
	_sounds(api)
	_layers(api)
	_calls(api)


static func _sounds(api: ModApi) -> void:
	var loop := func(id: String, file: String, volume_db: float, extra: Dictionary = {}) -> void:
		var d := {"id": id, "files": [DIR + file], "volume_db": volume_db, "loop": true, "bus": "Ambience",
			"pitch_random": 0.0, "volume_random_db": 0.0}
		d.merge(extra, true)
		api.sound(d)
	loop.call("amb_planet", "amb_planet_loop.wav", -19.0)
	loop.call("amb_rain", "amb_rain_loop.wav", -11.0)
	loop.call("amb_storm", "amb_storm_loop.wav", -14.5)
	loop.call("amb_pillar", "amb_pillar_loop.wav", -19.0, {"max_distance": 10.0, "pitch_random": 0.03})
	loop.call("amb_field", "amb_field_loop.ogg", -4.0)
	loop.call("amb_growth", "amb_growth_loop.ogg", -12.0)
	loop.call("amb_water", "amb_water_loop.ogg", -15.0)
	loop.call("amb_ruins", "amb_ruins_loop.ogg", -19.0)
	loop.call("amb_height", "amb_height_loop.ogg", -11.0)
	loop.call("amb_border", "amb_border_loop.ogg", -17.0)
	loop.call("amb_underwater", "amb_underwater_loop.ogg", -15.0)
	loop.call("amb_insects", "amb_insects_loop.ogg", -24.0)
	var far := func(id: String, volume_db: float) -> void:
		var files: Array = []
		for i in 3:
			files.append("%s%s_%02d.ogg" % [DIR, id, i + 1])
		api.sound({"id": id, "files": files, "volume_db": volume_db, "bus": "Ambience", "pitch_random": 0.08,
			"volume_random_db": 2.5, "max_voices": 2})
	far.call("call_beast", -13.0)
	far.call("call_bird", -20.0)
	far.call("call_water", -15.0)
	far.call("call_stone", -16.0)
	far.call("call_collapse", -11.0)
	far.call("call_metal", -17.0)
	far.call("call_howl", -18.0)


static func _layers(api: ModApi) -> void:
	# The bed: heard everywhere, more of the wind once the living is gone.
	api.ambience({"id": "planet", "sound": "amb_planet", "fades": -0.15})
	api.ambience({"id": "field", "sound": "amb_field", "places": ["open"], "not_weather": ["storm"], "fades": 0.3})
	api.ambience({"id": "growth", "sound": "amb_growth", "places": ["growth"]})
	api.ambience({"id": "insects", "sound": "amb_insects", "places": ["growth", "water"], "not_weather": ["rain", "storm"],
		"shy": 0.8, "fades": 1.0})
	api.ambience({"id": "water", "sound": "amb_water", "places": ["water"]})
	api.ambience({"id": "ruins", "sound": "amb_ruins", "places": ["ruins"]})
	api.ambience({"id": "height", "sound": "amb_height", "places": ["height"], "fades": -0.3})
	api.ambience({"id": "border", "sound": "amb_border", "places": ["border"]})
	api.ambience({"id": "underwater", "sound": "amb_underwater", "places": ["underwater"]})


static func _calls(api: ModApi) -> void:
	var call := func(d: Dictionary) -> void:
		d.kind = AmbienceDef.CALL
		api.ambience(d)
	# The living: gone once the planet is spent.
	call.call({"id": "beast", "sound": "call_beast", "places": ["open", "growth", "height"], "weight": 1.2,
		"cooldown": 70.0, "distance": Vector2(60.0, 120.0), "height": Vector2(0.0, 8.0), "fades": 1.0})
	call.call({"id": "bird", "sound": "call_bird", "places": ["open", "height", "ruins"], "weight": 1.0,
		"cooldown": 55.0, "height": Vector2(20.0, 45.0), "not_weather": ["storm"], "fades": 1.0})
	call.call({"id": "surfacing", "sound": "call_water", "places": ["water"], "weight": 1.6, "cooldown": 35.0,
		"distance": Vector2(10.0, 24.0), "height": Vector2(-1.0, 0.0), "fades": 1.0})
	# Stone and metal: they outlast the living.
	call.call({"id": "stone", "sound": "call_stone", "places": ["open", "ruins", "height"], "weight": 0.7,
		"cooldown": 60.0, "fades": 0.5})
	call.call({"id": "collapse", "sound": "call_collapse", "weight": 0.35, "cooldown": 150.0,
		"distance": Vector2(100.0, 180.0), "fades": -0.4})
	call.call({"id": "metal", "sound": "call_metal", "places": ["ruins"], "weight": 1.2, "cooldown": 50.0, "fades": 0.6})
	# The wind in the towers, the last voice left.
	call.call({"id": "howl", "sound": "call_howl", "places": ["ruins", "height", "border"], "weight": 0.9,
		"cooldown": 45.0, "height": Vector2(8.0, 30.0), "fades": -0.6})
