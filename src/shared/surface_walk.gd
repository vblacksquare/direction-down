class_name SurfaceWalk
## Running on walls and ceilings, for a body with the "surface_walk" stat. A part of PlayerMotor.step, so the server and
## the predicting client run the same: it goes only by the body, the frame, the stats and the level.
##
## On the ground its legs carry it over whatever is lower than they reach (_glide): it sees the bump coming, rises before
## it and comes down behind it, and gaps it can straddle do not count. Enemies (BackField) are bumps to it too: it walks
## over small ones and climbs up the side of big ones. In the air it moves like any other. It takes hold of a wall it walks, jumps or leaps into, goes round
## inner and outer edges, and is handed back to the ordinary step once it stands on something flat again. A jump pushes
## off, crouch lets go. A teammate it takes hold of as well (TeammateHold).
##
## Its `position` stays RIDE below its middle whatever it hangs on, so nothing jumps when it changes surfaces.

## How far the middle of the body is from what it runs on, metres.
const RIDE := 0.5
## The height of the capsule such a body collides with on ordinary ground: its middle is RIDE above the feet.
const BODY_HEIGHT := 1.0
## A surface steeper than this (the y of its normal) is taken hold of; the body lets go of it for the ordinary step on
## one flatter than FLAT.
const STEEP := 0.72
const FLAT := 0.93
## How squarely it has to run into a wall to take hold of it: minus the cosine to the wall's normal.
const HEAD_ON := 0.35
## Slower than this the way it wants to go, m/s, it is held up by something and takes hold of whatever is nearest.
const BLOCKED := 1.0
## How much farther than RIDE the wall ahead may be, and how far a surface may fall away before the body loses it, metres.
const GRAB := 0.15
const REACH := 0.45
## Seconds after letting go in which it takes hold of nothing.
const REST := 0.25
## How fast the direction the camera's shoulder goes by follows the surface, radians a second.
const UP_TURN := 7.0
## Round a corner the keys go on leading where they led. A smaller difference from what they mean there is made up for at
## STRAIGHTEN radians a second, a larger one lasts until they are let go.
const HOLD_TURN := 1.3
const STRAIGHTEN := 4.0
## The shoulder over the middle of the body, metres (PlayerMotor.aim_origin on the ground).
const SHOULDER := 1.1
const SHOULDER_SIDE := 0.6
## The share of a leap's speed that is left when it meets nothing.
const LEAP_LEFT := 0.45

## What the legs step over on the ground: this much higher than where they stand, and this much lower, metres.
const STEP_UP := 1.35
const STEP_DOWN := 1.1
## The ground is felt along the way at these distances, metres, and beside it at SIDES. A bump counts for less the farther
## it is: by BEND times the square of the distance, so the body goes over an edge in an arc.
const FEELERS := [-1.05, -0.7, -0.35, 0.0, 0.35, 0.7, 1.05, 1.4]
const SIDES := [-0.55, 0.55]
const BEND := 0.6
## An enemy too big to step over is climbed once it is this near ahead (m), rising at CLIMB_SPEED m/s and going on at
## CLIMB_PACE of its speed meanwhile.
const ENEMY_AHEAD := 0.7
const CLIMB_SPEED := 6.0
const CLIMB_PACE := 0.35
## So is a thing of the level no higher than this (a chest, a crate, a low wall), once it is this near: straight up and
## over, where the keys lead. What is higher is a wall, and is run up.
const CLIMB_OVER := 2.4
const THING_AHEAD := 0.95
## How fast the body follows the height it should have, radians a second (a spring without a swing).
const RISE := 17.0
## It never comes closer to what is under it or beside it than this, metres.
const CLEAR := 0.3
## A body that comes down is carried by its legs once its middle is no farther than this over RIDE, metres.
const TOUCH := 0.2

# What is in motor["grip"]. It is empty for a body without the stat, which costs nothing in a snapshot. Never changed in
# place: a copy is stored after each step.
const NORMAL := 0     ## of the surface it holds on to; zero: none
const UP := 1         ## the same, following smoothly; up without one
const TURN := 2       ## what the keys are turned by round NORMAL, radians
const YAW := 3        ## the view's yaw of the last step
const RESTING := 4    ## seconds until it may take hold again
const LEAP_TIME := 5  ## seconds left of a leap
const LEAP_VEL := 6
const CARRIED := 7    ## the legs carry it over the ground (_glide)


static func fresh() -> Array:
	return [Vector3.ZERO, Vector3.UP, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, false]


static func can(stats: Dictionary) -> bool:
	return float(stats.get("surface_walk", 0.0)) > 0.0


## The normal of the wall or ceiling the body holds on to, zero when it does not.
static func normal(motor: Dictionary) -> Vector3:
	var g: Array = motor.get("grip", [])
	return g[NORMAL] if not g.is_empty() else Vector3.ZERO


## Which way is up for the body.
static func up(motor: Dictionary) -> Vector3:
	var g: Array = motor.get("grip", [])
	return g[UP] if not g.is_empty() else Vector3.UP


static func leaping(motor: Dictionary) -> bool:
	var g: Array = motor.get("grip", [])
	return not g.is_empty() and float(g[LEAP_TIME]) > 0.0


## The point the camera turns round and shots start from, off the surface the body is on.
static func eye(pos: Vector3, yaw: float, size: float, motor: Dictionary, lift := 0.0) -> Vector3:
	var u := up(motor)
	var out := (u + Vector3.UP * (1.0 - maxf(-u.y, 0.0))).normalized()
	return pos + (Vector3.UP * RIDE + out * SHOULDER + Basis(Vector3.UP, yaw) * Vector3(SHOULDER_SIDE, 0.0, 0.0)) * size \
		+ out * lift


## Lets go of the surface (a blow, death).
static func let_go(motor: Dictionary) -> void:
	var g: Array = motor.get("grip", [])
	if g.is_empty():
		return
	g = g.duplicate()
	g[NORMAL] = Vector3.ZERO
	g[RESTING] = REST
	g[LEAP_TIME] = 0.0
	TeammateHold.drop(g)
	motor["grip"] = g


## Flies straight along `direction` for up to `time` seconds and takes hold of whatever it meets. For AbilityDef.predict.
static func leap(motor: Dictionary, direction: Vector3, speed: float, time: float) -> void:
	var g: Array = motor.get("grip", [])
	g = g.duplicate() if not g.is_empty() else fresh()
	# Off the surface it stands on, not along it or into it.
	var off: Vector3 = g[NORMAL] if g[NORMAL] != Vector3.ZERO else (Vector3.UP if motor.get("grounded", false) else Vector3.ZERO)
	var into := direction.dot(off)
	if off != Vector3.ZERO and into < 0.2:
		direction = (direction + off * (0.2 - into)).normalized()
	g[NORMAL] = Vector3.ZERO
	g[LEAP_TIME] = time
	g[LEAP_VEL] = direction * speed
	motor["grip"] = g


## Where the movement keys lead on a surface: `wish` is what they mean on level ground. Towards a wall is up it, away
## from it down.
static func along(wish: Vector3, n: Vector3) -> Vector3:
	var way := Quaternion(Vector3.UP, n) * wish if n.y > -0.7 else wish
	return (way - n * way.dot(n)).normalized() * wish.length()


## `from` turned towards `to`, by at most `most` radians.
static func turned(from: Vector3, to: Vector3, most: float) -> Vector3:
	var angle := from.angle_to(to)
	if angle <= most:
		return to
	var axis := from.cross(to)
	if axis.length_squared() < 0.000001:
		axis = from.cross(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.BACK)
	return from.rotated(axis.normalized(), most).normalized()


## The step of a body that holds on to something or leaps. False: the ordinary step is to be made. wish, speed: where the
## keys lead on level ground, and how fast.
static func step(body: CharacterBody3D, frame: Array, wish: Vector3, speed: float, buttons: int, stats: Dictionary,
		state: Dictionary, delta: float, hooked: bool, backs: Callable = Callable()) -> bool:
	if not can(stats):
		if not (state["grip"] as Array).is_empty():
			state["grip"] = []
		return false
	var g: Array = (state["grip"] as Array).duplicate() if not (state["grip"] as Array).is_empty() else fresh()
	state["grip"] = g
	g[RESTING] = maxf(float(g[RESTING]) - delta, 0.0)
	var size: float = body.size_scale() if body.has_method("size_scale") else 1.0
	var ride := RIDE * size
	var space := body.get_world_3d().direct_space_state
	var c := body.position + Vector3.UP * ride
	var was := c
	var alive: bool = body.get("alive") != false
	var bursting := float(state["burst_time"]) > 0.0
	if float(state["stun_time"]) > 0.0 or not alive or bursting:
		g[LEAP_TIME] = 0.0
	var free := not alive or bursting or buttons & NetConst.BTN_CROUCH != 0
	if body.has_method("mate") and TeammateHold.step(body, frame, wish, buttons, stats, state, g, delta, free):
		return true
	if float(g[LEAP_TIME]) > 0.0:
		state["on_back"] = false
		_fly(body, space, c, ride, state, g, delta)
		_stay_this_side(body, space, was, ride, state, g)
		return true
	var n: Vector3 = g[NORMAL]
	if n != Vector3.ZERO and free:
		body.velocity += n * 1.5
		_leave(state, g)
		n = Vector3.ZERO
	if n == Vector3.ZERO and not free and float(g[RESTING]) <= 0.0:
		var hit := _wall_ahead(space, c, ride, wish, body.velocity, delta)
		var over: bool = not hit.is_empty() and (hit.normal as Vector3).y > -0.4 and buttons & NetConst.BTN_JUMP == 0 \
			and _climbs_over(space, c, ride, hit, wish)
		if over and not state["grounded"] and body.velocity.y < CLIMB_SPEED and _top_ahead(space, c, wish, ride) > -INF:
			# Out of the air as well it pulls itself up over it, and is not led round its sides.
			state["grounded"] = true
			g[CARRIED] = true
		if not hit.is_empty() and not over and not (state["grounded"] and _steps_over(space, c, ride, hit)):
			g[CARRIED] = false
			n = hit.normal
			c += n * (ride - (c - hit.position).dot(n))
			g[YAW] = float(frame[3])
			_carry_keys(g, Vector3.UP, n, wish, wish)
			# The run goes on up the wall.
			body.velocity = Quaternion(Vector3.UP, n) * Vector3(body.velocity.x, 0.0, body.velocity.z) \
				+ Vector3.UP * maxf(body.velocity.y, 0.0) * (1.0 - absf(n.y))
	if n == Vector3.ZERO:
		g[UP] = turned(g[UP], Vector3.UP, UP_TURN * delta)
		if alive and not bursting \
				and _glide(body, space, c, ride, frame, wish, speed, buttons, stats, state, g, delta, hooked, backs):
			_stay_this_side(body, space, was, ride, state, g)
			return true
		if g[CARRIED]:
			_set_down(body, space, c)
		g[CARRIED] = false
		return false
	state["on_back"] = false
	_walk(body, space, c, n, ride, frame, wish, speed, buttons, stats, state, g, delta, hooked)
	_stay_this_side(body, space, was, ride, state, g)
	return true


## The same for the ordinary step, `was` being the middle of the body before it (middle()). It holds on nearer to things
## than its body is wide, so the step after it lets go may start with the body in the edge of a rock, and be pushed on
## through it: a small hero at a run covers the rest in one step. A rock is solid from inside too and never lets it out.
static func after_step(body: CharacterBody3D, was: Vector3, stats: Dictionary, state: Dictionary) -> void:
	if not can(stats) or body.collision_mask & 1 == 0 or (state["grip"] as Array).is_empty():
		return
	_stay_this_side(body, body.get_world_3d().direct_space_state, was, middle(body).y - body.position.y, state, state["grip"])


## The middle of such a body.
static func middle(body: CharacterBody3D) -> Vector3:
	return body.position + Vector3.UP * RIDE * (body.size_scale() if body.has_method("size_scale") else 1.0)


## Where a thing and the ground make a wedge (the underside of a rock half sunk in a slope), keeping clear of the one
## puts the middle of the body into the other, and from the far side nothing stops a fall through the whole world. Such a
## step is undone, and the body lets go.
static func _stay_this_side(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, was: Vector3, ride: float,
		state: Dictionary, g: Array) -> void:
	if _ray(space, was, body.position + Vector3.UP * ride).is_empty():
		return
	body.position = was - Vector3.UP * ride
	# Where it was, its legs may have carried it with the feet a little in the ground.
	_set_down(body, space, was)
	body.velocity = Vector3.ZERO
	g[LEAP_TIME] = 0.0
	g[CARRIED] = false
	_leave(state, g)


## The legs may carry it with its feet a little in the ground, beside a thing that presses it down. Before the ordinary
## step takes over (a blow, a jump, a dash) the feet are put on the ground again: from below it, nothing stops a fall
## through the whole world. c: the middle of the body.
static func _set_down(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, c: Vector3) -> void:
	var hit := _ray(space, c, body.position)
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.05:
		body.position.y = (hit.position as Vector3).y


## One step over the ground on its legs. False: it is in the air, or jumps, and the ordinary step is to be made.
static func _glide(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, c: Vector3, ride: float, frame: Array,  # gdlint: ignore=function-arguments-number
		wish: Vector3, speed: float, buttons: int, stats: Dictionary, state: Dictionary, g: Array, delta: float,
		hooked: bool, backs: Callable) -> bool:
	if not state["grounded"] or buttons & NetConst.BTN_JUMP or float(state["jump_buffer"]) > 0.0:
		return false
	var size := ride / RIDE
	var v := Vector3(body.velocity.x, 0.0, body.velocity.z)
	v = v.move_toward(wish * speed, PlayerMotor.tuned(stats, "ground_accel") * delta)
	var rise := body.velocity.y if g[CARRIED] else 0.0
	if hooked and not state.get("holding", false) and Hooks.has_handlers("move.velocity"):
		var changed: Vector3 = Hooks.emit("move.velocity", {"body": body, "frame": frame, "stats": stats, "motor": state,
			"delta": delta, "velocity": v, "time": state.get("time", 0.0)}).velocity
		if changed.y > 0.5:
			body.velocity = changed
			return false
		v = Vector3(changed.x, 0.0, changed.z)
	var field: BackField = backs.call() if backs.is_valid() else null
	if field != null and field.is_empty():
		field = null
	if field != null and state["on_back"]:
		c += field.velocity_at(body.position, PlayerMotor.BACK_STEP, PlayerMotor.FLOOR_SNAP) * delta
	# The side of an enemy it cannot step over, ahead where the keys lead: up it.
	var climb := -INF
	if field != null and wish.length_squared() > 0.01:
		var ahead := c + wish.normalized() * ENEMY_AHEAD * size
		var feet := c.y - ride
		var top := field.top_at(ahead.x, ahead.z, INF, feet + STEP_UP * size)
		# On its way up it climbs on until the rest is a small step, or it would cut through the top of a narrow one.
		if top > feet + STEP_UP * size * (0.5 if g[CARRIED] and rise > CLIMB_SPEED * 0.9 else 1.0):
			climb = top
	var thing := climb == -INF
	if thing:
		climb = _top_ahead(space, c, wish, ride)
	var under := _carrying(space, c, c, ride, field)
	if not g[CARRIED] and climb == -INF and (is_nan(under) or c.y - under > ride + TOUCH * size):
		return false
	# Where it will be by the time the spring has caught up.
	var way := v.normalized() if v.length_squared() > 0.04 else Vector3.ZERO
	var from := c
	if climb > -INF:
		rise = minf(CLIMB_SPEED, (climb + ride - c.y) / delta)
		var on := c + v * CLIMB_PACE * delta
		# Up along the side of a thing, not pushed off along it.
		if not thing or _nearest(space, on, CLEAR * size).is_empty():
			c = on
	else:
		var goal := _height(space, c, v * (2.0 / RISE), way, ride, field)
		if is_nan(goal):
			return false
		goal += ride
		rise += ((goal - c.y) * RISE * RISE - rise * 2.0 * RISE) * delta
		c += (v + (state.get("drift", Vector3.ZERO) as Vector3)) * delta * float(state.get("time_rate", 1.0))
	c.y += rise * delta
	# Up over what it has not risen from in time, and out of what is beside it.
	under = _ground(space, from, c, ride)
	if not is_nan(under) and c.y < under + CLEAR * size:
		c.y = minf(under + CLEAR * size, c.y + 6.0 * delta)
	c = _keep_clear(space, c, CLEAR * size)
	# What stops it takes its speed too.
	var went := (c - from) / delta
	if way != Vector3.ZERO and climb == -INF and went.dot(way) < v.length() * 0.5:
		v = v.limit_length(maxf(went.dot(way), 0.0) + 1.0)
	body.velocity = Vector3(v.x, rise, v.z)
	body.position = c - Vector3.UP * ride
	g[CARRIED] = true
	g[NORMAL] = Vector3.ZERO
	state["grounded"] = true
	state["air_jumps"] = 0
	state["coyote_time"] = PlayerMotor.tuned(stats, "coyote_time")
	state["carry"] = false
	state["slide_vel"] = Vector3.ZERO
	state["slide_push"] = 0.0
	var on_back := false
	if field != null:
		var feet := c.y - ride
		var back := field.top_at(c.x, c.z, feet + STEP_UP * size, feet + STEP_UP * size)
		var floor_y := _ground(space, c, c, ride)
		on_back = climb > -INF and not thing or back > -INF and back >= feet - STEP_DOWN * size and (is_nan(floor_y) or back > floor_y + 0.05)
	if on_back or state["on_back"]:
		PlayerMotor.step_off_or_on(body, backs, state, on_back)
	return true


## The ground at `at` or the back of an enemy there, whichever is higher, as far as the legs of a body at `c` reach up and
## down: an enemy at the foot of the roof it steps off is not what it stands on.
static func _carrying(space: PhysicsDirectSpaceState3D, c: Vector3, at: Vector3, ride: float, field: BackField) -> float:
	var ground := _ground(space, c, at, ride)
	if field == null:
		return ground
	var reach := c.y + (STEP_UP - RIDE) * ride / RIDE
	var back := field.top_at(at.x, at.z, reach, reach)
	var lowest := c.y - ride - STEP_DOWN * ride / RIDE
	return back if back >= lowest and (is_nan(ground) or back > ground) else ground


## How high the ground is that carries a body at `c` once it has gone `lead` farther: no lower than any bump round it, less
## how far away that is. NAN: nothing carries it. way: where it goes, zero if it stands.
static func _height(space: PhysicsDirectSpaceState3D, c: Vector3, lead: Vector3, way: Vector3, ride: float,
		field: BackField = null) -> float:
	var size := ride / RIDE
	var best := NAN
	var before := false
	var behind := false
	var moves := way != Vector3.ZERO
	var at := lead.dot(way)
	var points: Array[Vector2] = []
	if way == Vector3.ZERO:
		way = Vector3.FORWARD
	for far: float in FEELERS:
		points.append(Vector2(at + far * size, 0.0))
	points.append(Vector2.ZERO)
	for side: float in SIDES:
		points.append(Vector2(at, side * size))
	var across := way.cross(Vector3.UP)
	for p in points:
		var top := _carrying(space, c, c + way * p.x + across * p.y, ride, field)
		if is_nan(top):
			continue
		var share := top - BEND * Vector2(p.x - at, p.y).length_squared() / size
		if is_nan(best) or share > best:
			best = share
		if absf(p.x) < 0.2 * size:
			before = true
			behind = true
		elif p.x > 0.0:
			before = true
		else:
			behind = true
	# On its way up over an edge there is nothing under it or behind it yet.
	return best if before and (behind or moves) else NAN


## The top of the ground at `at`, as far as the legs of a body at `c` reach up and down; NAN if there is none, or a wall
## is in between.
static func _ground(space: PhysicsDirectSpaceState3D, c: Vector3, at: Vector3, ride: float) -> float:
	var size := ride / RIDE
	# Under a low ceiling the legs reach no higher than that.
	var up := (STEP_UP - RIDE + 0.1) * size
	var roof := _ray(space, c, c + Vector3.UP * up)
	if not roof.is_empty():
		up = maxf((roof.position as Vector3).y - c.y - 0.05 * size, 0.0)
	var over := Vector3(at.x, c.y + up, at.z)
	var from := c + Vector3.UP * up
	if not over.is_equal_approx(from) and not _ray(space, from, over).is_empty():
		return NAN
	var hit := _ray(space, over, Vector3(at.x, c.y - ride - STEP_DOWN * size, at.z))
	return (hit.position as Vector3).y if not hit.is_empty() and (hit.normal as Vector3).y > 0.05 else NAN


## Whether what the body runs into is low enough for its legs: the ground goes on right behind its edge.
static func _steps_over(space: PhysicsDirectSpaceState3D, c: Vector3, ride: float, hit: Dictionary) -> bool:
	var into := (hit.normal as Vector3) * Vector3(-1.0, 0.0, -1.0)
	if into.length_squared() < 0.01:
		return false
	into = into.normalized()
	for far: float in [0.1, 0.35]:
		if is_nan(_ground(space, c, hit.position + into * far * ride / RIDE, ride)):
			return false
	return true


## Whether what the body runs into is climbed over, not run up as a wall: where the keys lead or, brushed by a shoulder,
## straight at it.
static func _climbs_over(space: PhysicsDirectSpaceState3D, c: Vector3, ride: float, hit: Dictionary, wish: Vector3) -> bool:
	return _top_ahead(space, c, wish, ride) > -INF \
		or _top_ahead(space, c, (hit.normal as Vector3) * Vector3(-1.0, 0.0, -1.0), ride) > -INF


## The top of a thing ahead where the keys lead that is too high to step over but low enough to climb over (CLIMB_OVER),
## with room over it for the body; -INF if there is none.
static func _top_ahead(space: PhysicsDirectSpaceState3D, c: Vector3, wish: Vector3, ride: float) -> float:
	if wish.length_squared() < 0.01:
		return -INF
	var size := ride / RIDE
	var way := wish.normalized()
	var step := c + Vector3.UP * (STEP_UP - RIDE) * size
	var ahead := way * THING_AHEAD * size
	if _ray(space, step - Vector3.UP * CLEAR * size, step - Vector3.UP * CLEAR * size + ahead).is_empty() \
			and _ray(space, c, c + ahead).is_empty():
		return -INF  # nothing in its way: the usual case, and all it costs
	var over := c + Vector3.UP * (CLIMB_OVER - RIDE + CLEAR) * size
	if not _ray(space, c, over).is_empty() or not _ray(space, over, over + ahead).is_empty():
		return -INF
	var hit := _ray(space, over + ahead, step + ahead)
	if hit.is_empty() or (hit.normal as Vector3).y < STEEP or (hit.position as Vector3).y > c.y + (CLIMB_OVER - RIDE) * size:
		return -INF
	return (hit.position as Vector3).y


## One step along the surface with the normal `n`.
static func _walk(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, c: Vector3, n: Vector3, ride: float, frame: Array,  # gdlint: ignore=function-arguments-number
		wish: Vector3, speed: float, buttons: int, stats: Dictionary, state: Dictionary, g: Array, delta: float,
		hooked: bool) -> void:
	var way := _follow_keys(g, n, wish, float(frame[3]))
	var v := body.velocity
	v -= n * v.dot(n)
	v = v.move_toward(way * speed, PlayerMotor.tuned(stats, "ground_accel") * delta)
	state["air_jumps"] = 0
	state["carry"] = false
	state["slide_vel"] = Vector3.ZERO
	state["slide_push"] = 0.0
	if buttons & NetConst.BTN_JUMP or float(state["jump_buffer"]) > 0.0:
		var push := PlayerMotor.jump_velocity(stats)
		state["jump_buffer"] = 0.0
		if push > 0.0:
			v += Vector3.UP * push * clampf(n.y + 0.5, 0.0, 1.0) + n * push * 0.9 * (1.0 - maxf(n.y, 0.0))
			body.velocity = v
			body.position = c - Vector3.UP * ride + v * delta
			_leave(state, g)
			state["coyote_time"] = 0.0
			state["carry"] = true
			return
	if hooked and not state.get("holding", false) and Hooks.has_handlers("move.velocity"):
		v = Hooks.emit("move.velocity", {"body": body, "frame": frame, "stats": stats, "motor": state, "delta": delta,
			"velocity": v, "time": state.get("time", 0.0)}).velocity
	var was := n
	var fast := v.length()
	var corner := {}
	if fast > 0.05:
		corner = _ray(space, c, c + v / fast * (ride + fast * delta))
		if not corner.is_empty() and (corner.normal as Vector3).dot(v / fast) > -HEAD_ON:
			corner = {}
	if not corner.is_empty():
		# An inner edge: on along what is ahead.
		n = corner.normal
		c += n * (ride - (c - corner.position).dot(n))
	else:
		c += v * delta
		var near := _nearest(space, c, ride + REACH * ride / RIDE)
		if near.is_empty():
			body.velocity = v
			body.position = c - Vector3.UP * ride
			_leave(state, g)
			return
		var to: Vector3 = near.normal
		if to.dot(n) < 0.8:
			# In an inner edge the other surface may be as near: stay on this one while it is there.
			var under := _ray(space, c, c - n * (ride + REACH * ride / RIDE))
			if not under.is_empty() and (under.normal as Vector3).dot(n) > 0.5:
				near = under
				to = under.normal
		n = to
		c += n * (ride - (c - near.position).dot(n))
	c = _keep_clear(space, c, ride * 0.9)
	if was.dot(n) < 0.99999:
		v = Quaternion(was, n) * v if was.dot(n) > -0.99 else v
		_carry_keys(g, was, n, wish, way)
	elif absf(float(g[TURN])) <= HOLD_TURN:
		g[TURN] = move_toward(float(g[TURN]), 0.0, STRAIGHTEN * delta)  # only past the edge, not on the way round it
	body.velocity = v
	body.position = c - Vector3.UP * ride
	state["grounded"] = true
	if n.y > FLAT:
		g[NORMAL] = Vector3.ZERO
		g[TURN] = 0.0
		g[UP] = turned(g[UP], Vector3.UP, UP_TURN * delta)
		body.velocity.y = 0.0
		return
	g[NORMAL] = n
	g[UP] = turned(g[UP], n, UP_TURN * delta)


## One step of a leap.
static func _fly(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, c: Vector3, ride: float, state: Dictionary,
		g: Array, delta: float) -> void:
	var v: Vector3 = g[LEAP_VEL]
	g[LEAP_TIME] = maxf(float(g[LEAP_TIME]) - delta, 0.0)
	state["grounded"] = false
	state["jump_buffer"] = 0.0
	var way := v.normalized()
	var hit := _ray(space, c, c + v * delta + way * ride)
	if hit.is_empty():
		hit = _nearest(space, c + v * delta, ride + 0.1 * ride / RIDE)
	if not hit.is_empty() and (hit.normal as Vector3).dot(way) < -0.1:
		var n: Vector3 = hit.normal
		c += v * delta
		c += n * (ride - (c - hit.position).dot(n))
		c = _keep_clear(space, c, ride * 0.9)
		body.velocity = (v - n * v.dot(n)) * LEAP_LEFT
		body.position = c - Vector3.UP * ride
		g[LEAP_TIME] = 0.0
		g[RESTING] = 0.0
		g[TURN] = 0.0
		state["grounded"] = true
		if n.y <= STEEP:
			g[NORMAL] = n
		else:
			body.velocity.y = 0.0
		return
	c = _keep_clear(space, c + v * delta, ride * 0.8)
	body.position = c - Vector3.UP * ride
	body.velocity = v
	if float(g[LEAP_TIME]) <= 0.0:
		body.velocity = v * LEAP_LEFT
		state["carry"] = true
	g[UP] = turned(g[UP], Vector3.UP, UP_TURN * delta)


static func _leave(state: Dictionary, g: Array) -> void:
	g[NORMAL] = Vector3.ZERO
	g[TURN] = 0.0
	g[RESTING] = REST
	state["grounded"] = false


## The steep surface the body runs into, or the ceiling it jumps up to: a hit, or {}.
static func _wall_ahead(space: PhysicsDirectSpaceState3D, c: Vector3, ride: float, wish: Vector3, v: Vector3,
		delta: float) -> Dictionary:
	if v.y > 0.5:
		var over := _ray(space, c, c + Vector3.UP * (ride + v.y * delta))
		if not over.is_empty() and (over.normal as Vector3).y < -0.4:
			return over
	if wish.length_squared() < 0.01:
		return {}
	var way := wish.normalized()
	var far := ride + GRAB * ride / RIDE + maxf(v.dot(way), 0.0) * delta
	for low: float in [0.0, 0.6]:
		var from := c - Vector3.UP * ride * low
		if low > 0.0 and not _ray(space, c, from - Vector3.UP * ride * 0.15).is_empty():
			continue  # in what it stands on, or right at it: from there it would take hold of the underside of a thin roof
		var hit := _ray(space, from, from + way * far)
		if not hit.is_empty() and (hit.normal as Vector3).y < STEEP and (hit.normal as Vector3).dot(way) < -HEAD_ON:
			return hit
	# Brought to a stop by something the rays pass by.
	if v.dot(way) < BLOCKED:
		var near := _nearest(space, c, ride + REACH * ride / RIDE)
		if not near.is_empty() and (near.normal as Vector3).y < STEEP and (near.normal as Vector3).dot(way) < -HEAD_ON:
			return near
	return {}


## Where the keys lead on the surface now.
static func _follow_keys(g: Array, n: Vector3, wish: Vector3, yaw: float) -> Vector3:
	var turn := float(g[TURN])
	if wish.length_squared() < 0.01:
		g[TURN] = 0.0
		g[YAW] = yaw
		return Vector3.ZERO
	var natural := along(wish, n)
	if absf(turn) > HOLD_TURN:
		# Still led the way of before the corner, wherever the view turns meanwhile.
		var before := along(wish.rotated(Vector3.UP, float(g[YAW]) - yaw), n)
		turn = wrapf(turn + natural.signed_angle_to(before, n), -PI, PI)
	g[TURN] = turn
	g[YAW] = yaw
	return natural.rotated(n, turn)


## The surface has changed from `was` to `n` while the keys led along `way`: they lead on the same way round the edge.
static func _carry_keys(g: Array, was: Vector3, n: Vector3, wish: Vector3, way: Vector3) -> void:
	if way.length_squared() < 0.01 or was.dot(n) < -0.99:
		g[TURN] = 0.0
		return
	var on := Quaternion(was, n) * way
	on -= n * on.dot(n)
	g[TURN] = along(wish, n).signed_angle_to(on, n) if on.length_squared() > 0.0001 else 0.0


## Pushes the point out of whatever is nearer than `least`.
static func _keep_clear(space: PhysicsDirectSpaceState3D, c: Vector3, least: float) -> Vector3:
	for i in 2:
		var near := _nearest(space, c, least)
		if near.is_empty():
			break
		c = near.position + (near.normal as Vector3) * least
	return c


## The nearest point of the level within `radius`: {"position", "normal" (from it to `c`)}, or {}.
static func _nearest(space: PhysicsDirectSpaceState3D, c: Vector3, radius: float) -> Dictionary:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	query.transform.origin = c
	var rest := space.get_rest_info(query)
	if rest.is_empty():
		return {}
	var out: Vector3 = c - (rest.point as Vector3)
	return {"position": rest.point, "normal": out.normalized() if out.length_squared() > 0.000001 else rest.normal}


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
