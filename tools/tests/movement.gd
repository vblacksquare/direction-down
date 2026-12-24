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
## Long enough to reach the walking speed, too short for the walk to turn into a run.
const WALK_STEPS := 30

var _body: CharacterBody3D
var _state: Dictionary
var _stats: Dictionary
var _seq := 0
var _frames := 0
var _failed := 0
## Enemies' backs the steps run with (null: none).
var _backs: BackField = null
## Border of the map the steps run with (INF: no fog), and the depth of the fog past it.
var _map_half := INF
var _fog_depth := 1.0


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
	# What every character has: the movement skills the game gives (hidden innate items).
	var base := _stats_with({})
	var bare := StatBlock.compute({}, {})

	_check("the game gives four hidden movement skills", Content.innate_items().keys().filter(
		func(id: String) -> bool: return (Content.items[id] as ItemDef).hidden).size(), 4, 0)

	_reset(Vector3.ZERO, base)
	_steps(WALK_STEPS, FORWARD)
	_check("walk speed is move_speed", _hspeed(), 5.0, 0.01)

	_reset(Vector3.ZERO, bare)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("no sprint without the sprint skill", _hspeed(), 5.0, 0.01)

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("sprint with the sprint skill", _hspeed(), 5.0 * PlayerMotor.SPRINT_MULT, 0.01)

	_reset(Vector3.ZERO, _stats_with({"leg_servos": 1}))
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("leg servos make the sprint faster", _hspeed(), 5.0 * 1.14 * PlayerMotor.SPRINT_MULT, 0.01)

	_reset(Vector3.ZERO, base)
	_check("jump reaches jump_height", _jump_apex(), PlayerMotor.DEFAULT_JUMP_HEIGHT, 0.1)

	_reset(Vector3.ZERO, bare)
	_check("no jump without the jump skill", _jump_apex(), 0.0, 0.01)

	_reset(Vector3.ZERO, StatBlock.compute({"jump_height": 3.0}, {}))
	_check("higher jump_height jumps higher", _jump_apex(), 3.0, 0.15)

	_reset(Vector3.ZERO, StatBlock.compute({"jump_height": 0.0}, {"jump_implant": 2}))
	_check("jump_height 0 takes jumping away", _jump_apex(), 0.0, 0.01)

	_check_auto_run()
	_check_speed_up()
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
	_steps(WALK_STEPS, FORWARD)
	_check("slow cuts speed", _hspeed(), 3.0, 0.01)

	_reset(Vector3.ZERO, base)
	PlayerMotor.burst(_state, Vector3.FORWARD, 30.0, 0.2, true)
	_steps(12, Vector2.ZERO)
	_check("hovering burst covers speed * time", -_body.position.z, 6.0, 0.05)
	_check("hovering burst holds the height", _body.position.y, 0.0, 0.01)

	_check_crouch_and_slide()
	_check_bunny_hop()
	_check_fog()
	_check_replay()
	_map_half = 2.0
	_fog_depth = 12.0
	_check_replay()


## The walk turns into a run by itself after AUTO_RUN_DELAY; stopping starts the wait over, a change of keys hardly.
func _check_auto_run() -> void:
	var run := 5.0 * PlayerMotor.SPRINT_MULT
	var delay := roundi(PlayerMotor.AUTO_RUN_DELAY / DT)
	_reset(Vector3.ZERO, _stats_with({}))
	_steps(delay - 2, FORWARD)
	_check("just before the delay it still walks", _hspeed(), 5.0, 0.01)
	_steps(10, FORWARD)
	_check("after it the walk becomes a run", _hspeed(), run, 0.01)
	_steps(1, Vector2.ZERO)
	_steps(12, FORWARD)
	_check("a moment without keys does not start the wait over", _hspeed(), run, 0.01)
	_steps(30, Vector2.ZERO)
	_steps(WALK_STEPS, FORWARD)
	_check("a stop does", _hspeed(), 5.0, 0.01)
	_reset(Vector3.ZERO, StatBlock.compute({}, {}))
	_steps(120, FORWARD)
	_check("no run by itself without the sprint skill", _hspeed(), 5.0, 0.01)


## The spearman gathers speed: 0.3 s to the walk, as long again to the run, about a second in all.
func _check_speed_up() -> void:
	var run := 5.0 * PlayerMotor.SPRINT_MULT
	var spearman: CharacterDef = Content.characters["spearman"]
	var stats := StatBlock.compute(spearman.stats, Content.innate_items())
	_check("the spearman's time to speed up", float(stats["speed_up_time"]), 0.3, 0.001)
	_reset(Vector3.ZERO, stats)
	_steps(9, FORWARD)
	_check("halfway to the walk he goes at half of it", _hspeed(), 2.5, 0.1)
	_steps(10, FORWARD)
	_check("then he walks", _hspeed(), 5.0, 0.01)
	_steps(32, FORWARD)
	_check("halfway to the run he is between the two", _hspeed(), (5.0 + run) * 0.5, 0.2)
	_steps(11, FORWARD)
	_check("a second or so after the start he runs", _hspeed(), run, 0.01)
	_steps(8, Vector2.ZERO)
	_check("he still stops at once", _hspeed(), 0.0, 0.01)
	_reset(Vector3.ZERO, stats)
	_steps(38, FORWARD, NetConst.BTN_SPRINT)
	_check("the sprint button skips the wait, not the speeding up", _hspeed(), run, 0.01)


func _check_air_jumps() -> void:
	_reset(Vector3.ZERO, _stats_with({"jump_implant": 2}))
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
		_reset(Vector3(0.0, LEDGE_TOP, LEDGE_EDGE_Z + 1.0), _stats_with({}))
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
	_reset(Vector3.ZERO, _stats_with({}))
	_steps(1, Vector2.ZERO, NetConst.BTN_JUMP)
	var air := 1
	while not _state["grounded"] and air < 300:
		_steps(1, Vector2.ZERO)
		air += 1
	for early: int in [4, 18]:
		_reset(Vector3.ZERO, _stats_with({}))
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


## Crouch on the ground slows the walk; landing with it held slides, as long as it is held; the
## next slide has to wait SLIDE_REST.
func _check_crouch_and_slide() -> void:
	const CROUCH := NetConst.BTN_CROUCH
	var base := _stats_with({})
	var crouch_speed := 5.0 * PlayerMotor.CROUCH_MULT

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, CROUCH | NetConst.BTN_SPRINT)
	_check("crouching walks slower, sprint or not", _hspeed(), crouch_speed, 0.01)
	_check("crouching on the ground is no slide", _sliding(), false, 0)
	_check("... and the state says crouching (the others draw it)", _state["crouching"], true, 0)
	_steps(1, FORWARD, CROUCH | NetConst.BTN_JUMP)
	_steps(1, FORWARD, CROUCH)
	_check("in the air it is not crouching", _state["crouching"], false, 0)

	_reset(Vector3.ZERO, base)
	_land(Vector2.ZERO, CROUCH)
	_check("landing with crouch held slides", _sliding(), true, 0)
	_check("... from a standstill it starts slow", _hspeed(), PlayerMotor.SLIDE_START_SPEED, 0.01)
	_check("... and speeds up to the least slide speed", _slide_top(Vector2.ZERO), PlayerMotor.SLIDE_MIN_SPEED, 0.1)

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_land(FORWARD, CROUCH | NetConst.BTN_SPRINT)
	_check("a running landing starts the slide at the running speed", _hspeed(), 5.0 * PlayerMotor.SPRINT_MULT, 0.1)
	var fast := _slide_top(FORWARD)
	_check("a running landing slides faster: the fall adds to the run", fast > 5.0 * PlayerMotor.SPRINT_MULT + 2.0, true, 0)
	_check("... the way it ran", Vector3(_body.velocity.x, 0.0, _body.velocity.z).normalized().dot(Vector3.FORWARD) > 0.99, true, 0)
	_steps(60, FORWARD, CROUCH)
	_check("a second later the slide has slowed down but is still fast",
		_sliding() and _hspeed() < fast - 2.0 and _hspeed() > 5.0 * PlayerMotor.SPRINT_MULT, true, 0)
	_steps(180, FORWARD, CROUCH)
	_check("it fades to the crouching walk", [_sliding(), snappedf(_hspeed(), 0.01)], [false, crouch_speed], 0)

	_reset(Vector3.ZERO, base)
	_land(Vector2.ZERO, CROUCH)
	_steps(1, Vector2.ZERO)
	_check("letting go of crouch ends the slide", _sliding(), false, 0)

	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_land(FORWARD, CROUCH)
	fast = _slide_top(FORWARD)
	_steps(12, FORWARD)
	_check("... but its speed runs out along the ground", not _sliding() and _hspeed() > fast - 3.0, true, 0)
	_steps(60, FORWARD)
	_check("... down to the run", _hspeed(), 5.0 * PlayerMotor.SPRINT_MULT, 0.01)

	_reset(Vector3.ZERO, base)
	_land(Vector2.ZERO, 0)
	_steps(1, Vector2.ZERO, CROUCH)
	_check("crouch pressed only after landing does not slide", _sliding(), false, 0)

	var skills := Content.innate_items()
	skills.erase("skill_slide")
	_reset(Vector3.ZERO, StatBlock.compute({}, skills))
	_land(Vector2.ZERO, CROUCH)
	_check("no slide without the slide skill", _sliding(), false, 0)

	# A jump out of the slide keeps its speed in the air but the next landing is too early to slide again.
	_reset(Vector3.ZERO, base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_land(FORWARD, CROUCH)
	_slide_top(FORWARD)
	_steps(1, FORWARD, CROUCH | NetConst.BTN_JUMP)
	_steps(20, FORWARD, CROUCH)
	_check("a jump out of a slide carries its speed", _hspeed() > 5.0 + 2.0, true, 0)
	while not _state["grounded"]:
		_steps(1, FORWARD, CROUCH)
	_check("the next landing does not slide again", _sliding(), false, 0)
	_steps(int(PlayerMotor.SLIDE_REST / DT), Vector2.ZERO)
	_land(Vector2.ZERO, CROUCH)
	_check("after a rest a landing slides again", _sliding(), true, 0)


## Jumping right on landing gains a little speed each time, up to a limit; a late or crouched jump gains none.
func _check_bunny_hop() -> void:
	const SPRINT := NetConst.BTN_SPRINT
	var run := 5.0 * PlayerMotor.SPRINT_MULT
	_reset(Vector3.ZERO, _stats_with({}))
	_steps(60, FORWARD, SPRINT)
	var speeds: Array = []
	for i in 8:
		_land(FORWARD, SPRINT)
		speeds.append(snappedf(_hspeed(), 0.01))
	print("         speed at each landing: ", speeds)
	_check("the first jump gains nothing", speeds[0], run, 0.01)
	_check("a jump right on landing gains speed", speeds[1] > run + 0.3, true, 0)
	_check("... each next one more", speeds[2] > speeds[1] + 0.3, true, 0)
	_check("... but not past the limit", speeds.max() <= run * PlayerMotor.HOP_MAX_MULT, true, 0)
	_steps(60, FORWARD, SPRINT)
	_check("staying on the ground goes back to the run", _hspeed(), run, 0.01)

	for case: Array in [["late", 9, SPRINT], ["crouched", 0, SPRINT | NetConst.BTN_CROUCH]]:
		_reset(Vector3.ZERO, _stats_with({}))
		_steps(60, FORWARD, SPRINT)
		_land(FORWARD, SPRINT)
		_steps(case[1], FORWARD, SPRINT)
		_steps(1, FORWARD, int(case[2]) | NetConst.BTN_JUMP)
		_check("a %s jump gains nothing" % case[0], _hspeed() <= run + 0.01, true, 0)


## The fog past the border: slower with every block, nobody gets through whatever he does, and there is a way back.
func _check_fog() -> void:
	var base := _stats_with({"jump_implant": 2})
	_map_half = 5.0
	_fog_depth = 90.0
	var last := 5.0
	var slower := true
	for block in 9:
		_reset(Vector3(0.0, 0.0, -(_map_half + 5.0 + block * 10.0)), base)
		_steps(12, FORWARD)
		slower = slower and _hspeed() < last - 0.3
		last = _hspeed()
	_check("the fog slows more with every block", slower, true, 0)
	_check("... almost to a stop in the last one", last, 0.0, 0.3)

	var stop := _map_half + _fog_depth
	_reset(Vector3(0.0, 0.0, -stop), base)
	_steps(60, FORWARD, NetConst.BTN_SPRINT)
	_check("at its full depth nobody goes on", -_body.position.z, stop, 0.01)
	_state["run_time"] = 0.0
	_steps(WALK_STEPS, -FORWARD)
	_check("... but walks back", _hspeed(), 5.0 * PlayerMotor.FOG_RETURN, 0.05)

	# Flung over the line by a blow (Player.knock) with no key held: the speed dies, the body does not coast on.
	_reset(Vector3(0.0, 0.0, -(_map_half + 5.0)), base)
	_body.velocity = Vector3(0.0, 8.0, -14.0)
	_state["grounded"] = false
	_state["carry"] = true
	_steps(240, Vector2.ZERO)
	_check("a blow past the border ends with a stop", _hspeed(), 0.0, 0.05)
	var landed := -_body.position.z
	_steps(240, Vector2.ZERO)
	_check("... and no drifting after it", -_body.position.z, landed, 0.01)

	# Two minutes of sprinting, jumping, sliding and dashing outward.
	_reset(Vector3.ZERO, base)
	var furthest := 0.0
	for i in 7200:
		if i % 90 == 0:
			PlayerMotor.burst(_state, Vector3.FORWARD, 30.0, 0.2, true)
		var buttons := NetConst.BTN_SPRINT | (NetConst.BTN_CROUCH if (i / 45) % 2 == 1 else 0)
		_steps(1, FORWARD, buttons | (NetConst.BTN_JUMP if i % 20 == 0 else 0))
		furthest = maxf(furthest, -_body.position.z)
	_check("dashes, jumps and slides do not get through", furthest < stop, true, 0)
	_check("... though they do get deep", furthest > stop - 20.0, true, 0)
	_map_half = INF


## The owning client replays its inputs from a server state: the replay must end where the
## uninterrupted run did, so everything movement depends on has to be in the packed state.
## Restarts from many points of one run, so a state that matters only now and then is caught too.
func _check_replay() -> void:
	var stats := _stats_with({"jump_implant": 1, "leg_servos": 1})
	stats["speed_up_time"] = 0.3
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var frames: Array = []
	for i in 360:
		var buttons := NetConst.BTN_SPRINT if rng.randf() < 0.5 else 0
		if rng.randf() < 0.06:
			buttons |= NetConst.BTN_JUMP
		# Crouch held in every other spell of 0.75 s, so landings turn into slides that last a while.
		if (i / 45) % 2 == 1:
			buttons |= NetConst.BTN_CROUCH
		frames.append([i + 1, rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.3), rng.randf_range(-PI, PI), 0.0, buttons, []])
	_reset(Vector3.ZERO, stats)
	var saved: Array = []
	var slid := 0
	for f: Array in frames:
		saved.append([_body.position, _body.velocity, PlayerMotor.pack_state(_state)])
		PlayerMotor.step(_body, f, _stats, _state, DT, Callable(), _map_half, _fog_depth)
		slid += 1 if _sliding() else 0
	var straight := _body.position
	_check("the replayed run slides at times", slid > 10, true, 0)
	var worst := 0.0
	for start in range(0, frames.size(), 2):
		_reset(Vector3.ZERO, stats)
		_body.position = saved[start][0]
		_body.velocity = saved[start][1]
		PlayerMotor.unpack_state(_state, saved[start][2])
		for i in range(start, frames.size()):
			PlayerMotor.step(_body, frames[i], _stats, _state, DT, Callable(), _map_half, _fog_depth)
		worst = maxf(worst, _body.position.distance_to(straight))
	_check("replays from packed states end in the same place", worst, 0.0, 0.001)


# --- Helpers -------------------------------------------------------------------

## Stats of a character with the movement skills the game gives everyone, plus `items`.
func _stats_with(items: Dictionary) -> Dictionary:
	var all := Content.innate_items()
	for id: String in items:
		all[id] = int(all.get(id, 0)) + int(items[id])
	return StatBlock.compute({}, all)


## Jumps and holds `buttons` until the step that lands.
func _land(move: Vector2, buttons: int) -> void:
	_steps(1, move, buttons | NetConst.BTN_JUMP)
	var air := 0
	while not _state["grounded"] and air < 300:
		_steps(1, move, buttons)
		air += 1


## Slides on until the slide has sped up; returns the speed it reached.
func _slide_top(move: Vector2) -> float:
	while float(_state["slide_push"]) > 0.0:
		_steps(1, move, NetConst.BTN_CROUCH)
	return _hspeed()


func _sliding() -> bool:
	return _state["slide_vel"] != Vector3.ZERO


## A row of spiders standing close one behind the other, as a crowd does: the hero lands on their backs,
## runs over them without falling through the gaps and drops off the end; walking he passes under them,
## jumping he gets on.
func _check_enemy_backs() -> void:
	var base := _stats_with({})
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
	for i in 66:  # the walk turns into a run on the way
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

	# A golem is higher than a jump: he pulls himself up the rest, from any distance he can jump from.
	var golem: EnemyDef = Content.enemies["golem"]
	_backs = BackField.new()
	_backs.add(Vector3(10.0, 0.0, 0.0), golem.radius, golem.height)
	for from: float in [1.6, 2.0, 2.5]:
		_reset(Vector3(10.0, 0.0, from), base)
		_steps(1, FORWARD, NetConst.BTN_JUMP)
		var on_golem := false
		var fastest := 0.0
		for i in 60:
			var y := _body.position.y
			# Once up there he stops.
			_steps(1, Vector2.ZERO if on_golem else FORWARD)
			fastest = maxf(fastest, _body.position.y - y)
			on_golem = on_golem or (_state["grounded"] and is_equal_approx(_body.position.y, golem.height))
		_check("a jump from %.1f m gets him onto a golem" % from, on_golem, true, 0.0)
		_check("... smoothly (highest step, m)", fastest < 0.31, true, 0.0)
		_check("... and he stays there", _body.position.y, golem.height, 0.001)
	_reset(Vector3(10.0, 0.0, 2.0), base)
	highest = 0.0
	for i in 60:
		_steps(1, FORWARD)
		highest = maxf(highest, _body.position.y)
	_check("walking, he is not lifted onto a golem", highest, 0.0, 0.01)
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
			(func() -> BackField: return _backs) if _backs else Callable(), _map_half, _fog_depth)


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
