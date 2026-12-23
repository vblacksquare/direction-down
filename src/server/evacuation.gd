class_name Evacuation
extends RefCounted
## Server: how a run ends once its boss is dead (the finale "evacuation"). The ship in orbit locks its gun on the boss
## point through the sight that unfolded there during the fight, and holds it; a landing zone opens under it. The players may stay on the planet as
## long as they like; once one of them, standing in the zone, asks to leave, the countdown runs. Meanwhile the void fog
## closes in from the edges of the map and reaches the zone in the last second. In the last minute it poisons whoever is
## in it. At the end those in the zone leave the planet, and only then the ship fires: hellfire runs from the zone over the
## whole sector and burns every enemy and every player who stayed behind. The run is won if anybody left.
##
## In a mode with a journey (the story) the ship takes them on to the next planet instead (Journey), unless most of those
## it takes voted to go home: "interact" in the zone during the countdown gives that vote or takes it back.
##
## The numbers are the rules "evacuation_*" (Dials), changed by the boss (EnemyDef.boss "evacuation") and by the hook
## "evacuation.start".
## The clients know the times by the run's clock (World.run_time), so nothing has to be sent while it runs, and a
## pause holds it all.
##
## Test switch (--test-evacuation=SECONDS): the countdown takes that long, the poisonous part of it a third.

## The effect the fog gives; its other numbers are rules.
const POISON := "void_poison"
const NOBODY := {"kind": "none", "id": 0}
## Seconds from the departure to the shot: those in the zone have to be gone.
const LIFT := 2.0
## The share of the burning in which the fire gets everywhere.
const SPREAD := 0.6

var world: World
## "none", "charge" (the ship aims), "open" (it has locked on, the zone waits), "leaving" (the countdown), "burning" (those
## in the zone have left, the ship fires) or "over".
var stage := "none"
var rules: Dictionary = defaults()
var center := Vector3.ZERO
## World.run_time when the zone opens, and of the end of the countdown.
var opens_at := 0.0
var ends_at := 0.0
## How far from the zone's centre the fog starts, metres.
var fog_from := 0.0
## Peer id -> seconds until the fog may poison it again.
var _waits: Dictionary = {}
## Peer ids of those who left the planet: nothing hurts them any more; and of those still to burn.
var saved: Array = []
var _lost: Array = []
## Peer id -> true: whoever wants the ship to take them home rather than on.
var homeward: Dictionary = {}
## Where it goes with them: decided as it leaves.
var _home := false
## A vote goes to everybody: a key can't be hammered into a flood.
var _votes := RateLimit.new(4.0, 1.0)


func _init(p_world: World) -> void:
	world = p_world


## What an evacuation starts with before the boss and the hook have their say.
static func defaults() -> Dictionary:
	return {
		# Seconds from the boss's death until the gun is locked on and the zone opens.
		"charge": Dials.of("evacuation_charge"),
		# The landing zone, metres.
		"radius": Dials.of("evacuation_radius"),
		# Seconds from the first wish to leave to the end, and how many of the last ones the fog poisons.
		"time": Dials.of("evacuation_time"),
		"poison_time": Dials.of("evacuation_poison_time"),
		# Every so many seconds in the fog a player gets one more stack of this effect.
		"poison_every": Dials.of("evacuation_poison_every"),
		"poison": POISON,
		# How the fog comes: 1 evenly, above 1 fast at first and slower near the zone.
		"rush": Dials.of("evacuation_rush"),
		# Seconds from the shot to the end of the run.
		"burn": Dials.of("evacuation_burn"),
	}


func start(at: Vector3, changes: Dictionary = {}) -> void:
	rules = defaults()
	rules.merge(changes, true)
	if Net.has_arg("test-evacuation"):
		rules.time = maxf(float(Net.arg("test-evacuation")), 1.0)
		rules.poison_time = rules.time / 3.0
	Hooks.emit("evacuation.start", {"world": world, "position": at, "rules": rules})
	center = at
	fog_from = _farthest_corner()
	opens_at = world.run_time + float(rules.charge)
	saved = []
	homeward.clear()
	_home = false
	stage = "charge"
	print("[server] evacuation: the ship has aimed in %.1fs" % rules.charge)
	_send(world.ready_peers.keys())


func step(dt: float) -> void:
	if stage == "charge" and world.run_time >= opens_at:
		stage = "open"
		print("[server] evacuation: the landing zone is open")
		_send(world.ready_peers.keys())
		Hooks.emit("evacuation.open", {"world": world, "position": center, "radius": rules.radius})
	if stage == "burning":
		_burn()
	if stage != "leaving":
		return
	_poison(dt)
	# The poison may have killed the last one.
	if world.run_time >= ends_at and not world.run_over:
		_depart()


## A player pressed "interact": the countdown starts if they stand in the open zone, and while it runs it is their vote.
func try_leave(p: Player) -> bool:
	if stage == "leaving" and Journey.on():
		return _vote(p)
	if not can_leave(state(), p) or world.run_over:
		return false
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "time": rules.time, "cancel": false}
	Hooks.emit("evacuation.leave", ctx)
	if ctx.cancel:
		return false
	rules.time = maxf(float(ctx.time), 1.0)
	ends_at = world.run_time + float(rules.time)
	stage = "leaving"
	_waits.clear()
	# The next planet is made ready while the zone is held (only when somebody is there to be kept waiting).
	if Journey.on() and not world.ready_peers.is_empty():
		LevelPrep.expect(Stages.after(world.stages.info))
	print("[server] evacuation: %s wants to leave, %.0fs left" % [p.player_name, rules.time])
	_send(world.ready_peers.keys())
	return true


func _vote(p: Player) -> bool:
	if world.run_over or not p.alive or not in_zone(state(), p.position) or not _votes.allow(p.peer_id):
		return false
	if not homeward.erase(p.peer_id):
		homeward[p.peer_id] = true
	print("[server] evacuation: %s votes to fly %s" % [p.player_name, "home" if homeward.has(p.peer_id) else "on"])
	Hooks.emit("evacuation.vote", {"world": world, "player": {"kind": "player", "id": p.peer_id},
		"home": homeward.has(p.peer_id)})
	_send(world.ready_peers.keys())
	return true


## Whether the ship takes them home: more than half of those aboard (`present`) voted for it.
static func goes_home(voters: Array, present: Array) -> bool:
	return present.filter(func(id: int) -> bool: return id in voters).size() * 2 > present.size()


func reset() -> void:
	_waits.clear()
	saved = []
	_lost = []
	homeward.clear()
	if stage == "none":
		return
	stage = "none"
	_send(world.ready_peers.keys())


## What the clients know of it; the static functions below take it on both sides.
func state() -> Dictionary:
	return {"stage": stage, "center": center, "radius": float(rules.radius), "opens_at": opens_at, "ends_at": ends_at,
		"time": float(rules.time), "poison_time": float(rules.poison_time), "rush": float(rules.rush), "fog_from": fog_from,
		"burn": float(rules.burn), "saved": saved, "home": homeward.keys()}


func send_to(peer: int) -> void:
	_send([peer])


static func can_leave(s: Dictionary, p: Player) -> bool:
	return s.stage == "open" and p.alive and in_zone(s, p.position)


static func in_zone(s: Dictionary, at: Vector3) -> bool:
	return absf(at.y - s.center.y) <= Dials.of("evacuation_height") \
		and Vector2(at.x - s.center.x, at.z - s.center.z).length() <= s.radius


## Seconds until the end of the countdown.
static func time_left(s: Dictionary, run_time: float) -> float:
	return clampf(s.ends_at - run_time, 0.0, s.time)


## The fog is everywhere further than this from the zone's centre, metres; INF while there is none.
static func fog_radius(s: Dictionary, run_time: float) -> float:
	if s.stage != "leaving":
		return INF
	return s.radius + (s.fog_from - s.radius) * pow(time_left(s, run_time) / s.time, s.rush)


## Everything nearer than this to the zone's centre burns, metres; INF once that is the whole sector.
static func fire_radius(s: Dictionary, run_time: float) -> float:
	if s.stage not in ["burning", "over"]:
		return 0.0
	var share := fire_share(s, run_time)
	return INF if share >= 1.0 else s.fog_from * share


static func fire_share(s: Dictionary, run_time: float) -> float:
	return clampf((run_time - s.ends_at - LIFT) / maxf(s.burn * SPREAD, 0.01), 0.0, 1.0)


static func in_fog(s: Dictionary, at: Vector3, run_time: float) -> bool:
	return Vector2(at.x - s.center.x, at.z - s.center.z).length() > fog_radius(s, run_time)


static func fog_kills(s: Dictionary, run_time: float) -> bool:
	return s.stage == "leaving" and time_left(s, run_time) <= s.poison_time


func _poison(dt: float) -> void:
	var s := state()
	if not fog_kills(s, world.run_time):
		return
	for p: Player in world.players.values():
		if not p.alive:
			_waits.erase(p.peer_id)
			continue
		# It goes on outside the fog: stepping out and in again brings no stack sooner.
		var wait := maxf(float(_waits.get(p.peer_id, 0.0)) - dt, 0.0)
		if wait <= 0.0 and in_fog(s, p.position, world.run_time) \
				and Effects.apply(world, NOBODY, {"kind": "player", "id": p.peer_id}, str(rules.poison)):
			wait = float(rules.poison_every)
		_waits[p.peer_id] = wait


## The countdown is over: the ship takes those in the zone and is about to fire at what is left.
func _depart() -> void:
	var s := state()
	_lost = []
	for p: Player in world.players.values():
		if not p.alive:
			continue
		if in_zone(s, p.position):
			saved.append(p.peer_id)
			p.effects.clear()
		else:
			_lost.append(p.peer_id)
	stage = "burning"
	print("[server] evacuation: %d left the planet, %d stayed behind" % [saved.size(), _lost.size()])
	_send(world.ready_peers.keys())
	var ctx := {"world": world, "saved": saved.duplicate(), "lost": _lost.duplicate(),
		"home": not Journey.on() or goes_home(homeward.keys(), saved)}
	Hooks.emit("evacuation.end", ctx)
	_home = bool(ctx.home)


## The fire takes everybody it reaches; when it has burned long enough the run is over.
func _burn() -> void:
	var radius := fire_radius(state(), world.run_time)
	var enemies := world.enemies
	for i in enemies.size:
		if enemies.alive[i] == 1 and _off(enemies.pos[i]) < radius:
			world.push_event(["kill", enemies.center_of(i), enemies.defs[enemies.etype[i]].id, 0, i, enemies.gen[i]])
			enemies.kill(i)
	for id: int in _lost.duplicate():
		var p: Player = world.players.get(id)
		if p and p.alive and _off(p.position) >= radius:
			continue
		# Once each: who has a way to outlive it does.
		_lost.erase(id)
		if p and p.alive and not p.god and not world.invulnerable:
			world.on_killed(NOBODY, {"kind": "player", "id": id}, {})
	# With nobody saved the last death has ended the run already.
	if world.run_over or world.run_time < ends_at + LIFT + float(rules.burn):
		return
	stage = "over"
	_send(world.ready_peers.keys())
	if saved.is_empty() or not Journey.on():
		world.finish_run(not saved.is_empty())
	else:
		world.journey.depart(_home)


func _off(at: Vector3) -> float:
	return Vector2(at.x - center.x, at.z - center.z).length()


## From the zone's centre to the corner of the playable map furthest from it.
func _farthest_corner() -> float:
	var half := world.level.map_half
	return maxf(Vector2(absf(center.x) + half, absf(center.z) + half).length(), float(rules.radius))


func _send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_evacuation.rpc_id(rp, state())
