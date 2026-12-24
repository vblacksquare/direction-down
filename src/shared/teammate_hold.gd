class_name TeammateHold
## A body that runs on walls (SurfaceWalk) holding on to a teammate. It takes hold when it jumps or leaps into one, or
## comes down on one; running into a teammate on the ground passes through as ever. It stays on them and crawls over them
## with the movement keys, jump pushes off, crouch lets go. The carrier feels nothing of it.
##
## What is kept is who is held and where on their body, never a path: the position is made of that and of where the
## carrier is. So the server and the predicting client agree however old their view of the carrier is: the client goes by
## the carrier it draws, the server by where that was at the rider's view tick (Player.mate).
##
## The carrier is asked for through the body: mate(peer) -> {"position", "velocity", "yaw", "radius", "height"}, or {}
## for one that cannot be held (gone, dead, moved to another place since, or holding on to this body), and mates() ->
## the peers that could be taken hold of.

# What is added to motor["grip"] while holding, so that holding nobody costs nothing in a snapshot.
const HOLD := 8  ## its place in the grip: [peer, way out of the carrier's middle in the carrier's frame]
const PEER := 0
const WAY := 1

## How fast a body crawls over another, m/s, and how far down their sides it gets (the y of the way out of their middle).
const CRAWL := 2.5
const LOWEST := -0.25
## It takes hold when its middle comes this much nearer than the two bodies are thick, metres.
const GRAB := 0.1
## Slower than this against them, m/s, it was not jumping into them: one put down on the same spot (a spawn, a revival)
## takes hold of nobody.
const TAKE_SPEED := 3.0
## The push off a teammate, as a share of a jump's.
const PUSH := 0.9


static func holding(motor: Dictionary) -> bool:
	var g: Array = motor.get("grip", [])
	return g.size() > HOLD


## The peer held on to, 0: nobody.
static func carrier(motor: Dictionary) -> int:
	var g: Array = motor.get("grip", [])
	return int(g[HOLD][PEER]) if g.size() > HOLD else 0


## Takes the hold out of `g` (a copy of motor["grip"] that is about to be stored).
static func drop(g: Array) -> void:
	if g.size() > HOLD:
		g.resize(HOLD)
		g[SurfaceWalk.RESTING] = SurfaceWalk.REST


## The part of SurfaceWalk.step for teammates. True: the body holds on and has been moved; the step is done.
static func step(body: CharacterBody3D, frame: Array, wish: Vector3, buttons: int, stats: Dictionary,
		state: Dictionary, g: Array, delta: float, free: bool) -> bool:
	var held := g.size() > HOLD
	if Dials.of("climb_teammates") <= 0.0:
		if held:
			_release(body, state, g, Vector3.ZERO)
		return false
	var size: float = body.size_scale() if body.has_method("size_scale") else 1.0
	var ride := SurfaceWalk.RIDE * size
	if not held:
		if free or float(state["stun_time"]) > 0.0 or float(g[SurfaceWalk.RESTING]) > 0.0 or state["grounded"]:
			return false
		return _take(body, size, ride, state, g)
	var hold: Array = g[HOLD]
	var mate: Dictionary = body.mate(int(hold[PEER]))
	if mate.is_empty() or free or float(state["stun_time"]) > 0.0 or float(g[SurfaceWalk.LEAP_TIME]) > 0.0:
		_release(body, state, g, mate.get("velocity", Vector3.ZERO))
		return false
	var turn := Basis(Vector3.UP, float(mate.yaw))
	var way: Vector3 = hold[WAY]
	var at := _surface(mate, turn * way)
	if buttons & NetConst.BTN_JUMP or float(state["jump_buffer"]) > 0.0:
		var push := PlayerMotor.jump_velocity(stats)
		state["jump_buffer"] = 0.0
		if push > 0.0:
			var n: Vector3 = at.normal
			_release(body, state, g, mate.velocity)
			body.velocity += Vector3.UP * push * clampf(n.y + 0.5, 0.0, 1.0) + Vector3(n.x, 0.0, n.z) * push * PUSH
			body.position += body.velocity * delta
			# Moved by hand, past anything that would stop it: not into the ground.
			SurfaceWalk._set_down(body, body.get_world_3d().direct_space_state, body.position + Vector3.UP * ride)
			state["coyote_time"] = 0.0
			return true
	# Over the body where the keys lead: towards it is up, away from it down.
	if wish.length_squared() > 0.01:
		var on := SurfaceWalk.along(wish, at.normal)
		var moved: Vector3 = at.position + on * CRAWL * delta - _middle(mate)
		way = turn.inverse() * moved.normalized()
		if way.y < LOWEST:
			var level := Vector2(way.x, way.z).normalized() * sqrt(1.0 - LOWEST * LOWEST)
			way = Vector3(level.x, LOWEST, level.y)
		g[HOLD] = [hold[PEER], way]
		at = _surface(mate, turn * way)
	_put(body, mate, at, ride, state, g, delta)
	return true


## Takes hold of a teammate the airborne body has flown into, if it was not on the way away from them.
static func _take(body: CharacterBody3D, size: float, ride: float, state: Dictionary, g: Array) -> bool:
	if not body.has_method("mates"):
		return false
	var c := body.position + Vector3.UP * ride
	var leaping := float(g[SurfaceWalk.LEAP_TIME]) > 0.0
	var velocity: Vector3 = g[SurfaceWalk.LEAP_VEL] if leaping else body.velocity
	for peer: int in body.mates():
		var mate: Dictionary = body.mate(peer)
		if mate.is_empty():
			continue
		var bottom: Vector3 = mate.position + Vector3.UP * float(mate.radius)
		var top: Vector3 = mate.position + Vector3.UP * maxf(float(mate.height) - float(mate.radius), float(mate.radius))
		var near := Geometry3D.get_closest_point_to_segment(c, bottom, top)
		var apart := c - near
		var against := velocity - (mate.velocity as Vector3)
		if apart.length() > float(mate.radius) + 0.4 * size - GRAB or against.length() < TAKE_SPEED \
				or against.dot(apart) > 0.01:
			continue
		var turn := Basis(Vector3.UP, float(mate.yaw))
		var out := c - _middle(mate)
		out = out.normalized() if out.length_squared() > 0.0001 else Vector3.UP
		out.y = maxf(out.y, LOWEST)
		g.resize(HOLD)
		g.append([peer, turn.inverse() * out.normalized()])
		g[SurfaceWalk.NORMAL] = Vector3.ZERO
		g[SurfaceWalk.LEAP_TIME] = 0.0
		g[SurfaceWalk.TURN] = 0.0
		g[SurfaceWalk.CARRIED] = false
		state["on_back"] = false
		state["back_ride"] = Vector3.ZERO
		state["jump_buffer"] = 0.0
		_put(body, mate, _surface(mate, out.normalized()), ride, state, g, NetConst.PHYS_DT)
		return true
	return false


## Puts the body on the spot and makes of it what a body standing on something is.
static func _put(body: CharacterBody3D, mate: Dictionary, at: Dictionary, ride: float, state: Dictionary, g: Array,
		delta: float) -> void:
	var n: Vector3 = at.normal
	var c: Vector3 = at.position + n * ride
	# Not into the level: under a low ceiling or against a wall it stays between them.
	var from := _middle(mate)
	var ray := PhysicsRayQueryParameters3D.create(from, c, 1)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		c = (hit.position as Vector3) + (from - c).normalized() * minf(0.3 * ride / SurfaceWalk.RIDE, from.distance_to(hit.position))
	body.position = c - Vector3.UP * ride
	# Low on their side its feet would be under the ground, and from there a release may fall through it.
	SurfaceWalk._set_down(body, body.get_world_3d().direct_space_state, c)
	body.velocity = mate.velocity
	g[SurfaceWalk.UP] = SurfaceWalk.turned(g[SurfaceWalk.UP], n, SurfaceWalk.UP_TURN * delta)
	state["grounded"] = true
	state["air_jumps"] = 0
	state["coyote_time"] = 0.0
	state["carry"] = false
	state["slide_vel"] = Vector3.ZERO
	state["slide_push"] = 0.0
	state["burst_time"] = 0.0
	state["burst_wait"] = 0.0


## Off the teammate, going on as fast as they were.
static func _release(body: CharacterBody3D, state: Dictionary, g: Array, velocity: Vector3) -> void:
	drop(g)
	body.velocity = velocity
	state["grounded"] = false
	state["carry"] = true


static func _middle(mate: Dictionary) -> Vector3:
	return (mate.position as Vector3) + Vector3.UP * float(mate.height) * 0.5


## Where the way out of the middle leaves the body, taken as an ellipsoid as thick and as tall: {"position", "normal"}.
static func _surface(mate: Dictionary, way: Vector3) -> Dictionary:
	var axes := Vector3(float(mate.radius), float(mate.height) * 0.5, float(mate.radius))
	var unit := way / axes
	var at := way / maxf(unit.length(), 0.0001)
	return {"position": _middle(mate) + at, "normal": (at / (axes * axes)).normalized()}


## Whether `rider` holds on to the player `peer`, or to one who does.
static func rides(players: Dictionary, rider: int, peer: int) -> bool:
	var at := rider
	for i in players.size():
		var p: Node = players.get(at)
		at = carrier(p.motor) if p else 0
		if at == peer:
			return true
		if at == 0:
			break
	return false


## Where a body holding on is, for drawing it on the carrier as drawn: {"position" (its own, RIDE under its middle),
## "normal"}. ride: the height of its middle over its position.
static func spot(mate: Dictionary, hold: Array, ride: float) -> Dictionary:
	var at := _surface(mate, Basis(Vector3.UP, float(mate.yaw)) * (hold[WAY] as Vector3))
	return {"position": (at.position as Vector3) + (at.normal as Vector3) * ride - Vector3.UP * ride, "normal": at.normal}


## What a ray from `from` to `to` meets of the carrier's body: {"position", "normal"}, or {}. For the feet of the one on it.
static func ray(mate: Dictionary, from: Vector3, to: Vector3) -> Dictionary:
	var middle := _middle(mate)
	var axes := Vector3(float(mate.radius), float(mate.height) * 0.5, float(mate.radius))
	var a := (from - middle) / axes
	var d := (to - from) / axes
	var dd := d.length_squared()
	var half := a.dot(d)
	var inside := half * half - dd * (a.length_squared() - 1.0)
	if dd < 0.000001 or inside < 0.0:
		return {}
	var t := (-half - sqrt(inside)) / dd
	if t < 0.0 or t > 1.0:
		return {}
	var at := from.lerp(to, t)
	return {"position": at, "normal": ((at - middle) / (axes * axes)).normalized()}
