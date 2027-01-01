class_name Journey
extends RefCounted
## The story after the first planet: once the boss is dead and the ship has taken those in the landing zone, the run goes
## on to the next planet instead of ending, unless most of them voted to go home. A mode says whether it does that
## (GameModeDef.journey). Which planets come is data: every planet with a PlanetDef.journey_order of 0 or more, and the
## order is drawn for each run from its seed, a round of ROUND planets after another, each beginning on a green one. A
## route a mod sets with ModApi.journey, and a mode with a planet of its own, go in a fixed order instead. Every further
## stage is harder (rule "difficulty_per_stage").
##
## A planet with PlanetDef.journey_end is where a drawn journey is over: it follows the ROUND planets of the first round,
## always, and nothing is flown to from it. With several, the run's seed draws one. Without any, round follows round
## without end. One that is also PlanetDef.journey_hidden does not follow by itself: the rounds go on as without it, and
## the party gets there only by another way than the ship (cross).
##
## Between two planets the players are aboard the ship (ShipFlight).
##
## The object is the server's (World.journey); the static functions serve both sides.

## How many planets a round of the draw has: the stages of a chapter before home. With fewer on the story, all of them.
const ROUND := 4

var world: World
## Planets cleared in this run.
var cleared := 0
## The planets cleared, in order, as far as this server saw them: a saved run gone on with starts without the earlier ones.
var burned: Array[String] = []
## Stages.info.n of the level counted last: a planet counts once.
var _counted := -1
## The ship is on its way: the dead come back when the next level is there.
var _flying := false


func _init(p_world: World) -> void:
	world = p_world


static func on() -> bool:
	return GameModeDef.now().journey


## The planets of the story, "" being the first one. Never empty. A mod's route as it was set; without one, every planet
## the story comes to, by its journey_order: what the draw is made from, and the order in a mode with a planet of its own.
static func route() -> Array[String]:
	var out := _mod_route()
	if not out.is_empty():
		return out
	# [order, place of registration, id]
	var sorted: Array = [[0, -1, ""]]
	var n := 0
	for def: PlanetDef in Content.planets.values():
		if def.journey_order >= 0 and not def.journey_end:
			sorted.append([def.journey_order, n, def.id])
		n += 1
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in sorted:
		out.append(entry[2])
	return out


static func _mod_route() -> Array[String]:
	var out: Array[String] = []
	for id: String in Content.journey_route:
		if id == "" or Content.planets.has(id):
			out.append(id)
	return out


## The planets the ship ends a drawn journey on (PlanetDef.journey_end, but for the hidden ones), by id: the same order
## on every side.
static func ends() -> Array[String]:
	var out: Array[String] = []
	for def: PlanetDef in Content.planets.values():
		if def.journey_end and not def.journey_hidden:
			out.append(def.id)
	out.sort()
	return out


## Whether the level `info` (Stages.info) is where the journey is over: nothing is flown to from it, and nobody is asked
## where to fly.
static func over_at(info: Dictionary) -> bool:
	var planet: PlanetDef = Content.planets.get(str(info.get("planet", "")))
	return planet != null and planet.journey_end and drawn()


## Whether the ship flies on from the level `info`, once its boss is dealt with.
static func goes_on(info: Dictionary) -> bool:
	return on() and not over_at(info)


## Whether the ship flies from the level `info` to where the journey is over.
static func next_is_end(info: Dictionary) -> bool:
	if not goes_on(info):
		return false
	return over_at(info.merged({"planet": planet_after(info)}, true))


## Whether the planets are drawn: unless a mod has set the route, or the mode begins on a planet of its own.
static func drawn(mode: GameModeDef = null) -> bool:
	return (mode if mode else GameModeDef.now()).planet == "" and _mod_route().is_empty()


## Where stage `stage` (0: the first of a run) stands for the players: x the round, y the stage within it, both from 0.
## After the last planet of a round they are on the first stage again; the difficulty goes on by `stage` itself. A fixed
## route has no rounds, and neither has a journey with an end. `planet`: the one stood on, if it is known: the end belongs
## to no round, wherever it was come to from.
static func place_of(stage: int, mode: GameModeDef = null, planet: String = "") -> Vector2i:
	var def: PlanetDef = Content.planets.get(planet)
	if not drawn(mode) or not ends().is_empty() or (def and def.journey_end):
		return Vector2i(0, stage)
	var size := mini(ROUND, route().size())
	return Vector2i(stage / size, stage % size)


## The planet of stage `stage` (0: the first of a run) of the run with `run_seed` (Stages.info.run). A mode with a planet
## of its own starts there.
static func planet_at(stage: int, run_seed: int) -> String:
	if drawn():
		# The end follows the planets of the first round. A run saved further on, under the old rounds, flies there next.
		var last := ends()
		if not last.is_empty() and stage >= mini(ROUND, route().size()):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([run_seed, "journey", "end"])
			return last[rng.randi() % last.size()]
		return _draw(stage, run_seed)
	var ids := route()
	var start := GameModeDef.now().planet
	if start == "":
		return ids[stage % ids.size()]
	var from := ids.find(start)
	if from < 0:
		return start if stage == 0 else ids[(stage - 1) % ids.size()]
	return ids[(from + stage) % ids.size()]


## Rounds of ROUND distinct planets, one after another. The first of a round is a green one (PlanetDef.green; "" is one)
## and not the planet just left, the others are any of the rest. Only the seed and the planets on the story decide, so
## the server, every client and a run gone on with from a save get the same.
static func _draw(stage: int, run_seed: int) -> String:
	var pool := route()
	# Not by who was registered first, which need not be the same on every side.
	pool.sort()
	var size := mini(ROUND, pool.size())
	var green: Array = pool.filter(func(id: String) -> bool: return id == "" or (Content.planets[id] as PlanetDef).green)
	var rng := RandomNumberGenerator.new()
	var drawn_round: Array = []
	for n in stage / size + 1:
		# The home planet, stage 5 of a chapter, is to go between two rounds: here, before the next one is drawn, and in
		# the count of stages above and below.
		rng.seed = hash([run_seed, "journey", n])
		var left: Variant = null if drawn_round.is_empty() else drawn_round[-1]
		var firsts := green.filter(func(id: String) -> bool: return id != left)
		if firsts.is_empty():
			firsts = green
		drawn_round = [firsts[rng.randi() % firsts.size()]]
		var rest := pool.filter(func(id: String) -> bool: return id != drawn_round[0])
		while drawn_round.size() < size:
			drawn_round.append(rest.pop_at(rng.randi() % rest.size()))
	return drawn_round[stage % size]


## The planet after the level `info` (Stages.info). A level may stand on another planet than its stage has: a run saved
## before the route changed (a newer version of the game, a mod), or a planet sent for by hand. It is never the next one
## once more: a fixed route goes on from the planet stood on, a drawn one with the planet its stage should have had.
static func planet_after(info: Dictionary) -> String:
	var stage := int(info.get("stage", 0))
	var here := str(info.get("planet", ""))
	var run_seed := int(info.get("run", 0))
	if drawn():
		# Nothing follows the end: whoever still asks stays there.
		if over_at(info):
			return here
		var next := planet_at(stage + 1, run_seed)
		return planet_at(stage, run_seed) if next == here else next
	var ids := route()
	var at := ids.find(here)
	if at < 0 or planet_at(stage, run_seed) == here:
		return planet_at(stage + 1, run_seed)
	return ids[(at + 1) % ids.size()]


func reset() -> void:
	cleared = 0
	burned.clear()
	_counted = -1
	_flying = false


func clear_planet() -> void:
	if int(world.stages.info.n) == _counted:
		return
	_counted = int(world.stages.info.n)
	cleared += 1
	burned.append(str(world.stages.info.get("planet", "")))
	Hooks.emit("planet.cleared", {"world": world, "planet": str(world.stages.info.get("planet", "")),
		"stage": int(world.stages.info.stage)})


## Every planet burned in this run; those from before a saved run are taken from the route.
func all_burned() -> Array[String]:
	var out := burned.duplicate()
	var run_seed := int(world.stages.info.get("run", 0))
	# Not planet_at: a planet burned earlier was never the end, however far a run saved under the old rounds had got.
	for stage in range(cleared - burned.size() - 1, -1, -1):
		out.push_front(_draw(stage, run_seed) if drawn() else planet_at(stage, run_seed))
	return out


## The ship has left and the sector has burned: on to the next planet, or home with the run won.
func depart(home: bool) -> void:
	clear_planet()
	if home:
		world.finish_run(true)
		return
	go_on()


## On to the next planet: by way of the ship's compartment (ShipFlight), if there is one.
func go_on() -> void:
	_flying = true
	var stage := int(world.stages.info.stage) + 1
	print("[server] the journey goes on: stage %d, %d cleared" % [stage + 1, cleared])
	var wanted := {"stage": stage, "planet": planet_after(world.stages.info)}
	var flies := world.flight.start(wanted)
	# Aboard, the fallen back among them: what is left in the purses becomes experience.
	GoldExchange.depart(world, int(world.flight.wanted.get("stage", stage)))
	if not flies:
		world.change_level(world.flight.wanted)


## Off this planet by another way than the ship (a door, a rift): everybody at once, wherever they stand, to `planet` as
## the next stage, with no flight between. The planet left behind is not burned and does not count as cleared. False if
## nobody can go now: the ship has them already, or the run is over.
func cross(planet: String) -> bool:
	if not can_cross() or not Content.planets.has(planet):
		return false
	_flying = true
	var stage := int(world.stages.info.stage) + 1
	print("[server] the party crosses over to %s: stage %d, %d cleared" % [planet, stage + 1, cleared])
	# What is left in the purses becomes experience, as aboard.
	GoldExchange.depart(world, stage)
	world.change_level({"stage": stage, "planet": planet})
	return true


## Begins to work out `planet` for a cross() that is soon to come, which then takes that much less time.
func expect(planet: String) -> void:
	# Nobody is kept waiting where nobody has a level on a screen.
	if not world.ready_peers.is_empty():
		LevelPrep.expect({"planet": planet, "seed": hash([int(world.stages.info.seed), int(world.stages.info.stage) + 1])})


## Whether the party is still on the planet and may leave it by a way of its own.
func can_cross() -> bool:
	return not (_flying or world.run_over or world.flight.on() or world.evacuation.stage in ["burning", "over"])


## Everybody has built the next planet.
func arrived() -> void:
	if not _flying:
		return
	_flying = false
	bring_back()


## The fallen come back, those who only watched enter play: aboard the ship and on the next planet.
func bring_back() -> void:
	# Without revival (the rule "revival_allowed") the dead stay dead; those who joined late still come in.
	var revives := Dials.of("revival_allowed") > 0.5
	# Those who are gone for the moment come back alive too.
	for state: Dictionary in world.saved_players.values():
		if state.waiting or (revives and not state.alive):
			state.alive = true
			state.waiting = false
			state.hp = INF  # cut to the full health as it is restored
	for id: int in world.players:
		if revives or (world.players[id] as Player).waiting:
			world.revive_player({"kind": "player", "id": id}, {"kind": "none"}, 1.0)
	# Those who only watched are part of the group now.
	world.objects.fill()
	# The planet has just begun: who joins now plays at once, as at the start of a run.
	world.spectators.arrived()
