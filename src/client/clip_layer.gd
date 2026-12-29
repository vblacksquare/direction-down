class_name ClipLayer
extends SkeletonModifier3D
## Lays a clip over whatever the body is doing (AnimationDef.upper): it plays from the waist up while the legs go on
## running or flying. The torso takes the clip's direction in the model, not relative to the hips, so a blow goes forward
## however far the body leans, and the hips give in half of the way. With `aim` the torso and the arms follow the look up
## and down. With `legs` the rest of him joins in as far as he stays where he is. Bones that hang on springs
## (SpringBoneSimulator3D) are left to them. An arm whose hand is behind the back goes round the hip, not through it, on
## its way to the clip and back. Time runs through advance(), driven by PlayerAnimator.

const FADE_OUT := 0.2
## A clip that begins during another starts from where that one had the body and is clear of it after this.
const TAKE_OVER := 0.08
## ... and the hips, the legs and the height he stands at after this: they carry him.
const STEP_OVER := 0.16
## How far the hips come to the clip's own.
const HIPS := 0.5
## ... and all the way in a clip that turns him round: from the first angle between the two on, radians, wholly at the second.
const TURNS := Vector2(1.4, 2.3)
## Each one's part of the look up and down; the arms' comes on top of the torso's.
const AIM := {"spine": 0.22, "chest": 0.26, "shoulder.L": 0.52, "shoulder.R": 0.52, "head": 0.3}
## At the first speed (m/s) the legs still do what the clip does, at the second only what they do anyway.
const STAYS := Vector2(0.6, 3.0)
## Looking further up or down than this moves the body no more, radians.
const AIM_MOST := 1.2
## An arm coming out from behind the back has its elbow this wide of the body half way there, radians.
const ROUND := 0.6
## A hand is behind the back this far behind the spine, metres, and no wider than its own shoulder.
const BEHIND := 0.08
## ... and it goes round as the joints have this far to turn, radians: none below the first, all of it from the second.
const ROUND_FROM := Vector2(0.4, 1.2)

## Where he looks, radians up from level. Set every frame.
var aim := 0.0
## How fast he goes, m/s. Set every frame.
var going := 0.0
## Whether a clip that moves the whole body aside pushes him there while he goes, too (a body that floats).
var pushes := false
var _sk: Skeleton3D
var _hips := -1
var _spine := -1
var _upper: PackedInt32Array = []  # every bone above the spine, parents first
var _lower: PackedInt32Array = []  # every bone below the hips, parents first
var _aiming: Dictionary = {}  # bone -> its part of the look
var _arms: Array[PackedInt32Array] = []  # upper arm, forearm, hand of each side that has them
var _tracks: Dictionary = {}  # Animation -> {bone: rotation track}
var _heights: Dictionary = {}  # Animation -> the track that moves the bone the hips stand on, -1: none
var _anim: Animation
var _speed := 1.0
var _fade_in := 0.08
var _aims := false
var _legs := 0.0
var _stays := 0.0  # how much of the clip the legs follow now
var _time := -1.0
var _left := INF  # seconds a held clip still goes on; INF: it plays once
var _from: Dictionary = {}  # bone -> the pose the clip before this one had it in; "at" -> where the hips stood
var _now: Dictionary = {}


## Whether a skeleton has what it takes.
static func fits(sk: Skeleton3D) -> bool:
	return sk.find_bone("hips") >= 0 and sk.find_bone("spine") >= 0 \
			and sk.get_bone_parent(sk.find_bone("spine")) == sk.find_bone("hips")


## Call it once the layer and the simulators are on the skeleton.
func setup(sk: Skeleton3D) -> void:
	_sk = sk
	_hips = sk.find_bone("hips")
	_spine = sk.find_bone("spine")
	var hanging := {}
	for sim: SpringBoneSimulator3D in sk.find_children("*", "SpringBoneSimulator3D", false, false):
		for i in sim.setting_count:
			hanging[sim.get_root_bone(i)] = true
	for from: Array in [[_spine, _upper], [_hips, _lower]]:
		var left: Array[int] = [from[0]]
		while not left.is_empty():
			var bone: int = left.pop_front()
			for child in sk.get_bone_children(bone):
				if not hanging.has(child) and child != _spine:
					from[1].append(child)
					left.append(child)
	for side: String in [".R", ".L"]:
		var arm := PackedInt32Array([sk.find_bone("upper_arm" + side), sk.find_bone("forearm" + side), sk.find_bone("hand" + side)])
		if not arm.has(-1):
			_arms.append(arm)
	for bone_name: String in AIM:
		if sk.find_bone(bone_name) >= 0:
			_aiming[sk.find_bone(bone_name)] = AIM[bone_name]


func playing() -> bool:
	return _time >= 0.0


## Whether a clip that is held is playing: this one, or any.
func holds(anim: Animation = null) -> bool:
	return playing() and _left < INF and (anim == null or anim == _anim)


## The held clip goes on for at least this long.
func keep(seconds: float) -> void:
	_left = maxf(_left, seconds)


## fade: seconds it takes to take the body over. aims: the torso and the arms follow the look. held: above 0 it repeats, for
## this many seconds after the last keep(). legs: AnimationDef.legs.
func start(anim: Animation, speed: float = 1.0, fade: float = 0.08, aims: bool = false, held: float = 0.0, legs: float = 0.0) -> void:
	if not playing():
		_stays = legs * _still()
	_from = _now.duplicate() if playing() else {}
	_anim = anim
	_speed = speed
	_fade_in = maxf(fade, 0.001)
	_aims = aims
	_legs = legs
	_time = 0.0
	_left = held if held > 0.0 else INF
	if not _tracks.has(anim):
		var found := {}
		_heights[anim] = -1
		for i in anim.get_track_count():
			var bone := _sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
			if bone >= 0 and anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				found[bone] = i
			elif bone >= 0 and bone == _sk.get_bone_parent(_hips) and anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
				_heights[anim] = i
		_tracks[anim] = found


## How still he stays, 0 to 1.
func _still() -> float:
	return 1.0 - smoothstep(STAYS.x, STAYS.y, going)


## Gives the body back at once (something else needs it).
func stop() -> void:
	_time = -1.0
	_now.clear()


func advance(delta: float) -> void:
	if not playing():
		return
	_time += delta * _speed
	_left -= delta
	_stays = lerpf(_stays, _legs * _still(), 1.0 - exp(-delta * 14.0))
	if _left <= 0.0 or _left == INF and _time >= _anim.length:
		stop()


func _process_modification() -> void:
	if not playing():
		return
	var out := smoothstep(0.0, FADE_OUT, _left) if _left < INF else 1.0 - smoothstep(_anim.length - FADE_OUT, _anim.length, _time)
	var weight := (1.0 if not _from.is_empty() else smoothstep(0.0, _fade_in, _time)) * out
	var wide := _round_the_hip(weight)  # asked while the body still has the pose the movement gave it
	var hips := _carry(_hips)
	var above := _sk.get_bone_parent(_hips)
	var ground := _sk.get_bone_global_pose(above).basis.get_rotation_quaternion() if above >= 0 else Quaternion.IDENTITY
	var torso := ground * hips * _clip_pose(_spine)
	var moved := _sk.get_bone_pose_rotation(_hips)
	var gives := lerpf(HIPS, 1.0, maxf(_stays, smoothstep(TURNS.x, TURNS.y, moved.angle_to(hips))))
	_sk.set_bone_pose_rotation(_hips, moved.slerp(hips, gives * weight))
	if _stays > 0.0:
		for bone in _lower:
			_sk.set_bone_pose_rotation(bone, _sk.get_bone_pose_rotation(bone).slerp(_carry(bone), _stays * weight))
		if _heights[_anim] >= 0:
			var stands := _anim.position_track_interpolate(_heights[_anim], fmod(_time, _anim.length))
			if _from.has("at") and _time < STEP_OVER:
				stands = (_from["at"] as Vector3).lerp(stands, smoothstep(0.0, STEP_OVER, _time))
			_now["at"] = stands
			_sk.set_bone_pose_position(above, _sk.get_bone_pose_position(above).lerp(stands, _stays * weight))
	if pushes and _heights[_anim] >= 0:
		var aside := _anim.position_track_interpolate(_heights[_anim], fmod(_time, _anim.length)) - _sk.get_bone_rest(above).origin
		_sk.set_bone_pose_position(above, _sk.get_bone_pose_position(above) + Vector3(aside.x, 0.0, aside.z) * (1.0 - _stays) * weight)
	var carried := _sk.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
	_turn(_spine, carried.inverse() * torso, weight)
	for bone in _upper:
		_turn(bone, _clip_pose(bone), weight)
	for bone: int in wide:
		_set_global(bone, Quaternion(Vector3.BACK, wide[bone]) * _sk.get_bone_global_pose(bone).basis.get_rotation_quaternion())
	if _aims:
		var look := clampf(aim, -AIM_MOST, AIM_MOST) * weight
		for bone: int in _aiming:
			var tilt := Quaternion(Vector3.RIGHT, look * float(_aiming[bone]))
			_set_global(bone, tilt * _sk.get_bone_global_pose(bone).basis.get_rotation_quaternion())


## Upper arm -> how far to swing it away from the body, radians, on the way between the movement's pose and the clip's.
func _round_the_hip(weight: float) -> Dictionary:
	var found := {}
	var way := sin(PI * weight)
	if way <= 0.01:
		return found
	var back := _sk.get_bone_global_pose(_spine).origin.z + BEHIND
	for arm in _arms:
		var shoulder := _sk.get_bone_global_pose(arm[0]).origin.x
		var hand := _sk.get_bone_global_pose(arm[2]).origin
		if hand.z < back or absf(hand.x) > absf(shoulder):
			continue
		var turns := 0.0
		for bone in [arm[0], arm[1]]:
			turns += _sk.get_bone_pose_rotation(bone).angle_to(_clip_pose(bone))
		found[arm[0]] = signf(shoulder) * ROUND * way * smoothstep(ROUND_FROM.x, ROUND_FROM.y, turns)
	return found


func _clip_pose(bone: int) -> Quaternion:
	var track: int = _tracks[_anim].get(bone, -1)
	return _anim.rotation_track_interpolate(track, fmod(_time, _anim.length)) if track >= 0 else _sk.get_bone_rest(bone).basis.get_rotation_quaternion()


## The pose of the hips or of a bone below them, coming out of the one the clip before had.
func _carry(bone: int) -> Quaternion:
	var to := _clip_pose(bone)
	if _from.has(bone) and _time < STEP_OVER:
		to = (_from[bone] as Quaternion).slerp(to, smoothstep(0.0, STEP_OVER, _time))
	_now[bone] = to
	return to


## Turns a bone to its pose in the clip, coming out of the one the clip before it had.
func _turn(bone: int, to: Quaternion, weight: float) -> void:
	if _from.has(bone) and _time < TAKE_OVER:
		to = (_from[bone] as Quaternion).slerp(to, smoothstep(0.0, TAKE_OVER, _time))
	_now[bone] = to
	_sk.set_bone_pose_rotation(bone, _sk.get_bone_pose_rotation(bone).slerp(to, weight))


func _set_global(bone: int, to: Quaternion) -> void:
	var parent := _sk.get_bone_parent(bone)
	var carried := _sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	_sk.set_bone_pose_rotation(bone, carried.inverse() * to)
