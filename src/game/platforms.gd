class_name Platforms
extends Node
## Moving platforms, the node World/Platforms: boxes and cylinders that go along a path or are driven by a player, and
## carry whoever stands on them. The server sends a platform and its path once (and to late joiners), so both sides know
## where it is at any time of the server's clock; only driven ones are sent as they go. A client runs its own inputs, and
## the server each client's, with the platforms posed at that input's own time (the ninth element of a frame), so the
## prediction replays exactly. PlatformRide moves who stands on them, PlatformVehicles drives them, PlatformRiders takes
## enemies and items along.
##
## Hooks (client): "platform.draw" {world, platform, node, cancel}.

const SHAPES: Array[String] = ["box", "cylinder"]
const FIELDS: Array[String] = ["size", "shape", "center", "yaw", "path", "loop", "ease", "time", "wait", "start", "color",
	"model", "data", "seats", "exit_jump", "turn_view", "drive"]
const MAX_SIZE := 40.0
const MAX_PLATFORMS := 64
## A change of a running path starts this much later by default, so that clients hear of it before their inputs reach it.
const CHANGE_LEAD := 0.25
## How far from its own clock the server takes a client's time of an input, seconds.
const CLOCK_BACK := 1.0
const CLOCK_AHEAD := 0.25
## A client's clock jumps to the server's if they differ by more than this, else drifts there by CLOCK_DRIFT a snapshot.
const CLOCK_SNAP := 0.1
const CLOCK_DRIFT := 0.05

var world: World
## Id -> {id, size, shape, model, color, data, seats, exit_jump, turn_view, segments, drive, driver, state; body, node}.
var list: Dictionary = {}
var riders: PlatformRiders
var vehicles: PlatformVehicles
var _next := 0

# Owning client: the server's time of the input being made, and how far it has been set right.
var _clock := -1.0
var _shift := 0.0
var _shifts := PackedFloat64Array()
var _stamped := false


func _init(p_world: World) -> void:
	name = "Platforms"
	world = p_world
	riders = PlatformRiders.new(self)
	vehicles = PlatformVehicles.new(self)
	_shifts.resize(128)


# --- Server API ------------------------------------------------------------------

## Server: puts a platform into the level; returns its id, -1 if `d` is not one. `d`: size (Vector3; of a cylinder x is
## the diameter and y the height), shape, center and yaw, or path, loop, ease, time, wait (PlatformPath), start (the
## run's time it sets off, now by default), color, or model (a .glb whose origin is the middle of the floor), data, seats
## (Array of Vector3 from the middle), exit_jump (a jump leaves a seat), turn_view (riders' views turn with it), drive (id
## of api.platform_drive).
func add(d: Dictionary) -> int:
	if not world.is_server:
		return -1
	for key: Variant in d:
		if key not in FIELDS:
			push_warning("[platforms] unknown field '%s' (fields: %s)" % [key, ", ".join(FIELDS)])
	var size: Variant = d.get("size")
	var center: Variant = d.get("center", Vector3.ZERO)
	var shape := str(d.get("shape", "box"))
	var yaw := float(d.get("yaw", 0.0))
	var start := float(d.get("start", world.run_time))
	var drive := str(d.get("drive", ""))
	if not size is Vector3 or not (size as Vector3).is_finite() or (size as Vector3)[(size as Vector3).min_axis_index()] <= 0.0 \
			or (size as Vector3)[(size as Vector3).max_axis_index()] > MAX_SIZE or shape not in SHAPES \
			or not center is Vector3 or not (center as Vector3).is_finite() or not is_finite(yaw) or not is_finite(start):
		push_warning("[platforms] not a platform: size a Vector3 above 0 and at most %d, shape one of %s" % [MAX_SIZE, SHAPES])
		return -1
	if list.size() >= MAX_PLATFORMS:
		push_warning("[platforms] at most %d platforms" % MAX_PLATFORMS)
		return -1
	if drive != "" and not Content.platform_drives.has(drive):
		push_warning("[platforms] no drive '%s' (api.platform_drive)" % drive)
		return -1
	var spec := PlatformPath.compile(d, center, yaw)
	if spec.is_empty():
		return -1
	var at: Array = PlatformPath.pose(spec, 0.0)
	var seats: Array = (d.get("seats", []) as Array).filter(func(v: Variant) -> bool: return v is Vector3)
	if seats.is_empty():
		seats = [Vector3(0.0, (size as Vector3).y * 0.5, 0.0)]
	var s := {"id": _next, "size": size, "shape": shape, "color": d.get("color", Color(0.42, 0.45, 0.52)),
		"model": str(d.get("model", "")), "data": (d.get("data", {}) as Dictionary).duplicate(true), "seats": seats,
		"exit_jump": bool(d.get("exit_jump", true)), "turn_view": bool(d.get("turn_view", true)), "segments": [[start, spec]],
		"drive": drive, "driver": 0, "state": {}}
	if drive != "":
		s.state = {"center": at[0], "yaw": at[1], "velocity": Vector3.ZERO, "data": {}}
	_next += 1
	_take_in(s)
	for peer: int in world.ready_peers:
		_s_add.rpc_id(peer, _pack(s))
	return s.id


## Server: takes a platform away; whoever stood on it falls.
func remove(id: int) -> void:
	if not world.is_server or not list.has(id):
		return
	_drop(id)
	for peer: int in world.ready_peers:
		_s_remove.rpc_id(peer, id)


## Server: gives a platform another path (as of add()), from `options.start` on (CHANGE_LEAD from now by default).
## `options`: start, loop, ease, time, wait. False if there is no such platform or path, or it is driven.
func set_path(id: int, path: Variant, options: Dictionary = {}) -> bool:
	var s: Dictionary = list.get(id, {})
	if not world.is_server or s.is_empty() or s.drive != "":
		return false
	var start := float(options.get("start", world.run_time + CHANGE_LEAD))
	var was := pose(id, start)
	var spec := PlatformPath.compile(options.merged({"path": path}, true), was.origin, was.basis.get_euler().y)
	if spec.is_empty() or not is_finite(start):
		return false
	_add_segment(s, start, spec)
	for peer: int in world.ready_peers:
		_s_path.rpc_id(peer, id, s.segments)
	return true


## Server: stops it where it will be at `at` (CHANGE_LEAD from now by default).
func stop(id: int, at: float = -1.0) -> bool:
	return set_path(id, [], {"start": world.run_time + CHANGE_LEAD if at < 0.0 else at})


## Where a platform is (its middle, turned) at a time of the run, `world.run_time` by default. A driven one is where it
## is now, whatever the time.
func pose(id: int, time: float = -1.0) -> Transform3D:
	var s: Dictionary = list.get(id, {})
	if s.is_empty():
		return Transform3D.IDENTITY
	return _pose_of(s, world.run_time if time < 0.0 else time)


## How fast the point `at` of a platform moves, m/s.
func velocity_at(id: int, at: Vector3, time: float = -1.0) -> Vector3:
	var s: Dictionary = list.get(id, {})
	if s.is_empty():
		return Vector3.ZERO
	var t := world.run_time if time < 0.0 else time
	if s.drive != "":
		return s.state.velocity
	var local := _pose_of(s, t).affine_inverse() * at
	return (_pose_of(s, t) * local - _pose_of(s, t - NetConst.PHYS_DT) * local) / NetConst.PHYS_DT


## The id of the platform whose top is under `at` (within `slack` metres of it, `beyond` past its edge), -1 for none.
func under(at: Vector3, slack: float = 0.25, beyond: float = 0.3, time: float = -1.0) -> int:
	var t := world.run_time if time < 0.0 else time
	var best := -1
	var best_top := -INF
	for s: Dictionary in list.values():
		var xf := _pose_of(s, t)
		var local := xf.affine_inverse() * at
		var half: Vector3 = s.size * 0.5
		if absf(local.y - half.y) <= slack and in_footprint(s, local, beyond) and xf.origin.y + half.y > best_top:
			best = s.id
			best_top = xf.origin.y + half.y
	return best


## Server: the player (or its peer id) sits down on a seat, the first free one with -1. False if it may not.
func sit(id: int, who: Variant, seat: int = -1) -> bool:
	return vehicles.sit(id, who, seat)


## Server: the player takes the wheel (seat 0) of a platform with a "drive"; 0 or null: nobody drives.
func drive(id: int, who: Variant) -> bool:
	return vehicles.drive(id, who)


## Server: the player gets off its seat.
func leave(who: Variant) -> void:
	vehicles.leave(who)


func driver_of(id: int) -> int:
	return int(list.get(id, {}).get("driver", 0))


# --- Both sides ------------------------------------------------------------------

static func in_footprint(s: Dictionary, local: Vector3, beyond: float) -> bool:
	if s.shape == "cylinder":
		return Vector2(local.x, local.z).length() <= s.size.x * 0.5 + beyond
	return absf(local.x) <= s.size.x * 0.5 + beyond and absf(local.z) <= s.size.z * 0.5 + beyond


## Whether a point is inside a platform as posed now: projectiles stop there.
func blocks(p: Vector3) -> bool:
	for s: Dictionary in list.values():
		var local: Vector3 = (s.posed as Transform3D).affine_inverse() * p
		if absf(local.y) <= s.size.y * 0.5 and in_footprint(s, local, 0.0):
			return true
	return false


## Client: where to draw what stands at `p` of the past that other things are drawn in: with the platform it is on.
func shown(p: Vector3) -> Vector3:
	for s: Dictionary in list.values():
		if not s.has("then"):
			continue
		var local: Vector3 = (s.then as Transform3D) * p
		if local.y - s.size.y * 0.5 >= -0.3 and local.y - s.size.y * 0.5 <= 0.5 and in_footprint(s, local, 0.2):
			return (s.drawn as Transform3D) * local
	return p


## The time of the server's clock an input frame is run at.
func input_time(frame: Array) -> float:
	if frame.size() <= NetConst.F_TIME:
		return world.run_time
	var t := float(frame[NetConst.F_TIME])
	return clampf(t, world.run_time - CLOCK_BACK, world.run_time + CLOCK_AHEAD) if world.is_server else t


## Puts the bodies where they are at `time`: what the physics of this moment meets.
func pose_bodies(time: float) -> void:
	for s: Dictionary in list.values():
		_pose_body(s, _pose_of(s, time))


func _pose_body(s: Dictionary, xf: Transform3D) -> void:
	if s.posed == xf:
		return
	s.posed = xf
	PhysicsServer3D.body_set_state((s.body as StaticBody3D).get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)


func _pose_of(s: Dictionary, t: float) -> Transform3D:
	if s.drive != "":
		return vehicles.pose(s, t)
	var segments: Array = s.segments
	var i := segments.size() - 1
	while i > 0 and float(segments[i][0]) > t:
		i -= 1
	var at: Array = PlatformPath.pose(segments[i][1], t - float(segments[i][0]))
	return Transform3D(Basis(Vector3.UP, at[1]), at[0])


func _add_segment(s: Dictionary, start: float, spec: Dictionary) -> void:
	var segments: Array = s.segments
	while not segments.is_empty() and float(segments[-1][0]) >= start:
		segments.pop_back()
	segments.append([start, spec])
	# Older ones are kept long enough for the inputs still under way.
	while segments.size() > 1 and float(segments[1][0]) < world.run_time - 2.0 * CLOCK_BACK:
		segments.pop_front()


# --- Server ----------------------------------------------------------------------

## Server, every tick after the players: the bodies go to the present, riders go with them.
func server_tick(delta: float) -> void:
	if list.is_empty():
		return
	vehicles.server_tick(delta)
	pose_bodies(world.run_time)
	riders.server_tick()


## Server: what a peer that looks at the level needs.
func send_to(peer: int) -> void:
	_s_all.rpc_id(peer, list.values().map(_pack), riders.pack())


func _pack(s: Dictionary) -> Array:
	return [s.id, s.size, s.shape, s.color, s.model, s.data, s.seats, s.exit_jump, s.turn_view, s.segments, s.drive,
		s.driver, s.state]


## Everything goes: another level, or another run.
func clear() -> void:
	for id: int in list.keys():
		_drop(id)
	riders.clear()
	_clock = -1.0


func _drop(id: int) -> void:
	var s: Dictionary = list[id]
	if is_instance_valid(s.body):
		s.body.get_parent().remove_child(s.body)
		s.body.queue_free()
	if s.has("node") and is_instance_valid(s.node):
		s.node.queue_free()
	list.erase(id)
	if list.is_empty() and world.level:
		world.level.movers = null


func _take_in(s: Dictionary) -> void:
	if list.has(s.id):
		_drop(s.id)
	var shape: Shape3D
	if s.shape == "cylinder":
		var round_shape := CylinderShape3D.new()
		round_shape.radius = s.size.x * 0.5
		round_shape.height = s.size.y
		shape = round_shape
	else:
		var box := BoxShape3D.new()
		box.size = s.size
		shape = box
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(node)
	s["state_time"] = world.run_time
	s["posed"] = _pose_of(s, world.run_time)
	body.transform = s.posed
	world.level.add_child(body)
	s["body"] = body
	list[s.id] = s
	world.level.movers = self
	if not world.is_server and not world.is_bot:
		_make_view(s)


# --- Client ----------------------------------------------------------------------

## Owning client, once for every input frame it makes (not for replays): the frame gets the server's time it will be run
## at, the view turns with the platform underfoot, and the wheel is turned.
func client_frame(p: Player, frame: Array) -> void:
	if list.is_empty() and not _timed_hooks():
		_clock = -1.0  # nothing keeps it while frames carry no time: it starts over
		return
	_advance()
	var ride: Array = p.motor.ride
	if p.alive and ride.size() >= 3 and int(ride[0]) >= 0:
		var s: Dictionary = list.get(ride[0], {})
		if not s.is_empty() and s.turn_view and s.drive == "":
			var turn := angle_difference(_pose_of(s, ride[1]).basis.get_euler().y, _pose_of(s, _clock).basis.get_euler().y)
			frame[3] = wrapf(float(frame[3]) + turn, -PI, PI)
	frame.append(_clock)
	_shifts[int(frame[0]) & 127] = _shift
	vehicles.client_drive(p, frame)


static func _timed_hooks() -> bool:
	return Hooks.has_handlers("move.before") or Hooks.has_handlers("move.velocity") or Hooks.has_handlers("move.after")


func _advance() -> void:
	_stamped = true
	if _clock < 0.0 or absf(_clock - world.run_time) > 2.0:
		_clock = world.run_time
	else:
		_clock += NetConst.PHYS_DT * MatchClock.speed()


## Owning client: the server ran `frame` of ours at its present time (that of the snapshot): the clock follows it.
func synced(frame: Array) -> void:
	if frame.size() <= NetConst.F_TIME:
		return
	var error := world.run_time - (float(frame[NetConst.F_TIME]) + _shift - _shifts[int(frame[0]) & 127])
	var step := error if absf(error) > CLOCK_SNAP else error * CLOCK_DRIFT
	_clock += step
	_shift += step


## Client, every physics tick after the local player: where the platforms are drawn.
func client_tick() -> void:
	if list.is_empty():
		return
	if not _stamped and not world.paused:
		_advance()
	_stamped = false
	for s: Dictionary in list.values():
		var at := _pose_of(s, _clock)
		s["prev"] = s.get("cur", at)
		s["cur"] = at if s.drive == "" or s.driver == multiplayer.get_unique_id() else (s.prev as Transform3D).interpolate_with(at, 0.5)
		_pose_body(s, at)
	riders.client_tick()


func _process(_delta: float) -> void:
	if world.is_server or list.is_empty():
		return
	# Enemies and other players are drawn this far behind the platforms.
	var lag := clampf(_clock - world.run_time + NetConst.INTERP_DELAY, 0.0, CLOCK_BACK)
	var fraction := Engine.get_physics_interpolation_fraction()
	for s: Dictionary in list.values():
		if not s.has("cur"):
			continue
		s["drawn"] = (s.prev as Transform3D).interpolate_with(s.cur, fraction)
		s["then"] = (s.drawn if s.drive != "" else _pose_of(s, _clock - lag)).affine_inverse()
		if s.has("node") and is_instance_valid(s.node):
			s.node.transform = s.drawn


func _make_view(s: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Platform%d" % s.id
	node.transform = s.posed
	world.level.add_child(node)
	s["node"] = node
	if Hooks.emit("platform.draw", {"world": world, "platform": s, "node": node, "cancel": false}).cancel:
		return
	var scene: PackedScene = ModFiles.scene(s.model) if s.model != "" else null
	if scene:
		var model := scene.instantiate() as Node3D
		model.position.y = -s.size.y * 0.5
		node.add_child(model)
		return
	var mi := MeshInstance3D.new()
	if s.shape == "cylinder":
		var disc := CylinderMesh.new()
		disc.top_radius = s.size.x * 0.5
		disc.bottom_radius = s.size.x * 0.5
		disc.height = s.size.y
		mi.mesh = disc
	else:
		var box := BoxMesh.new()
		box.size = s.size
		mi.mesh = box
	mi.material_override = Palette.solid(s.color)
	node.add_child(mi)


func _unpack(e: Array) -> Dictionary:
	return {"id": e[0], "size": e[1], "shape": e[2], "color": e[3], "model": e[4], "data": e[5], "seats": e[6],
		"exit_jump": e[7], "turn_view": e[8], "segments": e[9], "drive": e[10], "driver": e[11], "state": e[12]}


## In the order and after the delay the snapshots come in (--sim-lag).
func _arrived(action: Callable) -> void:
	if world.net_sim:
		world.net_sim.delay(action)
	else:
		action.call()


@rpc("authority", "reliable")
func _s_all(entries: Array, holds: Array) -> void:
	_arrived(func() -> void:
		clear()
		for e: Array in entries:
			_take_in(_unpack(e))
		riders.apply(holds))


@rpc("authority", "reliable")
func _s_add(entry: Array) -> void:
	_arrived(func() -> void: _take_in(_unpack(entry)))


@rpc("authority", "reliable")
func _s_remove(id: int) -> void:
	_arrived(func() -> void:
		if list.has(id):
			_drop(id))


@rpc("authority", "reliable")
func _s_path(id: int, segments: Array) -> void:
	_arrived(func() -> void:
		if list.has(id):
			list[id].segments = segments)


@rpc("authority", "reliable")
func _s_driver(id: int, peer: int) -> void:
	_arrived(func() -> void:
		if list.has(id):
			list[id].driver = peer)


@rpc("authority", "unreliable_ordered")
func _s_driven(time: float, records: Array) -> void:
	if world.net_sim:
		world.net_sim.send(vehicles.received.bind(time, records))
	else:
		vehicles.received(time, records)


@rpc("authority", "reliable")
func _s_hold(pickup: int, platform: int, local: Vector3) -> void:
	_arrived(riders.hold.bind(pickup, platform, local))
