class_name PlatformVehicles
extends RefCounted
## Seats on platforms, and platforms driven by a player (api.platform_drive). The mod's drive function turns the input
## into the platform's state {center, yaw, velocity, data}; the game then moves it by the velocity and stops it at the
## level. It runs on the server, and in the driver's client for its own vehicle, which replays the inputs the server has
## not run yet when the state arrives.

## A driven platform that stands still is sent this many more times.
const SETTLE := 15
## Seconds the others' clients carry a vehicle's speed on past the last word of it.
const EXTRAPOLATE := 0.3

var _movers: Platforms
var _tick := 0


func _init(movers: Platforms) -> void:
	_movers = movers


func pose(s: Dictionary, t: float) -> Transform3D:
	var state: Dictionary = s.state
	var center: Vector3 = state.center
	if not _movers.world.is_server and not _predicts(s):
		center += (state.velocity as Vector3) * clampf(t - float(s.state_time), 0.0, EXTRAPOLATE)
	return Transform3D(Basis(Vector3.UP, state.yaw), center)


func _predicts(s: Dictionary) -> bool:
	return s.driver != 0 and s.driver == _movers.multiplayer.get_unique_id() \
		and bool(Content.platform_drives.get(s.drive, {}).get("predict", false))


# --- Server ----------------------------------------------------------------------

func player_of(who: Variant) -> Player:
	if who is Player:
		return who
	return _movers.world.players.get(who) if who is int else null


func sit(id: int, who: Variant, seat: int) -> bool:
	var p := player_of(who)
	var s: Dictionary = _movers.list.get(id, {})
	if not _movers.world.is_server or s.is_empty() or p == null or not p.alive:
		return false
	var taken: Array = []
	for other: Player in _movers.world.players.values():
		var ride: Array = other.motor.ride
		if other != p and ride.size() == 4 and int(ride[0]) == id:
			taken.append(int(ride[3]))
	if seat < 0:
		for i in s.seats.size():
			if i not in taken:
				seat = i
				break
	if seat < 0 or seat >= s.seats.size() or seat in taken:
		return false
	p.teleport(_movers.pose(id) * (s.seats[seat] as Vector3))
	p.motor.ride = [id, _movers.world.run_time, s.seats[seat], seat]
	p.motor.grounded = true
	return true


func drive(id: int, who: Variant) -> bool:
	var s: Dictionary = _movers.list.get(id, {})
	if not _movers.world.is_server or s.is_empty() or s.drive == "":
		return false
	var p := player_of(who)
	var old := player_of(int(s.driver))
	if old and old != p:
		leave(old)
	if p == null:
		_set_driver(s, 0)
		return who == null or (who is int and who == 0)
	if not sit(id, p, 0):
		return false
	_set_driver(s, p.peer_id)
	return true


func leave(who: Variant) -> void:
	var p := player_of(who)
	if not _movers.world.is_server or p == null or p.motor.ride.size() != 4:
		return
	p.teleport(p.position + Vector3(0.0, 0.05, 0.0))


func _set_driver(s: Dictionary, peer: int) -> void:
	if s.driver == peer:
		return
	s.driver = peer
	s["send"] = SETTLE
	for rp: int in _movers.world.ready_peers:
		_movers._s_driver.rpc_id(rp, s.id, peer)


## Server: what a driver's input frame does to its vehicle.
func server_drive(p: Player, frame: Array, delta: float) -> void:
	var ride: Array = p.motor.ride
	if ride.size() != 4:
		return
	var s: Dictionary = _movers.list.get(ride[0], {})
	if not s.is_empty() and s.drive != "" and s.driver == p.peer_id:
		_drive(s, frame, delta, float(p.motor.time))


func server_tick(delta: float) -> void:
	var world := _movers.world
	for p: Player in world.players.values():
		if not p.alive and p.motor.ride.size() == 4:
			p.motor.ride = []
			p.motor.grounded = false
	for s: Dictionary in _movers.list.values():
		if s.drive == "":
			continue
		var driver := player_of(int(s.driver))
		if s.driver != 0 and (driver == null or driver.motor.ride.size() != 4 or int(driver.motor.ride[0]) != int(s.id)):
			_set_driver(s, 0)
		if s.driver == 0:
			_drive(s, [], delta, world.run_time)
	_tick += 1
	if _tick % NetConst.SNAPSHOT_EVERY == 0:
		_send()


func _send() -> void:
	var out := records()
	if out.is_empty():
		return
	for rp: int in _movers.world.ready_peers:
		if _movers.world._reachable(rp):
			_movers._s_driven.rpc_id(rp, _movers.world.run_time, out)


## The driven platforms there is news of: [id, state, the driver's last input run].
func records() -> Array:
	var out: Array = []
	for s: Dictionary in _movers.list.values():
		if s.drive == "" or (s.driver == 0 and int(s.get("send", 0)) <= 0):
			continue
		s["send"] = int(s.get("send", 0)) - 1
		var driver := player_of(int(s.driver))
		out.append([s.id, s.state.duplicate(true), driver.last_processed_seq if driver else 0])
	return out


# --- Both sides ------------------------------------------------------------------

## One step of the drive function and of the move it asks for. `frame` [] without a driver.
func _drive(s: Dictionary, frame: Array, delta: float, time: float) -> void:
	var drive: Dictionary = Content.platform_drives.get(s.drive, {})
	if drive.is_empty():
		return
	var world := _movers.world
	var was := [s.state.center, s.state.yaw]
	var state: Dictionary = s.state.duplicate(true)
	var at: Vector3 = state.center
	var input := {"driven": not frame.is_empty(), "move": Vector2.ZERO, "yaw": state.yaw, "pitch": 0.0, "buttons": 0,
		"frame": frame, "time": time, "ground": world.level.height_at(at.x, at.z), "world": world, "platform": s}
	if not frame.is_empty():
		input.move = Vector2(float(frame[1]), float(frame[2])).limit_length(1.0)
		input.yaw = float(frame[3])
		input.pitch = float(frame[4])
		input.buttons = int(frame[NetConst.F_BUTTONS])
	(drive.drive as Callable).call(input, state, delta)
	if not (state.get("center") is Vector3 and state.get("velocity") is Vector3 and state.get("data") is Dictionary) \
			or not (state.center as Vector3).is_finite() or not (state.velocity as Vector3).is_finite() \
			or not is_finite(float(state.get("yaw", NAN))):
		return
	s.state = state
	_move(s, delta)
	if s.state.center != was[0] or s.state.yaw != was[1]:
		s["send"] = SETTLE


## Moves it by its velocity; the level stops it and bends its way.
func _move(s: Dictionary, delta: float) -> void:
	var state: Dictionary = s.state
	var motion: Vector3 = (state.velocity as Vector3) * delta
	if motion.length_squared() < 0.0000001:
		return
	var box := BoxShape3D.new()
	# Less than the whole height, so that what it skims over does not hold it.
	box.size = s.size * Vector3(1.0, 0.8, 1.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1
	query.exclude = [(s.body as StaticBody3D).get_rid()]
	var space := _movers.world.get_world_3d().direct_space_state
	var center: Vector3 = state.center
	for i in 2:
		query.transform = Transform3D(Basis(Vector3.UP, state.yaw), center)
		query.motion = motion
		var share := space.cast_motion(query)
		center += motion * share[0]
		if share[0] >= 1.0:
			break
		query.transform.origin = center + motion * (share[1] - share[0] + 0.01)
		query.motion = Vector3.ZERO
		var rest := space.get_rest_info(query)
		if rest.is_empty():
			state.velocity = Vector3.ZERO
			break
		var normal: Vector3 = rest.normal
		motion = (motion * (1.0 - share[0])).slide(normal)
		state.velocity = (state.velocity as Vector3).slide(normal)
	state.center = _movers.world.level.clamp_inside(center)


# --- Client ----------------------------------------------------------------------

## The driver's own new input, once.
func client_drive(p: Player, frame: Array) -> void:
	var ride: Array = p.motor.ride
	if not p.alive or ride.size() != 4:
		return
	var s: Dictionary = _movers.list.get(ride[0], {})
	if not s.is_empty() and s.drive != "" and _predicts(s):
		_drive(s, frame, NetConst.PHYS_DT * MatchClock.speed(), _movers.input_time(frame))


func received(time: float, records: Array) -> void:
	var me := _movers.world.local_player
	for r: Array in records:
		var s: Dictionary = _movers.list.get(r[0], {})
		if s.is_empty():
			continue
		s.state = r[1]
		s["state_time"] = time
		if me and _predicts(s):
			for frame: Array in me.history:
				if int(frame[0]) > int(r[2]):
					_drive(s, frame, NetConst.PHYS_DT * MatchClock.speed(), _movers.input_time(frame))
