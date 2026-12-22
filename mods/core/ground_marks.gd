extends RefCounted
## What steps, fire and blows leave on the ground (GroundMarkDef).

const SOOT := Color(0.022, 0.02, 0.021, 0.94)


static func register(api: ModApi) -> void:
	api.ground_mark({"id": "footprint", "shape": "foot", "size": Vector2(0.15, 0.33), "color": Color(0.05, 0.047, 0.043, 0.85),
		"life": 45.0, "dry": 0.45, "wash": 1.5, "press": true, "count": 768})
	api.ground_mark({"id": "spider_track", "shape": "pricks", "size": Vector2(0.85, 0.7), "color": Color(0.05, 0.047, 0.043, 0.8),
		"life": 22.0, "dry": 0.4, "wash": 2.0, "stride": 0.8, "side": 0.0, "count": 512})
	api.ground_mark({"id": "golem_track", "shape": "block", "size": Vector2(0.6, 0.75), "color": Color(0.055, 0.052, 0.048, 0.9),
		"life": 50.0, "dry": 0.65, "stride": 1.1, "side": 0.45, "press": true, "count": 192})
	api.ground_mark({"id": "guardian_track", "shape": "block", "size": Vector2(1.3, 1.6), "color": Color(0.05, 0.047, 0.045, 0.92),
		"life": 70.0, "dry": 0.8, "stride": 2.4, "side": 0.95, "press": true, "count": 64})
	# Fire: soot, embers in its cracks for a while, and the grass is gone.
	api.ground_mark({"id": "scorch", "size": 2.0, "color": SOOT, "life": 60.0, "glow_time": 5.0, "wash": 0.6, "burn": true, "count": 192})
	api.ground_mark({"id": "singe", "size": 0.9, "color": Color(SOOT, 0.7), "life": 25.0, "glow_time": 1.6, "burn": true, "count": 256})
	api.ground_mark({"id": "ashes", "size": 1.6, "color": Color(0.07, 0.068, 0.07, 0.75), "life": 35.0, "glow_time": 2.5,
		"wash": 2.5, "burn": true, "count": 128})
	api.ground_mark({"id": "crater", "shape": "crack", "size": 3.0, "color": Color(0.045, 0.042, 0.04, 0.9), "life": 60.0,
		"wash": 0.4, "press": true, "count": 96})
