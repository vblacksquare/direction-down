extends RefCounted
## A handful of enemies after one hero, with one plan. It gathers out of the hero's reach, each at its own place of a
## ring; strikes when the ring is closed or the hero has nothing to answer with; falls back when it has lost too many,
## and gathers again.

const Foe := preload("foe.gd")
const Kind := preload("kind.gd")

enum Phase { GATHER, STRIKE, REGROUP }

## The most in one squad.
const MOST := 12
## So many squads strike one hero at the same time, one more while the hero is open; the others wait behind them, each
## row this much farther out, metres, down to the last row.
const WAVE := 2
const ROW := 3.0
const LAST_ROW := 3
## This share of the melee at the ring is enough; how long it waits for them at most is the hero's ("patience").
const CLOSED := 0.85
const LEAST_WAIT := 0.8
## So near the ring counts as at it, metres, and so near one's own place on it as there, radians.
const AT_RING := 4.0
const IN_PLACE := 0.45
## A hero this near is in the fight already, metres; one weaker than WEAK of their health is finished off.
const ENGAGED := 6.0
const WEAK := 0.35
## What is left of those who struck when it falls back, for how many seconds, and how long before it may do so again.
const BEATEN := 0.45
const REGROUP_TIME := 3.0
const REGROUP_REST := 16.0
## So many of the light hide behind one of the broad ("screen").
const SHADOW := 4
## Whoever carries this item mends those round it.
const MENDS := "mend_gland"
## From so many of the melee on, a strike is called out.
const CALLED := 4

var world: World
var foe: Foe
var phase := Phase.GATHER
## Seconds in the phase; while it gathers, only those since the first of it came to the ring.
var clock := 0.0
## Slot -> its generation.
var members: Dictionary = {}
var centre := Vector3.ZERO
## Those of its own broad enough to hide behind, slots: by its body, so an elite of a light kind may be one.
var covers: Array[int] = []
## One of its own who mends those near it (an elite), a slot, or -1.
var mender := -1
## Its part of the way round the hero: the middle of it, and how wide it is, radians. The mind shares it out.
var front := 0.0
var arc := TAU
## Whether `front` was ever set: then it changes only with the number of squads, or while a lone one is still on its way.
var placed := false
## 0 for those who strike next, 1 and more for those behind them.
var row := 0
## How many of it keep off and fire.
var shooting := 0
## Set as a strike begins, for the mind to have it heard.
var called := false

var _kinds: Array
var _began := 0
var _beaten_at := -INF


func _init(p_world: World, kinds: Array, p_foe: Foe) -> void:
	world = p_world
	_kinds = kinds
	foe = p_foe


func size() -> int:
	return members.size()


func enlist(i: int) -> void:
	members[i] = world.enemies.gen[i]


## Drops those who are gone, or not to be had: over to the players, or back at their post.
func muster() -> void:
	var e := world.enemies
	for i: int in members.keys():
		if e.gen[i] != members[i] or not is_free(e, i):
			members.erase(i)


## Whether a squad may have enemy i: alive and awake, on nobody's side, and not kept out of its kind's swarms
## (EnemyTactics.on), as a mod does with one it leads itself.
static func is_free(e: EnemyWorld, i: int) -> bool:
	return e.alive[i] == 1 and not e.posts.has(i) and e.side_of(i) == "" and e.tactics.on[i] == 1


## Where it stands as a whole.
func gauge() -> void:
	if members.is_empty():
		return
	centre = Vector3.ZERO
	for i: int in members:
		centre += world.enemies.pos[i]
	centre /= members.size()


## Metres from the hero at which it gathers.
func ring() -> float:
	return float(foe.profile.ring) + ROW * mini(row, LAST_ROW)


## Thinks the plan over, `dt` seconds after the last time. `striking`: so many other squads are at the same hero.
func plan(dt: float, striking: int) -> void:
	var e := world.enemies
	var melee: Array[int] = []
	var shooters: Array[int] = []
	var own: Array[int] = []
	covers.clear()
	mender = -1
	for i: int in members:
		var kind: Kind = _kinds[e.etype[i]]
		if kind.bites():
			melee.append(i)
		elif kind.role == Kind.Role.SHOOT:
			shooters.append(i)
		elif kind.closes():
			own.append(i)
		if (kind.nimble <= 0.0 or e.radius_of(i) >= Kind.HEAVY_RADIUS) and kind.role != Kind.Role.OWN:
			covers.append(i)
		if (e.items[i] as Dictionary).has(MENDS):
			mender = i
	shooting = shooters.size()
	if members.is_empty():
		return
	# Those with a head of their own have the squad wait and strike as the others do: there may be nobody else in it.
	var close := melee + own
	if phase != Phase.GATHER or _nearest(close) < ring() + AT_RING:
		clock += dt
	_decide(close, striking)
	_place(melee, shooters, own)


func strikes() -> bool:
	return phase == Phase.STRIKE


func _decide(melee: Array[int], striking: int) -> void:
	match phase:
		Phase.GATHER:
			if _may_strike(melee, striking):
				_enter(Phase.STRIKE)
				_began = members.size()
				called = melee.size() >= CALLED
		Phase.STRIKE:
			if members.size() >= 3 and members.size() <= _began * BEATEN and clock > 2.0 and not foe.open and foe.health > WEAK \
					and world.run_time - _beaten_at > REGROUP_REST:
				_beaten_at = world.run_time
				_enter(Phase.REGROUP)
			elif clock > 6.0 and _nearest(melee) > ring() + AT_RING:
				_enter(Phase.GATHER)  # the hero got away
		Phase.REGROUP:
			if clock > REGROUP_TIME:
				_enter(Phase.GATHER)


func _enter(next: Phase) -> void:
	phase = next
	clock = 0.0


func _may_strike(melee: Array[int], striking: int) -> bool:
	if melee.is_empty():
		return false
	var near := _nearest(melee)
	if near < ENGAGED:
		return true
	var weak := foe.open or foe.kneeling or foe.health < WEAK
	if near > ring() + 10.0 or striking >= WAVE + (1 if weak else 0):
		return false
	if weak:
		return true
	if clock < LEAST_WAIT:
		return false
	if clock > float(foe.profile.patience):
		return true
	var there := 0
	for i in melee:
		var seat: Dictionary = world.enemies.memories[i].get("warband", {})
		if not seat.is_empty() and _flat(world.enemies.pos[i] - foe.at) < ring() + AT_RING \
				and absf(angle_difference(bearing(world.enemies.pos[i]), seat.angle)) < IN_PLACE:
			there += 1
	return there >= ceili(melee.size() * CLOSED)


func _nearest(slots: Array[int]) -> float:
	var near := INF
	for i in slots:
		near = minf(near, _flat(world.enemies.pos[i] - foe.at))
	return near


## Gives everybody a place round the hero, in the memory of each: "warband", {"squad", "angle" (the way from the hero,
## radians, 0 along +z), "out" (metres farther out than the ring), "rank", "lead" (Lessons.LEADS), "cover" (a slot to
## keep behind until the hero is open, or -1)}.
func _place(melee: Array[int], shooters: Array[int], own: Array[int]) -> void:
	var e := world.enemies
	var straight: Array[int] = []
	var round_it: Array[int] = []
	for i in melee:
		if (_kinds[e.etype[i]] as Kind).role == Kind.Role.BITE:
			round_it.append(i)
		else:
			straight.append(i)
	# Nobody crosses another's way: they take the places in the order they already stand in round the hero.
	var turn := func(i: int) -> float: return wrapf(bearing(e.pos[i]) - front, -PI, PI)
	if arc >= TAU:
		turn = func(i: int) -> float: return wrapf(bearing(e.pos[i]) - front, 0.0, TAU)
	round_it.sort_custom(func(a: int, b: int) -> bool: return turn.call(a) < turn.call(b))
	var back := bearing(foe.at - foe.gaze())
	var pull := float(foe.profile.behind) * 0.35
	# The broad ones have the front; without them the first of the light does, two take the hero between them.
	var gap := 0.6 if not straight.is_empty() else 0.0
	var first := 0.5 if not straight.is_empty() or arc < TAU else 0.0
	# Too narrow for all of them side by side: every other one a pace behind.
	var room := float(foe.profile.room)
	var stagger := room if arc * ring() / maxi(round_it.size(), 1) < room else 0.0
	for k in round_it.size():
		var share := (k + first) / round_it.size()
		var angle := front + (lerpf(gap, TAU - gap, share) if arc >= TAU else lerpf(-arc * 0.5, arc * 0.5, share))
		_seat(round_it[k], lerp_angle(angle, back, pull), stagger * (k % 2))
	if foe.profile.screen and not straight.is_empty():
		for k in mini(round_it.size(), straight.size() * SHADOW):
			(e.memories[round_it[k]].warband as Dictionary).cover = straight[k % straight.size()]
	for k in straight.size():
		_seat(straight[k], front + _alternate(k) * 0.38, 0.0)
	shooters.sort_custom(func(a: int, b: int) -> bool:
		return wrapf(bearing(e.pos[a]) - front, -PI, PI) < wrapf(bearing(e.pos[b]) - front, -PI, PI))
	# The shooters of several squads share the hero's fan as the squads share the ring.
	var fan := minf(float(foe.profile.fan), maxf(arc * 0.5, 0.6))
	var step := minf(maxf(room / maxf(float(foe.profile.keep), 1.0), fan / maxi(shooters.size(), 1)),
		2.0 * fan / maxi(shooters.size(), 1))
	for k in shooters.size():
		_seat(shooters[k], front + (k - (shooters.size() - 1) * 0.5) * step, 0.0, foe.lessons.lead(k))
	for i: int in members:
		if not melee.has(i) and not shooters.has(i) and not own.has(i):
			_seat(i, front, 0.0)
	for k in own.size():
		_seat(own[k], front + _alternate(k + straight.size()) * 0.38, 0.0)
	# Who is nearest goes in first, the rest wait for room.
	var by_distance := melee.duplicate()
	by_distance.sort_custom(func(a: int, b: int) -> bool:
		return e.pos[a].distance_squared_to(foe.at) < e.pos[b].distance_squared_to(foe.at))
	for k in by_distance.size():
		(e.memories[by_distance[k]].warband as Dictionary).rank = k


func _seat(i: int, angle: float, out: float, lead: int = 0) -> void:
	world.enemies.memories[i].warband = {"squad": self, "angle": angle, "out": out, "rank": 0, "lead": lead, "cover": -1}


## The way from the hero to a place, radians.
func bearing(p: Vector3) -> float:
	return atan2(p.x - foe.at.x, p.z - foe.at.z)


## 0, 1, -1, 2, -2...
static func _alternate(k: int) -> float:
	@warning_ignore("integer_division")
	return float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
