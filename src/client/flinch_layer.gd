class_name FlinchLayer
extends SkeletonModifier3D
## A hit taken: throws the hero's torso and head by one of the "hurt" clips, over whatever he is doing. Only the
## difference from the clip's first frame is used, so the legs run on, a swing goes through, and the arms and the
## polearm ride along with the chest. With `keeps_hands` the shoulders give too and the hands stay where they were,
## whatever they are doing. Time runs through advance(), driven by PlayerAnimator.

const BONES := ["spine", "chest", "neck", "head"]
const SHOULDERS := ["shoulder.R", "shoulder.L"]
## Another hit this soon after the last one changes nothing: a crowd biting must not freeze him in the first frames.
const AGAIN := 0.12
## A flinch that begins during another starts from where that one had the body and gets clear of it this fast.
const BLEND := 0.08

var _clips: Array[Dictionary] = []  # each: {"anim": Animation, "tracks": {bone: rotation track}}
var _which := -1
var _time := -1.0
var _strength := 1.0
var _from: Dictionary = {}  # bone -> how far it was thrown when this flinch began
var _now: Dictionary = {}
var _arms: Array[Vector2i] = []  # upper arm and hand of each side whose hand stays


func setup(sk: Skeleton3D, anims: Array[Animation], keeps_hands: bool = false) -> void:
	var turns: Array = BONES + SHOULDERS if keeps_hands else BONES
	for side: String in [".R", ".L"]:
		var arm := Vector2i(sk.find_bone("upper_arm" + side), sk.find_bone("hand" + side))
		if keeps_hands and arm.x >= 0 and arm.y >= 0:
			_arms.append(arm)
	for anim in anims:
		var tracks := {}
		for i in anim.get_track_count():
			var bone_name := anim.track_get_path(i).get_concatenated_subnames()
			if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D and bone_name in turns:
				tracks[sk.find_bone(bone_name)] = i
		_clips.append({"anim": anim, "tracks": tracks})


func playing() -> bool:
	return _time >= 0.0


## strength: how far it throws him, 1 as the clip has it. which: one of the clips, -1 for any but the last.
func start(strength: float = 1.0, which: int = -1) -> void:
	if _clips.is_empty() or (playing() and _time < AGAIN):
		return
	_which = AnimStates.another(_clips.size(), _which) if which < 0 else which
	_from = _now.duplicate() if playing() else {}
	_strength = strength
	_time = 0.0


func stop() -> void:
	_time = -1.0
	_now.clear()


func advance(delta: float) -> void:
	if not playing():
		return
	_time += delta
	if _time >= (_clips[_which]["anim"] as Animation).length:
		stop()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not playing():
		return
	var anim: Animation = _clips[_which]["anim"]
	var tracks: Dictionary = _clips[_which]["tracks"]
	var held: Array[Transform3D] = []
	for arm in _arms:
		held.append(sk.get_bone_global_pose(arm.y))
	for bone: int in tracks:
		var track: int = tracks[bone]
		var thrown := anim.rotation_track_interpolate(track, 0.0).inverse() * anim.rotation_track_interpolate(track, _time)
		thrown = Quaternion.IDENTITY.slerp(thrown, _strength)
		if _from.has(bone) and _time < BLEND:
			thrown = (_from[bone] as Quaternion).slerp(thrown, _time / BLEND)
		_now[bone] = thrown
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone) * thrown)
	for i in _arms.size():
		# The arm is aimed from the thrown shoulder back at where the hand was, and the hand is turned as it was.
		var arm := _arms[i]
		var from := sk.get_bone_global_pose(arm.x).origin
		var back := Quaternion((sk.get_bone_global_pose(arm.y).origin - from).normalized(), (held[i].origin - from).normalized())
		_set_global(sk, arm.x, back * sk.get_bone_global_pose(arm.x).basis.get_rotation_quaternion())
		_set_global(sk, arm.y, held[i].basis.get_rotation_quaternion())


static func _set_global(sk: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var parent := sk.get_bone_parent(bone)
	var carried := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bone, carried.inverse() * turn)
