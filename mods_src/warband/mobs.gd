extends RefCounted
## How one of the warband acts out its squad's plan: the behaviour (EnemyDef.behavior) of every enemy that is no boss.
## One with a head of its own keeps it, and is only held back, sent in and kept out of harm.

const Foe := preload("foe.gd")
const Kind := preload("kind.gd")
const Mind := preload("mind.gd")
const Squad := preload("squad.gd")

## Those of a squad for whom there is no room at the hero yet (Heroes "front") wait their turn this far off, metres.
const ORBIT := 4.5
## Farther out than this from its place an enemy goes by the path, metres; nearer it goes round as it comes closer.
const BY_PATH := 13.0
## Below this share of its health a light one leaves the fight, once, for so many seconds, if the squad has others.
const HURT := 0.3
const HURT_TIME := 3.5
const HURT_SQUAD := 4
## A shooter below this share of its health gets behind somebody broad, so far behind them, metres.
const SHELTERS := 0.5
const SHELTER := 1.4
const FAR_COVER := 18.0
## From so many shooters of a squad on they fire together.
const VOLLEY_FROM := 3
## Attacks in a row that found something in the way before a shooter goes to look for a better place.
const BLIND := 2
## A straight run at a hero who points at the runner becomes a zigzag this wide, radians.
const ZIGZAG := 0.6
## How far to the sides a shooter sways round its place, radians.
const SWAY := 0.2
## Clear of deadly ground round a hero by so many metres.
const CLEAR := 3.0
## A flyer this near the height of a hero who soars can get at them, metres.
const LEVEL := 9.0
## At the edge of a soaring hero's reach they turn round to face them, so far from it at most, metres.
const EDGE := 3.0
## Seconds between two looks at whether an enemy gets anywhere, the least it should have gone, metres, and how long
## it then goes another way.
const LOOK := 0.6
const HEADWAY := 0.3
const DETOUR := 1.2

var mind: Mind


func _init(p_mind: Mind) -> void:
	mind = p_mind


func act(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var kind := mind.kinds[e.etype[i]]
	var memory := turn.memory
	var seat: Dictionary = memory.get("warband", {})
	# After an ally of the heroes, a decoy or a turret, or not in a squad yet: as it always did.
	if seat.is_empty() or turn.target <= 0:
		return _as_ever(turn, kind)
	var squad: Squad = seat.squad
	var foe := squad.foe
	if squad.members.get(i, -1) != e.gen[i] or mind.foes.get(foe.peer) != foe:
		return _as_ever(turn, kind)
	if turn.target != foe.peer:
		turn.target = foe.peer
		turn.target_position = foe.player.position
		turn.distance = _flat(turn.target_position - turn.position).length()

	mind.threats.dodge(i, kind, memory)
	var decided := true
	if _runs(turn, memory):
		pass
	elif foe.soaring and not foe.open:
		_clear_off(turn, kind, seat, squad, foe)
	elif kind.own.is_valid():
		decided = _own_way(turn, kind, seat, squad, foe)
	elif kind.bites():
		decided = _bite(turn, kind, seat, squad, foe)
	else:
		_shoot(turn, kind, seat, squad, foe)
	if decided:
		# The path leads to the hero: no way out for one who has to get away from them.
		var near := INF if foe.soaring and not foe.open else (ORBIT if squad.strikes() else squad.ring() + BY_PATH * 0.5)
		turn.direction = mind.threats.round_zones(turn.position, _unstuck(turn, memory, near))
	return decided


func _as_ever(turn: EnemyTurn, kind: Kind) -> bool:
	if not kind.own.is_valid():
		return false
	var decided: Variant = kind.own.call(turn)
	return decided is bool and decided


## Out from under what is about to land here.
func _runs(turn: EnemyTurn, memory: Dictionary) -> bool:
	var run: Array = memory.get("warband_run", [])
	if run.is_empty():
		return false
	if turn.world.run_time >= float(run[0]):
		memory.erase("warband_run")
		return false
	turn.direction = run[1]
	return true


# --- Out of reach -------------------------------------------------------------

## The hero is too high up to be got at: out of the reach of their weapon, and after them just outside it, so that they
## have to come down to hurt anybody. The shooters fire from there.
func _clear_off(turn: EnemyTurn, kind: Kind, seat: Dictionary, squad: Squad, foe: Foe) -> void:
	var e := turn.world.enemies
	var i := turn.enemy
	if kind.own.is_valid() and kind.def.fly_height > 0.0 and absf(foe.at.y - turn.position.y) < LEVEL:
		_as_ever(turn, kind)
		return  # up there with them: it goes about it its own way
	var keep := float(foe.profile.keep) if kind.role == Kind.Role.SHOOT else float(foe.profile.ring)
	var edge := maxf(foe.refuge(e.center_of(i).y), keep)
	var far := turn.distance
	if kind.own.is_valid() and far > edge - EDGE:
		_as_ever(turn, kind)
	if kind.role == Kind.Role.SHOOT and far <= edge + EDGE:
		# Nothing slows a straight shot down on its way: it reaches as far as the shooter dares to come.
		turn.distance = minf(turn.distance, turn.reach)
		_fire(turn, kind, squad, foe)
	turn.facing = turn.to_target() if absf(far - edge) < EDGE else Vector3.ZERO
	turn.direction = _round(turn, foe, float(seat.angle), edge)


# --- With a head of its own ---------------------------------------------------

func _own_way(turn: EnemyTurn, kind: Kind, seat: Dictionary, squad: Squad, foe: Foe) -> bool:
	if not _as_ever(turn, kind):
		return false
	var ring := squad.ring()
	if squad.phase == Squad.Phase.REGROUP:
		if turn.distance < ring + CLEAR:
			turn.direction = -turn.to_target()
	elif squad.phase == Squad.Phase.GATHER and turn.distance < ring and turn.distance > Squad.ENGAGED \
			and turn.direction.dot(turn.to_target()) > 0.3:
		# The shields stand before the others, not among them.
		turn.direction = _round(turn, foe, seat.angle, ring - (2.0 if kind.role == Kind.Role.FRONT else 0.0))
	return true


# --- Hand to hand ---------------------------------------------------------------

func _bite(turn: EnemyTurn, kind: Kind, seat: Dictionary, squad: Squad, foe: Foe) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	var now := turn.world.run_time
	if foe.aloft or (foe.weightless and foe.height > Foe.OFF):
		return _below(turn, kind, seat, foe)
	turn.attack()
	turn.facing = turn.to_target()
	var ring := squad.ring()
	if kind.nimble > 0.0 and not memory.has("warband_fled") and e.hp[i] < e.max_hp[i] * HURT and squad.size() >= HURT_SQUAD \
			and not foe.open:
		memory.warband_fled = now + HURT_TIME
	if float(memory.get("warband_fled", 0.0)) > now or squad.phase == Squad.Phase.REGROUP:
		if _hide(turn, squad.mender, foe):
			return true
		turn.direction = _round(turn, foe, seat.angle, ring + CLEAR)
		if turn.distance < ring:
			turn.facing = Vector3.ZERO
		return true
	if squad.phase == Squad.Phase.GATHER:
		if not foe.open and _hide(turn, int(seat.cover), foe):
			return true
		turn.direction = _round(turn, foe, seat.angle, ring + float(seat.out))
		if foe.firing and foe.aims_at(e.center_of(i)):
			turn.direction = (turn.direction + _across(turn) * _side(turn) * 2.0 * float(foe.profile.jink)).normalized()
		return true
	_strike(turn, kind, seat, foe)
	return true


func _strike(turn: EnemyTurn, kind: Kind, seat: Dictionary, foe: Foe) -> void:
	var e := turn.world.enemies
	var i := turn.enemy
	var near := turn.distance
	if int(seat.rank) >= int(foe.profile.front) and not foe.open and near < ORBIT + CLEAR:
		turn.direction = _round(turn, foe, seat.angle, ORBIT)
		return
	if near <= turn.reach and kind.nimble > 0.0 and e.attack_cd[i] > 0.3 and e.strike_wait[i] < 0.0:
		# Between two bites it does not stand in front of the hero: it goes round to their back.
		turn.direction = _round(turn, foe, foe_back(foe), turn.reach * 0.75)
		return
	var way := turn.way()
	var to := turn.to_target()
	if way.dot(to) < 0.9:
		turn.direction = way  # something is in between
		turn.facing = Vector3.ZERO
		return
	# To where the hero will be, from the side it was given.
	var speed := maxf(e.speed[i] * turn.pace, 0.5)
	var goal := foe.ahead(minf(near / speed, 1.0))
	if near > ORBIT:
		goal += _dir(seat.angle) * minf(near * 0.3, 3.5)
	var go := _flat(goal - turn.position)
	go = go.normalized() if go.length() > 0.4 else to
	if near > ORBIT and foe.firing and foe.aims_at(e.center_of(i)):
		go = go.rotated(Vector3.UP, ZIGZAG * float(foe.profile.jink) * _side(turn))
	if near > turn.reach * 0.7:
		turn.direction = go


## The hero is out of reach overhead. Whoever climbs goes after them unless that is death; the rest keep out from under
## them and leave it to those who shoot.
func _below(turn: EnemyTurn, kind: Kind, seat: Dictionary, foe: Foe) -> bool:
	if kind.def.climbs and (foe.nova <= 0.0 or foe.open):
		return false
	turn.facing = turn.to_target()
	turn.direction = _round(turn, foe, seat.angle, maxf(float(foe.profile.ring), foe.nova + CLEAR))
	return true


# --- From afar --------------------------------------------------------------------

func _shoot(turn: EnemyTurn, kind: Kind, seat: Dictionary, squad: Squad, foe: Foe) -> void:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	turn.facing = turn.to_target()
	var keep := clampf(float(foe.profile.keep), kind.def.preferred_range * 0.8, kind.def.attack_range * 0.88)
	if squad.phase == Squad.Phase.REGROUP:
		keep = minf(keep + CLEAR, kind.def.attack_range * 0.95)
	_fire(turn, kind, squad, foe)
	if int(memory.get("warband_blind", 0)) >= BLIND:
		turn.direction = turn.way()
		if turn.distance < keep * 0.5:
			memory.warband_blind = 0
		return
	if e.hp[i] < e.max_hp[i] * SHELTERS and not squad.covers.is_empty() and _hide(turn, squad.covers[i % squad.covers.size()], foe):
		return
	var sway := sin(turn.world.run_time * 0.9 + i * 1.7) * SWAY
	turn.direction = _round(turn, foe, float(seat.angle) + sway, keep)
	if kind.nimble > 0.0 and foe.firing and foe.aims_at(e.center_of(i)):
		turn.direction = (turn.direction * 0.4 + _across(turn) * _side(turn) * float(foe.profile.jink)).limit_length(1.0)


## Fires if it is ready, the hero in range and it is its turn.
func _fire(turn: EnemyTurn, kind: Kind, squad: Squad, foe: Foe) -> void:
	var e := turn.world.enemies
	var i := turn.enemy
	var together := kind.in_volleys and squad.shooting >= VOLLEY_FROM
	if turn.distance > turn.reach or e.attack_cd[i] > 0.0 or e.strike_wait[i] >= 0.0 or (together and not mind.volley(foe)):
		return
	if turn.attack():
		turn.memory.warband_blind = 0
		if together:
			mind.fired(foe)
	else:
		turn.memory.warband_blind = int(turn.memory.get("warband_blind", 0)) + 1


## Gets behind `cover`, seen from the hero, a little to one side or the other. False if there is nobody to hide behind
## within reach.
func _hide(turn: EnemyTurn, cover: int, foe: Foe) -> bool:
	var e := turn.world.enemies
	if cover < 0 or cover == turn.enemy or e.alive[cover] == 0:
		return false
	var back := _flat(e.pos[cover] - foe.at).normalized()
	var beside := Vector3(-back.z, 0.0, back.x) * (turn.enemy % 3 - 1) * 0.9
	var to := _flat(e.pos[cover] + back * (e.radius_of(cover) + SHELTER) + beside - turn.position)
	if to.length() > FAR_COVER:
		return false
	turn.direction = to.limit_length(1.0) if to.length() > 0.5 else Vector3.ZERO
	return true


# --- Ways ---------------------------------------------------------------------------

## The way to a place of a ring round the hero, along the ring.
func _round(turn: EnemyTurn, foe: Foe, angle: float, radius: float) -> Vector3:
	var out := _flat(turn.position - foe.at)
	var far := out.length()
	if far > radius + BY_PATH:
		return turn.way()
	if far < 0.1:
		return _dir(angle)
	out /= far
	var off := angle_difference(atan2(out.x, out.z), angle)
	var along := Vector3(out.z, 0.0, -out.x)
	return (along * clampf(off * radius / 2.5, -1.0, 1.0) + out * clampf((radius - far) / 2.0, -1.0, 1.0)).limit_length(1.0)


## Whoever wants to go and gets nowhere goes by the path for a while, or aside if the hero is nearer than `near`.
func _unstuck(turn: EnemyTurn, memory: Dictionary, near: float) -> Vector3:
	var wanted := turn.direction
	var now := turn.world.run_time
	if wanted.length_squared() < 0.25:
		memory.erase("warband_was")
		return wanted
	if float(memory.get("warband_detour", 0.0)) > now:
		return turn.way() if turn.distance > near else wanted.rotated(Vector3.UP, PI * 0.5 * _side(turn))
	if not memory.has("warband_was"):
		memory.warband_was = [now + LOOK, turn.position]
	elif now >= float(memory.warband_was[0]):
		if turn.position.distance_to(memory.warband_was[1]) < HEADWAY * turn.pace and turn.distance > turn.reach:
			memory.warband_detour = now + DETOUR
		memory.warband_was = [now + LOOK, turn.position]
	return wanted


## Which way it jinks now, -1 or 1: never for long the same.
func _side(turn: EnemyTurn) -> float:
	var memory := turn.memory
	if turn.world.run_time >= float(memory.get("warband_flip", 0.0)):
		memory.warband_side = -float(memory.get("warband_side", 1.0 if turn.enemy % 2 == 0 else -1.0))
		memory.warband_flip = turn.world.run_time + turn.world.rng.randf_range(0.35, 0.8)
	return memory.warband_side


func _across(turn: EnemyTurn) -> Vector3:
	var to := turn.to_target()
	return Vector3(-to.z, 0.0, to.x)


static func foe_back(foe: Foe) -> float:
	var back := -foe.gaze()
	return atan2(back.x, back.z)


static func _dir(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
