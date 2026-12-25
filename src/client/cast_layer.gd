class_name CastLayer
extends SkeletonModifier3D
## Lays the hero's "cast" animation (a bolt thrown from the right hand) over whatever the skeleton is
## doing: idle, walk, run, jump or fall. Only the torso, the head and the right arm follow the cast. The
## legs and hips keep moving as they were, and the left arm keeps holding the polearm where the movement
## put it. Time runs through advance(), driven by PlayerAnimator.
##
## Five casts are made of the one animation: CASTS says how far each goes from it.

## The bolt leaves the hand: where it is, in global space.
signal released(hand: Vector3)

## The moment in the animation the bolt leaves the hand (hero_anim.CAST_RELEASE).
const RELEASE := 0.22
const FADE_IN := 0.08
const FADE_OUT := 0.18
## From the wrist to the middle of the palm, metres.
const PALM := 0.07
const BONES := ["neck", "head", "chest", "shoulder.R", "upper_arm.R", "forearm.R", "hand.R"]
## The casts, as differences from the animation: when the hand is drawn back, when the bolt leaves it and after.
## hand: the wrist moved, metres (+X right, +Y up, -Z forward); roll: the hand turned about the way it shoots,
## its fingers to the right, degrees; pitch: the palm turned up; elbow: where it goes more; twist: the torso turned to
## the left; lean: forward. What is not named does not differ.
const CASTS := [
	{},  # straight from the shoulder
	{  # from above the head, pressed down
		"drawn": {"hand": Vector3(0.0, 0.2, 0.04), "elbow": Vector3(0.25, 0.2, 0.0), "lean": -6.0},
		"release": {"hand": Vector3(0.02, 0.13, 0.03), "elbow": Vector3(0.15, 0.1, 0.0), "lean": 4.0},
		"after": {"hand": Vector3(0.0, -0.14, 0.02), "pitch": -14.0, "lean": 9.0},
	},
	{  # from the hip, the fingers down
		"drawn": {"hand": Vector3(0.02, -0.26, 0.04), "roll": 80.0, "twist": -5.0, "lean": 3.0},
		"release": {"hand": Vector3(0.04, -0.2, 0.03), "roll": 110.0, "elbow": Vector3(0.0, -0.1, 0.0), "lean": -3.0},
		"after": {"hand": Vector3(0.03, -0.06, 0.02), "roll": 95.0, "pitch": 12.0, "lean": -5.0},
	},
	{  # swept in from the side
		"drawn": {"hand": Vector3(0.2, -0.04, 0.02), "roll": 45.0, "twist": -10.0},
		"release": {"hand": Vector3(0.12, -0.02, 0.05), "roll": 62.0, "elbow": Vector3(0.15, 0.1, 0.0), "twist": 6.0},
		"after": {"hand": Vector3(-0.15, -0.03, 0.05), "roll": 40.0, "twist": 14.0},
	},
	{  # a short push with a hard kick: the arm is thrown up and back
		"drawn": {"hand": Vector3(-0.1, -0.06, -0.1), "twist": 7.0},
		"release": {"hand": Vector3(-0.02, 0.0, 0.0), "lean": 5.0},
		"after": {"hand": Vector3(0.09, 0.17, 0.17), "pitch": 26.0, "elbow": Vector3(0.1, -0.1, 0.0), "twist": -9.0,
			"lean": -9.0},
	},
]
## [seconds, name in a cast]: eased from one to the next; "" is the animation as it is.
const KEYS := [[0.0, ""], [0.12, "drawn"], [RELEASE, "release"], [0.31, "after"], [0.4, "after"], [0.6, ""]]
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

var _anim: Animation
var _tracks: Dictionary = {}  # bone index -> rotation track
var _bones: PackedInt32Array = []  # the bones that take the cast's own (local) rotation
var _time := -1.0
var _fire := false
var _which := -1  # of CASTS, the last one
var _arm: Dictionary = {}  # the right arm, for PoseFade.reach


## Hangs a node on the right hand, for palm_of().
static func watch_palm(sk: Skeleton3D) -> void:
	if sk.find_bone("hand.R") < 0:
		return
	var hand := BoneAttachment3D.new()
	hand.name = "RightHand"
	hand.bone_name = "hand.R"
	sk.add_child(hand)


## The middle of the right palm as it is drawn, in global space, or `fallback` for a skeleton without one. The hand's pose
## asked of the skeleton itself is the one under its layers: a cast that raises the arm is not in it.
static func palm_of(sk: Skeleton3D, fallback: Vector3) -> Vector3:
	var hand := sk.get_node_or_null("RightHand") as BoneAttachment3D if sk else null
	if hand == null or not hand.is_inside_tree():
		return fallback
	return hand.global_position + hand.global_basis.y.normalized() * PALM * sk.global_basis.get_scale().y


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
	var at := func(bone: int) -> Vector3: return sk.get_bone_global_rest(bone).origin
	_arm = {"up": sk.find_bone("upper_arm.R"), "fore": sk.find_bone("forearm.R"), "hand": sk.find_bone("hand.R")}
	_arm["a"] = (at.call(_arm["up"]) as Vector3).distance_to(at.call(_arm["fore"]))
	_arm["b"] = (at.call(_arm["fore"]) as Vector3).distance_to(at.call(_arm["hand"]))


func playing() -> bool:
	return _time >= 0.0


## How far the body follows the cast now, 0 to 1.
func share() -> float:
	if not playing() or _anim == null:
		return 0.0
	var t := minf(_time, _anim.length)
	return smoothstep(0.0, FADE_IN, t) * (1.0 - smoothstep(_anim.length - FADE_OUT, _anim.length, t))


## Starts a cast. False while the last one has not let its bolt go yet. which: one of CASTS, -1 for any but the last.
func start(which: int = -1) -> bool:
	if _anim == null or (playing() and _time < RELEASE):
		return false
	_which = AnimStates.another(CASTS.size(), _which) if which < 0 else which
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
	var weight := share()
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
	var own := _own_way(t)
	_turn_torso(sk, own, weight)
	# The polearm arm does not follow the torso's twist.
	var chest := sk.get_bone_global_pose(sk.get_bone_parent(left)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(left, chest.inverse() * left_was)
	_move_hand(sk, own, weight)
	if _fire:
		_fire = false
		var hand := sk.get_bone_global_pose(sk.find_bone("hand.R"))
		var palm := hand.origin + hand.basis.y.normalized() * PALM
		released.emit.call_deferred(sk.global_transform * palm)


## How far this cast is from the animation at a moment: everything a CASTS entry can name.
func _own_way(t: float) -> Dictionary:
	var i := 0
	while i < KEYS.size() - 2 and t > KEYS[i + 1][0]:
		i += 1
	var a: Dictionary = CASTS[_which].get(KEYS[i][1], {})
	var b: Dictionary = CASTS[_which].get(KEYS[i + 1][1], {})
	var k := smoothstep(KEYS[i][0], KEYS[i + 1][0], t)
	var out := {}
	for what: String in ["hand", "elbow"]:
		out[what] = (a.get(what, Vector3.ZERO) as Vector3).lerp(b.get(what, Vector3.ZERO), k)
	for what: String in ["roll", "pitch", "twist", "lean"]:
		out[what] = deg_to_rad(lerpf(a.get(what, 0.0), b.get(what, 0.0), k))
	return out


## The torso's part of it, half in the spine and half in the chest; the head keeps looking where it looked.
func _turn_torso(sk: Skeleton3D, own: Dictionary, weight: float) -> void:
	if own["twist"] == 0.0 and own["lean"] == 0.0:
		return
	var neck := sk.find_bone("neck")
	var neck_was := sk.get_bone_global_pose(neck).basis.get_rotation_quaternion()
	var half := Quaternion(Vector3.UP, own["twist"] * 0.5 * weight) * Quaternion(Vector3.RIGHT, -own["lean"] * 0.5 * weight)
	for bone: int in [sk.find_bone("spine"), sk.find_bone("chest")]:
		_set_global(sk, bone, half * sk.get_bone_global_pose(bone).basis.get_rotation_quaternion())
	_set_global(sk, neck, neck_was)


## The right hand's part: the arm reaches for where this cast has it.
func _move_hand(sk: Skeleton3D, own: Dictionary, weight: float) -> void:
	if (CASTS[_which] as Dictionary).is_empty():
		return
	var up := sk.get_bone_global_pose(_arm["up"]).origin
	var elbow := sk.get_bone_global_pose(_arm["fore"]).origin
	var hand := sk.get_bone_global_pose(_arm["hand"])
	var hint := elbow - (up + hand.origin) * 0.5 + (own["elbow"] as Vector3)
	hand.origin += own["hand"]
	hand.basis = Basis(Vector3.FORWARD, own["roll"]) * Basis(Vector3.RIGHT, own["pitch"]) * hand.basis
	var bones: Array[int] = [_arm["up"], _arm["fore"], _arm["hand"]]
	var was := bones.map(func(bone: int) -> Quaternion: return sk.get_bone_pose_rotation(bone))
	PoseFade.reach(sk, _arm, hand, hint)
	for i in bones.size():
		var reached := sk.get_bone_pose_rotation(bones[i])
		sk.set_bone_pose_rotation(bones[i], (was[i] as Quaternion).slerp(reached, weight))


func _set_global(sk: Skeleton3D, bone: int, to: Quaternion) -> void:
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, parent.inverse() * to)


func _sample(sk: Skeleton3D, bone: int, t: float) -> Quaternion:
	if _tracks.has(bone):
		return _anim.rotation_track_interpolate(_tracks[bone], t)
	return sk.get_bone_rest(bone).basis.get_rotation_quaternion()  # a track that never left rest is dropped


func _turn(sk: Skeleton3D, bone: int, to: Quaternion, weight: float) -> void:
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(to, weight))
