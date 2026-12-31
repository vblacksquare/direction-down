extends RefCounted
## How the game's own runs end, before the table of results: the way home aboard the ship when the group has flown
## home, and the world going on without the party when a run is lost.

const WHAT := 4.2
## An ending of the chapter is four lines over a longer picture.
const LAST := 4.6
const CHAPTER_TAKES := 22.0
const Site := preload("threshold_site.gd")
const Hole := preload("threshold_hole.gd")


static func register(api: ModApi) -> void:
	# The station goes down by the finale's own clock: the hole over the Threshold takes it as the ship leaves.
	api.on("evacuation.view", _swallow)
	# After whoever may still call the end off.
	api.on("run.ending", _count.bind(api), 1000)
	api.on("music.update", _quiet)
	_chapter(api)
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
		[["END_LOST_THRESHOLD", 4.6, {"planet": Site.ID}], ["END_LOST_CITY", 3.6, {"planet": "native_city"}], ["END_LOST_COAST", 3.6, {"planet": "ashen_coast"}],
			["END_LOST_ALONE", 3.6, {"planet": "", "players_max": 1}], ["END_LOST_PLAINS", 3.6, {"planet": ""}],
			["END_LOST_ANYWHERE", 3.6]],
	]})


## The two ways the chapter is won, at its end: the order carried out to the last link, or somebody left on watch. The
## same evening at home after both.
static func _chapter(api: ModApi) -> void:
	api.ending({"id": "last_order", "won": true, "picture": "ship", "priority": 10, "length": CHAPTER_TAKES,
		"when": {"teams": false, "planet": Site.ID, "held_max": 0}, "lines": [
			[["END_ORDER_DONE", LAST]],
			[["END_ORDER_CHAIN", LAST]],
			[["END_ORDER_LOST", LAST, {"lost_min": 1, "lost_max": 3}], ["END_HOME_LOST_MANY", LAST, {"lost_min": 4}],
				["END_ORDER_ALONE", LAST, {"players_max": 1}], ["END_ORDER_NOBODY", LAST]],
			[["END_ORDER_EVENING", LAST]],
		]})
	api.ending({"id": "relief", "won": true, "picture": "hold", "priority": 10, "length": CHAPTER_TAKES,
		"when": {"teams": false, "planet": Site.ID, "held_min": 1}, "lines": [
			[["END_RELIEF_WATCH", LAST]],
			[["END_RELIEF_DOOR", LAST]],
			# Nobody aboard; somebody who did not make it; the others, flying home.
			[["END_RELIEF_EMPTY", LAST, _nobody_aboard], ["END_ORDER_LOST", LAST, {"lost_min": 1, "lost_max": 3}],
				["END_HOME_LOST_MANY", LAST, {"lost_min": 4}], ["END_RELIEF_HOME", LAST]],
			[["END_RELIEF_EVENING", LAST]],
		]})


## Once it is over at the Threshold, won or lost, no fight's music comes back under the last lines and the results: the
## ship's slow track does.
static func _quiet(ctx: Dictionary) -> void:
	if ctx.world != null and ctx.world.run_over and PlanetDef.current and PlanetDef.current.id == Site.ID:
		ctx.track = "ship"


static func _nobody_aboard(facts: Dictionary) -> bool:
	return int(facts.get("players", 0)) <= (facts.get("held", []) as Array).size() + (facts.get("lost", []) as Array).size()


## What an achievement counts of the two ends, for everybody who played.
static func _count(ctx: Dictionary, api: ModApi) -> void:
	var world: World = ctx.world
	if ctx.cancel or not ctx.won or str(world.stages.info.get("planet", "")) != Site.ID:
		return
	var fact := "core:relief" if not world.evacuation.holding.is_empty() else "core:last_order"
	for p: Player in world.players.values():
		if not p.waiting:
			api.count(p.peer_id, fact)


static func _swallow(ctx: Dictionary) -> void:
	if str(ctx.world.level_info().get("planet", "")) == Site.ID:
		Hole.swallow(float(ctx.share))
