class_name PlatformRide
## The motor's step of a player while there are platforms (Platforms), the same on the server and in the owning client's
## prediction: it goes only by the body, the input, its time and motor.ride. The platforms are posed at the input's time,
## whoever stands on one is taken along (motor.ride keeps where on it he stands), one that runs into him pushes him aside,
## never into the ground, and leaving it in the air keeps its speed.
##
## motor.ride: [] on the level; [platform id, time of the last step, where on it]; [-1, time, speed of the platform left];
## [platform id, time, seat, seat number] sitting on it.

const AIR := -1
## A platform's top this much over the feet is stepped onto; a higher one pushes aside.
const STEP_ON := 0.4
## How far off a top the feet still count as standing on it, metres; a body on legs (SurfaceWalk) springs more.
const STAND := 0.2
const STAND_LEGS := 0.35


static func step(movers: Platforms, p: Player, frame: Array, stats: Dictionary, state: Dictionary, delta: float,
		backs: Callable, map_half: float, fog_depth: float) -> void:
	var time := float(state.time)
	movers.pose_bodies(time)
	if TeammateHold.holding(state):
		state.ride = []  # they are taken along, and it with them
		PlayerMotor.step(p, frame, stats, state, delta, backs, map_half, fog_depth)
		_settle(movers, p, state, time, delta)
		return
	var ride: Array = state.ride
	if ride.size() == 4:
		var s: Dictionary = movers.list.get(ride[0], {})
		var gets_off: bool = not s.is_empty() and s.exit_jump and int(frame[NetConst.F_BUTTONS]) & NetConst.BTN_JUMP != 0 \
			and float(state.stun_time) <= 0.0
		if not s.is_empty() and not gets_off:
			_sit(movers, p, state, ride, time, delta)
			return
		ride = [AIR, time, Vector3.ZERO if s.is_empty() else movers.velocity_at(ride[0], p.position, time)]
		state.grounded = true
	elif ride.size() == 3 and int(ride[0]) >= 0:
		ride = _carry(movers, p, state, ride, time)
	ride = _push_out(movers, p, state, ride, time)
	state.ride = ride
	PlayerMotor.step(p, frame, stats, state, delta, backs, map_half, fog_depth)
	_settle(movers, p, state, time, delta)


static func _sit(movers: Platforms, p: Player, state: Dictionary, ride: Array, time: float, delta: float) -> void:
	p.position = movers.pose(ride[0], time) * (ride[2] as Vector3)
	p.velocity = Vector3.ZERO
	state.grounded = true
	state.carry = false
	state.slide_vel = Vector3.ZERO
	state.burst_time = 0.0
	state.ride = [ride[0], time, ride[2], ride[3]]
	PlayerMotor._run_timers(state, delta, false)


## Takes the rider to where his spot of the platform is now; walls stop him.
static func _carry(movers: Platforms, p: Player, state: Dictionary, ride: Array, time: float) -> Array:
	var s: Dictionary = movers.list.get(ride[0], {})
	if s.is_empty():
		return [AIR, time, Vector3.ZERO]
	var now := movers.pose(ride[0], time)
	var turn := angle_difference(movers.pose(ride[0], ride[1]).basis.get_euler().y, now.basis.get_euler().y)
	if turn != 0.0:
		p.velocity = p.velocity.rotated(Vector3.UP, turn)
		for key: String in ["slide_vel", "burst_vel"]:
			state[key] = (state[key] as Vector3).rotated(Vector3.UP, turn)
	var body: PhysicsBody3D = s.body
	p.add_collision_exception_with(body)
	_sweep(p, now * (ride[2] as Vector3) - p.position)
	p.remove_collision_exception_with(body)
	return [ride[0], time, ride[2]]


static func _sweep(p: Player, motion: Vector3) -> void:
	if motion.length_squared() < 0.0000001:
		return
	var hit := p.move_and_collide(motion)
	if hit:
		p.move_and_collide(hit.get_remainder().slide(hit.get_normal()))


## Out of the platforms that have run into the body: up onto a low one, else to the nearest side with room, else up.
static func _push_out(movers: Platforms, p: Player, state: Dictionary, ride: Array, time: float) -> Array:
	if SurfaceWalk.normal(state) != Vector3.ZERO:
		return ride  # its legs keep clear by themselves
	var size := p.size_scale()
	var radius := 0.4 * size
	var tall := (SurfaceWalk.BODY_HEIGHT if SurfaceWalk.can(p.stats) else 1.8) * size
	for s: Dictionary in movers.list.values():
		var xf := movers.pose(s.id, time)
		var half: Vector3 = s.size * 0.5
		var local := xf.affine_inverse() * p.position
		if local.y >= half.y - 0.05 or local.y + tall <= -half.y or not Platforms.in_footprint(s, local, radius - 0.02):
			continue
		var body: PhysicsBody3D = s.body
		p.add_collision_exception_with(body)
		var up := Vector3(0.0, half.y - local.y + 0.02, 0.0)
		if up.y > STEP_ON or p.test_move(p.global_transform, up):
			var out: Variant = null
			for side: Vector3 in _sides(s, local, radius + 0.05):
				var motion: Vector3 = xf * side - p.position
				motion.y = 0.0
				if not p.test_move(p.global_transform, motion):
					out = motion
					break
			if out != null:
				p.position += out
				if ride.size() == 3 and int(ride[0]) == int(s.id):
					ride = [AIR, time, Vector3.ZERO]
			else:
				_sweep(p, up)
		else:
			p.position += up
		p.remove_collision_exception_with(body)
	return ride


## Places just past each side, the nearest first.
static func _sides(s: Dictionary, local: Vector3, clear: float) -> Array:
	var half: Vector3 = s.size * 0.5
	var out: Array[Vector3] = []
	if s.shape == "cylinder":
		var flat := Vector3(local.x, 0.0, local.z)
		var way := flat.normalized() if flat.length_squared() > 0.0001 else Vector3.RIGHT
		for turn: float in [0.0, PI * 0.25, -PI * 0.25, PI * 0.5, -PI * 0.5, PI]:
			out.append(way.rotated(Vector3.UP, turn) * (half.x + clear) + Vector3(0.0, local.y, 0.0))
		return out
	out = [Vector3(half.x + clear, local.y, local.z), Vector3(-half.x - clear, local.y, local.z),
		Vector3(local.x, local.y, half.z + clear), Vector3(local.x, local.y, -half.z - clear)]
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(local) < b.distance_squared_to(local))
	return out


## After the step: whether he stands on a platform now, or has just left one.
static func _settle(movers: Platforms, p: Player, state: Dictionary, time: float, delta: float) -> void:
	if TeammateHold.holding(state):
		state.ride = []
		return
	var ride: Array = state.ride
	if ride.size() == 3 and int(ride[0]) == AIR:
		var momentum: Vector3 = ride[2]
		if momentum != Vector3.ZERO:
			var hit := p.move_and_collide(momentum * delta)
			if hit:
				momentum = momentum.slide(hit.get_normal())
				momentum.y = 0.0
			ride = [AIR, time, momentum]
	var on := -1
	var legs := SurfaceWalk.can(p.stats)
	if SurfaceWalk.normal(state) != Vector3.ZERO:
		on = movers.under(p.position, 1.5, 0.9, time)  # on its wall
	elif (state.grounded or legs) and p.velocity.y <= 0.5:
		on = movers.under(p.position, STAND_LEGS if legs else STAND, 0.3 * p.size_scale(), time)
	if on >= 0 and (state.grounded or SurfaceWalk.normal(state) != Vector3.ZERO):
		state.ride = [on, time, movers.pose(on, time).affine_inverse() * p.position]
	elif ride.size() == 3 and int(ride[0]) >= 0:
		# Off it: its speed goes along.
		var speed := movers.velocity_at(ride[0], p.position, time)
		if p.velocity.y > 0.5 and speed.y > 0.0:
			p.velocity.y += speed.y
		speed.y = 0.0
		state.ride = [AIR, time, speed] if speed.length_squared() > 0.01 else []
	elif ride.size() == 3:
		state.ride = [] if state.grounded or (ride[2] as Vector3) == Vector3.ZERO else ride
