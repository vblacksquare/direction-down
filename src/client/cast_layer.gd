class_name CastLayer
extends SkeletonModifier3D
## Lays the hero's "cast" animation (a bolt thrown from the right hand) over whatever the skeleton is
## doing: idle, walk, run, jump or fall. Only the torso, the head and the right arm follow the cast. The
## legs and hips keep moving as they were, and the left arm keeps holding the polearm where the movement
## put it. Time runs through advance(), driven by PlayerAnimator.

## The bolt leaves the hand: where it is, in global space.
signal released(hand: Vector3)

## The moment in the animation the bolt leaves the hand (hero_anim.CAST_RELEASE).
const RELEASE := 0.22
const FADE_IN := 0.08
const FADE_OUT := 0.18
## From the wrist to the middle of the palm, metres.
const PALM := 0.07
const BONES := ["neck", "head", "chest", "shoulder.R", "upper_arm.R", "forearm.R", "hand.R"]
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

var _anim: Animation
var _tracks: Dictionary = {}  # bone index -> rotation track
var _bones: PackedInt32Array = []  # the bones that take the cast's own (local) rotation
var _time := -1.0
var _fire := false


func setup(sk: Skeleton3D, anim: Animation) -> void:
	_anim = anim
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if bone >= 0:
			_tracks[bone] = i
	var names := BONES.duplicate()
	for finger: String in FINGERS:
		for joint in range(1, 4):
			names.append("%s.%02d.R" % [finger, joint])
	for bone_name: String in names:
		var bone := sk.find_bone(bone_name)
		if bone >= 0:
			_bones.append(bone)


func playing() -> bool:
	return _time >= 0.0


## Starts a cast. False while the last one has not let its bolt go yet.
func start() -> bool:
	if _anim == null or (playing() and _time < RELEASE):
		return false
	_time = 0.0
	_fire = false
	return true


## Gives the upper body back (something else needs it).
func stop() -> void:
	_time = -1.0
	_fire = false


func advance(delta: float) -> void:
	if not playing():
		return
	var before := _time
	_time += delta
	if before < RELEASE and _time >= RELEASE:
		_fire = true
	elif _time >= _anim.length:
		stop()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not playing():
		return
	var t := minf(_time, _anim.length)
	var weight := smoothstep(0.0, FADE_IN, t) * (1.0 - smoothstep(_anim.length - FADE_OUT, _anim.length, t))
	var spine := sk.find_bone("spine")
	var left := sk.find_bone("shoulder.L")
	var left_was := sk.get_bone_global_pose(left).basis.get_rotation_quaternion()
	# The spine takes the cast's direction in the model, not relative to the hips: the bolt goes forward
	# however the legs' animation turns them.
	var hips := sk.get_bone_parent(spine)
	var wanted := _sample(sk, hips, t) * _sample(sk, spine, t)
	var parent := sk.get_bone_global_pose(hips).basis.get_rotation_quaternion()
	_turn(sk, spine, parent.inverse() * wanted, weight)
	for bone in _bones:
		_turn(sk, bone, _sample(sk, bone, t), weight)
	# The polearm arm does not follow the torso's twist.
	var chest := sk.get_bone_global_pose(sk.get_bone_parent(left)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(left, chest.inverse() * left_was)
	if _fire:
		_fire = false
		var hand := sk.get_bone_global_pose(sk.find_bone("hand.R"))
		var palm := hand.origin + hand.basis.y.normalized() * PALM
		released.emit.call_deferred(sk.global_transform * palm)


func _sample(sk: Skeleton3D, bone: int, t: float) -> Quaternion:
	if _tracks.has(bone):
		return _anim.rotation_track_interpolate(_tracks[bone], t)
	return sk.get_bone_rest(bone).basis.get_rotation_quaternion()  # a track that never left rest is dropped


func _turn(sk: Skeleton3D, bone: int, to: Quaternion, weight: float) -> void:
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(to, weight))
