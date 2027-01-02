class_name SwarmMind
extends RefCounted
## Server: enemies of a swarming kind (EnemyDef.flock) that are near each other and after the same player are one swarm
## with one mind: one aim, one look for what is in the way and one decision, taken a few times a second. A member steers
## by it and by the three rules of a flock round it: it keeps apart (EnemyWorld's bodies), keeps to its half of the swarm
## and goes the way that half goes, each weaving a little on its own. A swarm that opens into two halves as it comes
## closes on its player from two sides.
##
## A decision (DECISIONS): "come" (opening out to both sides), "surge" (all in), "circle" (a lull of the swarm's waves,
## EnemyTactics), "scatter" (it has lost many at once) and "gather" (it draws back together before it comes again).
## In a horde (EnemyTactics.horde) there is only "rush": straight at the player, as a flock, with no tactics.
##
## A member costs less than a single enemy: it makes no decisions of its own, looks for what is in its way a third as
## often while nobody of its swarm has found anything, and beyond arm's reach of its player takes the cheap step of a
## horde (EnemyThinker.creep), further off every other step. Under load (LoadControl) the mind takes more: any plain
## melee kind, smaller groups, wider apart, and members think less often still.
##
## Not for bosses, elites, enemies with a behaviour (the natives' army), guards of camps, those of another side, or what
## has tactics "none". Nothing of it is sent: clients see where enemies are.
##
## Hook: "enemy.flock".

## Enemy steps between two looks at who is in which swarm, and between two decisions of one swarm.
const REGROUP_EVERY := 30
const DECIDE_EVERY := 9
## The most members of one mind; a bigger crowd is several swarms.
const MOST := 40
const DECISIONS: Array[String] = ["rush", "come", "surge", "circle", "scatter", "gather"]
const RUSH := 0
const COME := 1
const SURGE := 2
const CIRCLE := 3
const SCATTER := 4
const GATHER := 5
## Fields of EnemyDef.flock.
const FIELDS: Array[String] = ["cohesion", "align", "wander", "wings"]
## How the mind coarsens with the load, by LoadControl's level of it: within "front" metres of its player a member takes
## the full step every step, beyond "tail" metres only every "every"-th; a member thinks of its way every "think" steps;
## groups of "fewer" less than "enemy_flock_from"
## are a swarm, "link" times as far apart; "all": plain melee kinds that are not swarming ones join too.
const COARSE: Array[Dictionary] = [
	{"front": 4.0, "tail": 9.0, "every": 2, "think": 6, "fewer": 0, "link": 1.0, "all": false},
	{"front": 3.5, "tail": 7.0, "every": 2, "think": 9, "fewer": 2, "link": 1.3, "all": true},
	{"front": 3.0, "tail": 5.0, "every": 3, "think": 12, "fewer": 2, "link": 1.5, "all": true},
]
## Half the swarm opens this far (radians) off the straight line while it is WING_FULL metres or more from its player,
## and closes in again nearer, not at all within WING_NONE.
const WING := 1.0
const WING_NONE := 2.5
const WING_FULL := 8.0
## In a surge, this share of that.
const SURGE_WING := 0.3
## A member changes halves only once it is this far (m) on the other side of the swarm's line to its player.
const SIDE_HOLD := 2.5
## Nearer its player than this, a member goes its own way: no flock, it goes for them.
const CLOSE := 3.5
## Cohesion, alignment and weaving at full.
const COHESION := 0.45
const ALIGN := 0.3
const WANDER := 0.35
## A half of a swarm is this wide (m) round its middle before it pulls its members in, and per square root of its number.
const ROOM := 1.5
const ROOM_EACH := 0.35
## How far ahead of its way a member feels for a wall while its swarm has one in the way, metres.
const FEEL := 2.5
## A player faster than this, metres a second, is on the move.
const RUNNING := 2.0
## In a lull a swarm circles this far beyond a member's reach, metres.
const CIRCLE_OUT := 2.8
## It surges once this share of it is within SURGE_NEAR metres, and goes on till fewer than SURGE_HOLD of it are.
const SURGE_NEAR := 9.0
const SURGE_FROM := 0.45
const SURGE_HOLD := 0.2
## Breaking: losses are counted over LOSS_WINDOW seconds; it flies apart for SCATTER_TIME, draws together GATHER_BACK
## metres from its player for GATHER_TIME, and does not break again for BREAK_PAUSE.
const LOSS_WINDOW := 2.5
const LEAST_LOST := 3
const SCATTER_TIME := 0.6
const GATHER_TIME := 1.2
const BREAK_PAUSE := 9.0
const GATHER_BACK := 8.0
const _ROUND: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(1, 1, 0), Vector3i(1, -1, 0), Vector3i(-1, 1, 0), Vector3i(-1, -1, 0)]


## One swarm.
class Swarm:
	extends RefCounted

	var id := 0
	var peer := 0
	var members := PackedInt32Array()
	var gens := PackedByteArray()
	var decision := SwarmMind.COME
	var until := 0.0
	var horde := false
	var centre := Vector3.ZERO
	## Where its player was at the last decision, and where it draws together.
	var prey := Vector3.ZERO
	## Whether its player was on the move then, and the step it was (-1: never looked).
	var running := false
	var seen := -1
	var rally := Vector3.ZERO
	## Per half (0: one side, 1: the other): its middle and the way it goes.
	var mid := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var way := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	var room := PackedFloat32Array([1.0, 1.0])
	## Somebody of it is going round something.
	var blocked := false
	var spin := 1.0
	## Losses: members lost since `since`, of `peak`; when it may break again.
	var lost := 0
	var peak := 0
	var since := 0.0
	var can_break := 0.0


## Per slot, read by EnemyWorld.step: the swarm it is in (-1: none) and which half of it (-1 or 1).
var of := PackedInt32Array()
var side := PackedFloat32Array()
## Per slot: a member's way as a turn off the line to its player (x towards, y aside), and the step to think of it anew.
var _turn := PackedVector2Array()
var _think := PackedInt32Array()
var _think_every := 6
## id -> Swarm.
var swarms: Dictionary = {}
## Load: an index into COARSE (LoadControl).
var coarse := 0
## Set from COARSE each step: see there.
var front_sq := 0.0
var tail_sq := 0.0
var tail_every := 2

## The swarms as EnemyThinker reads them, by id less `least`: the decision plus 1 (0: there is none), which way round it
## goes, and whether something stands in the way of some of it (Swarm.blocked).
var least := 0
var chosen := PackedByteArray()
var spins := PackedFloat32Array()
var among_rocks := PackedByteArray()

var _world: World
var _enemies: EnemyWorld
## Per enemy type: null, or [cohesion, align, wander, wings]; and whether it is a plain melee kind.
var _kinds: Array = []
var _plain: Array = []
var _next_id := 1
var _wait := 0
var _from := 8.0
var _wings := 1.0
var _losses := 0.34
## Haste of a member's bites while its swarm's wave comes on against a player on the move: less than a single enemy's
## (EnemyTactics.WAVE_HASTE), for a flock keeps up with whoever runs from it and more of its bites land.
var _bite := 1.3


func _init(world: World, enemies: EnemyWorld) -> void:
	_world = world
	_enemies = enemies
	read_kinds()


## Which kinds swarm, and how. Whoever gives a kind a behaviour later, or takes one away, says so by calling this again.
func read_kinds() -> void:
	_kinds.clear()
	_plain.clear()
	for def: EnemyDef in _enemies.defs:
		var own: Variant = def.flock
		var on: bool = (own is bool and own) or (own is Dictionary and not (own as Dictionary).is_empty())
		var d: Dictionary = own if own is Dictionary else {}
		var numbers := [maxf(float(d.get("cohesion", 1.0)), 0.0), maxf(float(d.get("align", 1.0)), 0.0),
			maxf(float(d.get("wander", 1.0)), 0.0), maxf(float(d.get("wings", 1.0)), 0.0)]
		var plain: bool = def.projectile == "" and def.fly_height <= 0.0 and def.boss.is_empty() and not def.behavior.is_valid() \
				and def.speed > 0.0
		_kinds.append(numbers if on and def.boss.is_empty() and not def.behavior.is_valid() else null)
		_plain.append([1.0, 1.0, 1.0, 1.0] if plain else null)


## What is wrong with an enemy's "flock", for the mod's author.
static func problems(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value == null or value is bool:
		return out
	if not value is Dictionary:
		out.append("flock must be true, false or a dictionary")
		return out
	for key: Variant in value:
		if str(key) not in FIELDS:
			out.append("unknown field of flock \"%s\"%s" % [key, ModCheck.hint(str(key), FIELDS)])
	return out


func add_slot() -> void:
	of.append(-1)
	side.append(1.0)
	_turn.append(Vector2.ZERO)
	_think.append(0)


func reset(i: int) -> void:
	of[i] = -1
	side[i] = 1.0 if i & 1 == 0 else -1.0
	_think[i] = 0


## The swarm of enemy i, null for none.
func swarm_of(i: int) -> Swarm:
	return swarms.get(of[i]) if of[i] >= 0 else null


## What the swarm of enemy i has decided, "" if it is in none.
func decision_of(i: int) -> String:
	var s := swarm_of(i)
	return DECISIONS[s.decision] if s != null else ""


## Makes a swarm do this for so many seconds. False if there is no such decision.
func decide(s: Swarm, decision: String, seconds: float) -> bool:
	var k := DECISIONS.find(decision)
	if k < 0:
		return false
	s.decision = k
	s.until = _enemies.clock() + seconds
	_rethink(s)
	return true


## Its members think of their way anew at their next step, not all at the same one.
func _rethink(s: Swarm) -> void:
	for i in s.members:
		_think[i] = mini(_think[i], _enemies._step_count + i % 3)


## Once a step, before the enemies move: who is with whom, and what each swarm does.
func step(targets: Array) -> void:
	_from = Dials.of("enemy_flock_from")
	if _from <= 0.0 or targets.is_empty():
		_disband()
		return
	_wings = Dials.of("enemy_flock_wings")
	_losses = Dials.of("enemy_flock_losses")
	_bite = Dials.of("enemy_flock_bite")
	var level: Dictionary = COARSE[clampi(coarse, 0, COARSE.size() - 1)]
	front_sq = float(level.front) * float(level.front)
	tail_sq = float(level.tail) * float(level.tail)
	tail_every = level.every
	_think_every = level.think
	var now_step := _enemies._step_count
	_wait -= 1
	if _wait <= 0:
		_wait = REGROUP_EVERY
		_regroup(targets, level)
	for id: int in swarms:
		if (id + now_step) % DECIDE_EVERY == 0:
			_decide(swarms[id], targets)


## Writes down what the swarms are doing, for their members to go by in this step.
func tell() -> void:
	least = 0
	var last := -1
	for id: int in swarms:
		least = id if last < 0 else mini(least, id)
		last = maxi(last, id)
	for of: Variant in [chosen, spins, among_rocks]:
		of.resize(last - least + 1 if last >= 0 else 0)
	chosen.fill(0)
	for id: int in swarms:
		var s: Swarm = swarms[id]
		chosen[id - least] = s.decision + 1
		spins[id - least] = s.spin
		among_rocks[id - least] = 1 if s.blocked else 0


func _disband() -> void:
	if swarms.is_empty():
		return
	swarms.clear()
	of.fill(-1)
	_wait = 0


## Who of a swarm has fallen since it was last looked at.
func _tally(s: Swarm) -> void:
	var e := _enemies
	var left := PackedInt32Array()
	var gens := PackedByteArray()
	for k in s.members.size():
		var i := s.members[k]
		if e.alive[i] == 0 or e.gen[i] != s.gens[k]:
			s.lost += 1
		elif of[i] == s.id:
			left.append(i)
			gens.append(s.gens[k])
	s.members = left
	s.gens = gens


func _regroup(targets: Array, level: Dictionary) -> void:
	var e := _enemies
	for id: int in swarms:
		_tally(swarms[id])
	var least := maxi(int(_from) - int(level.fewer), 2)
	var link := Dials.of("enemy_flock_link") * float(level.link)
	var all: bool = level.all
	var picking := e.sides.active
	var was := of.duplicate()
	of.fill(-1)
	# Cell of the world and player -> the slots in it.
	var cells := {}
	for i in e.size:
		if e.alive[i] == 0:
			continue
		var t := e.etype[i]
		if _kinds[t] == null and (not all or _plain[t] == null):
			continue
		if e.elite[i] != 0 or e.sides.owner[i] != 0 or e.sides.side[i] != EnemySides.HOSTILE or e.tactics.on[i] == 0 \
				or e.appearing[i] > 0.0 or e.posts.has(i) or _world.enemy_roles.auras.has(i):
			continue
		var p := e.pos[i]
		var peer := 0
		if picking:
			peer = maxi(e.sides.pick[i], 0)
		else:
			var best := INF
			for target: Array in targets:
				var d2 := p.distance_squared_to(target[1])
				if d2 < best:
					best = d2
					peer = target[0]
		# A horde too big to be simulated in full is the horde's own business.
		if peer <= 0 or (e._coarse and e.tactics.horde.has(peer)):
			continue
		var key := Vector3i(floori(p.x / link), floori(p.z / link), peer)
		var list: Variant = cells.get(key)
		if list == null:
			cells[key] = [i]
		else:
			list.append(i)
	var made := {}
	var seen := {}
	for key: Vector3i in cells:
		if seen.has(key):
			continue
		seen[key] = true
		var queue: Array[Vector3i] = [key]
		var group := PackedInt32Array()
		var head := 0
		while head < queue.size():
			var at := queue[head]
			head += 1
			group.append_array(PackedInt32Array(cells[at]))
			for off in _ROUND:
				var next := at + off
				if cells.has(next) and not seen.has(next):
					seen[next] = true
					queue.append(next)
		if group.size() < least:
			continue
		var parts := ceili(group.size() / float(MOST))
		for part in parts:
			_form(group.slice(group.size() * part / parts, group.size() * (part + 1) / parts), key.z, was, made, targets)
	swarms = made


## One swarm of these: the one most of them were in goes on, with what it was doing.
func _form(group: PackedInt32Array, peer: int, was: PackedInt32Array, made: Dictionary, targets: Array) -> void:
	var e := _enemies
	var votes := {}
	var chosen := -1
	var most := 0
	for i in group:
		var id := was[i] if i < was.size() else -1
		if id < 0 or made.has(id) or not swarms.has(id) or (swarms[id] as Swarm).peer != peer:
			continue
		var n := int(votes.get(id, 0)) + 1
		votes[id] = n
		if n > most:
			most = n
			chosen = id
	var s: Swarm
	var fresh := chosen < 0
	if fresh:
		s = Swarm.new()
		s.id = _next_id
		_next_id += 1
		s.peer = peer
		s.spin = 1.0 if s.id & 1 == 0 else -1.0
		s.since = e.clock()
	else:
		s = swarms[chosen]
	s.members = group
	s.gens = PackedByteArray()
	s.gens.resize(group.size())
	for k in group.size():
		var i := group[k]
		s.gens[k] = e.gen[i]
		of[i] = s.id
	s.peak = maxi(s.peak, group.size())
	made[s.id] = s
	if fresh:
		_decide(s, targets)


## One look and one decision for the whole swarm.
func _decide(s: Swarm, targets: Array) -> void:
	var e := _enemies
	_tally(s)
	var count := s.members.size()
	if count == 0:
		return
	var prey := Vector3.ZERO
	var found := false
	for target: Array in targets:
		if target[0] == s.peer:
			prey = target[1]
			found = true
			break
	if not found:
		return
	var centre := Vector3.ZERO
	for i in s.members:
		centre += e.pos[i]
	centre /= count
	s.centre = centre
	if s.seen >= 0 and e._step_count > s.seen:
		var went := Vector2(prey.x - s.prey.x, prey.z - s.prey.z).length()
		s.running = went > RUNNING * (e._step_count - s.seen) / 30.0
	s.seen = e._step_count
	s.prey = prey
	var line := Vector2(prey.x - centre.x, prey.z - centre.z)
	var aside := Vector2(-line.y, line.x).normalized()
	var mid := [Vector3.ZERO, Vector3.ZERO]
	var vel := [Vector3.ZERO, Vector3.ZERO]
	var n := [0, 0]
	var near := 0
	var blocked := false
	for i in s.members:
		var p := e.pos[i]
		var off := (p.x - centre.x) * aside.x + (p.z - centre.z) * aside.y
		if absf(off) > SIDE_HOLD:
			side[i] = 1.0 if off > 0.0 else -1.0
		var h := 1 if side[i] > 0.0 else 0
		mid[h] += p
		vel[h] += e.vel[i]
		n[h] += 1
		if (p.x - prey.x) * (p.x - prey.x) + (p.z - prey.z) * (p.z - prey.z) < SURGE_NEAR * SURGE_NEAR:
			near += 1
		if e.follow[i] == 1:
			blocked = true
	for h in 2:
		s.mid[h] = mid[h] / n[h] if n[h] > 0 else centre
		var v: Vector3 = vel[h]
		var flat := Vector2(v.x, v.z)
		s.way[h] = flat.normalized() if flat.length_squared() > 0.25 * n[h] * n[h] else Vector2.ZERO
		s.room[h] = ROOM + ROOM_EACH * sqrt(n[h])
	if blocked and not s.blocked:  # something in the way: the others look for it at once
		for i in s.members:
			e.look_at[i] = mini(e.look_at[i], e._step_count + 1 + i % EnemyWorld.LOOK_EVERY)
	s.blocked = blocked
	_choose(s, count, near)
	_bites(s)


## What it does now.
func _choose(s: Swarm, count: int, near: int) -> void:
	var e := _enemies
	var now := e.clock()
	if now - s.since > LOSS_WINDOW:
		s.since = now
		s.lost = 0
		s.peak = count
	var plan: Dictionary = e.tactics.plans.get(s.peer, {})
	var planned: bool = not plan.is_empty() and bool(plan.active)
	# A change of the waves spreads from one of them to the rest: a swarm hears of it when it gets to its middle.
	var heard: bool = planned and e.tactics.heard(plan, s.centre)
	var lull: bool = planned and bool(plan.lull if heard else plan.was_lull)
	s.horde = e.tactics.horde.has(s.peer)
	var want := s.decision
	if s.horde:
		want = RUSH
	elif s.decision == SCATTER and now < s.until:
		want = SCATTER
	elif s.decision == SCATTER:
		want = GATHER
	elif s.decision == GATHER and now < s.until:
		want = GATHER
	elif _losses > 0.0 and now >= s.can_break and s.lost >= maxi(LEAST_LOST, ceili(s.peak * _losses)):
		want = SCATTER
	elif lull:
		want = CIRCLE
	else:
		var share := SURGE_HOLD if s.decision == SURGE else SURGE_FROM
		want = SURGE if near >= count * share else COME
	if want == s.decision:
		return
	var seconds := 0.0
	if want == SCATTER:
		seconds = SCATTER_TIME
	elif want == GATHER:
		seconds = GATHER_TIME
	elif want == CIRCLE:
		seconds = maxf(float(plan.until) - now, 0.0)
	if Hooks.has_handlers("enemy.flock"):
		var ctx := {"world": _world, "swarm": s.id, "peer": s.peer, "count": count, "horde": s.horde,
			"decision": DECISIONS[want], "seconds": seconds}
		Hooks.emit("enemy.flock", ctx)
		var k := DECISIONS.find(str(ctx.decision))
		if k >= 0:
			want = k
		seconds = float(ctx.seconds)
	if want == SCATTER:
		s.can_break = now + BREAK_PAUSE
		s.lost = 0
		s.peak = count
	elif want == GATHER:
		var back := Vector2(s.centre.x - s.prey.x, s.centre.z - s.prey.z)
		var far := maxf(GATHER_BACK, minf(back.length(), GATHER_BACK * 2.0))
		back = back.normalized() * far
		s.rally = Vector3(s.prey.x + back.x, s.centre.y, s.prey.z + back.y)
	if want == CIRCLE:
		s.spin = float(plan.get("spin", s.spin))
	s.decision = want
	s.until = now + seconds
	_rethink(s)


## How its members bite, and in a swarm's waves (EnemyTactics) the role of each.
func _bites(s: Swarm) -> void:
	var e := _enemies
	var tactics := e.tactics
	var plan: Dictionary = tactics.plans.get(s.peer, {})
	var planned: bool = not s.horde and not plan.is_empty() and bool(plan.active)
	for i in s.members:
		tactics.mood[i] = -1
		tactics.use[i] = 0
		tactics.lift[i] = 0.0
		tactics.quiet[i] = 0.0
		if planned:
			tactics.wave_bite(i, plan)
			if s.running and tactics.haste[i] > 1.0:
				tactics.haste[i] = _bite
		else:
			tactics.wave[i] = -1
			tactics.haste[i] = 1.0
			tactics.lunge[i] = 0.0 if s.horde else e.attack_range_of(i) * EnemyTactics.WAVE_LUNGE


## The way member i of swarm `s`, at `p`, goes about its player `to` away flat (`dist` long): flat, no longer than 1.
## Thought of a few times a second; in between it keeps the same turn off the line to its player.
func way_of(s: Swarm, i: int, p: Vector3, to: Vector3, dist: float) -> Vector3:
	var now := _enemies._step_count
	var d := maxf(dist, 0.001)
	if now < _think[i]:
		var m := _turn[i]
		return Vector3((to.x * m.x - to.z * m.y) / d, 0.0, (to.z * m.x + to.x * m.y) / d)
	_think[i] = now + _think_every
	var w := _steer(s, i, p, to, dist)
	_turn[i] = Vector2((w.x * to.x + w.z * to.z) / d, (w.z * to.x - w.x * to.z) / d)
	return w


func _steer(s: Swarm, i: int, p: Vector3, to: Vector3, dist: float) -> Vector3:
	var numbers: Variant = _kinds[_enemies.etype[i]]
	if typeof(numbers) == TYPE_NIL:
		numbers = _plain[_enemies.etype[i]]
	var d := maxf(dist, 0.001)
	var tx := to.x / d
	var tz := to.z / d
	# Aside: to the right of the way to the player.
	var ax := -tz
	var az := tx
	var hand := side[i]
	var x := tx
	var z := tz
	var decision := s.decision
	if decision == COME or decision == SURGE:
		var open := WING * _wings * float(numbers[3]) * clampf((dist - WING_NONE) / (WING_FULL - WING_NONE), 0.0, 1.0)
		if decision == SURGE:
			open *= SURGE_WING
		var role := _enemies.tactics.role_of_slot(i)
		if role == 1:  # flanker: wider
			open *= 1.5
		elif role == 2 and dist < EnemyTactics.HOLD_RING + 1.0:  # holds off, and goes round meanwhile
			var hold := clampf((dist - EnemyTactics.HOLD_RING) * 0.5, -0.8, 1.0)
			x = tx * hold - ax * s.spin * 0.7
			z = tz * hold - az * s.spin * 0.7
			return Vector3(x, 0.0, z).limit_length(1.0)
		# Each half its own way out, by a little more or less for every one.
		open = minf(open * (0.6 + 0.8 * fposmod(i * 0.618, 1.0)), 1.35)
		var c := cos(open)
		var n := sin(open) * hand
		x = tx * c + ax * n
		z = tz * c + az * n
	elif decision == CIRCLE:
		var ring := _enemies.attack_range_of(i) + CIRCLE_OUT + 1.2 * fposmod(i * 0.381, 1.0)
		var radial := clampf((dist - ring) * 0.7, -1.0, 1.0)
		x = tx * radial - ax * s.spin * 0.85
		z = tz * radial - az * s.spin * 0.85
		return Vector3(x, 0.0, z).limit_length(1.0)
	elif decision == SCATTER:
		x = p.x - s.centre.x
		z = p.z - s.centre.z
		var l := sqrt(x * x + z * z)
		if l < 0.3:
			x = ax * hand
			z = az * hand
			l = 1.0
		x = x / l - tx * 0.8
		z = z / l - tz * 0.8
		return Vector3(x, 0.0, z).limit_length(1.0)
	elif decision == GATHER:
		x = s.rally.x - p.x
		z = s.rally.z - p.z
		var l := sqrt(x * x + z * z)
		if l < 1.5 * s.room[0]:
			# There: it turns about where the others are.
			return Vector3(ax * s.spin * 0.45 * hand, 0.0, az * s.spin * 0.45 * hand)
		return Vector3(x / l, 0.0, z / l)
	if dist <= CLOSE:
		return Vector3(x, 0.0, z)
	# The rules of the flock, fading in with the distance.
	var fade := minf((dist - CLOSE) / 3.0, 1.0)
	var h := 1 if hand > 0.0 else 0
	var mid := s.mid[h]
	var cx := mid.x - p.x
	var cz := mid.z - p.z
	var apart := sqrt(cx * cx + cz * cz)
	var room := s.room[h]
	if apart > room:
		var pull := COHESION * float(numbers[0]) * fade * minf((apart - room) / 3.0, 1.0) / apart
		x += cx * pull
		z += cz * pull
	var way := s.way[h]
	if way != Vector2.ZERO:
		var share := ALIGN * float(numbers[1]) * fade
		x += (way.x - x) * share
		z += (way.y - z) * share
	var weave := sin(_enemies.clock() * (1.6 + fposmod(i * 0.7548, 1.2)) + i * 2.4) * WANDER * float(numbers[2]) * fade
	x += ax * weave
	z += az * weave
	var long := sqrt(x * x + z * z)
	# Some are quicker than others, so that it strings out into a stream.
	var pace := 0.86 + 0.14 * fposmod(i * 0.5698, 1.0)
	if long < 0.001:
		return Vector3.ZERO
	x /= long
	z /= long
	# Among rocks: the flock does not push one of its own into what stands beside its way.
	if s.blocked and _enemies.nav.blocked(_enemies.defs[_enemies.etype[i]], p,
			Vector3(p.x + x * FEEL, p.y, p.z + z * FEEL)):
		x = tx
		z = tz
	return Vector3(x * pace, 0.0, z * pace)


## Where a member whose bite is not ready yet goes, up against its player: half as hard forward, and to the side.
static func bide(spin: float, to: Vector3, dist: float) -> Vector3:
	var x := to.x / maxf(dist, 0.001)
	var z := to.z / maxf(dist, 0.001)
	return Vector3(x * 0.5 + z * spin * 0.4, 0.0, z * 0.5 - x * spin * 0.4)


## A way round something, from the path field, taken a little to one side of it so that not all go in one line.
static func lane(i: int, way: Vector3, clock: float) -> Vector3:
	var weave := sin(clock * 1.3 + i * 2.4) * 0.45
	return Vector3(way.x - way.z * weave, 0.0, way.z + way.x * weave).limit_length(1.0)


## Whether the members of a swarm that has decided so look at their player as they go.
static func faces(decision: int) -> bool:
	return decision == CIRCLE or decision == GATHER
