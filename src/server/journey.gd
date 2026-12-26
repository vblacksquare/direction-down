class_name Journey
extends RefCounted
## The story after the first planet: once the boss is dead and the ship has taken those in the landing zone, the run goes
## on to the next planet instead of ending, unless most of them voted to go home. A mode says whether it does that
## (GameModeDef.journey); which planets come in which order is data: PlanetDef.journey_order, or the route a mod sets
## with ModApi.journey. The route goes round without end; every further stage is harder (rule "difficulty_per_stage").
##
## Between two planets the players are aboard the ship (ShipFlight).
##
## The object is the server's (World.journey); the static functions serve both sides.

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


## The planets of the story in order, "" being the first one. Never empty.
static func route() -> Array[String]:
	var out: Array[String] = []
	for id: String in Content.journey_route:
		if id == "" or Content.planets.has(id):
			out.append(id)
	if not out.is_empty():
		return out
	# [order, place of registration, id]
	var sorted: Array = [[0, -1, ""]]
	var n := 0
	for def: PlanetDef in Content.planets.values():
		if def.journey_order >= 0:
			sorted.append([def.journey_order, n, def.id])
		n += 1
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in sorted:
		out.append(entry[2])
	return out


## The planet of stage `stage` (0: the first of a run). A mode with a planet of its own starts there.
static func planet_at(stage: int) -> String:
	var ids := route()
	var start := GameModeDef.now().planet
	if start == "":
		return ids[stage % ids.size()]
	var from := ids.find(start)
	if from < 0:
		return start if stage == 0 else ids[(stage - 1) % ids.size()]
	return ids[(from + stage) % ids.size()]


## The planet after the level `info` (Stages.info). A run saved before the route changed (a newer version of the game, a
## mod) stands on another planet than its stage has now: the route goes on from that planet, not back to it.
static func planet_after(info: Dictionary) -> String:
	var stage := int(info.get("stage", 0))
	var here := str(info.get("planet", ""))
	var ids := route()
	var at := ids.find(here)
	if at < 0 or planet_at(stage) == here:
		return planet_at(stage + 1)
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
	for stage in range(cleared - burned.size() - 1, -1, -1):
		out.push_front(planet_at(stage))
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
	# The planet has just begun: who joins now plays at once, as at the start of a run.
	world.spectators.arrived()
