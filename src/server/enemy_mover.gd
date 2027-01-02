class_name EnemyMover
extends RefCounted
## Server: the way of the enemies' bodies in one step: out of each other, round what holds them up, over walls and backs,
## through the air. Where each wants to go is decided first (EnemyThinker, orders); then they move, many at once
## (TURNS), shared out among the server's cores (ServerCores), a mover to each.
##
## So that nothing depends on how many share the work, an enemy sees those who move with it where they were before (_pos_was
## and the like), and writes only what is its own. A mover calls no hooks, throws no dice and touches no nodes. What it has
## to say about others (dues, asked) it hands back, and EnemyWorld sees to it in the order of the slots.
##
## Threads that reach for the same array through another object, or put it into a variable of their own, wait for each
## other, so every array is held here (take()) and used straight from here, and what an EnemyDef says is read from tables
## by type.

## Written into orders.flags.
const STUNNED := 1
## It cannot walk, stunned or rooted.
const STILL := 2
## It lets go of the pile it is on and drops onto its target.
const DROP := 4
## Near enough to a player that it looks for its neighbours every step if it touches any.
const CLOSE := 8
## It goes along the wall its prey hangs on.
const CLING := 16
## It is after somebody: a flyer rises to the height of its target.
const CHASES := 32

## In how many turns the enemies of a share move. In a single one two step into the same gap, and a crowd sinks into itself;
## in four it is hardly deeper than when they go one by one (docs/performance.md).
const TURNS := 4


## By type, read anew each step (a mod may change an EnemyDef).
class Kinds:
	extends RefCounted

	var fly_height := PackedFloat64Array()
	var jump_height := PackedFloat64Array()
	var hop := PackedFloat64Array()
	var reach := PackedFloat64Array()
	var climbs := PackedByteArray()
	## Whether its reach grows with its body: not that of one that shoots.
	var bites := PackedByteArray()
	## For SwarmNav.blocked: whether it goes on foot (and is no archer, who asks for a clear shot), how high a step of the
	## ground it takes, and how much room it needs on both sides (0: none).
	var walks := PackedByteArray()
	var rise := PackedFloat64Array()
	var wide := PackedFloat64Array()
	## Whether a mod decides for it (EnemyDef.behavior): 1 on the main thread, 2 on any; how far one that shoots keeps off; the pause between attacks; what
	## it shoots (ProjectileWorld.defs, -1: nothing); and whether water is nothing to it.
	var behaves := PackedByteArray()
	var behaviors: Array[Callable] = []
	var keep := PackedFloat64Array()
	var cooldown := PackedFloat64Array()
	var shot := PackedInt32Array()
	var any_ground := PackedByteArray()

	## by_call: a mod changes what is shared (ServerCores.changed), so that every behaviour is asked on the main thread.
	func read(defs: Array[EnemyDef], shots: Dictionary, by_call: bool = false) -> void:
		for of: Variant in [fly_height, jump_height, hop, reach, climbs, bites, walks, rise, wide, behaves, keep, cooldown, shot,
				any_ground, behaviors]:
			of.resize(defs.size())
		for t in defs.size():
			var def := defs[t]
			fly_height[t] = def.fly_height
			jump_height[t] = def.jump_height
			hop[t] = def.hop
			reach[t] = def.attack_range
			climbs[t] = 1 if def.climbs else 0
			bites[t] = 1 if def.projectile == "" else 0
			walks[t] = 1 if def.projectile == "" and def.fly_height <= 0.0 else 0
			rise[t] = SwarmNav.CLIMB_STRAIGHT if def.climbs else SwarmNav.rise_of(def)
			wide[t] = def.radius * 0.7 if SwarmNav.widen_of(def) != 0 else 0.0
			behaviors[t] = def.behavior
			behaves[t] = 0 if not def.behavior.is_valid() else (2 if not by_call and def.thinks_apart() else 1)
			keep[t] = def.preferred_range if def.preferred_range > 0.0 else def.attack_range * 0.7
			cooldown[t] = def.attack_cooldown
			shot[t] = shots.get(def.projectile, -1)
			any_ground[t] = 1 if def.water.is_empty() else 0


## Where each enemy wants to go in this step, by slot.
class Orders:
	extends RefCounted

	## By the turn they move in; marked[i] is the turn of enemy i from 1 on, 0 for one that does not move.
	var turns: Array[PackedInt32Array] = []
	var marked := PackedInt32Array()
	var gen := PackedByteArray()
	var flags := PackedByteArray()
	var every := PackedByteArray()
	var peer := PackedInt32Array()
	var dt := PackedFloat64Array()
	var desired := PackedVector3Array()
	var facing := PackedVector3Array()
	## Whom it is after, or itself.
	var at := PackedVector3Array()
	## The highest back it may climb.
	var max_top := PackedFloat64Array()
	## How fast the ground there lets it walk.
	var pace := PackedFloat32Array()
	var wall := PackedVector2Array()

	func fit(size: int) -> void:
		for of: Variant in [marked, gen, flags, every, peer, dt, desired, facing, at, max_top, pace, wall]:
			of.resize(size)
		while turns.size() < TURNS * NetConst.ENEMY_TICK_EVERY:
			turns.append(PackedInt32Array())

	func add(i: int) -> void:
		var turn := i % turns.size()
		turns[turn].append(i)
		marked[i] = turn + 1

	func done() -> void:
		for turn in turns.size():
			for i in turns[turn]:
				marked[i] = 0
			turns[turn] = PackedInt32Array()


## For EnemyWorld, after all have moved: what a wide body leaves the narrower ones it sinks into to do ([slot, by, x, z]
## each), and the path fields that were asked for ([type, peer]).
var dues: Array = []
var asked: Array = []

## Of the orders and the kinds.
var _slots: PackedInt32Array
var _marked: PackedInt32Array
var _turn := 0
var _order_gen: PackedByteArray
var _flags: PackedByteArray
var _every: PackedByteArray
var _peer: PackedInt32Array
var _dt: PackedFloat64Array
var _want: PackedVector3Array
var _facing: PackedVector3Array
var _at: PackedVector3Array
var _max_top: PackedFloat64Array
var _ground_pace: PackedFloat32Array
var _wall: PackedVector2Array
var _fly_height: PackedFloat64Array
var _jump_height: PackedFloat64Array
var _hop: PackedFloat64Array
var _reach: PackedFloat64Array
var _climbs: PackedByteArray
var _bites: PackedByteArray
var _nav: SwarmNav
var _level: Level
## Whether the level lies under a vault (Level.vault): nobody steps into its rock.
var _vaulted := false
## The void's line (LevelGenerator.Layout.abyss), -INF without one.
var _line := -INF
## As they were before anyone moved.
var _pos_was: PackedVector3Array
var _vel_was: PackedVector3Array
var _carrier_was: PackedInt32Array
## ... and where those that move now are going by themselves (look_ahead); the others stay.
var _ahead: PackedVector3Array
var _moved_was: PackedVector3Array
var _stuck_was: PackedByteArray
## EnemyWorld's own arrays, by slot: of the first ones only what is the enemy's own is written, the rest is only read.
var _pos: PackedVector3Array
var _vel: PackedVector3Array
var _yaw: PackedFloat32Array
var _carrier: PackedInt32Array
var _moved: PackedVector3Array
var _follow: PackedByteArray
var _jump_cd: PackedFloat32Array
var _shoved: PackedFloat32Array
var _stuck: PackedByteArray
var _side: PackedByteArray
var _calm: PackedByteArray
var _sep: PackedVector3Array
var _held: PackedInt32Array
var _due_by: PackedInt32Array
var _due_x: PackedFloat64Array
var _due_z: PackedFloat64Array
var _under: PackedByteArray
var _tactic: PackedByteArray
var _think_at: PackedInt32Array
var _alive: PackedByteArray
var _gen: PackedByteArray
var _etype: PackedInt32Array
var _tossed: PackedByteArray
var _hold_time: PackedFloat32Array
var _appearing: PackedFloat32Array
var _speed: PackedFloat32Array
var _fx_speed: PackedFloat32Array
var _lift: PackedFloat32Array
var _body_scale: PackedFloat32Array
var _radius: PackedFloat64Array
var _height: PackedFloat64Array
var _weight: PackedFloat64Array
var _mass: PackedFloat64Array
var _head: PackedInt32Array
var _next: PackedInt32Array
var _grid_w := 0
var _half := 0.0
var _widest := 0.0
var _overlap := 0.0
var _spire_over := 0.0
var _gravity := 0.0
var _step_count := 0
## What _separation found for the enemy being moved besides the push: how far to set it back out of the bodies it sinks
## into, and the body ahead of it that holds it up (-1: none).
var _shift_x := 0.0
var _shift_z := 0.0
## ... and how far it gives way to the one it sinks deepest into the way it presses: 1 it stops pressing on, 0 not at all.
var _give := 0.0
## ... and how that one moves: it may be followed as fast as it leaves.
var _flee := Vector3.ZERO
var _held_by := -1
## Set by _scan_bodies for the enemy being moved: the highest back under where it steps (its top no more
## than BODY_STEP above its feet) and the enemy in its way it could climb or leap onto; -1 for none.
var _foot := -1
var _block := -1


## What movers write to in EnemyWorld.
static func written(e: EnemyWorld) -> Array:
	return [e.pos, e.vel, e.yaw, e.carrier, e.moved, e.follow, e.jump_cd, e.shoved, e._stuck, e._side, e._calm, e._sep,
		e._held, e._due_by, e._due_x, e._due_z, e.hunt.under, e.tactics.use, e.tactics.think_at]


## Takes hold of the match before a step's first turn.
func take(e: EnemyWorld) -> void:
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
	_ground_pace = o.pace
	_wall = o.wall
	_fly_height = e.kinds.fly_height
	_jump_height = e.kinds.jump_height
	_hop = e.kinds.hop
	_reach = e.kinds.reach
	_climbs = e.kinds.climbs
	_bites = e.kinds.bites
	_nav = e.nav
	_level = e.world.level
	_vaulted = _level.has_vault()
	_line = _level.layout.abyss
	_pos = e.pos
	_vel = e.vel
	_yaw = e.yaw
	_carrier = e.carrier
	_moved = e.moved
	_follow = e.follow
	_jump_cd = e.jump_cd
	_shoved = e.shoved
	_stuck = e._stuck
	_side = e._side
	_calm = e._calm
	_sep = e._sep
	_held = e._held
	_due_by = e._due_by
	_due_x = e._due_x
	_due_z = e._due_z
	_under = e.hunt.under
	_tactic = e.tactics.use
	_think_at = e.tactics.think_at
	_alive = e.alive
	_gen = e.gen
	_etype = e.etype
	_tossed = e.tossed
	_hold_time = e.hold_time
	_appearing = e.appearing
	_speed = e.speed
	_fx_speed = e.fx_speed
	_lift = e.tactics.lift
	_body_scale = e.body_scale
	_radius = e._radius
	_height = e._height
	_weight = e._weight
	_mass = e._mass
	_head = e._head
	_next = e._next
	_grid_w = e._grid_w
	_half = e._half
	_widest = e._widest
	_overlap = e._overlap
	_spire_over = e._spire_over
	_gravity = EnemyWorld.GRAVITY * Dials.of("gravity")
	_step_count = e._step_count


## Those that move now, their turn from 1 on, and the match as it is before they do: copies of pos, vel, carrier, moved and
## _stuck, which every mover reads and none writes, and one more of pos for look_ahead().
func take_turn(slots: PackedInt32Array, turn: int, was: Array) -> void:
	dues.clear()
	asked.clear()
	_slots = slots
	_turn = turn
	_pos_was = was[0]
	_vel_was = was[1]
	_carrier_was = was[2]
	_moved_was = was[3]
	_stuck_was = was[4]
	_ahead = was[5]


## Where the enemies _slots[from .. to - 1] are going by themselves, for all to see before any is moved (run). On any
## thread.
func look_ahead(from: int, to: int) -> void:
	for k in range(from, to):
		var i := _slots[k]
		if _alive[i] == 1 and _gen[i] == _order_gen[i] and _tossed[i] == 0 and _hold_time[i] <= 0.0:
			var p := _carried(i)
			if _flags[i] & STILL == 0:
				var edt := _dt[i]
				var blend := clampf(edt * 8.0, 0.0, 1.0)
				var pace := _speed[i] * _fx_speed[i]
				var v := _vel_was[i]
				var to_go := _want[i]
				p.x += (v.x + (to_go.x * pace - v.x) * blend) * edt
				p.z += (v.z + (to_go.z * pace - v.z) * blend) * edt
			_ahead[i] = p


## Where enemy i starts from: one on another moves with it, by as much as that one went in its last step.
func _carried(i: int) -> Vector3:
	var p := _pos_was[i]
	var c := _carrier_was[i]
	if c >= 0 and _alive[c] == 1:
		var by := _moved_was[c]
		var low := p.y
		p += by
		if by.y < 0.0:  # carried down, but not into the ground
			p.y = maxf(p.y, minf(low, _level.height_at(p.x, p.z)))
	return p


## Moves the enemies _slots[from .. to - 1]. On any thread.
func run(from: int, to: int) -> void:
	for k in range(from, to):
		var i := _slots[k]
		# Not one that something has happened to since it was told where to go.
		if _alive[i] == 1 and _gen[i] == _order_gen[i] and _tossed[i] == 0 and _hold_time[i] <= 0.0:
			_move(i)


func _move(i: int) -> void:
	var t := _etype[i]
	var flags := _flags[i]
	var edt := _dt[i]
	var every := _every[i]
	var desired := _want[i]
	var facing := _facing[i]
	var at := _at[i]
	var ground_pace := _ground_pace[i]
	var start := _pos_was[i]
	var p := _carried(i)
	var v := _vel_was[i]
	var still := flags & STILL != 0
	var flies := _fly_height[t] > 0.0
	var climbs := _climbs[t] == 1
	var jumps := _jump_height[t] > 0.0
	var hops := _hop[t] > 0.0

	var c := _carrier_was[i]
	_carrier[i] = -1
	if _peer[i] < 0:
		at = p

	var steer := Vector3.ZERO
	var sep := Vector3.ZERO
	# Who is in the way is looked for where its own movement is taking it, so that it is set back out of them there.
	var blend := clampf(edt * 8.0, 0.0, 1.0)
	var pace := _speed[i] * _fx_speed[i]
	var ahead := _ahead[i]
	if still:
		v = Vector3(0.0, v.y, 0.0)
	_shift_x = 0.0
	_shift_z = 0.0
	_give = 0.0
	_flee = Vector3.ZERO
	_held_by = -1
	# Not for one that gives way to nobody and has no smaller to hand a share to, nor for a jumper on its way over.
	var leaping := (jumps or hops) and v.y != 0.0
	if not leaping and (_weight[i] < EnemyWorld.UNMOVABLE or _radius[i] > EnemyWorld.BIG_RADIUS):
		# Away from every player it is every other step too, however it stands.
		# One of a horde that steps only every few steps looks every time it does.
		if every > 1 or (_calm[i] == 0 and flags & CLOSE != 0) or (i + _step_count) & 1 == 0:
			sep = _separation(i, c, ahead, desired)
			_calm[i] = 1 if absf(_shift_x) + absf(_shift_z) < EnemyWorld.SHUFFLE else 0
			_sep[i] = sep
			_held[i] = _held_by
		else:
			sep = _sep[i]
			var held := _held[i]
			if held >= 0 and _alive[held] == 1:
				_held_by = held
	var by := _due_by[i]
	if by >= 0:
		# What a wider one handed it: not to one that has leapt off since.
		if not leaping and _weight[i] < EnemyWorld.UNMOVABLE:
			_shift_x += _due_x[i]
			_shift_z += _due_z[i]
			_give = 1.0
			# The wider one may be in its way, too far off for its own search to have seen.
			if _held_by < 0 and _alive[by] == 1 and _holds_up(by, p, desired, _speed[i]):
				_held_by = by
		_due_by[i] = -1
		_due_x[i] = 0.0
		_due_z[i] = 0.0
	if not still:
		if _held_by >= 0 and not flies and not climbs and not jumps and not hops:
			desired = _round(i, p, desired, _held_by, at)
		_stuck[i] = 1 if _held_by >= 0 else 0
		steer = (desired + sep * 1.5).limit_length(1.0) * pace * ground_pace
	var hv := Vector2(v.x, v.z).lerp(Vector2(steer.x, steer.z), blend)
	# A jumper in the air keeps the line of its leap.
	if leaping and not flies:
		hv = Vector2(v.x, v.z)
	var np := Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)
	if _shift_x != 0.0 or _shift_z != 0.0:
		# No deeper than _separation found it may be where it looked, however it got to stepping since.
		var out := Vector2(_shift_x, _shift_z)
		var far_out := out.length()
		out /= far_out
		var short := out.dot(Vector2(ahead.x - np.x, ahead.z - np.z)) + minf(far_out, EnemyWorld.SET_BACK * every)
		if short > 0.0:
			np = _set_back(flies, p, np, out * short)
			# What it is set back from it does not go on pressing into: a jammed crowd would be squeezed together.
			# Relative to the other: one walking off is followed at its own pace, not stopped behind.
			hv -= out * minf(hv.dot(out) - minf(_flee.x * out.x + _flee.z * out.y, 0.0), 0.0) * _give
			# Jammed, it stands rather than shifting about by a finger's breadth.
			if (np.x - p.x) * (np.x - p.x) + (np.z - p.z) * (np.z - p.z) < EnemyWorld.SHUFFLE * EnemyWorld.SHUFFLE:
				np.x = p.x
				np.z = p.z
	_foot = -1
	_block = -1
	# One that only hops looks for bodies when one holds it up or it is on one.
	if climbs or jumps or (hops and (_held_by >= 0 or c >= 0 or v.y != 0.0)):
		# Bodies matter while one holds it up or the crowd presses it back, and while it is up on something.
		var pressed := _held_by >= 0 or (desired != Vector3.ZERO and sep.dot(desired) < -EnemyWorld.PRESSED)
		var ground := _level.height_at(p.x, p.z)
		if flags & DROP == 0 and (pressed or c >= 0 or p.y > ground + 0.05):
			_scan_bodies(i, p, np, Vector3(desired.x, 0.0, desired.z).normalized(), ground, c, _max_top[i])
	var faced := _yaw[i]
	# Several steps' worth of time is walked in short stretches, so that no wall is stepped over.
	var parts := 1
	if every > 1:
		parts = clampi(ceili(hv.length() * edt / EnemyWorld.HORDE_STRIDE), 1, EnemyWorld.HORDE_DEEP_EVERY)
		if parts > 1:
			edt /= parts
			np = Vector3(p.x + (np.x - p.x) / parts, p.y, p.z + (np.z - p.z) / parts)
	for part in parts:
		if part > 0:
			p = _pos[i]
			v = _vel[i]
			hv = Vector2(v.x, v.z)
			np = Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)
			_foot = -1
			_block = -1
			_shift_x = 0.0
			_shift_z = 0.0
		if flies:
			_fly(i, t, p, np, hv, edt, flags)
			if facing != Vector3.ZERO:
				_yaw[i] = atan2(-facing.x, -facing.z)
		elif flags & CLING != 0:
			_cling(i, p, at, _wall[i], pace, edt)
		elif climbs:
			if _under[i] == 0 or not _walk_under(i, p, np, hv):
				_climb(i, p, np, hv, v, 0.0 if flags & STUNNED != 0 else pace * ground_pace, edt, facing, at)
		else:
			_walk(i, t, p, np, hv, v, edt, facing, flags & STUNNED != 0)
	if _shoved[i] > 0.0:
		_shoved[i] -= edt
		if facing == Vector3.ZERO:
			_yaw[i] = faced
	# However it got there (off a back, carried on one, set back out of a neighbour, in a hop): one that stood over firm
	# ground and was not shoved does not end its step over a void.
	if _line > -INF and not flies and _shoved[i] <= 0.0:
		var end := _pos[i]
		if _level.height_at(end.x, end.z) < _line and _level.height_at(start.x, start.z) >= _line:
			_pos[i] = Vector3(start.x, end.y, start.z)
			_vel[i] = Vector3(0.0, _vel[i].y, 0.0)
			_carrier[i] = -1
	_moved[i] = _pos[i] - start


## Push away from the neighbours it touches, for the steering. Bodies one above the other (a rider on a back, a flyer
## over the crowd) do not push each other. Also sets _shift_x/_shift_z (how far enemy i, about to be at `p`, is to be set
## back out of those it sinks into past the tolerance: its share by weight, the rest is theirs when they move) and
## _held_by: the nearest one in the way it wants to go (`desired`) that is slower than it wants to be. on: the enemy
## whose back it stands on.
func _separation(i: int, on: int, p: Vector3, desired: Vector3) -> Vector3:
	var radius := _radius[i]
	var push_x := 0.0
	var push_z := 0.0
	var weight := _weight[i]
	# Set back a little further than the tolerance: they go on pressing while they are being moved apart.
	var keep := 1.0 - _overlap * EnemyWorld.AIM
	var big := radius > EnemyWorld.BIG_RADIUS
	var most := EnemyWorld.MAX_NEIGHBORS * 4 if big else EnemyWorld.MAX_NEIGHBORS
	var heading := Vector2(desired.x, desired.z)
	var wants := heading != Vector2.ZERO
	if wants:
		heading = heading.normalized()
	var hold := _speed[i] * EnemyWorld.HOLDING_UP
	var nearest := INF
	var low := p.y + 0.05
	var high := p.y + _height[i] - 0.05
	var cx := floori((p.x + _half) / EnemyWorld.CELL)
	var cz := floori((p.z + _half) / EnemyWorld.CELL)
	var x0 := cx - 1
	var x1 := cx + 2
	var z0 := cz - 1
	var z1 := cz + 2
	if big or _widest != 0.0:
		# Among wide ones only the cells within reach: a wider span all round would be twice as many.
		var reach := (radius + minf(radius, EnemyWorld.BIG_REACH)) * keep
		if _widest != 0.0:
			reach = maxf(reach, radius + _widest)
		reach = minf(reach, EnemyWorld.MAX_SPAN * EnemyWorld.CELL)
		x0 = floori((p.x - reach + _half) / EnemyWorld.CELL)
		x1 = floori((p.x + reach + _half) / EnemyWorld.CELL) + 1
		z0 = floori((p.z - reach + _half) / EnemyWorld.CELL)
		z1 = floori((p.z + reach + _half) / EnemyWorld.CELL) + 1
	var checked := 0
	var deepest := 0.0
	for z in range(maxi(z0, 0), mini(z1, _grid_w)):
		for x in range(maxi(x0, 0), mini(x1, _grid_w)):
			var j := _head[z * _grid_w + x]
			while j >= 0:
				var q := _ahead[j]
				var dx := p.x - q.x
				var dz := p.z - q.z
				var min_d := radius + _radius[j]
				var l2 := dx * dx + dz * dz
				# Most are not touching: out before anything else is looked at.
				if l2 >= min_d * min_d or j == i or q.y >= high or q.y + _height[j] <= low or _weight[j] < 0.0 \
						or j == on or _carrier_was[j] == i or _alive[j] == 0:
					j = _next[j]
					continue
				var theirs := _weight[j]
				var other := _radius[j]
				if l2 < 0.0001:  # on the very same spot: each its own way out
					dx = cos(i * 2.4) * 0.01
					dz = sin(i * 2.4) * 0.01
					l2 = 0.0001
				var l := sqrt(l2)
				# By the squares of the weights: a heavy one hardly gives way to a light one.
				var share := theirs * theirs / (weight * weight + theirs * theirs) if weight < EnemyWorld.UNMOVABLE else 0.0
				# One much heavier than another does not steer out of its way: it shoves it aside.
				var shoves_it := weight > theirs * EnemyWorld.SHOVES
				if not shoves_it:
					var soft := (min_d - l) / min_d / l * share * 2.0
					push_x += dx * soft
					push_z += dz * soft
				var deep := (min_d * keep - l) / l
				if deep > 0.0:
					# More than its share of one that moves in another step and leaves some of its own undone; two that move
					# at once do a share each. A wider one that this one may not find in its own search hands it its share
					# itself.
					if other <= EnemyWorld.BIG_RADIUS or other <= radius:
						var mine := share if _marked[j] == _turn else minf(share * EnemyWorld.OVERSHOOT, 1.0)
						if not shoves_it:
							_give = maxf(_give, minf(share * 2.0, 1.0))
							if deep > deepest:
								deepest = deep
								_flee = _vel_was[j]
						_shift_x += dx * deep * mine
						_shift_z += dz * deep * mine
					if big and other < radius and theirs < EnemyWorld.UNMOVABLE:
						var part := 1.0 - share if weight < EnemyWorld.UNMOVABLE else 1.0
						dues.append([j, i, dx * deep * part, dz * deep * part])
				if wants and l < nearest and -(dx * heading.x + dz * heading.y) > l * EnemyWorld.AHEAD_COS \
						and _vel_was[j].x * heading.x + _vel_was[j].z * heading.y < hold:
					nearest = l
					_held_by = j
				checked += 1
				if checked >= most:
					return Vector3(push_x, 0.0, push_z)
				j = _next[j]
	return Vector3(push_x, 0.0, push_z)


## Where one at `p` about to step to `np` ends up once set back out of others by `shift`: not into a wall or off the map.
func _set_back(flies: bool, p: Vector3, np: Vector3, shift: Vector2) -> Vector3:
	var x := np.x + shift.x
	var z := np.z + shift.y
	if flies:
		return Vector3(x, np.y, z)
	if _level.height_at(x, z) - p.y > EnemyWorld.STEP_UP:
		if _level.height_at(x, np.z) - p.y <= EnemyWorld.STEP_UP:
			return Vector3(x, np.y, np.z)
		if _level.height_at(np.x, z) - p.y <= EnemyWorld.STEP_UP:
			return Vector3(np.x, np.y, z)
		return np
	return Vector3(x, np.y, z)


## Whether enemy j is in the way of one at `p` that wants to go `desired` at `pace` m/s: ahead of it and slower.
func _holds_up(j: int, p: Vector3, desired: Vector3, pace: float) -> bool:
	var heading := Vector2(desired.x, desired.z).normalized()
	var off := Vector2(_pos_was[j].x - p.x, _pos_was[j].z - p.z)
	return heading != Vector2.ZERO and off.dot(heading) > off.length() * EnemyWorld.AHEAD_COS \
		and _vel_was[j].x * heading.x + _vel_was[j].z * heading.y < pace * EnemyWorld.HOLDING_UP


## The way enemy i goes while `held` is in its way and it can neither climb nor leap it: past its side, always the same
## side once it has chosen. It walks on into one much lighter (which gives way), and behind one that is itself held up, or
## has got to the target it is after (`at`), it waits its turn.
func _round(i: int, p: Vector3, desired: Vector3, held: int, at: Vector3) -> Vector3:
	if _mass[i] > _mass[held] * EnemyWorld.SHOVES:
		return desired
	var t := _etype[held]
	var near := _reach[t] * (_body_scale[held] if _bites[t] == 1 else 1.0) + EnemyWorld.NEARLY
	var there := _pos_was[held]
	if _stuck_was[held] == 1 or (at != p and Vector2(at.x - there.x, at.z - there.z).length_squared() < near * near):
		return desired
	var side := Vector3(-desired.z, 0.0, desired.x)
	if _side[i] == 0:
		var off := (p - there).dot(side)
		_side[i] = (1 if off > 0.0 else 2) if absf(off) > 0.05 else 1 + (i & 1)
	return (desired * 0.3 + side * (1.0 if _side[i] == 1 else -1.0)).limit_length(maxf(desired.length(), 0.001))


## Looks at the enemies round one that climbs or jumps, about to step from `p` to `np` heading along
## `heading` (flat, or zero), and sets _foot (the highest back under np it can stand on) and _block (the
## highest enemy touching it ahead whose back is above its feet: one to climb or leap onto). Flyers are not
## ground, nor is anything riding on this enemy or on its way up (climbing a side, leaping: whatever rode
## on it would go up with it); a body that keeps ahead of it is no obstacle, and a pile above PILE_MAX
## over `ground` is not climbed, nor one whose back is above `max_top`.
## A back is stood on with the feet over its middle, but the one it was already on or climbing (`held`)
## holds it as long as the two touch: it gets from the side onto the back, and walks off its rim.
func _scan_bodies(i: int, p: Vector3, np: Vector3, heading: Vector3, ground: float, held: int, max_top: float) -> void:
	var foot_top := -INF
	var block_top := -INF
	var cx := clampi(floori((np.x + _half) / EnemyWorld.CELL), 0, _grid_w - 1)
	var cz := clampi(floori((np.z + _half) / EnemyWorld.CELL), 0, _grid_w - 1)
	var checked := 0
	var hold := _speed[i] * _fx_speed[i] * EnemyWorld.HOLDING_UP
	var radius := _radius[i]
	# How many cells round it to look for others that touch it: more among giants.
	var span := EnemyWorld.BODY_CELLS if _widest == 0.0 \
		else clampi(ceili((radius + _widest) / EnemyWorld.CELL), EnemyWorld.BODY_CELLS, EnemyWorld.MAX_SPAN)
	for z in range(maxi(cz - span, 0), mini(cz + span + 1, _grid_w)):
		for x in range(maxi(cx - span, 0), mini(cx + span + 1, _grid_w)):
			var j := _head[z * _grid_w + x]
			while j >= 0:
				if j != i and _alive[j] == 1 and _carrier_was[j] != i and _vel_was[j].y <= 0.01 and _appearing[j] <= 0.0:
					var q := _pos_was[j]
					var top := q.y + _height[j]
					var wide := _radius[j]
					var dx := q.x - np.x
					var dz := q.z - np.z
					var d2 := dx * dx + dz * dz
					var stand := wide + radius * (1.0 if j == held else 0.5)
					if top <= p.y + EnemyWorld.BODY_STEP:
						if d2 < stand * stand and top > foot_top:
							foot_top = top
							_foot = j
					elif heading != Vector3.ZERO and top > block_top and q.y <= p.y + EnemyWorld.STEP_UP \
							and top - ground <= EnemyWorld.PILE_MAX and top <= max_top \
							and _vel_was[j].x * heading.x + _vel_was[j].z * heading.z < hold:
						var touch := wide + radius
						var fx := q.x - p.x
						var fz := q.z - p.z
						var fl := sqrt(fx * fx + fz * fz)
						# Of two that go at each other in one step only the first climbs.
						if d2 < touch * touch and fl > 0.001 and (fx * heading.x + fz * heading.z) / fl >= EnemyWorld.AHEAD_COS \
								and not (j < i and _marked[j] == _turn and _want[j].x * heading.x + _want[j].z * heading.z < 0.0):
							block_top = top
							_block = j
					checked += 1
					if checked >= EnemyWorld.BODY_NEIGHBORS:
						return
				j = _next[j]


## Height of the back of enemy j.
func _top(j: int) -> float:
	return _pos_was[j].y + _height[j]


## Ground movement: a step higher than STEP_UP is a wall, water is waded through, and what is above
## the ground falls. A jumper (EnemyDef.jump_height) also stands on enemies' backs, and leaps onto a ledge or
## a back in its way that is within its jump height.
func _walk(i: int, t: int, p: Vector3, np: Vector3, hv: Vector2, v: Vector3, edt: float, facing: Vector3,
		stunned: bool) -> void:
	var vy := v.y
	var leap_hv := hv  # what a jumper in the air keeps of its leap while a wall holds it back
	var high := _jump_height[t]
	var hop := _hop[t]
	if high > 0.0 or (hop > 0.0 and (_block >= 0 or vy != 0.0 or _jump_cd[i] > 0.0)):
		_jump_cd[i] -= edt
		if vy == 0.0 and _jump_cd[i] <= 0.0 and not stunned:
			var leap := _leap(i, high, hop, p, hv)
			if leap != Vector3.ZERO:
				_jump_cd[i] = EnemyWorld.JUMP_COOLDOWN
				hv = Vector2(leap.x, leap.z)
				vy = leap.y
				leap_hv = hv
				np = Vector3(p.x + hv.x * edt, p.y, p.z + hv.y * edt)

	# Walls: a step higher than STEP_UP blocks; try sliding along one axis.
	var h := _level.height_at(np.x, np.z)
	if h - p.y > EnemyWorld.STEP_UP:
		var hx := _level.height_at(np.x, p.z)
		var hz := _level.height_at(p.x, np.z)
		if hx - p.y <= EnemyWorld.STEP_UP:
			np.z = p.z
			hv.y = 0.0
			h = hx
		elif hz - p.y <= EnemyWorld.STEP_UP:
			np.x = p.x
			hv.x = 0.0
			h = hz
		else:
			np.x = p.x
			np.z = p.z
			hv = Vector2.ZERO
			h = _level.height_at(p.x, p.z)
	if _vaulted and _level.no_room(p, np.x, np.z, _height[i]):
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
		h = _level.height_at(p.x, p.z)
	# Nobody walks over the edge of a void by itself; one thrown, shoved or in a leap goes over.
	if h < _line and vy == 0.0 and _shoved[i] <= 0.0 and _level.height_at(p.x, p.z) >= _line:
		var along := _along_edge(p, np)
		hv = Vector2(hv.x if along.x != p.x else 0.0, hv.y if along.z != p.z else 0.0)
		np.x = along.x
		np.z = along.z
		h = _level.height_at(np.x, np.z)

	# Ground (for a jumper also the backs of enemies): step up instantly, fall with gravity.
	var on_back := _foot >= 0 and _top(_foot) > h
	if on_back:
		h = _top(_foot)
	if np.y > h + 0.01 or vy > 0.0:
		vy -= _gravity * edt
		np.y = maxf(np.y + vy * edt, h)
		if np.y <= h:
			vy = 0.0
	else:
		np.y = h
		vy = 0.0
	if on_back and vy == 0.0:
		_carrier[i] = _foot
	if vy != 0.0 and (high > 0.0 or hop > 0.0):
		hv = leap_hv
	_pos[i] = np
	_vel[i] = Vector3(hv.x, vy, hv.y)
	if facing != Vector3.ZERO:
		_yaw[i] = atan2(-facing.x, -facing.z)
	elif hv.length_squared() > 0.01:
		_yaw[i] = atan2(-hv.x, -hv.y)


## The step from p towards `np`, which is over the void: along the edge, by the one axis that stays on ground, else
## none.
func _along_edge(p: Vector3, np: Vector3) -> Vector3:
	if _level.height_at(np.x, p.z) >= _line:
		return Vector3(np.x, np.y, p.z)
	if _level.height_at(p.x, np.z) >= _line:
		return Vector3(p.x, np.y, np.z)
	return Vector3(p.x, np.y, p.z)


## A jumper's leap (or the hop of one that only hops over bodies, EnemyDef.hop), as a launch velocity (or ZERO
## for none): onto the back of the enemy in its way (_block), else, for a jumper, up onto a ledge ahead too high to
## step on, if either is within its jump height (or hop). It clears the top by JUMP_CLEAR and lands in the middle of the
## back, or just past the ledge's edge.
func _leap(i: int, high: float, hop: float, p: Vector3, hv: Vector2) -> Vector3:
	var top := -INF
	var land := Vector2.ZERO
	if _block >= 0:
		top = _top(_block)
		land = Vector2(_pos_was[_block].x - p.x, _pos_was[_block].z - p.z)
	elif hv.length_squared() > 0.01 and high > 0.0:
		var dir := hv.normalized()
		var reach := _radius[i] + 0.8
		var h := _level.height_at(p.x + dir.x * reach, p.z + dir.y * reach)
		if h - p.y > EnemyWorld.STEP_UP:
			top = h
			land = dir * reach
	var rise := top - p.y
	if rise <= 0.0 or rise > maxf(high, hop):
		return Vector3.ZERO
	var pull := _gravity
	var up := sqrt(2.0 * pull * (rise + EnemyWorld.JUMP_CLEAR))
	var air := up / pull + sqrt(2.0 * EnemyWorld.JUMP_CLEAR / pull)
	var flat := (land / air).limit_length(_speed[i] * _fx_speed[i] * EnemyWorld.JUMP_SPEED)
	return Vector3(flat.x, up, flat.y)


## Climbing movement: a wall of any height is walked up, a drop of any depth walked down, at walking pace
## and without falling; on a wall the enemy faces it going up and faces away from it going down
## (EnemyView turns it onto the wall). The outer walls of the level still block.
## Another enemy in the way (_scan_bodies) is a wall that moves: it is climbed facing it, carries the climber
## along, and its back is ground. Off a back with no wall beside, the climber drops.
func _climb(i: int, p: Vector3, np: Vector3, hv: Vector2, v: Vector3, pace: float, dt: float, facing: Vector3,
		prey: Vector3) -> void:
	if absf(np.x) > _half - 0.5 or absf(np.z) > _half - 0.5:
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
	var here := _level.height_at(p.x, p.z)
	# On a face right over its prey it climbs down to it, rather than going after the few centimetres between them up
	# the face and back down for ever.
	if prey.y < p.y - EnemyWorld.MELEE_REACH_Y and p.y > here + EnemyWorld.STEP_UP \
			and Vector2(prey.x - p.x, prey.z - p.z).length_squared() < EnemyWorld.OVER_IT:
		var into := _wall_dir(p, p.y - EnemyWorld.STEP_UP)
		if into != Vector2.ZERO:
			hv = -into * pace
			np.x = p.x + hv.x * dt
			np.z = p.z + hv.y * dt
	var ahead := _level.height_at(np.x, np.z)
	# A spire far taller than where its prey is, and not the one it hangs on, is walked round, not gone over, wherever the
	# path field has a clear way on from here.
	if ahead > p.y + EnemyWorld.STEP_UP and p.y <= here + EnemyWorld.STEP_UP and ahead > prey.y + _spire_over \
			and _level.stacked_at(np.x, np.z) and Vector2(prey.x - np.x, prey.z - np.z).length_squared() > EnemyWorld.SPIRE_HANG * EnemyWorld.SPIRE_HANG \
			and _way_past(i, p):
		_follow[i] = 1
		# This step goes on along the side, where it only clips a corner.
		if _level.height_at(np.x, p.z) <= p.y + EnemyWorld.STEP_UP:
			np.z = p.z
			hv.y = 0.0
		elif _level.height_at(p.x, np.z) <= p.y + EnemyWorld.STEP_UP:
			np.x = p.x
			hv.x = 0.0
		else:
			np.x = p.x
			np.z = p.z
			hv = Vector2.ZERO
		ahead = _level.height_at(np.x, np.z)
	elif p.y > here + EnemyWorld.STEP_UP:
		# On a face and still making for it: a short step at a slant does not reach into it, yet it is not to let go.
		# Not for one that goes on far over the prey, unless it is a spire: that is a roof over it.
		var into := _wall_dir(p, p.y)
		if into != Vector2.ZERO and hv.dot(into) > 0.0:
			var x := p.x + into.x * Level.HCELL
			var z := p.z + into.y * Level.HCELL
			var face_top := _level.height_at(x, z)
			if face_top <= prey.y + EnemyWorld.STEP_UP or _level.stacked_at(x, z):
				ahead = maxf(ahead, face_top)
	# The wall of a cave runs up into its vault: it is not climbed, the way leads round it.
	if _vaulted and (_level.no_room(p, np.x, np.z, _height[i])
			or (ahead > p.y + EnemyWorld.STEP_UP and _level.ceiling(np.x, np.z, _height[i]) - ahead < _height[i])):
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
		ahead = here
		_follow[i] = 1
	# Nor climbed down into a void.
	if ahead < _line and _shoved[i] <= 0.0 and here >= _line and v.y > -1.0:
		var along := _along_edge(p, np)
		hv = Vector2(hv.x if along.x != p.x else 0.0, hv.y if along.z != p.z else 0.0)
		np.x = along.x
		np.z = along.z
		ahead = _level.height_at(np.x, np.z)
	var floor_y := ahead if _foot < 0 else maxf(ahead, _top(_foot))
	var face := Vector2.ZERO  # where the enemy looks while on a wall
	var vy := NAN  # set while it drops; otherwise the vertical speed is what it climbed
	if ahead > p.y + EnemyWorld.STEP_UP:
		# A wall: up it, staying where it met it.
		face = _wall_dir(p, p.y)
		np = _along_face(p, minf(p.y + pace * dt, ahead), face)
		# It thinks again once it is up (EnemyTactics).
		_tactic[i] = 0
		_think_at[i] = _step_count + EnemyTactics.THINK
	elif _block >= 0:
		# An enemy in the way: up its side, staying where it met it and moving with it.
		var b := _pos_was[_block]
		face = Vector2(b.x - p.x, b.z - p.z)
		np = _along_face(p, minf(p.y + pace * dt, _top(_block)), face.normalized())
		_carrier[i] = _block
	elif floor_y >= p.y - EnemyWorld.STEP_UP:
		# Ground within a step, also the top of a wall it has climbed or the back of an enemy.
		np.y = floor_y
		if floor_y > ahead:
			_carrier[i] = _foot
	elif p.y > here + EnemyWorld.STEP_UP and _wall_dir(p, p.y - EnemyWorld.STEP_UP) != Vector2.ZERO:
		# On a wall, going down it.
		face = -_wall_dir(p, p.y - EnemyWorld.STEP_UP)
		np = _along_face(p, maxf(p.y - pace * dt, here), -face)
	elif p.y <= here + EnemyWorld.STEP_UP:
		# Over an edge: onto the wall below, at the height it was.
		np.y = p.y
	else:
		# Off an enemy's back, nothing to cling to: it drops onto what is below.
		vy = minf(v.y, 0.0) - _gravity * dt
		np.y = maxf(p.y + vy * dt, floor_y)
		if np.y <= floor_y:
			vy = 0.0
	_pos[i] = np
	_vel[i] = Vector3(hv.x, (np.y - p.y) / maxf(dt, 0.001) if is_nan(vy) else vy, hv.y)
	if face != Vector2.ZERO:
		_yaw[i] = atan2(-face.x, -face.y)
	elif facing != Vector3.ZERO:
		_yaw[i] = atan2(-facing.x, -facing.z)
	elif hv.length_squared() > 0.01:
		_yaw[i] = atan2(-hv.x, -hv.y)


## Whether the path field leads on from p to the player by a step that is not itself into a wall.
func _way_past(i: int, p: Vector3) -> bool:
	asked.append([_etype[i], _peer[i]])
	var way := _nav.direction_now(_etype[i], p, _peer[i])
	return way != Vector3.ZERO and _level.height_at(p.x + way.x * Level.HCELL, p.z + way.z * Level.HCELL) <= p.y + EnemyWorld.STEP_UP


## A climber on a face towards `face` (flat, unit length) stays where it met it, at height `y`, but still makes way for
## others along it (_shift), never away from it.
func _along_face(p: Vector3, y: float, face: Vector2) -> Vector3:
	var shift := Vector2(_shift_x, _shift_z).limit_length(EnemyWorld.SET_BACK)
	shift -= face * shift.dot(face)
	if shift == Vector2.ZERO or _level.height_at(p.x + shift.x, p.z + shift.y) > y + EnemyWorld.STEP_UP:
		return Vector3(p.x, y, p.z)
	return Vector3(p.x + shift.x, y, p.z + shift.y)


## Direction (unit, flat) to the highest neighbouring height cell that rises above `above`, or ZERO if none does: along
## x or z (walls are box sides), and at a corner, where neither has one, across it.
func _wall_dir(p: Vector3, above: float) -> Vector2:
	var best := Vector2.ZERO
	var top := above
	for d: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		var h := _level.height_at(p.x + d.x * Level.HCELL, p.z + d.y * Level.HCELL)
		if h > top:
			top = h
			best = d
	if best != Vector2.ZERO:
		return best
	# At a corner the wall is only across it.
	for d: Vector2 in [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]:
		var h := _level.height_at(p.x + d.x * Level.HCELL, p.z + d.y * Level.HCELL)
		if h > top:
			top = h
			best = d.normalized()
	return best


## Flying movement: holds fly_height above the ground ahead, or above a target that is higher up, however high; rises over
## walls, never falls.
func _fly(i: int, t: int, p: Vector3, np: Vector3, hv: Vector2, dt: float, flags: int) -> void:
	var ground := _level.hover_at(np.x, np.z)
	if hv.length_squared() > 0.01:
		var ahead := Vector2(np.x, np.z) + hv.normalized() * EnemyWorld.FLY_LOOKAHEAD
		var there := _level.hover_at(ahead.x, ahead.y)
		# The rock of a vault ahead is no wall to climb over.
		if not _vaulted or _level.ceiling(ahead.x, ahead.y, _height[i]) - there >= _height[i]:
			ground = maxf(ground, there)
	# Over a void a flyer keeps the height it has.
	if ground < _line:
		ground = p.y - _fly_height[t]
	# Rock, under a vault: no way on there.
	if _vaulted and _level.ceiling(np.x, np.z, _height[i]) - _level.hover_at(np.x, np.z) < _height[i] \
			and _level.no_room(p, np.x, np.z, _height[i]):
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
		ground = _level.hover_at(p.x, p.z)
	# A wall higher than the flyer blocks it until it has climbed.
	if _level.hover_at(np.x, np.z) > p.y - EnemyWorld.FLY_CLEARANCE:
		np.x = p.x
		np.z = p.z
		hv = Vector2.ZERO
	# A flyer's mood may take it lower or higher (not while it finds its way round).
	var aim := ground + _fly_height[t]
	if flags & CHASES != 0:
		# Level with a target that is no player: two flyers after each other would climb for ever.
		aim = maxf(aim, _at[i].y + (_fly_height[t] if _peer[i] > 0 else 0.0))
	if _follow[i] == 0:
		aim += _lift[i]
	# A flyer ducks under a roof at its edge; one already on top of it stays there.
	if _level.has_roofs() and not _level.over_roof(p):
		var tall := _height[i]
		var roof := _level.ceiling(np.x, np.z, tall)
		if roof < INF:
			aim = minf(aim, roof - tall - 0.2)
			if p.y + tall > roof:
				np.x = p.x
				np.z = p.z
				hv = Vector2.ZERO
	var vy := clampf((aim - p.y) * EnemyWorld.FLY_CLIMB_RATE, -EnemyWorld.FLY_MAX_SINK, EnemyWorld.FLY_MAX_CLIMB)
	np.y = p.y + vy * dt
	_pos[i] = np
	_vel[i] = Vector3(hv.x, vy, hv.y)
	if hv.length_squared() > 0.01:
		_yaw[i] = atan2(-hv.x, -hv.y)


## One step on the wall beside its prey: along it to the player, up or down it to just under its feet, and there it
## stays, facing the wall.
func _cling(i: int, p: Vector3, at: Vector3, wall: Vector2, pace: float, dt: float) -> void:
	var side := Vector2(-wall.y, wall.x)
	var along := clampf(Vector2(at.x - p.x, at.z - p.z).dot(side), -pace * dt, pace * dt)
	var x := p.x + side.x * along
	var z := p.z + side.y * along
	if _level.height_at(x, z) > p.y + EnemyWorld.STEP_UP:
		x = p.x
		z = p.z
	var here := _level.height_at(x, z)
	var face := _level.height_at(x + wall.x * Level.HCELL, z + wall.y * Level.HCELL)
	if face <= here + EnemyWorld.STEP_UP:  # not against it yet
		var nx := x + wall.x * pace * dt
		var nz := z + wall.y * pace * dt
		if _level.height_at(nx, nz) <= p.y + EnemyWorld.STEP_UP:
			x = nx
			z = nz
			face = _level.height_at(x + wall.x * Level.HCELL, z + wall.y * Level.HCELL)
	var want := maxf(minf(at.y - EnemyHunt.CLING_BELOW, face), _level.height_at(x, z))
	if _vaulted:
		want = minf(want, _level.ceiling(x, z, _height[i]) - _height[i])
	var np := _along_face(Vector3(x, p.y, z), move_toward(p.y, want, pace * dt), wall)
	_pos[i] = np
	_vel[i] = (np - p) / maxf(dt, 0.001)
	_yaw[i] = atan2(-wall.x, -wall.y)


## A climber that leapt in under an overhang walks the ground there, not the top of what is over it. False: it is out.
func _walk_under(i: int, p: Vector3, np: Vector3, hv: Vector2) -> bool:
	if _under[i] == 0:
		return false
	if _level.height_at(p.x, p.z) <= p.y + EnemyWorld.STEP_UP:
		_under[i] = 0
		return false
	np.y = _level.layout.terrain_at(np.x, np.z)
	_pos[i] = np
	_vel[i] = Vector3(hv.x, 0.0, hv.y)
	if hv.length_squared() > 0.01:
		_yaw[i] = atan2(-hv.x, -hv.y)
	return true
