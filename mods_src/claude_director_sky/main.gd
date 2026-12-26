extends ModBase
## The fog and the darkness the mod Claude Director calls (its sky.gd names them by these ids). Looks only: they never come
## by themselves, and a match without that mod, which requires this one, never sees them.


func _mod_init() -> void:
	api.weather({"id": "claude_fog", "weight": 0.0, "wet": 0.3, "wind": 0.35,
		"air": {"fog_end": 0.05, "fog_max": 1.13, "fog_color": 0.8, "mist_density": 2.5, "sun_energy": 0.55, "sky_sun": 0.6,
			"sky_zenith": 0.95, "cloud_cover": 1.6, "planet_light": 0.4, "planet_land": 0.4, "planet_air": 0.4, "saturation": 0.8}})
	api.weather({"id": "claude_darkness", "weight": 0.0, "wind": 1.3,
		"air": {"sun_energy": 0.2, "ambient_energy": 0.4, "sky_zenith": 0.16, "sky_horizon": 0.2, "sky_ground": 0.2, "sky_cloud": 0.16,
			"sky_sun": 0.25, "cloud_cover": 1.3, "planet_light": 0.25, "planet_land": 0.25, "planet_dark": 0.4, "planet_air": 0.25,
			"fog_color": 0.2, "fog_end": 0.4, "mist_color": 0.25, "border_color": 0.25, "water_color": 0.4, "saturation": 0.85}})
