class_name SwingLayer
extends SkeletonModifier3D
## Lays one of the hero's polearm swings (swing_a, swing_b, swing_c) over whatever the legs are doing: standing,
## walking, jumping, falling. The torso, head, both arms and the polearm follow the swing; the hips and
## legs keep the movement's own animation, unless the hero stands (planted): then they swing too, the weight
## going from foot to foot. The spine takes the swing's direction in the model, not
## relative to the hips, so the blade goes where the swing says however the legs turn the hips.
## Fades in on the first swing and goes straight on into the next one when it comes (each swing ends in
## the pose the other starts from, hands already changed over). If no next swing comes, the end of the
## swing is held for a moment, then the hero throws the polearm back to the carry (toss_a after swing_a,
## toss_b after swing_b) and the layer fades out. The third swing (swing_c) is the ghost hand's: it takes
## the polearm out of the hero's hands, strikes with it a little ahead of him and brings it back to the
## guard, so it needs no toss; the layer just fades out after it. Time runs through advance(), driven by
## PlayerAnimator.
## A blow that lands is held for a moment (hold(): the blade bites), and what the hold took is made up in the
## follow-through. The blade leaves a trail while it strikes (BladeTrail).

## The blade crosses the front: the blow lands now.
signal struck

const FADE_IN := 0.1
const LINGER := 0.08  # the end pose is held this long waiting for the next swing
const FADE_OUT := 0.2  # after the toss, or after the ghost hand's blow
## The swings in combo order: how long each clip is and when its blade crosses the front, seconds
## (tools/blender/hero_anim.py: SWING_TIME, SWING_HIT, SWING_C_TIME, SWING_C_HIT).
const LENGTHS := [0.6333, 0.6333, 0.7]
const HITS := [0.25, 0.25, 0.3167]
## The blade leaves its trail this long before and after the hit.
const TRAIL := Vector2(0.075, 0.09)
## During a hold time all but stops; afterwards the swing runs this much faster until it has caught up.
const HOLD_SPEED := 0.04
const CATCH_UP := 1.45
const PLANT := 0.12  # how fast the legs join in when the hero stops, and let go when he walks off
## Along the shaft from the polearm bone (the left hand's grip in the guard) to the blade's base and point.
const BLADE := Vector2(0.72, 1.56)
## While the polearm is in the ghost hand (swing_c, seconds of the clip) the hand shows: it is made
## (fades in), holds the polearm, and is taken back into the right hand (fades out).
const GHOST_IN := Vector2(0.0, 0.1)
const GHOST_OUT := Vector2(0.58, 0.66)
const CANCEL := 0.1  # a dash or slide takes the body: how fast the swing lets go
## A swing that begins while the body is somewhere else (a toss under way, a fade) gets there this fast.
const BLEND := 0.09
## How far to the left the polearm swings out of the way, metres, while it moves between the way it is
## carried and the way it is swung (it would cut through the body on a straight path).
const ARC := 0.3
const BONES := ["neck", "head", "chest", "shoulder.L", "upper_arm.L", "forearm.L", "hand.L",
	"shoulder.R", "upper_arm.R", "forearm.R", "hand.R"]
const LEGS := ["hips", "thigh.L", "shin.L", "foot.L", "toe.L", "thigh.R", "shin.R", "foot.R", "toe.R"]
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

var _anims: Dictionary = {}  # swing name -> {"anim": Animation, "rot": {bone: track}, "pole_pos": track}
var _bones: PackedInt32Array = []  # the bones that take the swing's own (local) rotation
var _polearm := -1
var _spine := -1
var _name := ""
var _time := 0.0
var _speed := 1.0
var _in := 0.0
var _ended := 0.0  # seconds since the clip reached its end
var _cancel := 0.0
var _blend := 1.0  # 0..1: from the pose the layer left last frame to the clip's
var _last_rot: Array[Quaternion] = []
var _last_spine := Quaternion()
var _last_pole := Transform3D()
var _have_last := false
var _ghost_hand: Array[ShaderMaterial] = []
var _ghost_shown := -1.0
var _step := 0  # which of the swings, 0 to 2
var _hold := 0.0  # seconds the blow still bites
var _owed := 0.0  # seconds of the swing the hold took, not made up yet
var _landed := false  # this swing's blade has crossed the front
var _legs: PackedInt32Array = []  # LEGS; the first is the hips
var _planted := 0.0
var _plant_goal := 0.0
var _last_legs: Array[Quaternion] = []
var _last_hips := Vector3.ZERO
var _trail: BladeTrail
var _clock := 0.0  # the swings' own time: it stands still with the blade


## Seconds from the start of combo blow `step` to the moment it lands, when the attack comes every `period`
## seconds at attack speed 1. The server deals the damage then (mods/core/main.gd).
static func hit_delay(step: int, period: float, attack_speed: float) -> float:
	return HITS[step] / _pace(step, period, attack_speed)


## How fast a swing plays. One longer than the attack's period is made faster to fit. The ghost hand's blow
## is the finisher and keeps its own pace: squeezed it would lose the wind-up, the sharp strike and the hold
## at the hit, which is where its weight is.
static func _pace(step: int, period: float, attack_speed: float) -> float:
	return attack_speed * (maxf(1.0, LENGTHS[step] / period) if step < 2 and period > 0.0 else 1.0)


## anims: swing name -> Animation.
func setup(sk: Skeleton3D, anims: Dictionary) -> void:
	for swing: String in anims:
		var anim: Animation = anims[swing]
		var entry := {"anim": anim, "rot": {}, "pole_pos": -1, "hips_pos": -1}
		for i in anim.get_track_count():
			var bone := sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
			if bone < 0:
				continue
			if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				entry["rot"][bone] = i
			elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == sk.find_bone("polearm"):
				entry["pole_pos"] = i
			elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == sk.find_bone("hips"):
				entry["hips_pos"] = i
		_anims[swing] = entry
	var names := BONES.duplicate()
	for side in ["L", "R"]:
		for finger: String in FINGERS:
			for joint in range(1, 4):
				names.append("%s.%02d.%s" % [finger, joint, side])
	for bone_name: String in names:
		var bone := sk.find_bone(bone_name)
		if bone >= 0:
			_bones.append(bone)
	for bone_name: String in LEGS:
		_legs.append(sk.find_bone(bone_name))
	_trail = BladeTrail.new()
	sk.add_child(_trail)
	_polearm = sk.find_bone("polearm")
	_spine = sk.find_bone("spine")
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var hand := mi.get_surface_override_material(i) as ShaderMaterial
			if hand and hand.resource_name == "ghost_hand":
				_ghost_hand.append(hand)


func active() -> bool:
	return _name != ""


## A swing is being made (or its end held): both arms are on the polearm.
func swinging() -> bool:
	return _name.begins_with("swing")


## The combo is over and the polearm is being thrown back to the carry.
func tossing() -> bool:
	return _name.begins_with("toss")


## Starts combo blow `step` (0 to 2), made every `period` seconds at attack speed 1. During a swing or while
## the end of the last one is still held, the body is already in the swing and goes straight on into this one;
## from a toss or a fade it gets there quickly.
func start(step: int, period: float, attack_speed: float) -> void:
	var swing: String = PlayerAnimator.SWINGS[step]
	if not _anims.has(swing):
		return
	if _name == "":
		_in = 0.0
		_blend = 1.0
	else:
		_blend = 0.0 if _have_last else 1.0
	_name = swing
	_step = step
	_time = 0.0
	_speed = _pace(step, period, attack_speed)
	_ended = 0.0
	_cancel = 0.0
	_hold = 0.0
	_owed = 0.0
	_landed = false


## The blow bites: the swing all but stops for this long.
func hold(seconds: float) -> void:
	if swinging():
		_hold = maxf(_hold, seconds)


## Whether the hero stands on both feet, so the legs swing along.
func plant(on: bool) -> void:
	_plant_goal = 1.0 if on else 0.0


## Lets the body go quickly (a dash or slide needs it).
func cancel() -> void:
	if _name != "" and _cancel == 0.0:
		_cancel = 0.001


func stop() -> void:
	_name = ""
	_cancel = 0.0
	_have_last = false
	_hold = 0.0
	_show_ghost_hand(0.0)


func advance(delta: float) -> void:
	if _trail:
		_trail.fade(delta)
	if _name == "":
		_planted = _plant_goal
		return
	_planted = move_toward(_planted, _plant_goal, delta / PLANT)
	if _hold > 0.0:
		_hold -= delta
		_owed += delta * (1.0 - HOLD_SPEED)
		delta *= HOLD_SPEED
	elif _owed > 0.0:
		_owed -= delta * (CATCH_UP - 1.0)
		delta *= CATCH_UP
	_clock += delta
	_in = minf(_in + delta / FADE_IN, 1.0)
	_blend = minf(_blend + delta / BLEND, 1.0)
	var length: float = _anims[_name]["anim"].length
	if _time < length:
		_time += delta * _speed
		if swinging() and not _landed and _time >= HITS[_step]:
			_landed = true
			if _cancel == 0.0:
				struck.emit()
	else:
		_ended += delta
		if tossing() or _name == "swing_c":
			if _ended >= FADE_OUT:
				stop()
				return
		elif _ended >= LINGER:
			_name = "toss_" + _name.trim_prefix("swing_")
			_time = 0.0
			_speed = 1.0
			_ended = 0.0
	if _cancel > 0.0:
		_cancel += delta / CANCEL
		if _cancel >= 1.0:
			stop()


func _weight() -> float:
	var out := smoothstep(0.0, FADE_OUT, _ended) if tossing() or _name == "swing_c" else 0.0
	return smoothstep(0.0, 1.0, _in) * (1.0 - out) * (1.0 - smoothstep(0.0, 1.0, _cancel))


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _name == "":
		return
	var entry: Dictionary = _anims[_name]
	var anim: Animation = entry["anim"]
	var t := minf(_time, anim.length)
	var weight := _weight()
	if _name == "swing_c":
		_show_ghost_hand(smoothstep(GHOST_IN.x, GHOST_IN.y, t) * (1.0 - smoothstep(GHOST_OUT.x, GHOST_OUT.y, t))
				* (1.0 - smoothstep(0.0, 1.0, _cancel)))
	else:
		_show_ghost_hand(0.0)
	var carried := sk.get_bone_global_pose(_polearm)  # as the movement has it, before the swing changes it
	var stood := _swing_legs(sk, entry, t, weight)
	var before_rot: Array[Quaternion] = []
	for bone in _bones:
		before_rot.append(sk.get_bone_pose_rotation(bone))
	var spine_before := sk.get_bone_pose_rotation(_spine)
	var pole_before := sk.get_bone_pose(_polearm)
	# First the swing at full weight, to see where the polearm is in it.
	var hips := sk.get_bone_parent(_spine)
	var hips_turn := sk.get_bone_global_pose(hips).basis.get_rotation_quaternion()
	var spine_turn := hips_turn.inverse() * _sample(entry, sk, hips, t) * _sample(entry, sk, _spine, t)
	_apply(sk, entry, spine_turn, t, 1.0, before_rot)
	sk.set_bone_pose(_polearm, _pole_pose(entry, sk, t))
	var swung := sk.get_bone_global_pose(_polearm)
	# Then the same by the weight, and the polearm carried across by an arc of its own.
	sk.set_bone_pose_rotation(_spine, spine_before)
	sk.set_bone_pose(_polearm, pole_before)
	_apply(sk, entry, spine_turn, t, weight, before_rot)
	var pole := carried.interpolate_with(swung, weight)
	var arc := ARC * smoothstep(0.4, 1.3, carried.basis.y.angle_to(swung.basis.y))  # none if it hardly turns
	pole.origin.x -= arc * sin(PI * weight)
	if _blend < 1.0 and _have_last:  # on from the pose last frame left, not from the clip's start
		var k := smoothstep(0.0, 1.0, _blend)
		for i in _bones.size():
			sk.set_bone_pose_rotation(_bones[i], _last_rot[i].slerp(sk.get_bone_pose_rotation(_bones[i]), k))
		sk.set_bone_pose_rotation(_spine, _last_spine.slerp(sk.get_bone_pose_rotation(_spine), k))
		pole = _last_pole.interpolate_with(pole, k)
		if stood:
			for i in _legs.size():
				sk.set_bone_pose_rotation(_legs[i], _last_legs[i].slerp(sk.get_bone_pose_rotation(_legs[i]), k))
			sk.set_bone_pose_position(_legs[0], _last_hips.lerp(sk.get_bone_pose_position(_legs[0]), k))
	sk.set_bone_global_pose(_polearm, pole)
	_draw_trail(sk, pole, t)
	_last_rot.resize(_bones.size())
	for i in _bones.size():
		_last_rot[i] = sk.get_bone_pose_rotation(_bones[i])
	_last_legs.resize(_legs.size())
	for i in _legs.size():
		_last_legs[i] = sk.get_bone_pose_rotation(_legs[i])
	_last_hips = sk.get_bone_pose_position(_legs[0])
	_last_spine = sk.get_bone_pose_rotation(_spine)
	_last_pole = pole
	_have_last = true


## Standing, the hips and legs take the swing's own pose. False if they keep the movement's.
func _swing_legs(sk: Skeleton3D, entry: Dictionary, t: float, weight: float) -> bool:
	var w := weight * smoothstep(0.0, 1.0, _planted)
	if w <= 0.0:
		return false
	for bone in _legs:
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(_sample(entry, sk, bone, t), w))
	if entry["hips_pos"] >= 0:
		var at := (entry["anim"] as Animation).position_track_interpolate(entry["hips_pos"], t)
		sk.set_bone_pose_position(_legs[0], sk.get_bone_pose_position(_legs[0]).lerp(at, w))
	return true


func _draw_trail(sk: Skeleton3D, pole: Transform3D, t: float) -> void:
	if not swinging() or _cancel > 0.0 or t < HITS[_step] - TRAIL.x or t > HITS[_step] + TRAIL.y:
		_trail.cut()
		return
	var shaft := pole.basis.y.normalized()
	_trail.push(sk.global_transform * (pole.origin + shaft * BLADE.x),
			sk.global_transform * (pole.origin + shaft * BLADE.y), _clock)


func _show_ghost_hand(shown: float) -> void:
	if is_equal_approx(shown, _ghost_shown):
		return
	_ghost_shown = shown
	for hand in _ghost_hand:
		hand.set_shader_parameter("fade", shown)


func _apply(sk: Skeleton3D, entry: Dictionary, spine_turn: Quaternion, t: float, weight: float,
		from: Array[Quaternion]) -> void:
	sk.set_bone_pose_rotation(_spine, sk.get_bone_pose_rotation(_spine).slerp(spine_turn, weight))
	for i in _bones.size():
		var bone := _bones[i]
		sk.set_bone_pose_rotation(bone, from[i].slerp(_sample(entry, sk, bone, t), weight))


func _sample(entry: Dictionary, sk: Skeleton3D, bone: int, t: float) -> Quaternion:
	var tracks: Dictionary = entry["rot"]
	if tracks.has(bone):
		return (entry["anim"] as Animation).rotation_track_interpolate(tracks[bone], t)
	return sk.get_bone_rest(bone).basis.get_rotation_quaternion()  # a track that never left rest is dropped


func _pole_pose(entry: Dictionary, sk: Skeleton3D, t: float) -> Transform3D:
	var anim: Animation = entry["anim"]
	var rest := sk.get_bone_rest(_polearm)
	var rot := _sample(entry, sk, _polearm, t)
	var pos := rest.origin
	if entry["pole_pos"] >= 0:
		pos = anim.position_track_interpolate(entry["pole_pos"], t)
	return Transform3D(Basis(rot), pos)
