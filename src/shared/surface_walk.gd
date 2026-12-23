class_name SurfaceWalk
## Running on walls and ceilings, for a body with the "surface_walk" stat. A part of PlayerMotor.step, so the server and
## the predicting client run the same: it goes only by the body, the frame, the stats and the level.
##
## On ordinary ground such a body moves like any other. It takes hold of a wall it walks, jumps or leaps into, goes round
## inner and outer edges, and is handed back to the ordinary step once it stands on something flat again. A jump pushes
## off, crouch lets go.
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
const REACH := 0.35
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

# What is in motor["grip"]. It is empty for a body without the stat, which costs nothing in a snapshot. Never changed in
# place: a copy is stored after each step.
const NORMAL := 0     ## of the surface it holds on to; zero: none
const UP := 1         ## the same, following smoothly; up without one
const TURN := 2       ## what the keys are turned by round NORMAL, radians
const YAW := 3        ## the view's yaw of the last step
const RESTING := 4    ## seconds until it may take hold again
const LEAP_TIME := 5  ## seconds left of a leap
const LEAP_VEL := 6


static func fresh() -> Array:
	return [Vector3.ZERO, Vector3.UP, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO]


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
static func eye(pos: Vector3, yaw: float, size: float, motor: Dictionary) -> Vector3:
	var u := up(motor)
	var out := (u + Vector3.UP * (1.0 - maxf(-u.y, 0.0))).normalized()
	return pos + (Vector3.UP * RIDE + out * SHOULDER + Basis(Vector3.UP, yaw) * Vector3(SHOULDER_SIDE, 0.0, 0.0)) * size


## Lets go of the surface (a blow, death).
static func let_go(motor: Dictionary) -> void:
	var g: Array = motor.get("grip", [])
	if g.is_empty():
		return
	g = g.duplicate()
	g[NORMAL] = Vector3.ZERO
	g[RESTING] = REST
	g[LEAP_TIME] = 0.0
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
		state: Dictionary, delta: float, hooked: bool) -> bool:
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
	var alive: bool = body.get("alive") != false
	var bursting := float(state["burst_time"]) > 0.0
	if float(state["stun_time"]) > 0.0 or not alive or bursting:
		g[LEAP_TIME] = 0.0
	if float(g[LEAP_TIME]) > 0.0:
		_fly(body, space, c, ride, state, g, delta)
		return true
	var free := not alive or bursting or buttons & NetConst.BTN_CROUCH != 0
	var n: Vector3 = g[NORMAL]
	if n != Vector3.ZERO and free:
		body.velocity += n * 1.5
		_leave(state, g)
		n = Vector3.ZERO
	if n == Vector3.ZERO and not free and float(g[RESTING]) <= 0.0:
		var hit := _wall_ahead(space, c, ride, wish, body.velocity, delta)
		if not hit.is_empty():
			n = hit.normal
			c += n * (ride - (c - hit.position).dot(n))
			g[YAW] = float(frame[3])
			_carry_keys(g, Vector3.UP, n, wish, wish)
			# The run goes on up the wall.
			body.velocity = Quaternion(Vector3.UP, n) * Vector3(body.velocity.x, 0.0, body.velocity.z) \
				+ Vector3.UP * maxf(body.velocity.y, 0.0) * (1.0 - absf(n.y))
	if n == Vector3.ZERO:
		g[UP] = turned(g[UP], Vector3.UP, UP_TURN * delta)
		return false
	_walk(body, space, c, n, ride, frame, wish, speed, buttons, stats, state, g, delta, hooked)
	return true


## One step along the surface with the normal `n`.
static func _walk(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, c: Vector3, n: Vector3, ride: float, frame: Array,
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
	if hooked and Hooks.has_handlers("move.velocity"):
		v = Hooks.emit("move.velocity", {"body": body, "frame": frame, "stats": stats, "motor": state, "delta": delta,
			"velocity": v}).velocity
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
			var under := _ray(space, c, c - n * (ride + REACH))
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
		hit = _nearest(space, c + v * delta, ride + 0.1)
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
