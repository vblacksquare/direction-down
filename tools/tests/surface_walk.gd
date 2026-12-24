extends Node
## Running on walls and ceilings (SurfaceWalk): up a wall, over its top, along a ceiling, round inner and outer edges, off
## it by a jump, by crouch, by a blow and by death, the leap, and that the server and a client that starts over after a
## correction agree on all of it; and over ledges on the ground. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/surface_walk.gd


class Body:
	extends CharacterBody3D
	var scaled := 1.0

	func size_scale() -> float:
		return scaled


const DT := NetConst.PHYS_DT
const FORWARD := Vector2(0.0, -1.0)
## A block in front (-Z) with a roof that sticks out of its top towards the start, and a tall free-standing pillar.
const WALL_Z := -4.0
const WALL_TOP := 5.0
const ROOF_Z := 14.0
const ROOF_Y := 4.0
## A row of ledges to run over: how high each is.
const LEDGES := [0.15, 0.3, 0.45, 0.6, 0.9]
const LEDGES_X := -30.0
## Things to run over from every side, as big next to the body here as a chest and a barrel are next to the Walker.
const CHEST := Vector3(-60.0, 0.0, 0.0)
const BARREL := Vector3(-80.0, 0.0, 0.0)
const PILLAR := Vector3(30.0, 0.0, 0.0)
## Ground of its own, a one-sided mesh as a level's terrain is, with a slab that leans out of it.
const LEAN := Vector3(0.0, 0.0, -150.0)
## A tower of the first planet with a chest on its ledge, nearer to the rock than the body is wide, and the gap between.
const TOWER := Vector3(150.0, 0.0, 0.0)
const TOWER_PIECE := "tower_alien_3x3_b"
const CLEFT := TOWER + Vector3(4.85, 3.79, 3.78)

var _body: Body
var _state := {}
var _stats := {}
var _seq := 0
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var level := Node3D.new()
	add_child(level)
	_box(level, Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))
	_box(level, Vector3(0.0, WALL_TOP * 0.5, WALL_Z - 3.0), Vector3(8.0, WALL_TOP, 6.0))
	# A room open to -Z: a wall at its far end (+Z) with a ceiling over it.
	_box(level, Vector3(0.0, 3.0, ROOF_Z + 0.5), Vector3(12.0, 6.0, 1.0))
	_box(level, Vector3(0.0, ROOF_Y + 0.5, ROOF_Z - 4.0), Vector3(12.0, 1.0, 8.0))
	_box(level, PILLAR + Vector3(0.0, 5.0, 0.0), Vector3(2.0, 10.0, 2.0))
	for i in LEDGES.size():
		_box(level, Vector3(LEDGES_X, LEDGES[i] * 0.5, -5.0 - i * 4.6), Vector3(8.0, LEDGES[i], 1.4))
	_box(level, CHEST + Vector3(0.0, 1.1, 0.0), Vector3(2.7, 2.2, 1.9))
	_box(level, BARREL + Vector3(0.0, 0.9, 0.0), Vector3(1.3, 1.8, 1.3))
	_ground(level, LEAN, 30.0)
	_box(level, LEAN + Vector3(1.99, 1.43, 0.0), Vector3(4.6, 0.6, 6.0))
	level.get_child(-1).set_meta("leans", true)
	_box(level, TOWER + Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))
	_tower(level)
	_box(level, TOWER + Vector3(4.5, 4.0247, 4.5), Vector3(1.3, 1.05, 0.9))
	_body = Body.new()
	_body.collision_layer = 2
	_body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = SurfaceWalk.BODY_HEIGHT
	shape.shape = capsule
	shape.position.y = SurfaceWalk.RIDE
	_body.add_child(shape)
	add_child(_body)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_wall()
	_check_ceiling()
	_check_ledges()
	_check_things()
	_check_off_a_roof()
	_check_pillar()
	_check_letting_go()
	_check_leap()
	_check_leaning()
	_check_set_down()
	_check_undone_step()
	_check_cleft()
	_check_replay()
	print("[test] surface_walk: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_wall() -> void:
	_reset(Vector3(0.0, 0.0, 0.0))
	_stats["surface_walk"] = 0.0
	_steps(90, FORWARD)
	_check("without the stat a wall stops it", [_body.position.y < 0.1, _state.grip], [true, []])

	_reset(Vector3(0.0, 0.0, 0.0))
	var highest := 0.0
	var biggest := 0.0
	var held := false
	for i in 150:
		var before := _body.position
		_steps(1, FORWARD)
		biggest = maxf(biggest, before.distance_to(_body.position))
		held = held or SurfaceWalk.normal(_state).is_equal_approx(Vector3.BACK)
		highest = maxf(highest, _body.position.y)
	_check("it runs up the wall", held, true)
	_check("... over the top, and on along it", [_body.position.y > WALL_TOP - 0.1, _body.position.y < WALL_TOP + 0.1,
		_body.position.z < WALL_Z - 1.0], [true, true, true])
	_check("... where it goes the ordinary way", [SurfaceWalk.normal(_state), _state.grounded], [Vector3.ZERO, true])
	_check("... without a hop over the edge", highest < WALL_TOP + 0.15, true)
	_check("... and without a jump of its place (longest step, m)", biggest < 0.3, true)

	_reset(Vector3(0.0, 0.0, 0.0))
	_steps(75, FORWARD)
	var y := _body.position.y
	_check("on the wall", SurfaceWalk.normal(_state).is_equal_approx(Vector3.BACK), true)
	_check("at its own pace", is_equal_approx(_body.velocity.length(), float(_stats.move_speed)), true)
	_steps(20, Vector2.ZERO)
	var rest := _body.position
	_steps(120, Vector2.ZERO)
	_check("it hangs there without sliding down", _body.position.distance_to(rest) < 0.001 and rest.y >= y, true)
	_steps(30, Vector2(1.0, 0.0))
	_check("sideways is sideways", _body.position.x > 1.0 and absf(_body.position.y - rest.y) < 0.05, true)
	_steps(200, Vector2(0.0, 1.0))
	_check("back is down, and off onto the ground", [_body.position.y < 0.05, SurfaceWalk.normal(_state)], [true, Vector3.ZERO])


func _check_ceiling() -> void:
	# Facing +Z: up the wall at the end of the room, then on along the ceiling, back over his head.
	_reset(Vector3(0.0, 0.0, ROOF_Z - 4.0), PI)
	var ceiling := false
	var lowest := INF
	for i in 170:
		_steps(1, FORWARD)
		if SurfaceWalk.normal(_state).y < -0.9:
			ceiling = true
			lowest = minf(lowest, _body.position.y)
	_check("up the wall and on along the ceiling with the same key held", ceiling, true)
	_check("... hanging RIDE under it", absf(lowest - (ROOF_Y - 2.0 * SurfaceWalk.RIDE)) < 0.05, true)
	_check("... away from the wall", _body.position.z < ROOF_Z - 2.0, true)
	var z := _body.position.z
	_steps(5, Vector2.ZERO)
	_steps(20, FORWARD)
	_check("let go and pressed again, the key leads where the view points", _body.position.z > z, true)
	var out := SurfaceWalk.eye(_body.position, PI, 1.0, _state)
	_check("the shoulder hangs under the ceiling too", out.y < _body.position.y, true)

	_reset(Vector3(0.0, 0.0, ROOF_Z - 4.0))
	_stats["jump_height"] = 3.5
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	_steps(40, Vector2.ZERO)
	_check("a jump up to a ceiling holds on to it", SurfaceWalk.normal(_state).y < -0.9, true)


## Round a pillar's four sides and back to the first: outer edges only.
## What is lower than its legs reach does not stop it, slow it down or throw it about.
func _check_ledges() -> void:
	_reset(Vector3(LEDGES_X, 0.0, 0.0))
	_steps(40, FORWARD)
	var full := Vector2(_body.velocity.x, _body.velocity.z).length()
	var slowest := INF
	var lowest := INF
	var hardest := 0.0
	var left := 0
	var rise := 0.0
	while _body.position.z > -28.0 and left < 900:
		left += 1
		var before := _body.position
		_steps(1, FORWARD)
		slowest = minf(slowest, (before.z - _body.position.z) / DT)
		hardest = maxf(hardest, absf((_body.position.y - before.y) / DT - rise))
		rise = (_body.position.y - before.y) / DT
		var ledge := roundi((-5.0 - _body.position.z) / 4.6)
		if ledge in range(LEDGES.size()) and absf(-5.0 - ledge * 4.6 - _body.position.z) < 0.6:
			lowest = minf(lowest, _body.position.y - LEDGES[ledge])
	_check("ledges do not slow it down (%.1f of %.1f m/s)" % [slowest, full], slowest > full * 0.9, true)
	_check("it goes over them, not through (%.2f m)" % lowest, lowest > -0.3, true)
	_check("in an arc (its rise changes by %.1f m/s at most in a step)" % hardest, hardest < 3.0, true)
	_check("and is back on the ground", absf(_body.position.y) < 0.08, true)


## Over a chest or a barrel it goes on along its line, whichever side it comes from: not led round it, nor held up.
func _check_things() -> void:
	for at: Vector3 in [CHEST, BARREL]:
		var aside := 0.0
		var longest := 0
		for k in 12:
			var yaw := k * TAU / 12.0 + 0.2
			var way := Basis(Vector3.UP, yaw) * Vector3.FORWARD
			var across := way.cross(Vector3.UP)
			for off: float in [-0.7, 0.0, 0.7]:
				_reset(at - way * 5.0 + across * off, yaw)
				var steps := 0
				while (_body.position - at).dot(way) < 5.0 and steps < 300:
					_steps(1, FORWARD)
					steps += 1
				longest = maxi(longest, steps)
				aside = maxf(aside, absf((_body.position - at).dot(across) - off))
		_check("over a thing it keeps to its line (farthest aside, m: %.2f)" % aside, aside < 0.7, true)
		_check("... and is past it in time (steps: %d)" % longest, longest < 170, true)


## Off a roof with enemies at its foot: it falls like anything else, whatever stands down there.
func _check_off_a_roof() -> void:
	var crowd := BackField.new()
	for x in range(-6, 7):
		for z in range(-16, -10):
			crowd.add(Vector3(x, 0.0, z), 0.6, 1.5)
	var ways: Array = []
	for field: BackField in [null, crowd]:
		_reset(Vector3(0.0, WALL_TOP, WALL_Z - 2.0))
		_backs = field
		var way: Array = []
		for i in 80:
			_steps(1, FORWARD)
			if _body.position.y < 2.5:
				break
			way.append(_body.position)
		ways.append(way)
	_backs = null
	_check("off a roof it falls, enemies at its foot or none", ways[1] == ways[0] and ways[0].size() > 40, true)


func _check_pillar() -> void:
	_reset(PILLAR + Vector3(0.0, 0.0, 4.0))
	_steps(75, FORWARD)
	var y := _body.position.y
	var sides := {}
	for i in 200:
		_steps(1, Vector2(1.0, 0.0))
		var n := SurfaceWalk.normal(_state)
		if n.length() > 0.5 and maxf(absf(n.x), absf(n.z)) > 0.99:
			sides[Vector3(n.round())] = true
	_check("round the pillar with one key", sides.size(), 4)
	_check("... at one height", absf(_body.position.y - y) < 0.3, true)


func _check_letting_go() -> void:
	_hang()
	var y := _body.position.y
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	_check("a jump pushes off", [SurfaceWalk.normal(_state), _body.velocity.z > 4.0, _body.velocity.y > 2.0, _state.grounded],
		[Vector3.ZERO, true, true, false])
	_steps(120, Vector2.ZERO)
	_check("... and it lands", [_body.position.y < 0.05, _state.grounded, y > 1.0], [true, true, true])

	_hang()
	_steps(60, FORWARD, NetConst.BTN_CROUCH)
	_check("crouch lets go", [_body.position.y < 0.5, SurfaceWalk.normal(_state)], [true, Vector3.ZERO])

	_hang()
	SurfaceWalk.let_go(_state)
	_state.grounded = false
	_steps(10, FORWARD)
	_check("knocked off, it does not take hold at once", SurfaceWalk.normal(_state), Vector3.ZERO)

	_hang()
	_state.stun_time = 0.5
	var rest := _body.position
	_steps(20, FORWARD)
	_check("stunned it hangs still", _body.position.distance_to(rest) < 0.5 and SurfaceWalk.normal(_state) != Vector3.ZERO, true)


func _check_leap() -> void:
	_reset(Vector3(0.0, 0.0, 10.0))
	SurfaceWalk.leap(_state, Vector3(0.0, 0.25, -1.0).normalized(), 30.0, 0.5)
	_steps(60, Vector2.ZERO)
	_check("a leap at a wall ends on it", SurfaceWalk.normal(_state).is_equal_approx(Vector3.BACK), true)
	_check("... and stays there", _state.grounded and _body.position.y > 1.0, true)
	_reset(Vector3(-40.0, 0.0, 0.0))
	SurfaceWalk.leap(_state, Vector3.LEFT, 30.0, 0.4)
	_steps(3, Vector2.ZERO)
	_check("from the ground it rises", _body.position.y > 0.2 and not _state.grounded, true)
	_steps(90, Vector2.ZERO)
	_check("one that meets nothing comes down", [_state.grounded, _body.position.y < 0.05, _body.position.x < -50.0],
		[true, true, true])


## A thing that leans out of the ground makes a wedge under it: nothing the body does there takes it through the
## ground. Each seed is a slab's tilt and a run of leaps and turns that once ended in the void.
func _check_leaning() -> void:
	var slab: StaticBody3D = null
	for n in get_child(0).get_children():
		if n.has_meta("leans"):
			slab = n
	var rng := RandomNumberGenerator.new()
	for trial: int in [449, 605, 647]:
		rng.seed = trial
		var tilt := rng.randf_range(0.15, 1.3)
		slab.rotation = Vector3(0.0, 0.0, -tilt)
		# Its underside goes down into the ground at x = 3.8.
		var down := Vector3(cos(tilt), -sin(tilt), 0.0)
		var over := Vector3(sin(tilt), cos(tilt), 0.0)
		slab.position = LEAN + Vector3(3.8, 0.0, 0.0) - down * 2.0 + over * 0.3
		PhysicsServer3D.body_set_state(slab.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, slab.global_transform)
		var from := rng.randf_range(-3.0, 3.6)
		_reset(LEAN + Vector3(from, 0.0, rng.randf_range(-1.0, 1.0)), rng.randf_range(-PI, PI))
		var move := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var lowest := INF
		for i in 180:
			if i % 25 == 0:
				_yaw = rng.randf_range(-PI, PI)
				move = FORWARD if rng.randf() < 0.8 else Vector2.ZERO
				if rng.randf() < 0.5:
					SurfaceWalk.leap(_state, PlayerMotor.aim_dir(_yaw, rng.randf_range(-0.8, 1.4)), 32.0, 0.45)
			_steps(1, move, NetConst.BTN_JUMP if rng.randf() < 0.01 else 0)
			# Off the edge of this piece of ground there is nothing to stand on anyway.
			if maxf(absf(_body.position.x), absf(_body.position.z - LEAN.z)) > 29.0:
				break
			lowest = minf(lowest, _body.position.y)
		_check("in a wedge under a leaning slab it stays over the ground (run %d, lowest %.2f)" % [trial, lowest],
			lowest > -0.7, true)


## A blow that takes it off its legs while its feet ride a little in the ground: it starts again from on top of it.
func _check_set_down() -> void:
	_reset(LEAN + Vector3(-10.0, 0.0, 10.0))
	_steps(10, FORWARD)
	_body.position.y = -0.3
	var grip: Array = (_state.grip as Array).duplicate()
	grip[SurfaceWalk.CARRIED] = true
	_state.grip = grip
	_state.grounded = false
	var took := SurfaceWalk.step(_body, [0, Vector2.ZERO, 0, 0.0, 0.0], Vector3.ZERO, 6.0, 0, {"surface_walk": 1.0},
		_state, 1.0 / 60.0, false)
	_check("a blow hands it to the ordinary step", took, false)
	_check("... with its feet on the ground (%.2f)" % _body.position.y, _body.position.y > -0.001, true)


## A step through the ground is undone from where its feet rode a little under it: the ordinary step that follows must
## not start from there.
func _check_undone_step() -> void:
	_reset(LEAN + Vector3(-10.0, 0.0, 10.0))
	var was := _body.position + Vector3.UP * (SurfaceWalk.RIDE - 0.3)
	_body.position.y = -2.0
	var grip: Array = (_state.grip as Array).duplicate()
	SurfaceWalk._stay_this_side(_body, _body.get_world_3d().direct_space_state, was, SurfaceWalk.RIDE, _state, grip)
	_check("an undone step leaves its feet on the ground (%.2f)" % _body.position.y, _body.position.y > -0.001, true)


## In the gap between a rock's edge and a chest, on the chest's side, a hero made small lets go of it at a run: its middle
## never goes through the rock, which would not let it out again, and it gets away from there.
func _check_cleft() -> void:
	var space := _body.get_world_3d().direct_space_state
	var capsule: CapsuleShape3D = (_body.get_child(0) as CollisionShape3D).shape
	var through := 0
	var held := 0
	var runs := 0
	for size: float in [0.595, 0.8, 1.0]:
		_size(capsule, size)
		for key: int in [NetConst.BTN_JUMP, NetConst.BTN_CROUCH]:
			for turn in 16:
				runs += 1
				_reset(CLEFT)
				_stats["move_speed"] = 10.4
				_body.position = CLEFT + Vector3((turn % 4) * 0.03, 0.0, 0.0)
				_body.velocity = Vector3(0.0, -10.4, 0.0)
				_state.grounded = true
				_state.grip = [Vector3.FORWARD, Vector3.FORWARD, 0.0, 0.0, 0.0, 0.0, Vector3.ZERO, false]
				var way := FORWARD.rotated((turn - 8) * 0.12)
				for n in 200:
					var was := SurfaceWalk.middle(_body)
					# The other way after a while: it is not caught there either.
					_steps(1, way if n < 40 else -way, key if n == 3 else 0)
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(was, SurfaceWalk.middle(_body), 1)).is_empty():
						through += 1
						break
				if _body.position.distance_to(CLEFT) < 1.0:
					held += 1
	_size(capsule, 1.0)
	_check("letting go between a rock and a chest it never goes through the rock (of %d runs)" % runs, through, 0)
	_check("... and gets away from there", held, 0)


func _size(capsule: CapsuleShape3D, size: float) -> void:
	_body.scaled = size
	capsule.height = SurfaceWalk.BODY_HEIGHT * size
	capsule.radius = 0.4 * size
	(_body.get_child(0) as CollisionShape3D).position.y = SurfaceWalk.RIDE * size


func _tower(parent: Node) -> void:
	var piece: LevelPieceDef = Content.level_pieces[TOWER_PIECE]
	var body := StaticBody3D.new()
	body.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), TOWER)
	var solid := CollisionShape3D.new()
	solid.shape = PieceSolid.of(piece, load(piece.glb)).shape
	body.add_child(solid)
	parent.add_child(body)


func _ground(parent: Node, center: Vector3, half: float) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	var a := Vector3(-half, 0.0, -half)
	var b := Vector3(half, 0.0, -half)
	var c := Vector3(half, 0.0, half)
	var d := Vector3(-half, 0.0, half)
	mesh.set_faces(PackedVector3Array([a, b, c, a, c, d]))
	shape.shape = mesh
	body.add_child(shape)
	parent.add_child(body)


## The same frames from a state that went through the network give the same way, wherever the client starts over.
func _check_replay() -> void:
	_reset(Vector3(0.0, 0.0, ROOF_Z - 4.0), PI)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var frames: Array = []
	var saved: Array = []
	var places: Array = []
	var move := FORWARD
	var yaw := PI
	var walls := 0
	for i in 900:
		if rng.randf() < 0.04:
			move = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.3)).normalized()
		yaw = wrapf(yaw + rng.randf_range(-0.05, 0.05), -PI, PI)
		var frame := [i, move.x, move.y, yaw, 0.0, NetConst.BTN_JUMP if rng.randf() < 0.01 else 0, [], 0]
		if rng.randf() < 0.01:
			SurfaceWalk.leap(_state, PlayerMotor.aim_dir(yaw, 0.4), 30.0, 0.45)
		saved.append([_body.position, _body.velocity, bytes_to_var(var_to_bytes(PlayerMotor.pack_state(_state)))])
		frames.append(frame)
		PlayerMotor.step(_body, frame, _stats, _state, DT)
		places.append(_body.position)
		walls += 1 if SurfaceWalk.normal(_state) != Vector3.ZERO else 0
	var worst := 0.0
	for start in range(0, 880, 11):
		_body.position = saved[start][0]
		_body.velocity = saved[start][1]
		_state = PlayerMotor.new_state()
		PlayerMotor.unpack_state(_state, saved[start][2])
		for i in range(start, start + 12):
			# The leaps came from outside the frames: take them from what was sent.
			_state.grip = saved[i][2][PlayerMotor._fields().find("grip")]
			PlayerMotor.step(_body, frames[i], _stats, _state, DT)
			worst = maxf(worst, _body.position.distance_to(places[i]))
	_check("some of it was on walls (steps)", walls > 100, true)
	_check("a client that starts over goes the same way (worst, m: %.5f)" % worst, worst < 0.02, true)


## Half way up the wall, at rest.
func _hang() -> void:
	_reset(Vector3.ZERO)
	_steps(70, FORWARD)
	_steps(15, Vector2.ZERO)


var _yaw := 0.0
var _backs: BackField


func _reset(at: Vector3, yaw: float = 0.0) -> void:
	_yaw = yaw
	_body.position = at
	_body.velocity = Vector3.ZERO
	_state = PlayerMotor.new_state()
	_stats = StatBlock.compute({}, Content.innate_items("walker"))  # no sprint: one pace
	_stats["surface_walk"] = 1.0
	_steps(3, Vector2.ZERO)


func _steps(count: int, move: Vector2, buttons: int = 0) -> void:
	for i in count:
		_seq += 1
		PlayerMotor.step(_body, [_seq, move.x, move.y, _yaw, 0.0, buttons, [], 0], _stats, _state, DT,
			func() -> BackField: return _backs)


func _box(parent: Node, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
