class_name EnemyThinker
extends RefCounted
## Server: the first half of an enemy's step, in which each makes up its mind. It only looks: who is nearest, whether the
## way there is open, whether its bite is ready, which way its swarm or its mood takes it. What it wants to do to others is
## written down (Thoughts.todo) and done afterwards on the main thread, in the order of the slots (EnemyWorld._act): blows,
## shots, hooks, dice and whatever a mod's code decides. Where it wants to go is written into the orders for EnemyMover.
##
## So many can think at once, shared out among the server's cores (ServerCores), a thinker to each. Nobody sees in the same
## step what another has decided, and everybody writes only what is their own, so that nothing depends on how many share
## the work. The same code decides on the main thread for those that something is happening to (LIVE): there, and only
## there, it may call what is not for threads.
##
## Threads that reach for the same array through another object, or put it into a variable of their own, wait for each
## other, so every array is held here (take()) and used straight from here, and what an EnemyDef says is read from tables
## by type (EnemyMover.Kinds). For the same reason a call to an object that all share is kept for what is rare.

## What the main thread has to do for an enemy. It picks whom to go for, and then thinks:
const CHOOSE := 1
## Something is happening to it (an effect hurts or ends, a mod wants to hear of its healing, it is held or flung, it follows
## its owner): its whole step.
const LIVE := 2
## Its attack lands; its behaviour is asked; it starts its attack; it leaps at its prey; it has a new thought about how to
## come at it (EnemyTactics.think), which counts from the next step on; it is in the air on its own way.
const STRIKE := 4
const BEHAVE := 8
const ATTACK := 16
const LEAP := 32
const PONDER := 64
const FLY := 128
## Its behaviour, asked apart, wants a telegraphed attack or an ability of its own (wishes).
const WISH := 256

## Thoughts.crew, besides the place of its swarm in SwarmMind.chosen: in none, or a plain member of a horde.
const NOBODY := -1
const HORDE := -2


## What came of it, by slot.
class Thoughts:
	extends RefCounted

	var todo := PackedInt32Array()
	## Whose it is: the slot may be another's by the time it is read.
	var gen := PackedByteArray()
	## How far the nearest player is, squared.
	var near_sq := PackedFloat64Array()
	var crew := PackedInt32Array()
	## How far its target is, level, and the way it would take in no mood (EnemyTactics.think).
	var dist := PackedFloat64Array()
	var way := PackedVector3Array()
	## The straight way to its target, for EnemyWorld._look: 0 not looked at, 1 open, 2 something is in it.
	var straight := PackedByteArray()

	func fit(size: int) -> void:
		for of: Variant in [todo, gen, near_sq, crew, dist, way, straight]:
			of.resize(size)


## For EnemyWorld, after all have thought (_gather): the slots with something to do; those that go somewhere and those
## that take the cheap step, by turn; the path fields that were asked for (Vector2i(type, peer) -> true); how many more
## members of hordes are at each metre than there were; and the squares left and entered in the cheap step, by pairs.
var acts := PackedInt32Array()
var going: Array[PackedInt32Array] = []
var creepers: Array[PackedInt32Array] = []
var asked := {}
var ranked := PackedInt32Array()
var crossed := PackedInt32Array()
## What behaviours asked apart want done: slot -> [whether it is an ability, its id].
var wishes := {}

## What _pursue found: the way to go and to look, the highest back it may climb, flags for the mover, and the wall.
var _go := Vector3.ZERO
var _face := Vector3.ZERO
var _top := INF
var _marks := 0
var _by_wall := Vector2.ZERO
var _striking := false

## What a behaviour asked apart is given, of whom, and what it has asked for.
var _turn := EnemyTurn.new()
var _wants := 0

var _enemies: EnemyWorld
var _nav: SwarmNav
var _mind: SwarmMind
var _hunt: EnemyHunt
var _sides: EnemySides
var _level: Level
var _defs: Array[EnemyDef]
var _shots: Array[ProjectileDef]
var _first := 0
var _stride := 1
var _delta := 0.0
var _step_count := 0
var _clock := 0.0
var _by_call := false
var _regen_heard := false
var _picking := false
var _any_post := false
var _dry := false
var _far_sq := 0.0
var _lod_every := 1
var _stride_side := 0
var _turns := 1
## The players: who and where.
var _peers := PackedInt32Array()
var _places := PackedVector3Array()
## ... and those that enemies may pick (EnemySides), peer -> where.
var _seen: Dictionary
var _off_ground: Dictionary
var _posts: Dictionary
var _horde: Dictionary
var _carriers: Dictionary
var _auras: Dictionary
## A horde, and the grid as the cheap step needs it.
var _coarse := false
var _front_sq := 0.0
var _near_sq := 0.0
var _near_every := 1
var _deep_every := 1
var _overlap := 0.0
var _grid_w := 0
var _crowd: PackedInt32Array
var _head: PackedInt32Array
var _next: PackedInt32Array
var _slots: PackedInt32Array
var _pos_was: PackedVector3Array
## The swarms.
var _least := 0
var _chosen: PackedByteArray
var _spins: PackedFloat32Array
var _stuck_swarms: PackedByteArray
var _swarm_front_sq := 0.0
var _swarm_tail_sq := 0.0
var _swarm_tail_every := 1
var _swarm_of: PackedInt32Array
var _steer_at: PackedInt32Array
var _steered: PackedVector2Array
## The level's heights.
var _vault := PackedFloat32Array()
var _vaulted := false
var _heights: PackedFloat32Array
var _side_cells := 0
var _half := 0.0
var _world_half := 0.0
## By type.
var _fly_height: PackedFloat64Array
var _reach: PackedFloat64Array
var _climbs: PackedByteArray
var _bites: PackedByteArray
var _walks: PackedByteArray
var _rise: PackedFloat64Array
var _wide: PackedFloat64Array
var _behaves: PackedByteArray
var _keep: PackedFloat64Array
var _cooldown: PackedFloat64Array
var _shot_type: PackedInt32Array
var _any_ground: PackedByteArray
var _behaviors: Array[Callable]
var _memories: Array[Dictionary]
var _ready_at: Array[Dictionary]
var _attacks: Dictionary
var _abilities: Dictionary
var _plain: PackedByteArray
var _delay: PackedFloat32Array
## By slot, only read.
var _alive: PackedByteArray
var _gen: PackedByteArray
var _etype: PackedInt32Array
var _elite: PackedByteArray
var _body_scale: PackedFloat32Array
var _body_time: PackedFloat32Array
var _speed: PackedFloat32Array
var _max_hp: PackedFloat32Array
var _regen: PackedFloat32Array
var _fx_mask: PackedInt64Array
var _fx_n := 0
var _fx_stun: PackedByteArray
var _fx_attack: PackedFloat32Array
var _fx_speed: PackedFloat32Array
var _has_barrier: PackedByteArray
var _appearing: PackedFloat32Array
var _hold_time: PackedFloat32Array
var _tossed: PackedByteArray
var _shoved: PackedFloat32Array
var _carrier: PackedInt32Array
var _radius: PackedFloat64Array
var _flight: PackedFloat64Array
var _side_of: PackedInt32Array
var _owner: PackedInt64Array
var _pick: PackedInt64Array
var _pick_at: PackedInt32Array
var _pick_step := 0
var _tactic: PackedByteArray
var _use: PackedByteArray
var _mix: PackedVector2Array
var _press_from: PackedFloat32Array
var _lunge: PackedFloat32Array
var _haste: PackedFloat32Array
var _quiet: PackedFloat64Array
var _think_at: PackedInt32Array
## By slot, each its own also written.
var _pos: PackedVector3Array
var _vel: PackedVector3Array
var _yaw: PackedFloat32Array
var _moved: PackedVector3Array
var _hp: PackedFloat32Array
var _lod_dt: PackedFloat32Array
var _next_step: PackedInt32Array
var _rank: PackedByteArray
var _rooted: PackedFloat32Array
var _attack_cd: PackedFloat32Array
var _strike_wait: PackedFloat32Array
var _follow: PackedByteArray
var _look_at: PackedInt32Array
var _since: PackedFloat64Array
var _tries: PackedByteArray
var _fx_time: PackedFloat32Array
var _fx_dot_timer: PackedFloat32Array
## The thoughts and the orders.
var _todo: PackedInt32Array
var _whose: PackedByteArray
var _near: PackedFloat64Array
var _crew: PackedInt32Array
var _dist: PackedFloat64Array
var _way: PackedVector3Array
var _straight: PackedByteArray
var _marked: PackedInt32Array
var _order_gen: PackedByteArray
var _flags: PackedByteArray
var _every: PackedByteArray
var _peer: PackedInt32Array
var _dt: PackedFloat64Array
var _want: PackedVector3Array
var _facing: PackedVector3Array
var _at: PackedVector3Array
var _max_top: PackedFloat64Array
var _pace: PackedFloat32Array
var _wall: PackedVector2Array


## What thinkers write to in EnemyWorld.
static func written(e: EnemyWorld) -> Array:
	var t := e.thoughts
	var o := e.orders
	return [e.pos, e.vel, e.yaw, e.moved, e.hp, e.lod_dt, e._next_step, e._rank, e.rooted, e.attack_cd, e.strike_wait,
		e.follow, e.look_at, e._best, e._since, e._tries, e.fx_time, e.fx_dot_timer, e.barrier, e.barrier_time,
		e.has_barrier, e.mind._think, e.mind._turn,
		t.todo, t.gen, t.near_sq, t.crew, t.dist, t.way, t.straight,
		o.marked, o.gen, o.flags, o.every, o.peer, o.dt, o.desired, o.facing, o.at, o.max_top, o.pace, o.wall]


func _init() -> void:
	ranked.resize(64)


## Takes hold of the match. The enemies are the slots first, first + stride and so on, dt the step, peers and places the
## players.
func take(e: EnemyWorld, dt: float, first: int, stride: int, peers: PackedInt32Array, places: PackedVector3Array) -> void:
	var world := e.world
	_enemies = e
	_nav = e.nav
	_mind = e.mind
	_hunt = e.hunt
	_sides = e.sides
	_level = world.level
	_defs = e.defs
	_shots = world.projectiles.defs
	_first = first
	_stride = stride
	_delta = dt
	_step_count = e._step_count
	_clock = e._clock
	_by_call = world.cores.changed
	_regen_heard = Hooks.has_handlers("heal.before")
	_picking = e._picking
	_any_post = not e.posts.is_empty()
	# With no tide nothing slows an enemy that water does not matter to.
	_dry = not is_instance_valid(_level.tide)
	_far_sq = e.far * e.far
	_lod_every = e.lod_every
	_stride_side = 1 if (int(float(e._step_count) / EnemyWorld.STRAFE_SWITCH_TICKS) & 1) == 0 else 0
	_peers = peers
	_places = places
	_seen = e.sides._players
	_off_ground = e.hunt.off_ground
	_posts = e.posts
	_horde = e.tactics.horde
	_carriers = world.enemy_attacks.carriers
	_auras = world.enemy_roles.auras
	_turns = e.orders.turns.size()
	while going.size() < _turns:
		going.append(PackedInt32Array())
		creepers.append(PackedInt32Array())
	_coarse = e._coarse
	_front_sq = e._front_sq
	_near_sq = e._near_sq
	_near_every = e._near_every
	_deep_every = e._deep_every
	_overlap = e._overlap
	_grid_w = e._grid_w
	_crowd = e._crowd
	_head = e._head
	_next = e._next
	_world_half = e._half
	_least = _mind.least
	_chosen = _mind.chosen
	_spins = _mind.spins
	_stuck_swarms = _mind.among_rocks
	_swarm_front_sq = _mind.front_sq
	_swarm_tail_sq = _mind.tail_sq
	_swarm_tail_every = _mind.tail_every
	_swarm_of = _mind.of
	_steer_at = _mind._think
	_steered = _mind._turn
	_heights = _level.heights
	_vault = _level.vault
	_vaulted = not _vault.is_empty()
	_side_cells = _level._hsize
	_half = _level.outer_half
	var kinds := e.kinds
	_fly_height = kinds.fly_height
	_reach = kinds.reach
	_climbs = kinds.climbs
	_bites = kinds.bites
	_walks = kinds.walks
	_rise = kinds.rise
	_wide = kinds.wide
	_behaves = kinds.behaves
	_keep = kinds.keep
	_cooldown = kinds.cooldown
	_shot_type = kinds.shot
	_any_ground = kinds.any_ground
	_behaviors = kinds.behaviors
	_memories = e.memories
	_ready_at = e._ready_at
	_attacks = Content.enemy_attacks
	_abilities = Content.abilities
	_plain = e._plain
	_delay = e._strike_delay
	_alive = e.alive
	_gen = e.gen
	_etype = e.etype
	_elite = e.elite
	_body_scale = e.body_scale
	_body_time = e.body_time
	_speed = e.speed
	_max_hp = e.max_hp
	_regen = e.regen
	_fx_mask = e.fx_mask
	_fx_n = e._fx_n
	_fx_stun = e.fx_stun
	_fx_attack = e.fx_attack
	_fx_speed = e.fx_speed
	_has_barrier = e.has_barrier
	_appearing = e.appearing
	_hold_time = e.hold_time
	_tossed = e.tossed
	_shoved = e.shoved
	_carrier = e.carrier
	_radius = e._radius
	_flight = e.hunt.flight
	_side_of = _sides.side
	_owner = _sides.owner
	_pick = _sides.pick
	_pick_at = _sides.pick_at
	_pick_step = _sides._step
	var tactics := e.tactics
	_tactic = tactics.on
	_use = tactics.use
	_mix = tactics.mix
	_press_from = tactics.near
	_lunge = tactics.lunge
	_haste = tactics.haste
	_quiet = tactics.quiet
	_think_at = tactics.think_at
	_pos = e.pos
	_vel = e.vel
	_yaw = e.yaw
	_moved = e.moved
	_hp = e.hp
	_lod_dt = e.lod_dt
	_next_step = e._next_step
	_rank = e._rank
	_rooted = e.rooted
	_attack_cd = e.attack_cd
	_strike_wait = e.strike_wait
	_follow = e.follow
	_look_at = e.look_at
	_since = e._since
	_tries = e._tries
	_fx_time = e.fx_time
	_fx_dot_timer = e.fx_dot_timer
	var thoughts := e.thoughts
	_todo = thoughts.todo
	_whose = thoughts.gen
	_near = thoughts.near_sq
	_crew = thoughts.crew
	_dist = thoughts.dist
	_way = thoughts.way
	_straight = thoughts.straight
	var o := e.orders
	_marked = o.marked
	_order_gen = o.gen
	_flags = o.flags
	_every = o.every
	_peer = o.peer
	_dt = o.dt
	_want = o.desired
	_facing = o.facing
	_at = o.at
	_max_top = o.max_top
	_pace = o.pace
	_wall = o.wall


## The enemies from .. to - 1 of those it was told of think. On any thread.
func run(from: int, to: int) -> void:
	for n in range(from, to):
		var i := _first + n * _stride
		if _alive[i] == 1:
			think(i, false)


## Whom enemy i is after, and whether it is its turn at all. main: on the main thread, where it may do the rest at once.
func think(i: int, main: bool) -> void:
	_todo[i] = 0
	_whose[i] = _gen[i]
	_straight[i] = 0
	if _step_count < _next_step[i]:  # deep in a horde: not its turn
		_lod_dt[i] += _delta
		_moved[i] = Vector3.ZERO
		return
	var p := _pos[i]
	var near_sq := INF
	var peer := 0
	var at := Vector3.ZERO
	for k in _places.size():
		var d2 := p.distance_squared_to(_places[k])
		if d2 < near_sq:
			near_sq = d2
			peer = _peers[k]
			at = _places[k]
	var posted := _any_post and _posts.has(i)
	# Sides, hidden players or a hook: each one asks whom to go for, else it is the nearest player.
	if _picking and not posted:
		peer = _pick[i]
		if _pick_step >= _pick_at[i] or (peer > 0 and not _seen.has(peer)) or (peer < 0 and not _sides._valid(peer)):
			if main:
				peer = _sides.target_of(i)
			else:
				_leave(i, CHOOSE)
				return
		if peer != 0:
			at = _seen[peer] if peer > 0 else _sides._position(peer)
	var t := _etype[i]

	# A plain member of a horde goes by its rank in the crowd (EnemyWorld._shape_horde).
	var flat_sq := INF
	var crew := NOBODY
	var every := 1
	var creeps := false
	if _coarse:
		if peer > 0:
			flat_sq = (at.x - p.x) * (at.x - p.x) + (at.z - p.z) * (at.z - p.z)
			if _horde.has(peer) and _plain[t] == 1 and _side_of[i] == EnemySides.HOSTILE and _owner[i] == 0 and _fx_mask[i] == 0 \
					and _elite[i] == 0 and _has_barrier[i] == 0 and _at_ease(i) and not posted and not _carriers.has(i) \
					and not _auras.has(i):
				crew = HORDE
		var metres := mini(int(sqrt(flat_sq)), 63) if crew == HORDE else 255
		var was := _rank[i]
		if metres != was:
			if was != 255:
				ranked[was] -= 1
			if metres != 255:
				ranked[metres] += 1
			_rank[i] = metres
		if crew == HORDE and flat_sq >= _front_sq:
			var reach := _reach[t] * _body_scale[i]
			if flat_sq >= 4.0 * reach * reach:
				every = _near_every if flat_sq < _near_sq else _deep_every
				if every > 1:
					_next_step[i] = _step_count + 1 + posmod(-(_step_count + 1 + i), every)  # each its own phase
					creeps = flat_sq >= _near_sq
	# One of a swarm with one mind (SwarmMind): beyond arm's reach of its player, the cheap step while nothing is
	# happening to it, and further off not every time.
	if crew == NOBODY and _swarm_of[i] >= 0:
		var place := _swarm_of[i] - _least
		if place >= 0 and place < _chosen.size() and _chosen[place] != 0:
			crew = place
			if peer > 0:
				flat_sq = (at.x - p.x) * (at.x - p.x) + (at.z - p.z) * (at.z - p.z)
				creeps = flat_sq >= _swarm_front_sq and _fx_stun[i] == 0 and _carrier[i] < 0 and _at_ease(i) \
					and not _off_ground.has(peer)
				if creeps and flat_sq >= _swarm_tail_sq:
					every = _swarm_tail_every
					# By pairs of slots: the two shares of a step (odd and even slots) both thin out evenly.
					_next_step[i] = _step_count + 1 + posmod(-(_step_count + 1 + (i >> 1)), every)
	# Level of detail: far enemies update every LOD_EVERY ticks with the accumulated time
	# (riders every tick, so they keep up with what carries them).
	if near_sq > _far_sq and crew != HORDE and not creeps and _carrier[i] < 0 and _tossed[i] == 0 \
			and posmod(i + _step_count, _lod_every) != 0:
		_lod_dt[i] += _delta
		_moved[i] = Vector3.ZERO
		return
	var edt := (_delta + _lod_dt[i]) * _body_time[i]
	_lod_dt[i] = 0.0
	if edt <= 0.0:
		_moved[i] = Vector3.ZERO
		return  # its time stands still
	_near[i] = near_sq
	_crew[i] = crew
	_peer[i] = peer
	_at[i] = at
	_dt[i] = edt
	_every[i] = every
	if (_fx_mask[i] != 0 and _until_fx(i) <= edt) or _tossed[i] != 0 or _hold_time[i] > 0.0 \
			or _appearing[i] > 0.0 \
			or (_regen_heard and _regen[i] != 0.0) \
			or (_picking and peer == 0 and not posted and _side_of[i] == EnemySides.PLAYERS):
		if main:
			live(i, true)
		else:
			_leave(i, LIVE)
	elif creeps:
		creepers[posmod(i, _turns)].append(i)
	else:
		live(i, main)


## Whether nothing is happening to its body, and it strikes at nobody.
func _at_ease(i: int) -> bool:
	return _tossed[i] == 0 and _hold_time[i] <= 0.0 and _shoved[i] <= 0.0 and _rooted[i] <= 0.0 and _appearing[i] <= 0.0 \
		and _strike_wait[i] < 0.0 and _flight[i] <= 0.0


## Leaves enemy i to the main thread.
func _leave(i: int, what: int) -> void:
	_todo[i] = what
	acts.append(i)


## Seconds until one of its effects ends or does its harm.
func _until_fx(i: int) -> float:
	var least := _fx_dot_timer[i]
	var mask := _fx_mask[i]
	var k := i * _fx_n
	var end := k + _fx_n
	while mask != 0 and k < end:
		if mask & 1 != 0:
			least = minf(least, _fx_time[k])
		mask >>= 1
		k += 1
	return least


## What wears off and heals by itself. False: it is dead of it.
func _wear(i: int, edt: float, main: bool) -> bool:
	var mask := _fx_mask[i]
	if mask != 0:
		if main or _by_call:
			_enemies._step_effects(i, edt)
			if _alive[i] == 0 or _gen[i] != _whose[i]:
				return false
		else:  # they only grow older
			_fx_dot_timer[i] -= edt
			var k := i * _fx_n
			var end := k + _fx_n
			while mask != 0 and k < end:
				if mask & 1 != 0:
					_fx_time[k] -= edt
				mask >>= 1
				k += 1
	if _has_barrier[i] == 1:
		_enemies._step_barriers(i, edt)
	if _regen[i] != 0.0:
		if not _regen_heard:
			_hp[i] = minf(_hp[i] + _regen[i] * edt, _max_hp[i])
		elif main:
			var me := {"kind": "enemy", "id": i}
			_enemies.world.ref_heal(me, _regen[i] * edt, me, "regen")
	return true


## The whole step of enemy i but for its movement.
func live(i: int, main: bool) -> void:
	_todo[i] = 0
	var edt := _dt[i]
	if (_fx_mask[i] != 0 or _has_barrier[i] == 1 or _regen[i] != 0.0) and not _wear(i, edt, main):
		return
	if _appearing[i] > 0.0 and _enemies._emerge(i, edt, _peer[i] if _peer[i] != 0 else -1, _at[i]):
		return
	if _hold_time[i] > 0.0:
		_enemies._hang(i, edt)
		_moved[i] = Vector3.ZERO  # nobody rides along
		return
	if _tossed[i] != 0:
		if _tossed[i] == EnemyWorld.BLOWN:
			_attack_cd[i] -= edt * _fx_attack[i]  # it may strike as soon as it is up again
		_enemies._sail(i, _defs[_etype[i]], edt)
		_moved[i] = Vector3.ZERO
		return
	_decide(i, main)


func _decide(i: int, main: bool) -> void:
	var t := _etype[i]
	var p := _pos[i]
	var edt := _dt[i]
	var peer := _peer[i]
	var at := _at[i]
	var crew := _crew[i]
	var stunned := _fx_stun[i] == 1
	var still := _rooted[i] > 0.0
	if still:
		_rooted[i] -= edt
	_go = Vector3.ZERO
	_face = Vector3.ZERO
	_top = INF
	_marks = (EnemyMover.STUNNED if stunned else 0) | (EnemyMover.STILL if stunned or still else 0)
	_attack_cd[i] -= edt * _fx_attack[i] * (1.0 if crew == HORDE else _haste[i])
	var todo := 0
	# The attack under way strikes when its animation does; a stun interrupts it.
	var striking := false
	if _strike_wait[i] >= 0.0:
		if stunned:
			_strike_wait[i] = -1.0
		else:
			var left := _strike_wait[i] - edt
			striking = left >= 0.0
			if not striking:
				todo = STRIKE
			_strike_wait[i] = maxf(left, 0.0)  # 0: due, unless it is interrupted before its turn comes
	if _any_post and _posts.has(i):
		peer = 0
		if not stunned and not still:
			var post: Vector3 = _posts[i]
			var home := post - p
			home.y = 0.0
			if home.length_squared() > 1.0:
				_go = home.normalized()
	elif peer == 0 and main and _picking and _side_of[i] == EnemySides.PLAYERS and not stunned and not still:
		_go = _sides.follow(i, _defs[t], p)
	if peer != 0:
		_marks |= EnemyMover.CHASES
	if peer != 0 and not stunned and not still:
		var to := at - p
		to.y = 0.0
		var dist := to.length()
		# An enemy as the target is reached at its skin, not at a player's width from its middle.
		if peer < 0:
			var short := maxf(dist - _sides.extra_reach(peer), 0.0)
			to *= short / maxf(dist, 0.001)
			dist = short
		_dist[i] = dist
		_striking = striking
		_wants = 0
		if _behaves[t] == 1:
			todo |= BEHAVE
			if _step_count >= _look_at[i]:
				_probe_way(i, t, p, at)
		elif _behaves[t] == 2 and _ask(i, t, edt, peer, at, dist):
			_go = Vector3(_turn.direction.x, 0.0, _turn.direction.z).limit_length(1.0)
			_face = Vector3(_turn.facing.x, 0.0, _turn.facing.z)
		else:
			todo |= _pursue(i, t, p, peer, at, to, dist, crew, _striking)
		todo |= _wants
	if _flight[i] > 0.0:
		todo |= FLY
	if todo & (FLY | LEAP) == 0:
		# The rest is done for all at once (EnemyMover).
		_order_gen[i] = _gen[i]
		_flags[i] = _marks | (EnemyMover.CLOSE if _near[i] < (EnemyWorld.MEMBER_CLOSE_SQ if crew >= 0 else EnemyWorld.CLOSE_SQ) else 0)
		_peer[i] = peer
		_want[i] = _go
		_facing[i] = _face
		_max_top[i] = _top
		_wall[i] = _by_wall
		_pace[i] = 1.0 if _dry and _any_ground[t] == 1 else _enemies.pace_at(_defs[t], p)
		var turn := posmod(i, _turns)
		going[turn].append(i)
		_marked[i] = turn + 1
	if todo != 0:
		_todo[i] = todo
		if not main:
			acts.append(i)


## Asks the behaviour of enemy i, one that keeps to itself (EnemyDef.behavior_apart). Whether it says itself where to go.
func _ask(i: int, t: int, edt: float, peer: int, at: Vector3, dist: float) -> bool:
	_turn.world = _enemies.world
	_turn.enemy = i
	_turn.delta = edt
	_turn.target = peer
	_turn.target_position = at
	_turn.distance = dist
	_turn.memory = _memories[i]
	_turn.position = _pos[i]
	_turn.yaw = _yaw[i]
	_turn.reach = _reach[t] * _body_scale[i] if _bites[t] == 1 else _reach[t]
	_turn.pace = _fx_speed[i]
	_turn.direction = Vector3.ZERO
	_turn.facing = Vector3.ZERO
	_turn._thinker = self
	var decided: Variant = _behaviors[t].call(_turn)
	_turn._thinker = null
	return decided is bool and decided


## EnemyTurn.way() for one that is asked apart (EnemyWorld.way_to).
func turn_way() -> Vector3:
	var i := _turn.enemy
	var t := _etype[i]
	var p := _pos[i]
	var at := _turn.target_position
	if (_fly_height[t] <= 0.0 or _vaulted) and _looks_round(i, t, p, at, _turn.target):
		var round_it := _field_way(t, p, _turn.target)
		if round_it != Vector3.ZERO:
			return round_it
	return Vector3(at.x - p.x, 0.0, at.z - p.z).normalized()


## EnemyTurn.attack(), the same way (EnemyWorld.try_attack).
func turn_attack() -> bool:
	var i := _turn.enemy
	var t := _etype[i]
	var at := _turn.target_position
	if _attack_cd[i] > 0.0 or _striking or _rooted[i] > 0.0 or _turn.distance > _turn.reach:
		return false
	if _bites[t] == 1:
		if absf(at.y - _pos[i].y) >= EnemyWorld.MELEE_REACH_Y * maxf(_body_scale[i], 1.0):
			return false
	elif not _has_shot(i, t, _turn.target, at):
		return false
	_attack_cd[i] = _cooldown[t]
	_striking = _delay[t] > 0.0
	_wants |= ATTACK
	return true


## EnemyTurn.cast() and use_ability(), the same way: one in a turn.
func turn_wish(ability: bool, id: String) -> bool:
	var i := _turn.enemy
	if _wants & WISH != 0 or _rooted[i] > 0.0 or float(_ready_at[i].get("ability " + id if ability else id, 0.0)) > _clock \
			or not (_abilities if ability else _attacks).has(id):
		return false
	wishes[i] = [ability, id]
	_wants |= WISH
	return true


## Its behaviour has been asked. own: it says itself where to go; if not, enemy i goes as any other, and what that leaves to
## do is returned. On the main thread.
func after_behaving(i: int, own: bool, turn: EnemyTurn) -> int:
	_straight[i] = 0
	if own:
		if _rooted[i] <= 0.0:
			_want[i] = Vector3(turn.direction.x, 0.0, turn.direction.z).limit_length(1.0)
			_facing[i] = Vector3(turn.facing.x, 0.0, turn.facing.z)
		return 0
	var to := _at[i] - _pos[i]
	to.y = 0.0
	if _peer[i] < 0:
		to *= _dist[i] / maxf(to.length(), 0.001)
	_go = Vector3.ZERO
	_face = Vector3.ZERO
	_top = INF
	_marks = _flags[i]
	var todo := _pursue(i, _etype[i], _pos[i], _peer[i], _at[i], to, _dist[i], _crew[i], _strike_wait[i] >= 0.0)
	_flags[i] = _marks
	_want[i] = _go
	_facing[i] = _face
	_max_top[i] = _top
	_wall[i] = _by_wall
	return todo


## How enemy i, at `p`, goes about its target: `to` is the level way there, dist metres long, striking whether an attack of
## its own is under way. Returns what the main thread has to do.
func _pursue(i: int, t: int, p: Vector3, peer: int, at: Vector3, to: Vector3, dist: float, crew: int,
		striking: bool) -> int:
	var todo := 0
	var d := maxf(dist, 0.001)
	var bites := _bites[t] == 1
	var reach := _enemies.attack_range_of(i) if _by_call else (_reach[t] * _body_scale[i] if bites else _reach[t])
	var reach_y := EnemyWorld.MELEE_REACH_Y * maxf(_body_scale[i], 1.0)
	if bites:
		var over := p.y - at.y
		# Closing in also while out of reach above or below (on a pile): it walks off the edge.
		if dist > reach * 0.7 or absf(over) >= reach_y:
			_go = to / d
		# Highest back a melee enemy near its target may climb (still in reach of it), and whether it is
		# right over its target out of reach: then it lets go of the pile and drops onto it.
		if dist <= reach * 2.0:
			_top = at.y + reach_y
			if dist <= reach:
				if over >= reach_y:
					_marks |= EnemyMover.DROP
				if absf(over) < reach_y and _attack_cd[i] <= 0.0 and not striking \
						and (crew == HORDE or _quiet[i] <= _clock):
					todo = ATTACK
					_face = to
	else:
		var keep := _keep[t]
		var dir := to / d
		if dist > keep + EnemyWorld.RANGE_SLACK:
			_go = dir
		elif dist < keep - EnemyWorld.RANGE_SLACK:
			_go = -dir
		# Circle the target; each enemy switches direction every few seconds.
		var aside := EnemyWorld.STRAFE if (i & 1) != _stride_side else -EnemyWorld.STRAFE
		_go.x -= dir.z * aside
		_go.z += dir.x * aside
		_face = to
		if _attack_cd[i] <= 0.0 and dist <= reach and not striking and _quiet[i] <= _clock and _shot_type[t] >= 0:
			if _has_shot(i, t, peer, at):
				todo = ATTACK
			else:  # it closes in
				_go = dir + _go * 0.5
	if todo == ATTACK:
		_attack_cd[i] = _cooldown[t]
		striking = _delay[t] > 0.0

	# Something in the way: round it with the swarm (flyers just close in and rise over it).
	var round_it := _looks_round(i, t, p, at, peer)
	if round_it:
		var way := _field_way(t, p, peer) if _fly_height[t] <= 0.0 or _vaulted else to / d
		if way != Vector3.ZERO:
			_go = way
			if not striking:
				_face = Vector3.ZERO
	if crew >= 0:
		# One of a swarm goes as its mind says; its bite, once ready and near enough, is its own.
		var decision := _chosen[crew] - 1
		if round_it:
			_go = SwarmMind.lane(i, _go, _clock)
		elif decision < SwarmMind.CIRCLE and _attack_cd[i] > 0.0 and dist <= reach * 1.3:
			# Between bites it gives way and sidles, as one that presses on its own does (EnemyTactics).
			_go = SwarmMind.bide(_spins[crew], to, dist)
		elif _tries[i] != 2 and (_attack_cd[i] > 0.0 or dist >= _lunge[i]) \
				and (dist > reach * 1.2 or decision >= SwarmMind.CIRCLE):
			_go = _swarm_way(crew, i, p, to, dist)
			if SwarmMind.faces(decision) and not striking:
				_face = to
			# Not getting closer because it was told to: that is not being lost (EnemyWorld._stalled).
			if _go.dot(to) < 0.7 * dist:
				_since[i] = _clock
	# How it comes at them (EnemyTactics), unless it is finding its way round something.
	elif crew == NOBODY and _tactic[i] == 1 and not round_it and _tries[i] != 2:
		if _step_count >= _think_at[i]:
			todo |= PONDER
			_way[i] = _go
		# With its bite ready and its prey this near, it goes straight in, whatever it was doing.
		if _use[i] != 0 and (_attack_cd[i] > 0.0 or dist >= _lunge[i]):
			var m := _mix[i]
			if m.x > 0.0 and dist < _press_from[i]:
				m.x = 0.0
			_go = Vector3((to.x * m.x - to.z * m.y) / d, 0.0, (to.z * m.x + to.x * m.y) / d)
			if _use[i] == 2 and not striking:
				_face = to
	if _tries[i] == 2 and _go != Vector3.ZERO:
		var beside := 1.0 if (i & 1) == 0 else -1.0
		_go = Vector3(-_go.z * beside, 0.0, _go.x * beside)
	# A climber after one it cannot walk to (EnemyHunt).
	if bites and _climbs[t] == 1 and (p.y - at.y >= EnemyWorld.MELEE_REACH_Y or _off_ground.has(peer)):
		# Not a match: on several threads it may not compare untyped values (godotengine/godot#124010).
		var way := _hunt.weigh(i, _defs[t], p, peer, at, reach_y, _attack_cd[i] <= 0.0 and not striking)
		if way == EnemyHunt.Way.STRAIGHT:
			_go = to / d
		elif way == EnemyHunt.Way.WAIT:
			_since[i] = _clock  # not lost: waiting
			_top = -INF  # nor over the others
			if _hunt.stays(p, _go, dist):
				_go = Vector3.ZERO
		elif way == EnemyHunt.Way.CLING:
			_marks |= EnemyMover.CLING
			_by_wall = _hunt.wall_by(peer)
		elif way == EnemyHunt.Way.LEAP:
			todo |= LEAP
	# It does not walk after one that stands on its own back.
	if at.y > p.y + EnemyWorld.BACK_UNDER and dist < _radius[i] + BackField.MERGE \
			and absf(at.y - p.y - _enemies.height_of(i)) < EnemyWorld.BACK_UNDER and _enemies._on_a_back(peer):
		_go = Vector3.ZERO
	return todo


## Whether something is in the way of enemy i to `at`, looked at anew every LOOK_EVERY steps (EnemyWorld._look).
func _looks_round(i: int, t: int, p: Vector3, at: Vector3, peer: int) -> bool:
	if _step_count < _look_at[i]:
		return _follow[i] == 1
	if _straight[i] == 0:
		_probe_way(i, t, p, at)
	var round_it := _enemies._look(i, _defs[t], p, at, peer)
	_straight[i] = 0
	return round_it


## Whether what enemy i shoots gets to `at`. If not it looks again soon. Checked from its centre: where the shot will leave
## from is only known once it faces its target.
func _has_shot(i: int, t: int, peer: int, at: Vector3) -> bool:
	if _shot_type[t] < 0:
		return false
	if _enemies._shot(_enemies.center_of(i), at, _shots[_shot_type[t]], _sides.size_of(peer)) != Vector3.ZERO:
		return true
	_attack_cd[i] = EnemyWorld.NO_SHOT_RETRY
	return false


## The way on from the path field, ZERO if there is none (yet).
func _field_way(t: int, p: Vector3, peer: int) -> Vector3:
	asked[Vector2i(t, peer)] = true
	return _nav.direction(t, p, peer) if _by_call else _nav.direction_now(t, p, peer)


## SwarmMind.way_of. Between two thoughts it is not called.
func _swarm_way(crew: int, i: int, p: Vector3, to: Vector3, dist: float) -> Vector3:
	if _step_count >= _steer_at[i] or _by_call:
		return _mind.way_of(_mind.swarms[_least + crew], i, p, to, dist)
	var d := maxf(dist, 0.001)
	var m := _steered[i]
	return Vector3((to.x * m.x - to.z * m.y) / d, 0.0, (to.z * m.x + to.x * m.y) / d)


## Looks down the straight way for one on foot: what EnemyWorld._look will want to know.
func _probe_way(i: int, t: int, p: Vector3, at: Vector3) -> void:
	_straight[i] = 0 if _by_call or _walks[t] == 0 else (2 if _blocked(t, p, at) else 1)


## SwarmNav.blocked, by the tables.
func _blocked(t: int, p: Vector3, to: Vector3) -> bool:
	if _by_call:
		return _nav.blocked(_defs[t], p, to)
	var flat := Vector2(to.x - p.x, to.z - p.z)
	var dist := flat.length()
	if dist < 1.0 or dist > SwarmNav.RANGE:
		return false
	if _probe(p, flat, dist, _rise[t]):
		return true
	if _wide[t] == 0.0:
		return false
	var side := Vector2(-flat.y, flat.x) / dist * _wide[t]
	var offset := Vector3(side.x, 0.0, side.y)
	return _probe(p + offset, flat, dist, _rise[t]) or _probe(p - offset, flat, dist, _rise[t])


## SwarmNav._probe.
func _probe(p: Vector3, flat: Vector2, dist: float, rise: float) -> bool:
	var n := ceili(dist / SwarmNav.PROBE)
	var dx := flat.x / n / Level.HCELL
	var dz := flat.y / n / Level.HCELL
	var side := _side_cells
	var x := (p.x + _half) / Level.HCELL
	var z := (p.z + _half) / Level.HCELL
	var y := p.y
	for k in n:
		x += dx
		z += dz
		if x < 0.0 or z < 0.0 or x >= side or z >= side:
			return true
		var c := int(z) * side + int(x)
		var h := _heights[c]
		if h - y > rise or (_vaulted and _vault[c] - h < Level.PASSAGE):
			return true
		y = h
	return false


## Those that take the cheap step now, and where everybody was before they do.
func take_turn(slots: PackedInt32Array, was: PackedVector3Array) -> void:
	_slots = slots
	_pos_was = was


## The enemies _slots[from .. to - 1] take the cheap step, or, where that is not enough, make up their minds like the
## others. On any thread.
func creep(from: int, to: int) -> void:
	for k in range(from, to):
		var i := _slots[k]
		if _alive[i] == 0 or _gen[i] != _whose[i]:
			continue
		if _tossed[i] == 0 and _hold_time[i] <= 0.0 and _wear(i, _dt[i], false) and not _creep(i):
			_decide(i, false)


## A step of enemy i that is deep in a horde, or in a swarm that is on its way: along the straight line or the path field,
## away from full squares and out of the bodies it would sink into. Those that creep in the same turn see each other where
## they were. False if the ground there is not plain.
func _creep(i: int) -> bool:
	var p := _pos[i]
	if _carrier[i] >= 0 or absf(p.y - _level.height_at(p.x, p.z)) > 0.05:
		return false
	var t := _etype[i]
	var edt := _dt[i]
	var at := _at[i]
	var crew := _crew[i]
	var to := Vector2(at.x - p.x, at.z - p.z)
	var dist := maxf(to.length(), 0.001)
	var way := to / dist
	if _step_count >= _look_at[i]:
		_look_at[i] = _step_count + (EnemyWorld.LOOK_EVERY if crew >= 0 and _stuck_swarms[crew] == 1 else EnemyWorld.LOOK_EVERY * 3)
		_follow[i] = 1 if _blocked(t, p, at) else 0
	if _follow[i] == 1:
		var round_it := _field_way(t, p, _peer[i])
		if round_it != Vector3.ZERO:
			if crew >= 0:
				round_it = SwarmMind.lane(i, round_it, _clock)
			way = Vector2(round_it.x, round_it.z)
	elif crew >= 0:
		var own := _swarm_way(crew, i, p, Vector3(to.x, 0.0, to.y), dist)
		way = Vector2(own.x, own.z)
	var w := _grid_w
	var half := _world_half
	var cx := clampi(floori((p.x + half) / EnemyWorld.CELL), 1, w - 2)
	var cz := clampi(floori((p.z + half) / EnemyWorld.CELL), 1, w - 2)
	var c := cz * w + cx
	var here := _crowd[c]
	var lean := Vector2(_crowd[c - 1] - _crowd[c + 1], _crowd[c - w] - _crowd[c + w]) * EnemyWorld.HORDE_SPREAD
	if here > EnemyWorld.HORDE_CELL_CAP + 1:
		lean += Vector2.from_angle(i * 2.4)  # packed in: each its own way out
	var v := _vel[i]
	var blend := clampf(edt * 8.0, 0.0, 1.0)
	var ground_pace := 1.0 if _dry and _any_ground[t] == 1 else _enemies.pace_at(_defs[t], p)
	var steer := (way + lean).limit_length(1.0) * _speed[i] * _fx_speed[i] * ground_pace
	var hv := Vector2(v.x, v.z).lerp(steer, blend)
	var np := Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)
	var to_cell := clampi(floori((np.z + half) / EnemyWorld.CELL), 1, w - 2) * w \
		+ clampi(floori((np.x + half) / EnemyWorld.CELL), 1, w - 2)
	if to_cell != c and _crowd[to_cell] >= 1 + (to_cell & 1) and _crowd[to_cell] >= here - 1:
		# Full ahead: along the one axis that is not, else it waits its turn.
		var cell_x := c + (posmod(to_cell, w) - cx)
		var cell_z := c + (int(float(to_cell) / w) - cz) * w
		if cell_x != c and _crowd[cell_x] < 1 + (cell_x & 1):
			np.z = p.z
			hv.y = 0.0
			to_cell = cell_x
		elif cell_z != c and _crowd[cell_z] < 1 + (cell_z & 1):
			np.x = p.x
			hv.x = 0.0
			to_cell = cell_z
		else:
			np = p
			hv = Vector2.ZERO
			to_cell = c
	# Out of the bodies it would sink into: not all of them are looked at, only the first two of the square it goes to (four
	# where that one is packed) and the first of the two beside it that it is nearest.
	var fx := np.x + half
	var fz := np.z + half
	var beside_x := to_cell + (1 if fx - floorf(fx) > 0.5 else -1)
	var beside_z := to_cell + (w if fz - floorf(fz) > 0.5 else -w)
	for square in 3:
		var j := _head[to_cell if square == 0 else (beside_x if square == 1 else beside_z)]
		var looks := 1 if square > 0 else (4 if _crowd[to_cell] > EnemyWorld.HORDE_CELL_CAP else 2)
		while j >= 0 and looks > 0:
			if j != i:
				looks -= 1
				var q := _pos_was[j]
				var dx := np.x - q.x
				var dz := np.z - q.z
				var min_d := (_radius[i] + _radius[j]) * (1.0 - _overlap)
				var l2 := dx * dx + dz * dz
				if l2 < min_d * min_d:
					if l2 < 0.0001:  # on the very same spot: each its own way out
						dx = cos(i * 2.4) * 0.01
						dz = sin(i * 2.4) * 0.01
						l2 = 0.0001
					var l := sqrt(l2)
					var deep := minf((min_d - l) * 0.5, EnemyWorld.SET_BACK) / l
					np.x += dx * deep
					np.z += dz * deep
			j = _next[j]
	to_cell = clampi(floori((np.z + half) / EnemyWorld.CELL), 1, w - 2) * w \
		+ clampi(floori((np.x + half) / EnemyWorld.CELL), 1, w - 2)
	var h := _level.height_at(np.x, np.z)
	if absf(h - p.y) > EnemyWorld.HORDE_FLAT \
			or absf(_level.height_at((p.x + np.x) * 0.5, (p.z + np.z) * 0.5) - p.y) > EnemyWorld.HORDE_FLAT:
		return false
	if to_cell != c:
		crossed.append(c)
		crossed.append(to_cell)
	np.y = h
	_pos[i] = np
	_vel[i] = Vector3(hv.x, 0.0, hv.y)
	_moved[i] = np - p
	_attack_cd[i] -= edt * _fx_attack[i] * _haste[i]
	if crew >= 0 and SwarmMind.faces(_chosen[crew] - 1):
		_yaw[i] = atan2(-to.x, -to.y)
	elif hv.length_squared() > 0.01:
		_yaw[i] = atan2(-hv.x, -hv.y)
	return true
