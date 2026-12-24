class_name SwayLayer
extends SkeletonModifier3D
## A body that hangs in the air answers what moves it (CharacterDef.sway): it goes into a pose for the way it flies, is
## thrown the other way by what it gains or loses of that speed, leads a turn with the shoulders and is yanked by a blow.
## The poses are clips of the model, named "sway_" and one of POSES: a pose held, or a loop played round, so that a way
## of going keeps moving for as long as it lasts. They are blended over whatever plays, and every part of the body follows on a spring of its own, so that hips, chest, head, arms, legs and fingers
## do not move together. Time runs through advance(), driven by PlayerAnimator, in equal steps at any frame rate.

## The poses a model may bring: going somewhere, having just started or stopped, turning, a blow taken. "swung_ahead" is
## what she carried going on ahead of her as she stops or starts backwards.
const POSES: Array[String] = ["ahead", "back", "right", "left", "up", "down", "swung_ahead", "swung_back", "swung_right",
	"swung_left", "swung_up", "swung_down", "turn_right", "turn_left", "struck"]
## What a character may set and what it has otherwise: the speed (m/s) at which she is all the way in the pose of going
## along the ground and up or down, the turn (radians a second) that is all of the turning pose, the share of all of it
## left to a body on the ground, and how much of it there is at all. "clips": pose -> a clip of another name.
const DEFAULTS := {"speed": 6.0, "climb": 5.0, "turn": 3.5, "ground": 0.45, "amount": 1.0, "clips": {}}
## POSES by what they answer, in the order they are laid on: going and turning, what was gained or lost, a blow.
const LAYERS := [[0, 1, 2, 3, 4, 5, 12, 13], [6, 7, 8, 9, 10, 11], [14]]
## Of each part of the body: the bones it is, how fast its spring swings (a second), and how fast it swings in a turn,
## where the shoulders go first. A blow throws the parts from the arms down: FlinchLayer does the rest.
const PARTS := [
	{"bones": ["hips", "spine"], "swing": 2.6, "turn": 1.5, "struck": false},
	{"bones": ["chest", "shoulder", "drape"], "swing": 2.2, "turn": 3.2, "struck": false},
	{"bones": ["neck", "head"], "swing": 1.8, "turn": 2.8, "struck": false},
	{"bones": ["upper_arm", "elbow"], "swing": 1.55, "turn": 2.0, "struck": true},
	{"bones": ["forearm", "wrist", "hand", "thumb", "fingers", "fingertips"], "swing": 1.2, "turn": 1.6, "struck": true},
	{"bones": ["thigh", "knee"], "swing": 1.9, "turn": 1.2, "struck": true},
	{"bones": ["shin", "ankle", "foot"], "swing": 1.4, "turn": 1.0, "struck": true},
]
## The left side is this much slower than the right.
const LEFT_SLOWER := 0.86
## How much of its swing a spring loses: going somewhere it settles, thrown it swings through and back once.
const GOING_DAMPING := 0.75
const SWUNG_DAMPING := 0.42
## Seconds in which what was gained or lost of the speed is forgotten: at rest, where a stop is felt out, and at the full
## speed, where a start is over. And a blow.
const FORGETS := Vector2(0.5, 0.28)
const BLOW_FORGOTTEN := 0.25
const SWUNG_MORE := 1.7
## How much of being thrown along the ground gives way to flying there: after a reversal she is under way again while her
## limbs are still thrown that way, and the two together would lay her flat on her back.
const UNDER_WAY := 0.55
const BLOW_MORE := 3.0
const BLOW_LATE := 0.8
const TURN_SHARE := 1.0
## A clip of a pose longer than this, seconds, is a loop to play; a shorter one is a pose held.
const HELD := 0.2
## Faster than this she was put somewhere else, m/s; and for so many seconds after it the speed she is told is not
## believed: it is still coming down from the jump.
const TELEPORT := 40.0
const BLIND := 0.35
const STEP := 1.0 / 120.0

## Set every frame: how fast she goes, +X to her right, +Y up, -Z ahead; which way she faces (radians); whether she
## stands on something; whether she moves of herself at all (not dead, not stunned, no clip that has all of her).
var speed := Vector3.ZERO
var facing := 0.0
var grounded := false
var free := true
var _set := DEFAULTS.duplicate()
var _tables: Array[Dictionary] = []  # of POSES: bone -> the turn the pose has it in, or empty
var _loops: Dictionary = {}  # index in POSES -> [Animation, bone -> its track]: the poses that move
var _rests: Dictionary = {}  # bone -> its turn at rest
var _time := 0.0  # of the loops
var _bones: Array[PackedInt32Array] = []  # of PARTS, a right and a left (or middle) one: the bones
var _springs: Array[Dictionary] = []  # of _bones: where the springs are and how fast
var _weights: Array[PackedFloat32Array] = []  # of _bones: how much of each of POSES
var _going := Vector3.ZERO  # the speed as felt, as shares of the full one: right, up, ahead
var _swung := Vector3.ZERO  # what was lately gained (+) or lost of it
var _turning := 0.0
var _blow := 0.0
var _faced := INF
var _blind := 0.0
var _gate := 1.0
var _floor := 0.0
var _left := 0.0  # time not stepped yet


## Whether a skeleton and its clips have anything for it to do.
static func fits(sk: Skeleton3D, clips: AnimationPlayer, data: Dictionary) -> bool:
	if sk.find_bone("hips") < 0:
		return false
	var named: Dictionary = data.get("clips", {})
	return POSES.any(func(pose: String) -> bool: return clips.has_animation(str(named.get(pose, "sway_" + pose))))


## data: CharacterDef.sway. clips: the model's player, which has the poses.
func setup(sk: Skeleton3D, clips: AnimationPlayer, data: Dictionary) -> void:
	_set = DEFAULTS.duplicate()
	_set.merge(data, true)
	var named: Dictionary = _set["clips"]
	_tables.clear()
	_loops.clear()
	for pose in POSES:
		var table := {}
		var clip := str(named.get(pose, "sway_" + pose))
		if clips.has_animation(clip):
			var anim := clips.get_animation(clip)
			var tracks := {}
			for i in anim.get_track_count():
				var bone := sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
				if bone >= 0 and anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
					table[bone] = anim.rotation_track_interpolate(i, 0.0)
					tracks[bone] = i
			if anim.length > HELD:
				_loops[_tables.size()] = [anim, tracks]
		_tables.append(table)
	_rests.clear()
	for i in sk.get_bone_count():
		_rests[i] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
	_bones.clear()
	_springs.clear()
	_weights.clear()
	for part: Dictionary in PARTS:
		var sides: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		for bone_name: String in part["bones"]:
			for i in sk.get_bone_count():
				var found := sk.get_bone_name(i)
				if found == bone_name or found.get_slice(".", 0) == bone_name:
					sides[1 if found.ends_with(".L") else 0].append(i)
		for side in 2:
			if sides[side].is_empty():
				continue
			var slower := LEFT_SLOWER if side == 1 else 1.0
			_bones.append(sides[side])
			_springs.append({"swing": float(part["swing"]) * slower, "turn": float(part["turn"]) * slower,
				"struck": part["struck"], "going": Vector3.ZERO, "going_speed": Vector3.ZERO, "swung": Vector3.ZERO,
				"swung_speed": Vector3.ZERO, "turning": 0.0, "turning_speed": 0.0, "blow": 0.0, "blow_speed": 0.0})
			var none := PackedFloat32Array()
			none.resize(POSES.size())
			_weights.append(none)
	# A pose that has no track for a bone has it at rest: the import drops those.
	for table in _tables:
		if table.is_empty():
			continue
		for part in _bones:
			for bone in part:
				if not table.has(bone):
					table[bone] = _rests[bone]


## A blow taken; strength 1 as the pose has it.
func strike(strength: float = 1.0) -> void:
	_blow = maxf(_blow, strength)


func advance(delta: float) -> void:
	if delta <= 0.0 or _springs.is_empty():
		return
	if speed.length() > TELEPORT:
		_faced = INF
		_blind = BLIND
		return
	_blind = maxf(_blind - delta, 0.0)
	_left = minf(_left + delta, 0.1)
	var turned := wrapf(facing - _faced, -PI, PI) / delta if _faced != INF else 0.0
	_faced = facing
	while _left >= STEP:
		_left -= STEP
		_step(turned)
	for i in _springs.size():
		_weigh(_springs[i], _weights[i])
	_time += delta
	for pose: int in _loops:
		_play(pose)


## A pose that moves, as it is by now; nothing to do while no part of the body has any of it.
func _play(pose: int) -> void:
	if not _weights.any(func(weights: PackedFloat32Array) -> bool: return weights[pose] > 0.002):
		return
	var anim: Animation = _loops[pose][0]
	var tracks: Dictionary = _loops[pose][1]
	var at := fposmod(_time, anim.length)
	for bone: int in tracks:
		_tables[pose][bone] = anim.rotation_track_interpolate(tracks[bone], at)


func _step(turned: float) -> void:
	var full := Vector3(float(_set["speed"]), float(_set["climb"]), float(_set["speed"]))
	var felt := Vector3(speed.x, speed.y, -speed.z) / full if _blind == 0.0 else Vector3.ZERO
	var before := _going
	_going = _going.lerp(felt.limit_length(1.6), 1.0 - exp(-STEP / 0.08))
	_swung = ((_swung + _going - before) * exp(-STEP / lerpf(FORGETS.x, FORGETS.y, minf(_going.length(), 1.0)))).limit_length(1.4)
	_turning = lerpf(_turning, clampf(turned / float(_set["turn"]), -1.0, 1.0), 1.0 - exp(-STEP / 0.09))
	_blow *= exp(-STEP / BLOW_FORGOTTEN)
	_gate = lerpf(_gate, 1.0 if free else 0.0, 1.0 - exp(-STEP / 0.08))
	_floor = lerpf(_floor, 1.0 if grounded else 0.0, 1.0 - exp(-STEP / 0.15))
	for spring: Dictionary in _springs:
		var rate := float(spring["swing"]) * TAU
		var push: Vector3 = (_going - spring["going"]) * rate * rate - spring["going_speed"] * 2.0 * GOING_DAMPING * rate
		spring["going_speed"] += push * STEP
		spring["going"] += spring["going_speed"] * STEP
		push = (_swung - spring["swung"]) * rate * rate - spring["swung_speed"] * 2.0 * SWUNG_DAMPING * rate
		spring["swung_speed"] += push * STEP
		spring["swung"] += spring["swung_speed"] * STEP
		var blow := _blow if spring["struck"] else 0.0
		var slow := rate * BLOW_LATE  # the limbs come after the torso, which flinches at once
		spring["blow_speed"] += ((blow - spring["blow"]) * slow * slow - spring["blow_speed"] * slow) * STEP
		spring["blow"] += spring["blow_speed"] * STEP
		rate = float(spring["turn"]) * TAU
		spring["turning_speed"] += ((_turning - spring["turning"]) * rate * rate
				- spring["turning_speed"] * 2.0 * GOING_DAMPING * rate) * STEP
		spring["turning"] += spring["turning_speed"] * STEP


## How much of each pose a part of the body has now.
func _weigh(spring: Dictionary, into: PackedFloat32Array) -> void:
	var much := _gate * float(_set["amount"]) * lerpf(1.0, float(_set["ground"]), _floor)
	var going: Vector3 = spring["going"] * much
	# The pose of a thrown body shows what it has not yet followed: against what was gained, with what was lost.
	var swung: Vector3 = spring["swung"] * -SWUNG_MORE * much
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		swung[axis] = clampf(swung[axis], -1.0, 1.0) * (1.0 - UNDER_WAY * clampf(-going[axis] * signf(swung[axis]), 0.0, 1.0))
	var turning := float(spring["turning"]) * TURN_SHARE * much
	into[0] = maxf(going.z, 0.0)
	into[1] = maxf(-going.z, 0.0)
	into[2] = maxf(going.x, 0.0)
	into[3] = maxf(-going.x, 0.0)
	into[4] = maxf(going.y, 0.0)
	into[5] = maxf(-going.y, 0.0)
	into[6] = maxf(swung.z, 0.0)
	into[7] = maxf(-swung.z, 0.0)
	into[8] = maxf(swung.x, 0.0)
	into[9] = maxf(-swung.x, 0.0)
	into[10] = maxf(swung.y, 0.0)
	into[11] = maxf(-swung.y, 0.0)
	into[12] = maxf(-turning, 0.0)
	into[13] = maxf(turning, 0.0)
	into[14] = clampf(float(spring["blow"]) * BLOW_MORE * much, 0.0, 1.0)


## Each of LAYERS lies over the ones before it, so that a thrown limb is all the way thrown however fast she still is.
## Every turn is taken on the rest's side and blended in a straight line: an arm on its way from a pose ahead of her to one
## behind passes by her side as it hangs, where the shortest way would now and then flip over her head in one frame.
func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for part in _bones.size():
		var weights := _weights[part]
		for layer: Array in LAYERS:
			var used: PackedInt32Array = []
			var total := 0.0
			for pose in layer:
				if weights[pose] > 0.002 and not _tables[pose].is_empty():
					used.append(pose)
					total += weights[pose]
			if used.is_empty():
				continue
			var much := minf(total, 1.0)
			for bone in _bones[part]:
				var rest: Quaternion = _rests[bone]
				var now := sk.get_bone_pose_rotation(bone)
				var sum := now * ((1.0 - much) if now.dot(rest) >= 0.0 else (much - 1.0))
				for pose in used:
					var to: Quaternion = _tables[pose][bone]
					var share := weights[pose] * much / total
					sum += to * (share if to.dot(rest) >= 0.0 else -share)
				sk.set_bone_pose_rotation(bone, sum.normalized())
