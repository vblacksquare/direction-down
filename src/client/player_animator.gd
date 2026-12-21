class_name PlayerAnimator
extends RefCounted
## Plays the hero's animations (built by tools/blender/hero_anim.py) from how the player moves: idle,
## walk, run, jump, fall, an ability's dash or slide, and the light and heavy attacks on top when asked. A cast from the right hand is
## laid over the movement's upper body (CastLayer). Works the same for the local player and for others: it
## goes by where the model is drawn, not by input.

## A cast lets its bolt go: from the middle of the right palm, in global space. The bolt itself is made by
## whoever asked for the cast.
signal cast_released(hand: Vector3)

## Ground speed (m/s) the walk and run cycles were made for (hero_anim.WALK_SPEED, RUN_SPEED): the cycles
## play faster or slower to match the real speed, so the feet don't slide.
const WALK_SPEED := 1.0
const RUN_SPEED := 5.0
## Below this the hero stands; above RUN_FROM it runs.
const MOVE_FROM := 0.3
const RUN_FROM := 2.0
## Rising faster than this in the air plays the jump, otherwise the fall.
const RISE_FROM := 0.5
const BLEND := 0.15
const SLIDE_IN := 0.14  # getting on the polearm and off it, seconds
const SLIDE_OUT := 0.18
const SURGE_FROM := 0.09  # in the dash's own time: the push begins, then the leg lets go
const SURGE_TO := 0.3
const LOOPING := ["idle", "walk", "run", "fall", "slide"]

var player: AnimationPlayer
var _cast: CastLayer
var _last_pos := Vector3.INF
var _velocity := Vector3.ZERO
var _attack := ""
var _burst := ""  # the dash or slide being played
var _bursting := false
var _fade: PoseFade  # for getting on and off the polearm
var _was_grounded := true
var _surge := 0.0  # how much the ghost leg blazes, 0 to 1


func _init(p_player: AnimationPlayer) -> void:
	player = p_player
	for anim_name in LOOPING:
		if player.has_animation(anim_name):
			player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	player.animation_finished.connect(_on_finished)
	player.play("idle")
	_add_skeleton_layers()


## Starts an attack: it plays to its end over whatever the legs were doing.
func attack(heavy: bool) -> void:
	if _bursting:
		return  # the legs and both arms are busy
	_attack = "attack_heavy" if heavy else "attack_light"
	if _cast:
		_cast.stop()  # both arms swing the polearm
	player.speed_scale = 1.0
	player.play(_attack, 0.05)
	player.seek(0.0, true)


## Throws a bolt with the right hand while the legs go on: cast_released fires when it leaves the palm.
## False during an attack, or while the last cast has not let its bolt go yet.
func cast() -> bool:
	return _cast != null and _attack == "" and not _bursting and _cast.start()


## Every frame: pos is where the model is drawn, facing its forward direction (-Z of its basis); burst
## is the ability moving the hero right now, "dash", "slide" or "".
func update(delta: float, pos: Vector3, forward: Vector3, grounded: bool, burst: String = "") -> void:
	if _last_pos != Vector3.INF and delta > 0.0:
		_velocity = _velocity.lerp((pos - _last_pos) / delta, minf(1.0, delta * 15.0))
	_last_pos = pos
	var took_off := _was_grounded and not grounded
	_was_grounded = grounded
	if _cast:
		_cast.advance(delta)
	_leg_surge(delta)
	var began := burst != "" and (not _bursting or burst != _burst)
	_bursting = burst != ""
	if began and player.has_animation(burst):
		_burst = burst
		_attack = ""
		player.speed_scale = 1.0
		if burst == "slide" and _fade:
			_fade.start(SLIDE_IN)
			player.play(burst, 0.0)
		else:
			player.play(burst, 0.05)
		player.seek(0.0, true)
	if _bursting:
		return
	if _burst == "dash" and player.current_animation == "dash" and grounded:
		return  # the leap lands after the push is over
	var blend := BLEND
	if _burst == "slide" and _fade:
		_fade.start(SLIDE_OUT)
		blend = 0.0
	_burst = ""
	if _attack != "":
		return
	if not grounded:
		var anim_name := "jump" if _velocity.y > RISE_FROM else "fall"
		player.speed_scale = 1.0
		if took_off and anim_name == "jump":
			player.play("jump", minf(0.08, blend))
			player.seek(0.0, true)
		elif player.assigned_animation != anim_name:  # a finished jump holds its last pose
			player.play(anim_name, blend)
		return
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	var speed := flat.length()
	if speed < MOVE_FROM:
		_go("idle", 1.0, blend)
		return
	# Backing off plays the cycle backwards.
	var direction := -1.0 if flat.dot(forward) < -0.3 * speed else 1.0
	if speed < RUN_FROM:
		_go("walk", direction * clampf(speed / WALK_SPEED, 0.6, 2.0), blend)
	else:
		_go("run", direction * clampf(speed / RUN_SPEED, 0.6, 1.8), blend)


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


func _go(anim_name: String, speed_scale: float, blend: float) -> void:
	player.speed_scale = speed_scale
	if player.current_animation != anim_name:
		player.play(anim_name, blend)


func _on_finished(anim_name: StringName) -> void:
	if anim_name == _attack:
		_attack = ""
		player.play("idle", BLEND)
