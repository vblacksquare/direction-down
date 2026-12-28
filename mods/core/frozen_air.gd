extends RefCounted
## The air of the Frozen Reach (planet_frozen_reach.gd): its sounds, its slow snow and hard wind, the three ways it may
## look, the frost that glints in it and the breath of those who came.

## Seconds between two breaths of one hero.
const BREATH_EVERY := 3.4
## Those who do not breathe.
const BREATHLESS := ["hex"]


static func register(api: ModApi, planet: String) -> void:
	_sounds(api)
	_surroundings(api, planet)
	_weathers(api)
	_moods(api, planet)
	var breath := _Breath.new()
	breath.planet = planet
	api.on("client.tick", func(ctx: Dictionary) -> void: breath.tick(ctx.world, ctx.delta))


static func _sounds(api: ModApi) -> void:
	api.sound({"id": "amb_frozen", "files": ["sounds/ambience/amb_frozen_loop.ogg"], "volume_db": -14.0, "loop": true,
		"bus": "Ambience", "pitch_random": 0.0, "volume_random_db": 0.0})
	api.sound({"id": "call_frozen_ice", "files": ["sounds/ambience/call_frozen_ice_01.ogg",
		"sounds/ambience/call_frozen_ice_02.ogg", "sounds/ambience/call_frozen_ice_03.ogg"], "volume_db": -6.0,
		"bus": "Ambience", "pitch_random": 0.08, "volume_random_db": 2.0, "max_voices": 1})
	api.sound({"id": "frost_chest_freeze", "files": ["sounds/world/frost_chest_freeze_01.ogg"], "volume_db": 2.0,
		"priority": 1, "max_distance": 160.0, "pitch_random": 0.0, "volume_random_db": 0.0,
		"subtitle": "CAPTION_FROST_CHEST"})
	api.sound({"id": "frost_chest_voice", "files": ["sounds/world/frost_chest_voice_loop.ogg"], "volume_db": -6.0,
		"loop": true, "max_distance": 30.0, "pitch_random": 0.0, "volume_random_db": 0.0})


static func _surroundings(api: ModApi, planet: String) -> void:
	api.ambience({"id": "reach_still", "sound": "amb_frozen", "places": ["open", "border", "height"], "planets": [planet]})
	api.ambience({"id": "reach_ice", "kind": AmbienceDef.CALL, "sound": "call_frozen_ice",
		"places": ["open", "ruins", "height", "border"], "weight": 3.0, "cooldown": 30.0,
		"distance": Vector2(60.0, 160.0), "height": Vector2(0.0, 4.0), "planets": [planet]})
	# Rime that hangs in the air and catches the low light.
	api.ambient_life({"id": "reach_glint", "kind": LifeDef.SWARM, "model": "res://mods/core/models/life/mote.glb",
		"count": 80, "places": ["open", "ruins"], "speed": 0.12, "color": Color(0.82, 0.88, 0.96), "glow": 0.3,
		"height": Vector2(0.4, 4.0), "size": Vector2(0.18, 0.4), "planets": [planet]})


## Both are drawn only where a planet or a mood names them.
static func _weathers(api: ModApi) -> void:
	api.weather({"id": "reach_snow", "weight": 0.0, "min_time": 140.0, "max_time": 260.0, "wind": 0.5, "cover": 0.35,
		"cover_color": Color(0.66, 0.7, 0.78),
		"air": {"fog_end": 0.75, "sun_energy": 0.9},
		"fall": {"count": 3800, "color": Color(0.9, 0.92, 0.96, 0.7), "vary": 0.2, "width": 0.028, "length": 0.028,
			"speed": 0.75, "wind": 0.5, "sway": 0.55}})
	api.weather({"id": "reach_blizzard", "weight": 0.0, "min_time": 60.0, "max_time": 110.0, "wind": 2.4, "cover": 0.45,
		"cover_color": Color(0.66, 0.7, 0.78), "sound": "amb_height",
		"air": {"fog_end": 0.09, "fog_max": 1.15, "fog_color": Color(1.7, 1.8, 1.7), "mist_density": 4.5,
			"mist_color": Color(1.1, 1.15, 1.15), "sun_energy": 0.6, "cloud_cover": 2.2, "contrast": 0.96},
		"fall": {"count": 9000, "color": Color(0.86, 0.89, 0.94, 0.65), "width": 0.03, "length": 0.11, "speed": 3.2,
			"wind": 12.0, "sway": 0.3}})


static func _moods(api: ModApi, planet: String) -> void:
	api.planet_mood({"id": "reach_low_sun", "planet": planet})
	# The sun is all but gone: the thread of red on the edge of the sky is the last of it, and the snow keeps the pale
	# of the sky.
	api.planet_mood({"id": "reach_dusk", "planet": planet, "weather": {"clear": 3.0, "reach_snow": 2.0},
		"air": {"sun_pitch": -13.0, "sun_color": Color(0.78, 0.76, 0.84), "sun_energy": 1.0, "ambient_energy": 2.1,
			"fill_energy": 0.35, "fill_color": Color(0.6, 0.66, 0.82), "shadow_opacity": 0.5,
			"fog_color": Color(0.33, 0.36, 0.43), "mist_color": Color(0.52, 0.55, 0.64),
			"border_color": Color(0.35, 0.38, 0.46), "sky_zenith": Color(0.11, 0.13, 0.2),
			"sky_horizon": Color(0.37, 0.38, 0.45), "sky_cloud": Color(0.26, 0.28, 0.35),
			"sky_glow": Color(0.62, 0.22, 0.22, 0.6), "sky_glow_height": 0.04, "saturation": 0.62}})
	# Ice hangs in the air: a pale cold day in which the far things are only shapes.
	api.planet_mood({"id": "reach_ice_fog", "planet": planet, "weather": {"clear": 1.0, "reach_snow": 3.0},
		"air": {"sun_pitch": -24.0, "sun_color": Color(0.96, 0.96, 0.98), "sun_energy": 1.2, "ambient_energy": 2.0,
			"fog_color": Color(0.62, 0.67, 0.75), "fog_end": 760.0, "fog_curve": 0.55, "fog_max": 0.93,
			"mist_color": Color(0.78, 0.82, 0.9), "mist_density": 0.022, "border_color": Color(0.62, 0.68, 0.78),
			"sky_zenith": Color(0.36, 0.43, 0.55), "sky_horizon": Color(0.66, 0.71, 0.78),
			"sky_cloud": Color(0.6, 0.65, 0.73), "sky_glow": Color(0.62, 0.32, 0.28, 0.3), "cloud_cover": 0.6,
			"saturation": 0.78}})


## Small clouds of breath before every hero, on the screen of this client only.
class _Breath:
	extends RefCounted
	var planet := ""
	var _next: Dictionary = {}
	var _time := 0.0
	var _mesh: QuadMesh
	var _fade: Gradient

	func tick(world: World, delta: float) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet or delta <= 0.0:
			return
		_time += delta
		for p: Player in world.players.values():
			if not p.alive or p.character in BREATHLESS or _time < float(_next.get(p.peer_id, 0.0)):
				continue
			_next[p.peer_id] = _time + BREATH_EVERY * randf_range(0.85, 1.2)
			_puff(world, p)

	func _puff(world: World, p: Player) -> void:
		if _mesh == null:
			_make()
		var ahead := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
		var puff := CPUParticles3D.new()
		puff.mesh = _mesh
		puff.one_shot = true
		puff.amount = 7
		puff.lifetime = 1.3
		puff.explosiveness = 0.55
		puff.direction = ahead
		puff.spread = 16.0
		puff.gravity = Vector3(0.0, 0.25, 0.0)
		puff.initial_velocity_min = 0.35
		puff.initial_velocity_max = 0.75
		puff.damping_min = 0.3
		puff.damping_max = 0.5
		puff.scale_amount_min = 0.7
		puff.scale_amount_max = 1.5
		puff.color_ramp = _fade
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.position = p.position + Vector3(0.0, 1.55, 0.0) + ahead * 0.28
		world.add_child(puff)
		puff.finished.connect(puff.queue_free)

	func _make() -> void:
		var soft := GradientTexture2D.new()
		var round_off := Gradient.new()
		round_off.set_color(0, Color(1, 1, 1, 1))
		round_off.set_color(1, Color(1, 1, 1, 0))
		soft.gradient = round_off
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(1.0, 0.5)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = soft
		m.albedo_color = Color(0.75, 0.83, 1.0)
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.15
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(0.24, 0.24)
		_mesh.material = m
		_fade = Gradient.new()
		_fade.set_color(0, Color(1, 1, 1, 0.28))
		_fade.set_color(1, Color(1, 1, 1, 0.0))
