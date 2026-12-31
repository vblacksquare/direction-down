class_name ShipFlight
extends RefCounted
## Server: the way between two planets of a journey. The ship has taken the players and burned the sector; they stand in
## its navigation core (ShipBay), see the planet they left burn over the glass dome and what each of them has done on
## the walls. Nobody is hurt or hurried there: the difficulty does not grow, nothing spawns, and the flight lasts until
## somebody steps on the hatch in the floor. Then a countdown runs, short once every living player is on it, and stops
## if they all step off. At its end the hatch opens and everybody goes down to the next planet.
##
## The old level stays loaded under it until the jump, and the next one is being made ready (LevelPrep). The numbers
## are the rules "flight_*" (Dials) and the hook "flight.start".
## The clients know the times by the run's clock (World.run_time), like the evacuation's.

## Seconds from the opening of the hatch to the next level.
const FALL := 1.2
## How many of the planets burned and of those to come the clients are told of (state().route).
const ROUTE_BEHIND := 4
const ROUTE_AHEAD := 3

var world: World
## "none", "flying" (they wait) or "jumping" (the hatch is open).
var stage := "none"
var rules: Dictionary = {}
var started_at := 0.0
## World.run_time at which the hatch opens, 0 while nobody stands on it; while "jumping" when the next level comes.
var jumps_at := 0.0
## PlanetDef ids of the planet that burns and of the one they fly to.
var from := ""
var to := ""
## What World.change_level will be told.
var wanted: Dictionary = {}
## One entry per player for the walls (RunStats.boards).
var boards: Array = []
## The way of the run for the gyroscope (RouteChart): {"done": the planets burned, the last one the one just left,
## "ahead": those to come, the next one first}.
var route: Dictionary = {}
var _room: StaticBody3D


func _init(p_world: World) -> void:
	world = p_world


func on() -> bool:
	return stage != "none"


## Takes the players aboard; false if there is no flight and the next planet follows at once. `p_wanted`: where it goes,
## as for World.change_level.
func start(p_wanted: Dictionary) -> bool:
	wanted = p_wanted
	if on() or world.run_over:
		return false
	var ctx := {"world": world, "planet": str(world.stages.info.get("planet", "")), "wanted": p_wanted.duplicate(true),
		"rules": {"jump_time": Dials.of("flight_jump_time"), "ready_time": Dials.of("flight_ready_time")},
		"cancel": Dials.of("flight_allowed") < 0.5}
	Hooks.emit("flight.start", ctx)
	wanted = ctx.wanted
	if ctx.cancel:
		return false
	rules = ctx.rules
	# What was left on the planet burns with it.
	world._clear_level()
	from = ctx.planet
	to = str(wanted.get("planet", from))
	started_at = world.run_time
	jumps_at = 0.0
	stage = "flying"
	boards = world.stats.boards()
	_room = ShipBay.body(boards.size())
	world.add_child(_room)
	for p: Player in world.players.values():
		p.reset_status()
		p.recompute_stats()
		if p.alive:
			board(p, "flight")
	world.journey.bring_back()
	world.variations.deliver_due()
	world.entities.carry()
	route = _way()
	print("[server] flight: %d aboard" % world.alive_player_count())
	_send(world.ready_peers.keys())
	return true


## Puts a player into the hall, facing across it.
func board(p: Player, reason: String) -> void:
	world.respawns.place(p, reason, spot(p), 0.0)


func spot(p: Player) -> Vector3:
	return ShipBay.spot(maxi(world.players.keys().find(p.peer_id), 0))


func step() -> void:
	if stage == "jumping":
		if world.run_time >= jumps_at:
			# Once: the level changes at the next tick, and that ends the flight (World._clear_level).
			jumps_at = INF
			world.change_level(wanted)
		return
	if stage != "flying":
		return
	var crew := 0
	var ready := 0
	for p: Player in world.players.values():
		if not p.alive:
			continue
		crew += 1
		if ShipBay.in_hatch(p.position):
			ready += 1
		elif not ShipBay.inside(p.position):
			p.teleport(spot(p))
	if ready == 0:
		_count_to(0.0)
		return
	var at := world.run_time + float(rules.ready_time if ready == crew else rules.jump_time)
	_count_to(at if jumps_at <= 0.0 else minf(jumps_at, at))
	if world.run_time >= jumps_at:
		jump()


## Opens the hatch now.
func jump() -> void:
	if stage != "flying":
		return
	var ctx := {"world": world, "wanted": wanted}
	Hooks.emit("flight.jump", ctx)
	wanted = ctx.wanted
	stage = "jumping"
	jumps_at = world.run_time + FALL
	ShipBay.open_hatch(_room, true)
	print("[server] flight: the hatch is open")
	_send(world.ready_peers.keys())


func reset() -> void:
	if not on():
		return
	stage = "none"
	jumps_at = 0.0
	boards = []
	route = {}
	_room.queue_free()
	_room = null
	_send(world.ready_peers.keys())


## What the clients know of it.
func state() -> Dictionary:
	return {"stage": stage, "started_at": started_at, "jumps_at": jumps_at, "from": from, "to": to, "boards": boards,
		"route": route}


func _way() -> Dictionary:
	var done: Array = world.journey.all_burned()
	if done.is_empty() or done[-1] != from:
		done.append(from)
	var ahead: Array = []
	var info := {"stage": int(wanted.get("stage", int(world.stages.info.get("stage", 0)) + 1)), "planet": to,
		"run": int(world.stages.info.get("run", 0))}
	while ahead.size() < ROUTE_AHEAD:
		ahead.append(info.planet)
		if Journey.over_at(info):
			break
		info = info.merged({"stage": info.stage + 1, "planet": Journey.planet_after(info)}, true)
	return {"done": done.slice(-ROUTE_BEHIND), "ahead": ahead}


func send_to(peer: int) -> void:
	_send([peer])


func _count_to(at: float) -> void:
	if is_equal_approx(at, jumps_at):
		return
	jumps_at = at
	_send(world.ready_peers.keys())


func _send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_flight.rpc_id(rp, state())
