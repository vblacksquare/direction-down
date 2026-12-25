extends RefCounted
## What the whole warband shares in one world: what it sees of the heroes, what flies at it, and its squads.

const Foe := preload("foe.gd")
const Kind := preload("kind.gd")
const Lessons := preload("lessons.gd")
const Squad := preload("squad.gd")
const Threats := preload("threats.gd")

## A squad's part of the ring overlaps its neighbours' by this much; the part all of them share when a boss has the rest.
const OVERLAP := 1.25
const HALF := PI * 1.1
## Seconds between two looks at the plans.
const PLAN_EVERY := 0.25
## A squad takes in newcomers this near its middle once it has struck, metres.
const NEAR_SQUAD := 22.0
## A squad this small joins another after the same hero.
const REMNANT := 3
## A hero in need draws the warband as if this much nearer.
const WEAK_DRAWS := 0.6
const KNEELING_DRAWS := 0.65
## Another hero has to be this much better a prey before a squad turns to them.
const FAITHFUL := 0.7
## A boss this near the hero fights beside the squad, metres.
const BESIDE := 40.0
## Shooters fire by threes, all three within a short moment, one volley at a hero at a time (Heroes "volley"): a storm to
## get out of the way of, not a wall. Who has no turn yet moves on and waits for the next.
const VOLLEY := 3
const VOLLEY_LASTS := 0.3
## Seconds between two calls to strike, the sound they are heard by, and how far its ring runs, metres.
const CALL_REST := 6.0
const CALL := "army_rally"
const CALL_RING := 7.0

var world: World
## By the type of an enemy.
var kinds: Array[Kind] = []
## Peer id -> Foe, for every living hero that is not hidden.
var foes: Dictionary = {}
## Peer id -> Lessons: what was learnt of every player in this run.
var lessons: Dictionary = {}
var threats: Threats
var squads: Array[Squad] = []

var _plan_in := 0.0
var _called_at := -INF
## Peer id -> [when the last volley at them began, how many have fired in it].
var _volleys: Dictionary = {}


func _init(p_world: World, p_kinds: Array[Kind]) -> void:
	world = p_world
	kinds = p_kinds
	threats = Threats.new(world)


## Another level: nobody of the old one is left.
func forget() -> void:
	squads.clear()
	foes.clear()
	threats.clear()
	_plan_in = 0.0


func step(dt: float) -> void:
	_look(dt)
	threats.step()
	_plan_in -= dt
	if _plan_in <= 0.0:
		_plan_in += PLAN_EVERY
		_plan()


## Whether one of those who fire together may fire at a hero now.
func volley(foe: Foe) -> bool:
	var last: Array = _volleys.get(foe.peer, [])
	if last.is_empty() or world.run_time >= float(last[0]) + float(foe.profile.volley):
		return true
	return int(last[1]) < VOLLEY and world.run_time < float(last[0]) + VOLLEY_LASTS


## One of them has fired.
func fired(foe: Foe) -> void:
	var last: Array = _volleys.get(foe.peer, [])
	if last.is_empty() or world.run_time >= float(last[0]) + float(foe.profile.volley):
		_volleys[foe.peer] = [world.run_time, 1]
	else:
		last[1] += 1


## The hero nearest to a place, or null.
func nearest_foe(p: Vector3) -> Foe:
	var best: Foe = null
	for foe: Foe in foes.values():
		if best == null or foe.at.distance_squared_to(p) < best.at.distance_squared_to(p):
			best = foe
	return best


## The hero that is the best prey for whoever stands at `p`, or null.
func prey(p: Vector3) -> Foe:
	var best: Foe = null
	var least := INF
	for foe: Foe in foes.values():
		var cost := worth(foe, p)
		if cost < least:
			least = cost
			best = foe
	return best


## The less, the better: metres away, fewer for a hero who is weak or busy.
func worth(foe: Foe, p: Vector3) -> float:
	return Vector2(foe.at.x - p.x, foe.at.z - p.z).length() * (WEAK_DRAWS if foe.health < Squad.WEAK else 1.0) \
		* (KNEELING_DRAWS if foe.kneeling else 1.0)


## What is known of a player; with another hero it begins anew.
func lessons_of(p: Player) -> Lessons:
	var known: Lessons = lessons.get(p.peer_id)
	if known == null or known.character != p.character:
		known = Lessons.new(p)
		lessons[p.peer_id] = known
	return known


## One of the warband has fallen to a player.
func fell(peer: int, slot: int, at: Vector3) -> void:
	var foe: Foe = foes.get(peer)
	if foe == null:
		return
	var seat: Dictionary = world.enemies.memories[slot].get("warband", {})
	var waiting: bool = not seat.is_empty() and seat.squad.phase == Squad.Phase.GATHER
	foe.lessons.fell(at, world.run_time, waiting, (at - foe.at).dot(foe.gaze()) > 0.0)


func _look(dt: float) -> void:
	for peer: int in foes.keys():
		var p: Player = world.players.get(peer)
		if p == null or p != foes[peer].player or not p.alive or world.enemies.sides.is_hidden(peer):
			foes.erase(peer)
	for p: Player in world.players.values():
		if not p.alive or world.enemies.sides.is_hidden(p.peer_id):
			continue
		if not foes.has(p.peer_id):
			foes[p.peer_id] = Foe.new(p, lessons_of(p))
		elif foes[p.peer_id].lessons.character != p.character:
			foes[p.peer_id].lessons = lessons_of(p)
		(foes[p.peer_id] as Foe).look(dt)


func _plan() -> void:
	for squad in squads:
		squad.muster()
	_enlist()
	_merge()
	squads = squads.filter(func(s: Squad) -> bool: return s.size() > 0)
	if foes.is_empty():
		return
	for squad in squads:
		squad.gauge()
		if foes.get(squad.foe.peer) != squad.foe:
			_turn_to(squad, prey(squad.centre))
		elif squad.phase == Squad.Phase.GATHER and foes.size() > 1:
			var better := prey(squad.centre)
			if worth(better, squad.centre) < worth(squad.foe, squad.centre) * FAITHFUL:
				_turn_to(squad, better)
	_share_out()
	for squad in squads:
		var striking := squads.filter(func(s: Squad) -> bool: return s != squad and s.foe == squad.foe and s.strikes()).size()
		squad.plan(PLAN_EVERY, striking)
		if squad.called:
			squad.called = false
			_call(squad.centre)


func _turn_to(squad: Squad, foe: Foe) -> void:
	squad.foe = foe
	squad.placed = false


## Gives every squad its part of the way round its hero, near where it stands already, and its row. A boss at the hero
## has one side to itself.
func _share_out() -> void:
	var boss: Variant = _boss_at()
	for foe: Foe in foes.values():
		var mine := squads.filter(func(s: Squad) -> bool: return s.foe == foe)
		if mine.is_empty():
			continue
		var whole := TAU
		var middle := 0.0
		if boss != null and (boss as Vector3).distance_to(foe.at) < BESIDE:
			whole = HALF
			middle = mine[0].bearing(boss) + PI
		var each := whole / mine.size()
		# They keep their sides while their number stays: where one stands already, else where it comes from.
		var side := func(s: Squad) -> float:
			var stays := s.placed and (mine.size() > 1 or s.clock > 0.0 or s.phase != Squad.Phase.GATHER)
			return wrapf((s.front if stays else s.bearing(s.centre)) - middle, -PI, PI)
		mine.sort_custom(func(a: Squad, b: Squad) -> bool: return side.call(a) < side.call(b))
		if whole >= TAU:
			# Turned so that all of them together have the least to go; from one side all alike, that side is the middle.
			var off := Vector2.ZERO
			var from := Vector2.ZERO
			for k in mine.size():
				var angle: float = side.call(mine[k])
				off += Vector2.from_angle(angle - each * (k - (mine.size() - 1) * 0.5))
				from += Vector2.from_angle(angle)
			middle = off.angle() if off.length() > 0.2 * mine.size() else from.angle()
		for k in mine.size():
			mine[k].arc = whole if mine.size() == 1 else each * OVERLAP
			mine[k].front = middle + each * (k - (mine.size() - 1) * 0.5)
			mine[k].placed = true
		mine.sort_custom(func(a: Squad, b: Squad) -> bool:
			return a.centre.distance_squared_to(foe.at) < b.centre.distance_squared_to(foe.at))
		var waiting := 0
		for squad: Squad in mine:
			@warning_ignore("integer_division")
			squad.row = 0 if squad.strikes() else waiting / Squad.WAVE
			waiting += 0 if squad.strikes() else 1


## Everybody who can fight and belongs to no squad gets into one.
func _enlist() -> void:
	if foes.is_empty():
		return
	var e := world.enemies
	var taken := {}
	for squad in squads:
		for i: int in squad.members:
			taken[i] = true
	for i in e.size:
		if e.alive[i] == 0 or taken.has(i) or e.appearing[i] > 0.0 or e.posts.has(i) or e.side_of(i) != "":
			continue
		var kind := kinds[e.etype[i]]
		if kind.role == Kind.Role.STILL or kind.role == Kind.Role.BOSS:
			continue
		var foe := prey(e.pos[i])
		var into: Squad = null
		for squad in squads:
			if squad.foe == foe and squad.size() < Squad.MOST \
					and (squad.phase == Squad.Phase.GATHER or squad.centre.distance_to(e.pos[i]) < NEAR_SQUAD):
				into = squad
				break
		if into == null:
			into = Squad.new(world, kinds, foe)
			into.centre = e.pos[i]
			squads.append(into)
		into.enlist(i)


## Remnants join others after the same hero rather than die one by one.
func _merge() -> void:
	for squad in squads:
		if squad.size() == 0 or squad.size() > REMNANT:
			continue
		for other in squads:
			if other != squad and other.foe == squad.foe and other.size() > 0 and other.size() + squad.size() <= Squad.MOST:
				for i: int in squad.members:
					other.enlist(i)
				squad.members.clear()
				break


## Where the boss that is fighting now stands, or null.
func _boss_at() -> Variant:
	var fight := world.boss_fight
	if fight == null or fight.stage != "fight" or world.enemies.alive[fight.slot] == 0:
		return null
	return world.enemies.pos[fight.slot]


## The heroes hear that they are about to be struck, and see from where.
func _call(at: Vector3) -> void:
	if world.run_time - _called_at < CALL_REST:
		return
	_called_at = world.run_time
	if Content.sounds.has(CALL):
		world.push_event(["bosssfx", CALL, at])
	world.push_event(["vfx", "shockwave", at, {"radius": CALL_RING, "color": Color(1.0, 0.45, 0.2), "duration": 0.7}])
