extends "res://tools/showcase/boss_film.gd"
## The creatures of Storm Roost, filmed from a player's own camera:
##   FILM=storm_film tools/showcase/boss_film.sh out.mp4 [--film-mode=moths] [--film-planet=storm_roost]
## moths (the default): three storm moths take turns calling lightning; the last one to call is struck and drops low.
## boss: the Windborne arrives, strikes with each of its blows, loses its ribbons and falls; its planet has to be the
## one on screen (--film-planet=storm_roost).

## [seconds, what, argument]. "moths": that many are spawned round the boss point. "strike": the next one to call after
## that time is hit.
const MOTHS := [
	[0.0, "moths", 3],
	[5.0, "strike", 0],
	[12.0, "end", 0],
]
## "boss", in the steps of boss_film.gd.
const BOSS := [
	[0.0, "near", 28.0],
	[1.0, "activate", 0],
	[8.0, "near", 11.0],
	[8.2, "cast", "storm_sweep"],
	[11.5, "near", 17.0],
	[11.7, "cast", "storm_lanes"],
	[15.5, "near", 22.0],
	[15.7, "cast", "storm_scraps"],
	[20.0, "health", 0.6],
	[23.5, "near", 12.0],
	[23.7, "cast", "storm_gust_torn"],
	[27.0, "health", 0.3],
	[30.5, "near", 14.0],
	[30.7, "cast", "storm_bolt_bare"],
	[37.0, "near", 20.0],
	[37.2, "clear", 0],
	[37.5, "kill", 0],
	[44.0, "end", 0],
]
## Where they begin, from the boss point, metres.
const PLACES := [Vector3(-7.0, 0.0, -1.0), Vector3(6.0, 0.0, -3.0), Vector3(0.0, 0.0, -7.0)]


func _ready() -> void:
	super()
	if not Net.has_arg("boss-film"):
		return
	_steps = BOSS if Net.arg("film-mode", "") == "boss" else MOTHS
	var planet := Net.arg("film-planet", "")
	if planet != "":
		Hooks.on("level.choose", func(ctx: Dictionary) -> void:
			ctx.planet = planet)


func _direct() -> void:
	if _steps == BOSS:
		super()
		return
	var w := world()
	if tick == 0:
		w.director.enabled = false
		w.run_time = 0.0
		for i in w.enemies.size:
			if w.enemies.alive[i] == 1:
				w.enemies.kill(i)
	var player: Player = w.players.values()[0] if not w.players.is_empty() else null
	if player == null:
		return
	if tick < PREROLL:
		if tick == 1:
			_near(w, player, 13.0)
		return
	player.hp = float(player.stats["max_health"])
	while _next < _steps.size() and seconds() >= float(_steps[_next][0]):
		var step: Array = _steps[_next]
		if str(step[1]) == "strike" and not _strike(w, player):
			return
		_next += 1
		match str(step[1]):
			"moths":
				for i in int(step[2]):
					var at: Vector3 = w.boss_fight.point() + PLACES[i]
					at.y = w.level.height_at(at.x, at.z)
					w.enemies.spawn("storm_moth", at, {}, 1.0)


## Hits one that is well into its call: false while nobody is.
func _strike(w: World, player: Player) -> bool:
	for cast: Dictionary in w.enemy_attacks.casts.duplicate():
		if cast.def.id == "storm_call" and cast.time < 1.0 and cast.time > 0.5:
			Combat.deal(w, {"kind": "player", "id": player.peer_id}, {"kind": "enemy", "id": cast.slot}, 5.0, "physical", 0.0)
			return true
	return false
