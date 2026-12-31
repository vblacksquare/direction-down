extends RefCounted
## How the game's own runs end, before the table of results: the way home aboard the ship when the group has flown
## home, and the world going on without the party when a run is lost.

const WHAT := 4.2
const Site := preload("threshold_site.gd")
const Hole := preload("threshold_hole.gd")


static func register(api: ModApi) -> void:
	# The station goes down by the finale's own clock: the hole over the Threshold takes it as the ship leaves.
	api.on("evacuation.view", _swallow)
	api.ending({"id": "home", "won": true, "picture": "ship", "when": {"journey": true, "teams": false}, "lines": [
		# What was done.
		[["END_HOME_CITY", WHAT, {"burned": "native_city"}], ["END_HOME_ONE", WHAT, {"planets_max": 1}],
			["END_HOME_NOTHING", WHAT]],
		# Who is aboard.
		[["END_HOME_ALONE", WHAT, {"players_max": 1}], ["END_HOME_LOST_ONE", WHAT, {"lost_min": 1, "lost_max": 1}],
			["END_HOME_LOST_FEW", WHAT, {"lost_min": 2, "lost_max": 3}], ["END_HOME_LOST_MANY", WHAT, {"lost_min": 4}],
			["END_HOME_ALL", WHAT]],
		# The way.
		[["END_HOME_QUICK", WHAT, {"time_max": 900}], ["END_HOME_LONG", WHAT, {"time_min": 2700}],
			["END_HOME_COURSE", WHAT]],
	]})
	api.ending({"id": "lost", "won": false, "picture": "world", "when": {"teams": false}, "lines": [
		[["END_LOST_CITY", 3.6, {"planet": "native_city"}], ["END_LOST_COAST", 3.6, {"planet": "ashen_coast"}],
			["END_LOST_ALONE", 3.6, {"planet": "", "players_max": 1}], ["END_LOST_PLAINS", 3.6, {"planet": ""}],
			["END_LOST_ANYWHERE", 3.6]],
	]})


static func _swallow(ctx: Dictionary) -> void:
	if str(ctx.world.level_info().get("planet", "")) == Site.ID:
		Hole.swallow(float(ctx.share))
