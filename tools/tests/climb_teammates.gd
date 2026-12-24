extends Node
## A body that runs on walls holding on to a teammate (TeammateHold): taken hold of by a jump or a landing, never by
## running past; carried along; pushing off and letting go; the carrier dying, being moved and leaving; two such bodies;
## the client's prediction against the server under latency; feet that stay over the ground, held and let go. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/climb_teammates.gd

const DT := 1.0 / 60.0
## One-way latency of the prediction check, ticks (100 ms).
const LATENCY := 6

var _world: World
var _frames := 0
var _failed := 0
var _peer := 1


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_running_past, _check_jump_and_carried, _check_landing, _check_leap,
			_check_spawn,
			_check_leaving, _check_losing,
			_check_two, _check_friendly_fire, _check_rule, _check_drawn, _check_over_ground]:
		check.call()
		_clear()
	_check_prediction()
	print("[test] climb_teammates: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_running_past() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 13.0))
	var stood := mate.position
	_run(walker, 1.0, Vector2(0.0, -1.0))
	_check("running into a teammate passes through", [TeammateHold.carrier(walker.motor), walker.position.z < 9.0],
		[0, true])
	_check("... and does not move them", mate.position, stood)


func _check_jump_and_carried() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 12.0))
	_jump_at(walker, mate)
	_check("a jump into a teammate takes hold", TeammateHold.carrier(walker.motor), mate.peer_id)
	_run(walker, 0.5)
	var offset := walker.position - mate.position
	_check("it stays on them", [TeammateHold.carrier(walker.motor), offset.length() < 2.5, walker.motor.grounded],
		[mate.peer_id, true, true])
	# The carrier runs, jumps and turns: the rider goes with them.
	var from := mate.position
	for i in 90:
		var buttons := NetConst.BTN_JUMP if i == 20 else 0
		_step(mate, Vector2(0.0, -1.0), 1.0, buttons)
		_step(walker)
	_check("the carrier got somewhere", mate.position.distance_to(from) > 4.0, true)
	_check_near("the rider came along", walker.position.distance_to(mate.position), offset.length(), 0.5)
	# The carrier is not slowed, pushed or blocked: alone it runs as far.
	var alone := _player("archer", _ground(10.0, 10.0))
	alone.yaw = 1.0
	for i in 90:
		_step(alone, Vector2(0.0, -1.0), 1.0, NetConst.BTN_JUMP if i == 20 else 0)
	_check("the carrier moves as alone", alone.position.distance_to(mate.position), 0.0, 0.001)
	# It crawls over them with the keys: up to the top.
	for i in 120:
		_step(walker, Vector2(0.0, -1.0), _yaw_to(walker, mate))
		_step(mate)
	_check("towards them it gets on top", walker.position.y > mate.position.y + 1.3, true)
	var top := walker.position
	for i in 60:
		_step(walker, Vector2(0.0, 1.0), 0.0)
		_step(mate)
	_check("and crawls down their side again", [walker.position.y < top.y - 0.2, TeammateHold.carrier(walker.motor)],
		[true, mate.peer_id])


func _check_landing() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 10.0) + Vector3(0.0, 5.0, 0.0))
	_run(walker, 1.5)
	_check("coming down on a teammate takes hold", TeammateHold.carrier(walker.motor), mate.peer_id)
	_check("... on top of them", walker.position.y > mate.position.y + 1.2, true)


## The leap ends on a teammate in its way as it would on a wall.
func _check_leap() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 16.0))
	var way := walker.position.direction_to(mate.position + Vector3.UP)
	SurfaceWalk.leap(walker.motor, way, 20.0, 0.6)
	_run(walker, 0.6)
	_check("a leap into a teammate takes hold", TeammateHold.carrier(walker.motor), mate.peer_id)
	SurfaceWalk.leap(walker.motor, Vector3(0.0, 0.6, 0.8), 20.0, 0.6)
	_run(walker, 0.3)
	_check("... and a leap leaves them", [TeammateHold.carrier(walker.motor), walker.position.z > 12.0], [0, true])


## Put down on the same spot (a spawn, a revival at the reviver's feet), it takes hold of nobody.
func _check_spawn() -> void:
	_player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 20.0))
	walker.teleport(_ground(10.0, 10.0) + Vector3(0.0, 0.05, 0.0))
	walker.motor = PlayerMotor.new_state()
	_run(walker, 1.0)
	_check("a spawn on a teammate takes hold of nobody", TeammateHold.carrier(walker.motor), 0)


func _check_leaving() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 12.0))
	_jump_at(walker, mate)
	_run(walker, 0.3)
	var high := walker.position.y
	_step(walker, Vector2.ZERO, 0.0, NetConst.BTN_JUMP)
	_check("jump pushes off", [TeammateHold.carrier(walker.motor), walker.velocity.y > 3.0], [0, true])
	_run(walker, 0.2)
	_check("... and it flies free", [TeammateHold.carrier(walker.motor), walker.position.y > high], [0, true])
	_run(walker, 1.5)
	_jump_at(walker, mate)
	_step(walker, Vector2.ZERO, 0.0, NetConst.BTN_CROUCH)
	_check("crouch lets go", TeammateHold.carrier(walker.motor), 0)
	_run(walker, 1.0, Vector2.ZERO, 0.0, NetConst.BTN_CROUCH)
	_check("... and it drops", walker.position.y < _ground(walker.position.x, walker.position.z).y + 0.3, true)


func _check_losing() -> void:
	for how: String in ["dies", "is moved", "leaves"]:
		var mate := _player("archer", _ground(10.0, 10.0))
		var walker := _player("walker", _ground(10.0, 12.0))
		_jump_at(walker, mate)
		_check("holding before the carrier %s" % how, TeammateHold.carrier(walker.motor), mate.peer_id)
		var at := walker.position
		match how:
			"dies":
				mate.alive = false
			"is moved":
				mate.teleport(_ground(30.0, 30.0))
			"leaves":
				_world.players.erase(mate.peer_id)
				mate.free()
		_step(walker)
		_check("let go when the carrier %s, where it was" % how,
			[TeammateHold.carrier(walker.motor), walker.position.distance_to(at) < 1.0], [0, true])
		_clear()
	# Its own death: the body does not hang in the air.
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 12.0))
	_jump_at(walker, mate)
	walker.alive = false
	for i in 120:
		walker.server_tick(DT)
	_check("a dead rider falls off", [TeammateHold.carrier(walker.motor),
		walker.position.y < _ground(walker.position.x, walker.position.z).y + 0.5], [0, true])


func _check_two() -> void:
	var a := _player("walker", _ground(10.0, 10.0))
	var b := _player("walker", _ground(10.0, 10.0) + Vector3(0.0, 3.0, 0.0))
	_run(b, 1.0)
	_check("one Walker holds another it came down on", TeammateHold.carrier(b.motor), a.peer_id)
	# The one below jumps with the other right on it: it cannot take hold back.
	var caught := 0
	for i in 60:
		_step(a, Vector2.ZERO, 0.0, NetConst.BTN_JUMP if i == 0 else 0)
		_step(b)
		caught = maxi(caught, TeammateHold.carrier(a.motor))
	_check("... who cannot hold it back", [caught, TeammateHold.carrier(b.motor)], [0, a.peer_id])
	# A third on top of them: a chain that keeps together as the bottom one goes.
	var c := _player("walker", b.position + Vector3(0.0, 3.0, 0.0))
	_run(c, 1.5)
	_check("a third holds one of them", TeammateHold.carrier(c.motor) != 0, true)
	for i in 90:
		_step(a, Vector2(0.0, -1.0), 1.0)
		_step(b)
		_step(c)
	_check("the chain holds", [TeammateHold.carrier(b.motor), TeammateHold.carrier(c.motor) != 0,
		b.position.distance_to(a.position) < 2.5, c.position.distance_to(a.position) < 4.0], [a.peer_id, true, true, true])


func _check_friendly_fire() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 12.0))
	var other := _player("archer", _ground(10.0, 7.0))
	_world.friendly_fire = true
	_jump_at(walker, mate)
	var me := {"kind": "player", "id": mate.peer_id}
	var hit := FriendlyFire.around(_world, me, walker.middle(), 6.0)
	_check("the carrier's blows go past the rider, not past others", hit.map(func(b: Dictionary) -> int: return b.id),
		[other.peer_id])
	_check("others' blows do not", FriendlyFire.around(_world, {"kind": "player", "id": other.peer_id}, walker.middle(), 1.0)
		.any(func(b: Dictionary) -> bool: return b.id == walker.peer_id), true)
	_world.friendly_fire = false


func _check_rule() -> void:
	var mate := _player("archer", _ground(10.0, 10.0))
	var walker := _player("walker", _ground(10.0, 12.0))
	_world.set_rule("climb_teammates", 0.0, "test")
	_jump_at(walker, mate)
	_check("with the rule off nobody is held", TeammateHold.carrier(walker.motor), 0)
	_world.set_rule("climb_teammates", 1.0, "test")
	var archer := _player("archer", _ground(10.0, 10.0) + Vector3(0.0, 4.0, 0.0))
	_run(archer, 1.5)
	_check("an ordinary body holds nobody", TeammateHold.carrier(archer.motor), 0)


## The client draws a rider on the carrier as it draws them, not where the rider's own snapshots put it.
func _check_drawn() -> void:
	var client := _client_world()
	var mate := client._create_player(2, "Mate", false, _ground(10.0, 10.0), "archer")
	var walker := client._create_player(3, "Rider", false, _ground(20.0, 20.0), "walker")
	var now := Time.get_ticks_msec() / 1000.0
	mate.snaps = [[now - 1.0, _ground(10.0, 10.0), 0.0, 0.0], [now + 1.0, _ground(10.0, 10.0), 0.0, 0.0]]
	walker.snaps = [[now - 1.0, _ground(20.0, 20.0), 0.0, 0.0], [now + 1.0, _ground(20.0, 20.0), 0.0, 0.0]]
	walker.motor.grip = SurfaceWalk.fresh()
	walker.motor.grip.append([2, Vector3.UP])
	var at: Vector3 = walker.drawn_place()[0]
	_check("drawn on top of the drawn carrier", [at.distance_to(mate.position) < 2.5, at.y > mate.position.y + 1.2],
		[true, true])
	# On the carrier's own screen: its feet go along, and it does not fill the screen.
	client.local_player = mate
	walker.motor.grounded = true
	for i in 3:
		walker._process(DT)
	var feet: Array[Vector3] = walker.rig.feet()
	_check("see-through to the one who carries it", _fade_of(walker), Player.RIDER_FADE, 0.001)
	var along := Vector3(3.0, 0.0, 0.0)
	mate.snaps = [[now - 1.0, _ground(10.0, 10.0) + along, 0.0, 0.0], [now + 1.0, _ground(10.0, 10.0) + along, 0.0, 0.0]]
	walker._process(DT)
	var went := 0.0
	for k in feet.size():
		went += (walker.rig.feet()[k] - feet[k]).dot(along.normalized()) / feet.size()
	_check("... and its feet go where the carrier goes", went, 3.0, 0.6)
	walker.motor.grip = SurfaceWalk.fresh()
	walker._process(DT)
	_check("solid again off them", _fade_of(walker), 0.0, 0.001)
	client.queue_free()


## A server rider and the client's own copy of it get the same frames, the server's LATENCY ticks later, while the
## carrier runs about. The client goes by the carrier it draws, INTERP_DELAY old; the server by where that was at the
## frame's view tick. So both put the rider at the same place for the same frame.
func _check_prediction() -> void:
	var client := _client_world()
	var mate := _player("archer", _ground(10.0, 10.0))
	var server := _player("walker", _ground(10.0, 12.0))
	var copy := client._create_player(server.peer_id, "Copy", true, server.position, "walker")
	var drawn := client._create_player(mate.peer_id, "Mate", false, mate.position, "archer")
	copy.items = server.items.duplicate()
	copy.recompute_stats()
	copy.motor = server.motor.duplicate(true)
	var interp := roundi(NetConst.INTERP_DELAY / NetConst.PHYS_DT)
	var yaw := _yaw_to(server, mate)
	var frames: Array = []
	var predicted: Array = []
	var held := 0
	var held_while_moving := 0
	var gap := 0.0
	var moved := 0.0
	for i in 260:
		_world.tick += 1
		_step(mate, Vector2(0.0, -1.0) if i > 60 and i < 150 else Vector2.ZERO, 1.2, NetConst.BTN_JUMP if i == 100 else 0)
		var seen: Array = mate._past_at(_world.tick - interp)
		var now := Time.get_ticks_msec() / 1000.0 - NetConst.INTERP_DELAY
		var older: Array = mate._past_at(_world.tick - interp - Player.VELOCITY_TICKS)
		# As its snapshots would say: where it was then, and before that.
		drawn.snaps = [[now - Player.VELOCITY_TICKS * DT, older[0], older[1], 0.0], [now, seen[0], seen[1], 0.0],
			[now + 1.0, seen[0], seen[1], 0.0]]
		var buttons := NetConst.BTN_JUMP if i == 2 or i == 220 else 0
		# It runs at the carrier and jumps; then it crawls over them while they run.
		var move := Vector2(0.0, -1.0) if i < 30 or (i > 90 and i < 130) else Vector2.ZERO
		frames.append([i + 1, move.x, move.y, yaw, 0.0, buttons, [], _world.tick])
		copy._predict(frames[i], DT)
		predicted.append(copy.position)
		if i >= LATENCY:
			server.receive_input([frames[i - LATENCY]])
			server.server_tick(DT)
			if TeammateHold.holding(server.motor) and i - LATENCY > 50 and i - LATENCY < 215:
				held += 1
				gap = maxf(gap, server.position.distance_to(predicted[i - LATENCY]))
				if i > 70 and i < 150:
					held_while_moving += 1
					moved = maxf(moved, mate.position.distance_to(seen[0]))
	_check("the server held on through the run", [held > 150, held_while_moving > 60], [true, true])
	_check("the carrier it sees lags behind the one the server has by then", moved > 0.3, true)
	_check("yet both put it at the same place for every frame (m)", gap, 0.0, 0.12)
	_check("and both pushed off", [TeammateHold.holding(server.motor), TeammateHold.holding(copy.motor)], [false, false])
	client.queue_free()


## Low on a teammate's side the feet would reach under the ground, and one let go there in the wedge under a thing that
## leans out of it fell through the world. On a flat ground of its own, high over the level.
func _check_over_ground() -> void:
	var base := Vector3(10.0, 200.0, 10.0)
	var flat := ConcavePolygonShape3D.new()
	var h := 40.0
	flat.set_faces(PackedVector3Array([Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, 0.0, h),
		Vector3(-h, 0.0, -h), Vector3(h, 0.0, h), Vector3(-h, 0.0, h)]))
	_solid(flat, Transform3D(Basis(), base))
	var slab := BoxShape3D.new()
	slab.size = Vector3(4.6, 0.6, 6.0)
	var rock := _solid(slab, Transform3D(Basis(), base + Vector3(0.0, 50.0, 0.0)))
	var lowest := 0.0
	for k in 8:
		var mate := _player("walker", base + Vector3(0.0, 0.05, 0.0))
		var walker := _player("walker", base + Vector3(0.0, 0.05, 1.6))
		_hold(walker, mate, Vector3(cos(TAU * k / 8.0), -0.25, sin(TAU * k / 8.0)))
		_step(walker)
		lowest = minf(lowest, walker.position.y - base.y)
		_clear()
	_check("held low on a teammate its feet stay on the ground (m under)", lowest, 0.0, 0.01)
	# Each number is a slab's tilt and place, a hold and a way of letting go that once ended in the void.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5232
	var tilt := rng.randf_range(0.15, 1.4) * (1.0 if rng.randf() < 0.5 else -1.0)
	var turn := Basis.from_euler(Vector3(0.0, rng.randf_range(-PI, PI), tilt))
	var at := base + Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-0.4, 1.4), rng.randf_range(-3.0, 3.0))
	rock.global_transform = Transform3D(turn, at)
	PhysicsServer3D.body_set_state(rock.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, rock.global_transform)
	rng.randi()
	var mate := _player("walker", base + Vector3(0.0, 0.05, 0.0))
	var walker := _player("walker", base + Vector3(0.0, 0.05, 8.0))
	walker.teleport(mate.position + Vector3(0.0, 0.1, 1.6))
	walker.motor = PlayerMotor.new_state()
	var a := rng.randf_range(-PI, PI)
	_hold(walker, mate, Vector3(cos(a), rng.randf_range(-0.3, 0.3), sin(a)))
	var yaw := rng.randf_range(-PI, PI)
	var move := Vector2.ZERO
	for i in rng.randi_range(1, 40):
		_world.tick += 1
		_step(mate)
		if i % 8 == 0:
			move = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			yaw = rng.randf_range(-PI, PI)
		_step(walker, move, yaw)
	mate.alive = false
	for i in 90:
		_world.tick += 1
		_step(walker, move, yaw)
	_check("let go in a wedge under a leaning slab it stays over the ground", walker.position.y > base.y - 1.0, true)


func _solid(shape: Shape3D, place: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	_world.add_child(body)
	body.global_transform = place
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, place)
	return body


## Puts `p` on `mate`, the way out of their middle given.
func _hold(p: Player, mate: Player, way: Vector3) -> void:
	var grip := SurfaceWalk.fresh()
	grip.append([mate.peer_id, way.normalized()])
	p.motor.grip = grip
	p.motor.grounded = true


## How see-through the meshes of a drawn body are, the most of them.
func _fade_of(p: Player) -> float:
	var most := 0.0
	for mesh: GeometryInstance3D in p.visual.find_children("*", "GeometryInstance3D", true, false):
		most = maxf(most, mesh.transparency)
	return most


## The client's side of the World: it sends nothing and sees no enemies.
class ClientWorld extends World:
	func send_input(_frames: Array) -> void:
		pass


func _client_world() -> World:
	var client := ClientWorld.new()
	add_child(client)
	client.set_physics_process(false)
	client.level = _world.level
	return client


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _world.level.height_at(x, z) + 0.05, z)


func _player(character: String, at: Vector3) -> Player:
	_peer += 1
	var p := _world._create_player(_peer, "T%d" % _peer, false, at)
	_world.set_character(p, character)
	for i in 3:
		_step(p)
	return p


func _clear() -> void:
	for p: Player in _world.players.values():
		p.free()
	_world.players.clear()


func _step(p: Player, move: Vector2 = Vector2.ZERO, yaw: float = 0.0, buttons: int = 0) -> void:
	p.last_processed_seq += 1
	p.yaw = yaw
	p._simulate([p.last_processed_seq, move.x, move.y, yaw, 0.0, buttons, [], 0], DT)
	p._keep_past()


func _run(p: Player, seconds: float, move: Vector2 = Vector2.ZERO, yaw: float = 0.0, buttons: int = 0) -> void:
	for i in roundi(seconds / DT):
		_step(p, move, yaw, buttons)


func _yaw_to(from: Player, to: Player) -> float:
	return PlayerMotor.yaw_to(from.position, to.position)


## Runs at `mate` from where it is and jumps into them.
func _jump_at(p: Player, mate: Player) -> void:
	p.teleport(_ground(mate.position.x, mate.position.z + 1.6))
	p.motor = PlayerMotor.new_state()
	_run(p, 0.2)
	var yaw := _yaw_to(p, mate)
	_step(p, Vector2(0.0, -1.0), yaw, NetConst.BTN_JUMP)
	for i in 40:
		if TeammateHold.holding(p.motor):
			break
		_step(p, Vector2(0.0, -1.0), yaw)


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = got == want if tolerance < 0.0 else absf(float(got) - float(want)) <= tolerance
	if not ok:
		_failed += 1
	print("  %s %s%s" % ["ok " if ok else "FAIL", what, "" if ok else ": %s, not %s" % [got, want]])


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	_check(what, got, want, tolerance)
