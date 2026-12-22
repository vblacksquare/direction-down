extends Node3D
## Movement checks on real physics: PlayerMotor with the base game's stats, no network.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/movement.gd

const DT := 1.0 / 60.0
const FORWARD := Vector2(0.0, -1.0)
## A platform whose top is at y = 2; its -Z edge is at z = 18.
const LEDGE_TOP := 2.0
const LEDGE_EDGE_Z := 18.0

var _body: CharacterBody3D
var _state: Dictionary
var _stats: Dictionary
var _seq := 0
var _frames := 0
var _failed := 0
## Enemies' backs the steps run with (null: none).
var _backs: BackField = null


func _ready() -> void:
	Mods.load_all("server")
	var level := Node3D.new()
	add_child(level)
	_static_box(level, Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))
	_static_box(level, Vector3(0.0, LEDGE_TOP * 0.5, LEDGE_EDGE_Z + 2.0), Vector3(4.0, LEDGE_TOP, 4.0))
	# The same body as Player.setup().
	_body = CharacterBody3D.new()
	_body.collision_layer = 2
	_body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	_body.add_child(shape)
	add_child(_body)


## Waits two physics frames so the level is in the physics space, then runs every check at once.
func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_run()
	print("[test] movement: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _run() -> void:
	var base := StatBlock.compute({}, {})

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD)
	_check("walk speed is move_speed", _hspeed(), 5.0, 0.01)

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("no sprint without the stat", _hspeed(), 5.0, 0.01)

	_reset(Vector3.ZERO, StatBlock.compute({}, {"leg_servos": 1}))
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("sprint with leg servos", _hspeed(), 5.0 * 1.15 * PlayerMotor.SPRINT_MULT, 0.01)

	_reset(Vector3.ZERO, base)
	_check("jump reaches jump_height", _jump_apex(), PlayerMotor.DEFAULT_JUMP_HEIGHT, 0.1)

	_reset(Vector3.ZERO, StatBlock.compute({"jump_height": 3.0}, {}))
	_check("higher jump_height jumps higher", _jump_apex(), 3.0, 0.15)

	_reset(Vector3.ZERO, StatBlock.compute({"jump_height": 0.0}, {"jump_implant": 2}))
	_check("jump_height 0 takes jumping away", _jump_apex(), 0.0, 0.01)

	_check_enemy_backs()
	_check_air_jumps()
	_check_coyote_time()
	_check_jump_buffer()

	_reset(Vector3.ZERO, base)
	_state["stun_time"] = 1.0
	_steps(30, FORWARD, NetConst.BTN_JUMP)
	_check("stun holds still", _body.position.length(), 0.0, 0.01)

	_reset(Vector3.ZERO, base)
	_state["slow_mult"] = 0.6
	_state["slow_time"] = 2.0
	_steps(60, FORWARD)
	_check("slow cuts speed", _hspeed(), 3.0, 0.01)

	_reset(Vector3.ZERO, base)
	PlayerMotor.burst(_state, Vector3.FORWARD, 30.0, 0.2, true)
	_steps(12, Vector2.ZERO)
	_check("hovering burst covers speed * time", -_body.position.z, 6.0, 0.05)
	_check("hovering burst holds the height", _body.position.y, 0.0, 0.01)

	_check_replay()


func _check_air_jumps() -> void:
	_reset(Vector3.ZERO, StatBlock.compute({}, {"jump_implant": 2}))
	var up := PlayerMotor.jump_velocity(_stats)
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	var boosts := 0
	for press in 3:
		_steps(14, Vector2.ZERO)
		_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
		if _body.velocity.y > up - 0.5:
			boosts += 1
	_check("two jump implants give two air jumps", boosts, 2, 0)


## Frames after walking off a ledge: [3 (50 ms): still jumps, 12 (200 ms): no longer].
func _check_coyote_time() -> void:
	for wait: int in [3, 12]:
		_reset(Vector3(0.0, LEDGE_TOP, LEDGE_EDGE_Z + 1.0), StatBlock.compute({}, {}))
		var left := 0
		while _state["grounded"] and left < 120:
			_steps(1, FORWARD)
			left += 1
		_steps(wait, FORWARD)
		_steps(1, FORWARD, NetConst.BTN_JUMP)
		var jumped := _body.velocity.y > 0.0
		if wait == 3:
			_check("jump 50 ms after walking off a ledge", jumped, true, 0)
		else:
			_check("no jump 200 ms after walking off a ledge", jumped, false, 0)


## Frames before landing: [4 (67 ms): the press waits for the ground, 18 (300 ms): it is dropped].
func _check_jump_buffer() -> void:
	# Learn when a plain jump lands, then press again shortly / long before that frame.
	_reset(Vector3.ZERO, StatBlock.compute({}, {}))
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	var air := 1
	while not _state["grounded"] and air < 300:
		_steps(1, Vector2.ZERO)
		air += 1
	for early: int in [4, 18]:
		_reset(Vector3.ZERO, StatBlock.compute({}, {}))
		_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
		_steps(air - 1 - early, Vector2.ZERO)
		_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
		var jumped := false
		for i in early + 2:
			_steps(1, Vector2.ZERO)
			jumped = jumped or _body.velocity.y > 1.0
		if early == 4:
			_check("jump pressed 67 ms before landing happens on landing", jumped, true, 0)
		else:
			_check("jump pressed 300 ms before landing is dropped", jumped, false, 0)


## The owning client replays its inputs from a server state: the replay must end where the
## uninterrupted run did, so everything movement depends on has to be in the packed state.
## Restarts from many points of one run, so a state that matters only now and then is caught too.
func _check_replay() -> void:
	var stats := StatBlock.compute({}, {"jump_implant": 1, "leg_servos": 1})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var frames: Array = []
	for i in 240:
		var buttons := NetConst.BTN_SPRINT if rng.randf() < 0.5 else 0
		if rng.randf() < 0.15:
			buttons |= NetConst.BTN_JUMP
		frames.append([i + 1, rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.3), rng.randf_range(-PI, PI), 0.0, buttons, []])
	_reset(Vector3.ZERO, stats)
	var saved: Array = []
	for f: Array in frames:
		saved.append([_body.position, _body.velocity, PlayerMotor.pack_state(_state)])
		PlayerMotor.step(_body, f, _stats, _state, DT)
	var straight := _body.position
	var worst := 0.0
	for start in range(0, frames.size(), 2):
		_reset(Vector3.ZERO, stats)
		_body.position = saved[start][0]
		_body.velocity = saved[start][1]
		PlayerMotor.unpack_state(_state, saved[start][2])
		for i in range(start, frames.size()):
			PlayerMotor.step(_body, frames[i], _stats, _state, DT)
		worst = maxf(worst, _body.position.distance_to(straight))
	_check("replays from packed states end in the same place", worst, 0.0, 0.001)


# --- Helpers -------------------------------------------------------------------

## A row of spiders standing close one behind the other, as a crowd does: the hero lands on their backs,
## runs over them without falling through the gaps and drops off the end; walking he passes under them,
## jumping he gets on.
func _check_enemy_backs() -> void:
	var base := StatBlock.compute({}, {})
	var spider: EnemyDef = Content.enemies["spider"]
	_backs = BackField.new()
	for k in 8:
		_backs.add(Vector3(10.0, 0.0, -k * 1.1), spider.radius, spider.height)
	var top := spider.height

	_reset(Vector3(10.0, 3.0, -1.0), base)
	_steps(60, Vector2.ZERO)
	_check("the hero lands on a spider's back", _body.position.y, top, 0.001)
	_check("... and stands on it", _state["grounded"], true, 0.0)

	var lowest := INF
	for i in 80:
		_steps(1, FORWARD)
		lowest = minf(lowest, _body.position.y)
	_check("he runs over the crowd's backs without falling through", lowest, top, 0.001)
	_steps(60, FORWARD)
	_check("... and drops off its end", _body.position.y, 0.0, 0.01)

	_reset(Vector3(10.0, 0.0, 2.0), base)
	var highest := 0.0
	for i in 60:
		_steps(1, FORWARD)
		highest = maxf(highest, _body.position.y)
	_check("walking, he goes under the backs, not onto them", highest, 0.0, 0.01)

	_reset(Vector3(10.0, 0.0, 2.0), base)
	_steps(10, FORWARD)
	_steps(1, FORWARD, NetConst.BTN_JUMP)
	var landed := false
	for i in 60:
		_steps(1, FORWARD)
		landed = landed or (_state["grounded"] and is_equal_approx(_body.position.y, top))
	_check("jumping, he gets onto them", landed, true, 0.0)
	_backs = null


func _reset(pos: Vector3, stats: Dictionary) -> void:
	_body.position = pos
	_body.velocity = Vector3.ZERO
	_state = PlayerMotor.new_state()
	_stats = stats
	_steps(3, Vector2.ZERO)


func _steps(n: int, move: Vector2, buttons: int = 0) -> void:
	for i in n:
		_seq += 1
		PlayerMotor.step(_body, [_seq, move.x, move.y, 0.0, 0.0, buttons, []], _stats, _state, DT,
			(func() -> BackField: return _backs) if _backs else Callable())


## Highest point of the feet after one jump press from the ground, relative to the start.
func _jump_apex() -> float:
	var start := _body.position.y
	var top := start
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	for i in 120:
		top = maxf(top, _body.position.y)
		_steps(1, Vector2.ZERO)
	return top - start


func _hspeed() -> float:
	return Vector2(_body.velocity.x, _body.velocity.z).length()


func _check(what: String, got: Variant, want: Variant, tolerance: float) -> void:
	var ok: bool
	if typeof(want) == TYPE_FLOAT or typeof(want) == TYPE_INT and tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1


func _static_box(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
