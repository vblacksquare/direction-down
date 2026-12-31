class_name Evacuation
extends RefCounted
## Server: how a run ends once its boss is dead (the finale "evacuation"). The ship in orbit locks its gun on the boss
## point through the sight that unfolded there during the fight, and holds it; a landing zone opens under it. The players may stay on the planet as
## long as they like; once one of them, standing in the zone, asks to leave, the countdown runs. Meanwhile the void fog
## closes in from the edges of the map and reaches the zone in the last second. In the last minute it poisons whoever is
## in it. Once every living player is in the zone there is nobody to wait for: only a few seconds are left of the
## countdown, and the fog rushes in from where it stood. If somebody steps out before those run out, the whole countdown
## comes back, less the time gone. At the end those in the zone leave the planet, and only then the ship fires: hellfire runs from the zone over the
## whole sector and burns every enemy and every player who stayed behind. The run is won if anybody left.
##
## In a mode with a journey (the story) the ship takes them on to the next planet instead (Journey), unless most of those
## it takes voted to go home: "interact" in the zone during the countdown gives that vote or takes it back. A vote in the
## short countdown starts its seconds again, so that the others can answer. (Not in the first second, SAME_WISH.)
##
## A boss may change the way off (rules "at", "leaves", "end", "hold_radius"; the end of the story does): the zone opens
## where the party came down instead of at the boss point and the fog comes from behind that point; the countdown starts
## by itself; there is no gun and no fire, and what stays behind is swallowed; and somebody may stay at the boss point:
## "interact" held there for HOLD_TIME takes its place, held again lets it go. Who holds it cannot walk or fight, nothing
## hurts them, and they count as much as those aboard: once every living player is one or the other the short countdown
## runs, and the run is won if anybody left or anybody stayed to hold.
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
## Seconds somebody has to be out of the zone before the short countdown is given up, and everybody in it again before
## it is cut anew: a step on the rim changes nothing.
const SETTLE := 0.5
## Seconds after somebody asked to leave in which another press means the same and is no vote: the screens of the others
## still offered to leave, and a key is struck twice. Two such votes would take a party of three home against its will.
const SAME_WISH := 1.0
## Seconds "interact" is held at the boss point to take its place, and to let go of it: nobody stays behind by a slip.
const HOLD_TIME := 1.5
## With the zone where the party came down (rule "at": "landing"), the fog starts this far beyond the boss point, metres:
## it comes after those who run from there, never across their way.
const FOG_BEHIND := 70.0

var world: World
## "none", "charge" (the ship aims), "open" (it has locked on, the zone waits), "leaving" (the countdown), "burning" (those
## in the zone have left, the ship fires) or "over".
var stage := "none"
var rules: Dictionary = defaults()
var center := Vector3.ZERO
## World.run_time when the zone opens, and of the end of the countdown.
var opens_at := 0.0
var ends_at := 0.0
## World.run_time of the wish to leave.
var leaves_at := 0.0
## Everybody is in the zone: the countdown is cut short.
var hurried := false
## While it is: the whole countdown as it was, {"ends_at", "time", "poison_time"}.
var _whole: Dictionary = {}
## Seconds somebody has been out of a countdown cut short, or is still to be waited before it is cut again.
var _settle := 0.0
## The furthest corner of the map from the zone's centre, metres; and where the fog starts: there, or where it stood when
## the countdown was cut short.
var fog_from := 0.0
var fog_start := 0.0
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
## The boss point: where the sight unfolded, and whose place may be taken (rule "hold_radius").
var hold_at := Vector3.ZERO
## Peer id -> name of whoever holds that place. They stay in it when their connection drops.
var holding: Dictionary = {}
## Peer id -> seconds "interact" has been held towards taking or letting go of the place; and peer id -> true until the
## key is let go after it did: one long press does it once.
var _presses: Dictionary = {}
var _spent: Dictionary = {}
## The whole countdown in seconds, never cut short: how far it has gone is measured against it.
var _span := 0.0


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
		# ... and how many are left of them once every living player is in the zone.
		"ready_time": Dials.of("evacuation_ready_time"),
		# ... or with somebody holding the boss point: the choice ends the run for them, and there is time to take it back.
		"hold_ready_time": Dials.of("evacuation_hold_ready_time"),
		"poison_time": Dials.of("evacuation_poison_time"),
		# Every so many seconds in the fog a player gets one more stack of this effect.
		"poison_every": Dials.of("evacuation_poison_every"),
		"poison": POISON,
		# How the fog comes: 1 evenly, above 1 fast at first and slower near the zone.
		"rush": Dials.of("evacuation_rush"),
		# Seconds from the shot to the end of the run.
		"burn": Dials.of("evacuation_burn"),
		# Where the zone opens: "boss" (the boss point) or "landing" (where the party came down).
		"at": "boss",
		# The countdown starts by itself as the zone opens, with nobody asking.
		"leaves": false,
		# What becomes of whoever stays behind: "fire" (the ship burns the sector) or "swallowed" (there is no gun).
		"end": "fire",
		# "interact", held within this many metres of the boss point, takes its place; 0: there is none to take.
		"hold_radius": 0.0,
		# A translation key: what the HUD calls the countdown of a way off without a gun; "": "The Threshold is falling".
		"title": "",
	}


func start(at: Vector3, changes: Dictionary = {}) -> void:
	rules = defaults()
	rules.merge(changes, true)
	if Net.has_arg("test-evacuation"):
		rules.time = maxf(float(Net.arg("test-evacuation")), 1.0)
		rules.poison_time = rules.time / 3.0
	Hooks.emit("evacuation.start", {"world": world, "position": at, "rules": rules})
	release()
	hold_at = at
	center = _landing() if str(rules.at) == "landing" else at
	fog_from = _farthest_corner()
	var back := Vector2(hold_at.x - center.x, hold_at.z - center.z).length()
	if back > 0.0:
		fog_from = maxf(minf(fog_from, back + FOG_BEHIND), float(rules.radius))
	_span = float(rules.time)
	fog_start = fog_from
	hurried = false
	_settle = 0.0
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
		if rules.leaves and _set_off({"kind": "none", "id": 0}):
			print("[server] evacuation: the countdown starts by itself, %.0fs left" % rules.time)
	_watch_holds(dt)
	# Who holds is all that is left and nobody has asked to leave: no one is there to, so the countdown starts.
	if stage == "open" and _only_held() and not _set_off({"kind": "none", "id": 0}):
		# Over before the run is: its ending is told by who holds.
		stage = "over"
		world.finish_run(true)
	if stage == "burning":
		_burn()
	if stage != "leaving":
		return
	_watch_crew(dt)
	_poison(dt)
	# The poison may have killed the last one.
	if world.run_time >= ends_at and not world.run_over:
		_depart()


## A player pressed "interact": the countdown starts if they stand in the open zone, and while it runs it is their vote.
func try_leave(p: Player) -> bool:
	if stage == "leaving" and Journey.goes_on(world.stages.info):
		return world.run_time - leaves_at < SAME_WISH or _vote(p)
	if not can_leave(state(), p) or world.run_over or not _set_off({"kind": "player", "id": p.peer_id}):
		return false
	print("[server] evacuation: %s wants to leave, %.0fs left" % [p.player_name, rules.time])
	return true


## The countdown, asked for by `who` (a ref; {"kind": "none"} when it starts by itself). False if a mod refuses.
func _set_off(who: Dictionary) -> bool:
	var ctx := {"world": world, "player": who, "time": rules.time, "cancel": false}
	Hooks.emit("evacuation.leave", ctx)
	if ctx.cancel:
		return false
	rules.time = maxf(float(ctx.time), 1.0)
	_span = float(rules.time)
	leaves_at = world.run_time
	ends_at = world.run_time + float(rules.time)
	stage = "leaving"
	_waits.clear()
	_whole = {}
	_settle = 0.0
	# The next planet is made ready while the zone is held (only when somebody is there to be kept waiting).
	if Journey.goes_on(world.stages.info) and not world.ready_peers.is_empty():
		LevelPrep.expect(Stages.after(world.stages.info))
	_send(world.ready_peers.keys())
	return true


## Whoever holds interact at the boss point long enough takes its place, or lets go of it.
func _watch_holds(dt: float) -> void:
	for id: int in holding.keys():
		var held: Player = world.players.get(id)
		# Death lets go at once (let_go); this is for what a mod does to the body with no death about it.
		if held and (not held.alive or not held.motor.get("holding", false)):
			_hold(held, false)
	if stage not in ["open", "leaving"] or float(rules.hold_radius) <= 0.0 or world.run_over:
		return
	var s := state()
	for p: Player in world.players.values():
		if not p.holds_interact():
			_presses.erase(p.peer_id)
			_spent.erase(p.peer_id)
			continue
		if _spent.has(p.peer_id):
			continue
		# A fallen teammate within reach comes first: the same key brings them back (Revival).
		if not holding.has(p.peer_id) and (not can_hold(s, p) or Revival.nearest(world, p) != null):
			_presses.erase(p.peer_id)
			continue
		var pressed := float(_presses.get(p.peer_id, 0.0)) + dt
		_presses[p.peer_id] = pressed
		if pressed >= HOLD_TIME - 0.001:
			_presses.erase(p.peer_id)
			_spent[p.peer_id] = true
			_hold(p, not holding.has(p.peer_id))


## `p` holds no more, if it did: a death lets go of the place, also one that is undone at once.
func let_go(p: Player) -> void:
	if holding.has(p.peer_id):
		_hold(p, false)


## Whether somebody holds the boss point and nobody at all is alive beside: one who holds with the connection gone.
func _only_held() -> bool:
	return not holding.is_empty() and world.alive_player_count() == 0 and not world.respawns.waiting()


## How many seconds are left of the countdown once there is nobody to wait for.
func _ready_time() -> float:
	return maxf(float(rules.ready_time if holding.is_empty() else rules.hold_ready_time), 0.0)


func _hold(p: Player, takes: bool) -> void:
	if takes:
		holding[p.peer_id] = p.player_name
		p.effects.clear()
		SurfaceWalk.let_go(p.motor)
	else:
		holding.erase(p.peer_id)
	p.motor["holding"] = takes
	# Taken in the last seconds: they are as long as they are for a place held.
	if takes and hurried:
		_cut()
	print("[server] evacuation: %s %s" % [p.player_name, "holds the boss point" if takes else "lets go of it"])
	_send(world.ready_peers.keys())
	Hooks.emit("evacuation.hold", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "holding": takes})


## Nobody holds anything any more: another level, another evacuation.
func release() -> void:
	holding.clear()
	_presses.clear()
	_spent.clear()
	for p: Player in world.players.values():
		p.motor["holding"] = false


## Cuts the countdown short once nobody is left to wait for, and gives the whole of it back to who steps out in time.
func _watch_crew(dt: float) -> void:
	var s := state()
	# Whoever is on the way back to life is somebody to wait for as well.
	var waiting := world.respawns.waiting()
	var all_in := not waiting and (all_in_zone(s, world.players.values()) or _only_held())
	var left := time_left(s, world.run_time)
	if hurried:
		# Nobody left alive is nobody to wait for.
		var away := not all_in and (waiting or world.alive_player_count() > 0)
		_settle = _settle + dt if away else 0.0
		# Who would be left behind by the departure does not have to be out for long.
		if away and (_settle >= SETTLE or left <= SETTLE):
			_wait_again()
		return
	if not all_in:
		_settle = SETTLE if not _whole.is_empty() else 0.0
		return
	_settle = maxf(_settle - dt, 0.0)
	if _settle > 0.0 or left <= _ready_time():
		return
	_whole = {"ends_at": ends_at, "time": rules.time, "poison_time": rules.poison_time}
	hurried = true
	# A fog that does no harm yet does none in these seconds either.
	var harmless := not fog_kills(s, world.run_time)
	_cut()
	if harmless:
		rules.poison_time = 0.0
	print("[server] evacuation: everybody is in the zone, %.0fs left" % rules.time)
	_send(world.ready_peers.keys())


## The last seconds from now on, the fog coming from where it stands.
func _cut() -> void:
	fog_start = fog_radius(state(), world.run_time)
	ends_at = minf(world.run_time + _ready_time(), _whole.ends_at)
	rules.time = ends_at - world.run_time


## Somebody is not there after all: the countdown and the fog are as if it had never been cut.
func _wait_again() -> void:
	hurried = false
	_settle = SETTLE
	ends_at = _whole.ends_at
	rules.time = _whole.time
	rules.poison_time = _whole.poison_time
	fog_start = fog_from
	print("[server] evacuation: somebody is out of the zone, %.0fs left" % time_left(state(), world.run_time))
	_send(world.ready_peers.keys())


func _vote(p: Player) -> bool:
	if world.run_over or not p.alive or not in_zone(state(), p.position) or not _votes.allow(p.peer_id):
		return false
	if not homeward.erase(p.peer_id):
		homeward[p.peer_id] = true
	print("[server] evacuation: %s votes to fly %s" % [p.player_name, "home" if homeward.has(p.peer_id) else "on"])
	if hurried:
		_cut()
	Hooks.emit("evacuation.vote", {"world": world, "player": {"kind": "player", "id": p.peer_id},
		"home": homeward.has(p.peer_id)})
	_send(world.ready_peers.keys())
	return true


## Whether the ship takes them home: more than half of those aboard (`present`) voted for it.
static func goes_home(voters: Array, present: Array) -> bool:
	return present.filter(func(id: int) -> bool: return id in voters).size() * 2 > present.size()


func reset() -> void:
	release()
	_waits.clear()
	saved = []
	_lost = []
	homeward.clear()
	hurried = false
	_whole = {}
	_settle = 0.0
	if stage == "none":
		return
	stage = "none"
	_send(world.ready_peers.keys())


## What the clients know of it; the static functions below take it on both sides.
func state() -> Dictionary:
	return {"stage": stage, "center": center, "radius": float(rules.radius), "opens_at": opens_at, "ends_at": ends_at,
		"leaves_at": leaves_at, "time": float(rules.time), "ready_time": _ready_time(), "hurried": hurried,
		"poison_time": float(rules.poison_time), "rush": float(rules.rush), "fog_from": fog_from, "fog_start": fog_start,
		"burn": float(rules.burn), "saved": saved, "home": homeward.keys(), "at": str(rules.at), "end": str(rules.end),
		"hold_at": hold_at, "hold_radius": float(rules.hold_radius), "holding": holding.keys(),
		"holders": holding.values(), "span": _span,
		"title": str(rules.title)}


## A player is back under a new peer id: still gone with the ship if it had left, still to burn if not.
func came_back(was: int, now: int) -> void:
	if was in _lost:
		_lost[_lost.find(was)] = now
	if was in saved:
		saved[saved.find(was)] = now
		_send(world.ready_peers.keys())
	if holding.has(was):
		holding[now] = holding[was]
		holding.erase(was)
		_send(world.ready_peers.keys())


func send_to(peer: int) -> void:
	_send([peer])


static func can_leave(s: Dictionary, p: Player) -> bool:
	return s.stage == "open" and p.alive and in_zone(s, p.position)


static func in_zone(s: Dictionary, at: Vector3) -> bool:
	return absf(at.y - s.center.y) <= Dials.of("evacuation_height") \
		and Vector2(at.x - s.center.x, at.z - s.center.z).length() <= s.radius


## Whether there is a place to take and `p` stands at it.
static func can_hold(s: Dictionary, p: Player) -> bool:
	if s.stage not in ["open", "leaving"] or float(s.get("hold_radius", 0.0)) <= 0.0 or not p.alive:
		return false
	var at: Vector3 = s.hold_at
	return absf(p.position.y - at.y) <= Dials.of("evacuation_height") \
		and Vector2(p.position.x - at.x, p.position.z - at.z).length() <= float(s.hold_radius)


## Whether there is a living player, and nobody to wait for: every one of them is in the zone or holds the boss point.
static func all_in_zone(s: Dictionary, players: Array) -> bool:
	var living := players.filter(func(p: Player) -> bool: return p.alive)
	var held: Array = s.get("holding", [])
	return not living.is_empty() and living.all(func(p: Player) -> bool:
		return p.peer_id in held or in_zone(s, p.position))


## Seconds until the end of the countdown.
static func time_left(s: Dictionary, run_time: float) -> float:
	return clampf(s.ends_at - run_time, 0.0, s.time)


## The fog is everywhere further than this from the zone's centre, metres; INF while there is none.
static func fog_radius(s: Dictionary, run_time: float) -> float:
	if s.stage != "leaving":
		return INF
	return s.radius + (s.fog_start - s.radius) * pow(time_left(s, run_time) / maxf(s.time, 0.01), s.rush)


## Everything nearer than this to the zone's centre burns, metres; INF once that is the whole sector.
static func fire_radius(s: Dictionary, run_time: float) -> float:
	if s.stage not in ["burning", "over"] or str(s.get("end", "fire")) == "swallowed":
		return 0.0
	var share := fire_share(s, run_time)
	return INF if share >= 1.0 else s.fog_from * share


static func fire_share(s: Dictionary, run_time: float) -> float:
	return clampf((run_time - s.ends_at - LIFT) / maxf(s.burn * SPREAD, 0.01), 0.0, 1.0)


static func in_fog(s: Dictionary, at: Vector3, run_time: float) -> bool:
	return Vector2(at.x - s.center.x, at.z - s.center.z).length() > fog_radius(s, run_time)


static func fog_kills(s: Dictionary, run_time: float) -> bool:
	return s.stage == "leaving" and s.poison_time > 0.0 and time_left(s, run_time) <= s.poison_time


func _poison(dt: float) -> void:
	var s := state()
	if not fog_kills(s, world.run_time):
		return
	for p: Player in world.players.values():
		if not p.alive or holding.has(p.peer_id):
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
		if holding.has(p.peer_id):
			p.effects.clear()
		elif in_zone(s, p.position):
			saved.append(p.peer_id)
			p.effects.clear()
		else:
			_lost.append(p.peer_id)
	stage = "burning"
	print("[server] evacuation: %d left the planet, %d stayed behind, %d hold it" % [saved.size(), _lost.size(),
		holding.size()])
	_send(world.ready_peers.keys())
	var ctx := {"world": world, "saved": saved.duplicate(), "lost": _lost.duplicate(),
		"home": not Journey.goes_on(world.stages.info) or goes_home(homeward.keys(), saved)}
	Hooks.emit("evacuation.end", ctx)
	_home = bool(ctx.home)


## The fire takes everybody it reaches, and without a gun what stayed behind is swallowed at once; when it has gone on
## long enough the run is over.
func _burn() -> void:
	var swallowed := str(rules.end) == "swallowed"
	var radius := fire_radius(state(), world.run_time)
	if swallowed and world.run_time >= ends_at + LIFT:
		radius = INF
	var enemies := world.enemies
	for i in enemies.size:
		if not swallowed and enemies.alive[i] == 1 and _off(enemies.pos[i]) < radius:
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
	var won := not saved.is_empty() or not holding.is_empty()
	if not won or not Journey.goes_on(world.stages.info):
		world.finish_run(won)
	else:
		world.journey.depart(_home)


func _off(at: Vector3) -> float:
	return Vector2(at.x - center.x, at.z - center.z).length()


## On the ground where the party came down.
func _landing() -> Vector3:
	var c := world.level.spawn_rect.get_center()
	return Vector3(c.x, world.level.layout.terrain_at(c.x, c.y) if world.level.layout else 0.0, c.y)


## From the zone's centre to the corner of the playable map furthest from it.
func _farthest_corner() -> float:
	var half := world.level.map_half
	return maxf(Vector2(absf(center.x) + half, absf(center.z) + half).length(), float(rules.radius))


func _send(peers: Array) -> void:
	for rp: int in peers:
		if world._reachable(rp):
			world._s_evacuation.rpc_id(rp, state())
