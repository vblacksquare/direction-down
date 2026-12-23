extends RefCounted
## The stages of threat the HUD shows the difficulty by (ModApi.threat). Cold at first, warming to blood: the
## colours stay muted, so that only the last stages draw the eye.


static func register(api: ModApi) -> void:
	api.threat({"id": "quiet", "from": 1.0, "color": Color(0.62, 0.74, 0.82)})
	# The fiery wisps come from here on, and the first elites a little before.
	api.threat({"id": "wary", "from": 1.5, "color": Color(0.6, 0.76, 0.69)})
	# The natives' alarm.
	api.threat({"id": "danger", "from": 2.2, "color": Color(0.82, 0.72, 0.48)})
	api.threat({"id": "hunt", "from": 3.0, "color": Color(0.84, 0.57, 0.39)})
	api.threat({"id": "onslaught", "from": 4.0, "color": Color(0.79, 0.39, 0.36)})
	api.threat({"id": "doom", "from": 5.5, "color": Color(0.71, 0.36, 0.55)})
