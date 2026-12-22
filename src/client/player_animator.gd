class_name PlayerAnimator
extends RefCounted
## Plays the hero's animations (built by tools/blender/hero_anim.py) from how the player moves: idle,
## walk, run, crouch, jump, fall, an ability's dash or slide, and the light and heavy attacks on top when asked. A cast from the right hand is
## laid over the movement's upper body (CastLayer). Works the same for the local player and for others: it
## goes by where the model is drawn, not by input.

## A cast lets its bolt go: from the middle of the right palm, in global space. The bolt itself is made by
## whoever asked for the cast.
signal cast_released(hand: Vector3)

## Ground speed (m/s) the walk and run cycles were made for (hero_anim.WALK_SPEED, RUN_SPEED): the cycles
## play faster or slower to match the real speed, so the feet don't slide.
const WALK_SPEED := 1.0
const RUN_SPEED := 5.0
## The same for the crouched walk (hero_anim.CROUCH_WALK_SPEED).
const CROUCH_WALK_SPEED := 2.5
## Below this the hero stands; above RUN_FROM it runs.
const MOVE_FROM := 0.3
const RUN_FROM := 2.0
## Rising faster than this in the air plays the jump, otherwise the fall.
const RISE_FROM := 0.5
const BLEND := 0.15
## A change of movement must hold this long (seconds) before the clip changes, so a stop does not flicker
## through the walk.
const DWELL := 0.06
## A fall this long (seconds) ends in the landing clip, if the hero stands still after it.
const LAND_FROM := 0.25
## How the polearm is held in each clip: both hands on it (the guard), carried by the left hand at the side
## with the blade behind (run, dash; crouched: "low", the hand out from the raised knee), or ridden like a
## board (slide). PoseFade carries the polearm and the hands across a change of holds, so these changes take
## longer than the others.
const CARRY := ["run", "dash"]
const LOW := ["crouch", "crouch_walk"]
const BOARD := ["slide"]
## Seconds a change of clip takes, by hold: "from>to" -> [the arms and the polearm, how far the polearm
## swings out to the left on the way (metres), the rest of the body]. Anything not listed takes BLEND.
const FADES := {
	"guard>guard": [0.18, 0.0, 0.18], "guard>carry": [0.36, 0.12, 0.2], "carry>guard": [0.36, 0.12, 0.2],
	"carry>carry": [0.2, 0.0, 0.15], "guard>board": [0.3, 0.15, 0.2], "carry>board": [0.26, 0.15, 0.2],
	"board>guard": [0.3, 0.3, 0.26], "board>carry": [0.3, 0.3, 0.26],
	# Going down into the crouch the left knee comes up where the polearm's butt passes on its way to the front:
	# the polearm goes over first, wide, and the legs bend after it.
	"guard>low": [0.3, 0.2, 0.42], "low>guard": [0.36, 0.12, 0.2], "low>low": [0.2, 0.0, 0.15],
	"carry>low": [0.24, 0.0, 0.15], "low>carry": [0.24, 0.0, 0.15], "board>low": [0.3, 0.3, 0.26],
	"low>board": [0.26, 0.15, 0.2],
}
## Into these clips the body changes quickly: the clip itself is the blow, the leap.
const SNAP := {"dash": 0.07, "attack_heavy": 0.08, "jump": 0.15}
const SURGE_FROM := 0.09  # in the dash's own time: the push begins, then the leg lets go
const SURGE_TO := 0.3
## The light attack's three blows, one after the other: to the right, back to the left, then the ghost
## hand's chop (it takes the polearm out of the hero's hands and brings it back). If no next one comes
## after the first two, the polearm is thrown back to the carry: toss_a after swing_a, toss_b after swing_b.
const SWINGS := ["swing_a", "swing_b", "swing_c"]
const TOSSES := ["toss_a", "toss_b"]
const LOOPING := ["idle", "walk", "run", "fall", "slide", "crouch", "crouch_walk"]
## The movement clips a change between waits DWELL for.
const GROUND := ["idle", "walk", "run", "crouch", "crouch_walk"]

var player: AnimationPlayer
var _cast: CastLayer
var _swing: SwingLayer
var _combo := 0  # which sweep comes next
var _last_pos := Vector3.INF
var _velocity := Vector3.ZERO
var _attack := ""
var _burst := ""  # the dash or slide being played
var _bursting := false
var _fade: PoseFade  # for getting on and off the polearm
var _was_grounded := true
var _air_time := 0.0  # how long the hero has been in the air
var _landing := false  # taking a landing: the "land" clip is playing
var _dwell := 0.0  # how long the movement has asked for another clip
var _raw_speed := 0.0  # the ground speed this frame, unsmoothed
var _surge := 0.0  # how much the ghost leg blazes, 0 to 1
var _crouching := false


func _init(p_player: AnimationPlayer) -> void:
	player = p_player
	for anim_name in LOOPING:
		if player.has_animation(anim_name):
			player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	player.animation_finished.connect(_on_finished)
	player.play("idle")
	_add_skeleton_layers()


## One click, one sweep: the light attack lays a sweep over the movement (SwingLayer) and the next one
## goes back the other way; after a pause the combo starts over. speed 1 is the sweep's own length.
## The heavy one still takes the whole body and plays to its end.
func attack(heavy: bool, speed: float = 1.0) -> void:
	if _bursting or _crouching:
		return  # the legs and both arms are busy; crouched, the hero does not attack
	if _cast:
		_cast.stop()  # both arms swing the polearm
	if not heavy and _swing:
		if not _swing.swinging():  # the first sweep, or the combo was let go (the polearm already tossed)
			_combo = 0
		_swing.start(SWINGS[_combo], speed)
		_combo = (_combo + 1) % SWINGS.size()
		return
	_attack = "attack_heavy"
	player.speed_scale = 1.0
	_play(_attack)
	player.seek(0.0, true)


## Throws a bolt with the right hand while the legs go on: cast_released fires when it leaves the palm.
## False during an attack, or while the last cast has not let its bolt go yet.
func cast() -> bool:
	if _cast == null or _attack != "" or _bursting or (_swing != null and _swing.swinging()):
		return false
	if not _cast.start():
		return false
	if _swing:
		_swing.cancel()  # a toss in progress gives way to the bolt
	return true


## Every frame: pos is where the model is drawn, facing its forward direction (-Z of its basis); burst
## is the ability moving the hero right now, "dash", "slide" or ""; crouching: the crouch button is held on the
## ground (PlayerMotor's "crouching").
func update(delta: float, pos: Vector3, forward: Vector3, grounded: bool, burst: String = "",
		crouching: bool = false) -> void:
	_crouching = crouching and grounded
	if _last_pos != Vector3.INF and delta > 0.0:
		var moved := (pos - _last_pos) / delta
		_velocity = _velocity.lerp(moved, minf(1.0, delta * 15.0))
		_raw_speed = Vector2(moved.x, moved.z).length()
	_last_pos = pos
	var took_off := _was_grounded and not grounded
	var landed := grounded and not _was_grounded
	_was_grounded = grounded
	var air_for := _air_time
	_air_time = 0.0 if grounded else _air_time + delta
	if _cast:
		_cast.advance(delta)
	if _swing:
		_swing.advance(delta)
	_leg_surge(delta)
	var began := burst != "" and (not _bursting or burst != _burst)
	_bursting = burst != ""
	if began and _swing:
		_swing.cancel()
	if began and player.has_animation(burst):
		_burst = burst
		_attack = ""
		player.speed_scale = 1.0
		_play(burst)
		player.seek(0.0, true)
	if _bursting:
		return
	if _burst == "dash" and player.current_animation == "dash" and grounded:
		return  # the leap lands after the push is over
	_burst = ""
	if _attack != "":
		return
	if not grounded:
		var anim_name := "jump" if _velocity.y > RISE_FROM else "fall"
		player.speed_scale = 1.0
		if took_off and anim_name == "jump":
			_play("jump")
			player.seek(0.0, true)
		elif player.assigned_animation != anim_name:  # a finished jump holds its last pose
			_play(anim_name)
		_dwell = 0.0
		_landing = false
		return
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	var speed := flat.length()
	# Backing off plays the cycle backwards.
	var direction := -1.0 if flat.dot(forward) < -0.3 * speed else 1.0
	# Which clip goes by the speed this frame, so a stop does not wait for the smoothed speed to fall
	# through the walk; the pace of a cycle goes by the smoothed one.
	var want := "idle"
	if _crouching:
		want = "crouch_walk" if _raw_speed >= MOVE_FROM else "crouch"
	elif _raw_speed >= RUN_FROM:
		want = "run"
	elif _raw_speed >= MOVE_FROM:
		want = "walk"
	if _landing:
		if player.current_animation == "land" and want == "idle":
			return  # the knees give, the body comes up
		_landing = false
	if landed and want == "idle" and not _crouching and air_for >= LAND_FROM and player.has_animation("land"):
		_landing = true
		player.speed_scale = 1.0
		_play("land")
		player.seek(0.0, true)
		return
	var now := String(player.assigned_animation)
	if want != now and now in GROUND and player.current_animation == now:
		_dwell += delta
		if _dwell < DWELL:
			want = now
	else:
		_dwell = 0.0
	if want == "idle" or want == "crouch":
		_go(want, 1.0)
	elif want == "crouch_walk":
		_go(want, direction * clampf(speed / CROUCH_WALK_SPEED, 0.6, 1.6))
	elif want == "walk":
		_go("walk", direction * clampf(speed / WALK_SPEED, 0.6, 2.0))
	else:
		_go("run", direction * clampf(speed / RUN_SPEED, 0.6, 1.8))


## The ghost leg blazes from the push to the end of the leap, and dies down after.
func _leg_surge(delta: float) -> void:
	var target := 0.0
	if player.current_animation == "dash":
		var t := player.current_animation_position
		target = smoothstep(SURGE_FROM, SURGE_FROM + 0.05, t) * (1.0 - smoothstep(SURGE_TO, SURGE_TO + 0.12, t))
	if target == 0.0 and _surge == 0.0:
		return
	_surge = move_toward(_surge, target, delta * 14.0)
	var root := player.get_node_or_null(player.root_node)
	if root:
		Models.set_leg_surge(root, _surge)


func _add_skeleton_layers() -> void:
	var root := player.get_node_or_null(player.root_node)
	if root == null or not player.has_animation("cast"):
		return
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var sk := skeletons[0] as Skeleton3D
	_cast = CastLayer.new()
	sk.add_child(_cast)
	sk.move_child(_cast, 0)  # before the hair and rags, which swing from the pose it makes
	_cast.setup(sk, player.get_animation("cast"))
	_cast.released.connect(func(hand: Vector3) -> void: cast_released.emit(hand))
	_fade = PoseFade.new()
	sk.add_child(_fade)
	sk.move_child(_fade, 1)
	var swings := {}
	for swing_name: String in SWINGS + TOSSES:
		if player.has_animation(swing_name):
			swings[swing_name] = player.get_animation(swing_name)
	if swings.size() == SWINGS.size() + TOSSES.size():
		_swing = SwingLayer.new()
		sk.add_child(_swing)
		sk.move_child(_swing, 2)
		_swing.setup(sk, swings)


func _go(anim_name: String, speed_scale: float) -> void:
	player.speed_scale = speed_scale
	if player.current_animation != anim_name:
		_play(anim_name)


## Hold of the polearm a clip has: "guard", "carry", "low" or "board".
func _hold(anim_name: String) -> String:
	if anim_name in CARRY:
		return "carry"
	if anim_name in LOW:
		return "low"
	return "board" if anim_name in BOARD else "guard"


## Plays a clip. The animation player cuts at once and PoseFade carries the pose across (or, without it,
## the player's own cross-fade does).
func _play(anim_name: String) -> void:
	var from := String(player.assigned_animation)
	if _fade == null or not _fade.ready() or from == "":
		player.play(anim_name, BLEND)
		return
	var fade: Array = FADES.get("%s>%s" % [_hold(from), _hold(anim_name)], [BLEND, 0.0])
	var body: float = fade[2] if _hold(from) == "board" else SNAP.get(anim_name, fade[2])
	_fade.start(fade[0], fade[1], body)
	player.play(anim_name, 0.0)


func _on_finished(anim_name: StringName) -> void:
	if anim_name == _attack:
		_attack = ""  # update() picks what comes next, so the fade goes straight there
