class_name Evacuation
extends RefCounted
## Server: how a run ends once its boss is dead (the finale "evacuation"). The ship in orbit fires through the sight that
## unfolded over the boss point during the fight, and a landing zone opens there. The players may stay on the planet as
## long as they like; once one of them, standing in the zone, asks to leave, the countdown runs. Meanwhile the void fog
## closes in from the edges of the map and reaches the zone in the last second. In the last minute it poisons whoever is
## in it. At the end the run is won by those in the zone; whoever is outside stays behind.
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

var world: World
## "none", "charge" (the ship aims), "open" (the zone waits), "leaving" (the countdown) or "over".
var stage := "none"
var rules: Dictionary = defaults()
var center := Vector3.ZERO
## World.run_time of the shot, and of the end of the countdown.
var fires_at := 0.0
var ends_at := 0.0
## How far from the zone's centre the fog starts, metres.
var fog_from := 0.0
## Peer id -> seconds until the fog may poison it again.
var _waits: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world


## What an evacuation starts with before the boss and the hook have their say.
static func defaults() -> Dictionary:
	return {
		# Seconds from the boss's death to the shot.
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
	fires_at = world.run_time + float(rules.charge)
	stage = "charge"
	print("[server] evacuation: the ship fires in %.1fs" % rules.charge)
	_send(world.ready_peers.keys())


func step(dt: float) -> void:
	if stage == "charge" and world.run_time >= fires_at:
		stage = "open"
		print("[server] evacuation: the landing zone is open")
		_send(world.ready_peers.keys())
		Hooks.emit("evacuation.open", {"world": world, "position": center, "radius": rules.radius})
	if stage != "leaving":
		return
	_poison(dt)
	# The poison may have killed the last one.
	if world.run_time >= ends_at and not world.run_over:
		_finish()


## A player pressed "interact": the countdown starts if they stand in the open zone.
func try_leave(p: Player) -> bool:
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
	print("[server] evacuation: %s wants to leave, %.0fs left" % [p.player_name, rules.time])
	_send(world.ready_peers.keys())
	return true


func reset() -> void:
	_waits.clear()
	if stage == "none":
		return
	stage = "none"
	_send(world.ready_peers.keys())


## What the clients know of it; the static functions below take it on both sides.
func state() -> Dictionary:
	return {"stage": stage, "center": center, "radius": float(rules.radius), "fires_at": fires_at, "ends_at": ends_at,
		"time": float(rules.time), "poison_time": float(rules.poison_time), "rush": float(rules.rush), "fog_from": fog_from}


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
	if s.stage not in ["leaving", "over"]:
		return INF
	return s.radius + (s.fog_from - s.radius) * pow(time_left(s, run_time) / s.time, s.rush)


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


## The countdown is over: the ship takes those in the zone, and the void the others.
func _finish() -> void:
	var s := state()
	stage = "over"
	_send(world.ready_peers.keys())
	var saved: Array = []
	var lost: Array = []
	for p: Player in world.players.values():
		if p.alive:
			(saved if in_zone(s, p.position) else lost).append(p.peer_id)
	print("[server] evacuation: %d left the planet, %d stayed behind" % [saved.size(), lost.size()])
	Hooks.emit("evacuation.end", {"world": world, "saved": saved, "lost": lost})
	for id: int in lost:
		var p: Player = world.players.get(id)
		if p and p.alive and not p.god and not world.invulnerable:
			world.on_killed(NOBODY, {"kind": "player", "id": id}, {})
	# With nobody saved the last death has ended the run already.
	if not world.run_over:
		world.finish_run(not saved.is_empty())


## From the zone's centre to the corner of the playable map furthest from it.
func _farthest_corner() -> float:
	var half := world.level.map_half
	return maxf(Vector2(absf(center.x) + half, absf(center.z) + half).length(), float(rules.radius))


func _send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_evacuation.rpc_id(rp, state())
