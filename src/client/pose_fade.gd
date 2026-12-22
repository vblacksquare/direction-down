class_name PoseFade
extends SkeletonModifier3D
## Cross-fades the hero from the pose shown last to whatever the animation shows from now on, for every
## change of clip. The animation player switches at once (blend 0) and this does the fading.
##
## Most bones are blended by their own turns. The polearm and the arms are not: the polearm hangs off the
## left hand, whose turn and the polearm's own do not add up to a straight path, so blending the bones
## would swing the blade through the body and the hands off the shaft. Instead the polearm is carried from
## where it was to where it is going in the torso's space, and the hands go with it: a hand that holds the
## shaft before or after the change stays on the shaft while it moves, a hand that lets go or takes hold
## does it part of the way through. The arms are then reached for those hands (two-bone IK, the elbows
## pointing as they did before and as they will).

## The most the polearm swings out to the left on its way, metres (a change that turns the blade over).
const ARC := 0.12
## A hand this close to the shaft's axis (the wrist, metres) is holding it.
const HOLDING := 0.16
## The polearm's ends along its own bone (butt and blade tip), metres.
const POLE_FROM := -0.91
const POLE_TO := 1.54
## The first and last part of a fade the arms blend with the animation's own, so the solved arm and the
## animated arm (which differ by a hair) do not pop where they meet.
const EDGE := 0.15
## 0 moves the arms and the polearm at an even pace, 1 eases them in and out fully.
const LIMB_EASE := 0.6
const SIDES := ["L", "R"]
## The way an arm's elbow bends at rest: backward (the model faces -Z).
const REST_POLE := Vector3(0.0, 0.0, 1.0)

var _bones_ready := false
var _chest := -1
var _pole := -1
var _special := PackedByteArray()  # per bone: 1 for the arms' bones and the polearm
var _arm: Dictionary = {}  # side -> {"shoulder", "up", "fore", "hand": bone index, "a", "b": lengths}
var _from: Array[Transform3D] = []
var _last: Array[Transform3D] = []
var _last_global: Dictionary = {}  # key bone -> global pose, last frame
var _src: Dictionary = {}  # key bone -> pose relative to the chest, where the fade started
var _src_held := {"L": false, "R": false}
var _length := 0.0
var _time := 0.0
var _arc := ARC
var _body := 0.0
var _limb_time := 0.0


## Fades from the pose shown last to whatever the animation shows from now on, in length seconds.
## The body (everything but the arms and the polearm) takes body seconds, if that is shorter.
func start(length: float, arc: float = ARC, body: float = -1.0) -> void:
	if _last.is_empty() or length <= 0.0:
		return
	_from = _last.duplicate()
	_body = length if body < 0.0 else body
	_limb_time = length
	_length = maxf(length, _body)
	_time = 0.0
	_arc = arc
	var chest_inv: Transform3D = (_last_global[_chest] as Transform3D).affine_inverse()
	_src.clear()
	for bone: int in _last_global:
		_src[bone] = chest_inv * (_last_global[bone] as Transform3D)
	for side: String in SIDES:
		_src_held[side] = _holds(_last_global[_pole], _last_global[_arm[side]["hand"]])


func active() -> bool:
	return _time < _length


## Has it seen a pose yet (so start() has something to fade from)?
func ready() -> bool:
	return not _last.is_empty()


## Where the polearm was drawn last, in the skeleton's space. Only when ready().
func pole_pose() -> Transform3D:
	return _last_global[_pole]


func _prepare(sk: Skeleton3D) -> bool:
	_chest = sk.find_bone("chest")
	_pole = sk.find_bone("polearm")
	if _chest < 0 or _pole < 0:
		return false
	_special.resize(sk.get_bone_count())
	_special.fill(0)
	_special[_pole] = 1
	for side: String in SIDES:
		var shoulder := sk.find_bone("shoulder." + side)
		var up := sk.find_bone("upper_arm." + side)
		var fore := sk.find_bone("forearm." + side)
		var hand := sk.find_bone("hand." + side)
		if shoulder < 0 or up < 0 or fore < 0 or hand < 0:
			return false
		for b in [up, fore, hand]:
			_special[b] = 1
		var up_o := sk.get_bone_global_rest(up).origin
		var fore_o := sk.get_bone_global_rest(fore).origin
		var hand_o := sk.get_bone_global_rest(hand).origin
		_arm[side] = {"shoulder": shoulder, "up": up, "fore": fore, "hand": hand,
			"a": (fore_o - up_o).length(), "b": (hand_o - fore_o).length()}
	_bones_ready = true
	return true


## Does the hand (global poses) hold the polearm's shaft?
func _holds(pole: Transform3D, hand: Transform3D) -> bool:
	var axis := pole.basis.y.normalized()
	var along := clampf((hand.origin - pole.origin).dot(axis), POLE_FROM, POLE_TO)
	return (hand.origin - (pole.origin + axis * along)).length() < HOLDING


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or (not _bones_ready and not _prepare(sk)):
		return
	if _time < _length:
		_time += delta
		_fade(sk, clampf(_time / _length, 0.0, 1.0), smoothstep(0.0, 1.0, clampf(_time / _body, 0.0, 1.0)))
	_record(sk)


func _record(sk: Skeleton3D) -> void:
	_last.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		_last[i] = sk.get_bone_pose(i)
	_last_global.clear()
	_last_global[_chest] = sk.get_bone_global_pose(_chest)
	_last_global[_pole] = sk.get_bone_global_pose(_pole)
	for side: String in SIDES:
		var arm: Dictionary = _arm[side]
		for key in ["up", "fore", "hand"]:
			_last_global[arm[key]] = sk.get_bone_global_pose(arm[key])


func _fade(sk: Skeleton3D, linear_all: float, w_body: float) -> void:
	var linear := clampf(linear_all * _length / maxf(_limb_time, 0.001), 0.0, 1.0)
	var w := lerpf(linear, smoothstep(0.0, 1.0, linear), LIMB_EASE)  # the blade is long: no whip in the middle
	# The animation's own arms and polearm, before anything is changed.
	var chest_to: Transform3D = sk.get_bone_global_pose(_chest)
	var to_inv := chest_to.affine_inverse()
	var dst := {}
	var dst_global := {}
	var animated := {}
	for bone in [_pole] + _arm_bones():
		dst_global[bone] = sk.get_bone_global_pose(bone)
		dst[bone] = to_inv * (dst_global[bone] as Transform3D)
		animated[bone] = sk.get_bone_pose(bone)
	var pole_dst_held := {}
	for side: String in SIDES:
		pole_dst_held[side] = _holds(dst_global[_pole], dst_global[_arm[side]["hand"]])
	var hints_to := {}
	for side: String in SIDES:
		hints_to[side] = _hint(dst_global[_arm[side]["up"]], dst_global[_arm[side]["fore"]], dst_global[_arm[side]["hand"]], to_inv)
	# Everything else, bone by bone.
	for i in sk.get_bone_count():
		if _special[i] == 0:
			sk.set_bone_pose(i, _from[i].interpolate_with(sk.get_bone_pose(i), w_body))
	var chest := sk.get_bone_global_pose(_chest)
	# The polearm, carried in the chest's space.
	var pole_from: Transform3D = chest * (_src[_pole] as Transform3D)
	var pole_to: Transform3D = chest * (dst[_pole] as Transform3D)
	var pole := pole_from.interpolate_with(pole_to, w)
	pole.origin.x += signf(pole_from.origin.x + pole_to.origin.x) * _arc * sin(PI * w)
	# The hands with it.
	var edge := smoothstep(0.0, EDGE, linear) * (1.0 - smoothstep(1.0 - EDGE, 1.0, linear))
	for side: String in SIDES:
		var arm: Dictionary = _arm[side]
		var hand_b: int = arm["hand"]
		var held_from: bool = _src_held[side]
		var held_to: bool = pole_dst_held[side]
		var from_hand: Transform3D
		var to_hand: Transform3D
		var pole_from_inv: Transform3D = (_src[_pole] as Transform3D).affine_inverse()
		var pole_to_inv: Transform3D = (dst[_pole] as Transform3D).affine_inverse()
		if held_from:
			from_hand = pole * (pole_from_inv * (_src[hand_b] as Transform3D))
		else:
			from_hand = chest * (_src[hand_b] as Transform3D)
		if held_to:
			to_hand = pole * (pole_to_inv * (dst[hand_b] as Transform3D))
		else:
			to_hand = chest * (dst[hand_b] as Transform3D)
		var s := w
		if held_from and not held_to:
			s = smoothstep(0.0, 0.6, w)  # lets go early
		elif held_to and not held_from:
			s = smoothstep(0.4, 1.0, w)  # takes hold late
		var hand := from_hand.interpolate_with(to_hand, s)
		var hint_from := _hint_of(_src, arm)
		var hint: Vector3 = (chest.basis * hint_from).lerp(chest.basis * (hints_to[side] as Vector3), w)
		reach(sk, arm, hand, hint)
		# At the very start and end the animation's own bones take over, so a hair of difference is hidden.
		for key in ["up", "fore", "hand"]:
			var b: int = arm[key]
			var from_local: Transform3D = _from[b]
			var own: Transform3D = animated[b]
			var pose: Transform3D = sk.get_bone_pose(b)
			var begin := own if linear >= 0.5 else from_local
			pose.basis = begin.basis.slerp(pose.basis, edge)
			sk.set_bone_pose(b, pose)
	sk.set_bone_global_pose(_pole, pole)


func _arm_bones() -> Array:
	var out := []
	for side: String in SIDES:
		var arm: Dictionary = _arm[side]
		out.append_array([arm["up"], arm["fore"], arm["hand"]])
	return out


## The way the elbow points, in the chest's frame: its offset from the line between shoulder and wrist.
func _hint(up: Transform3D, fore: Transform3D, hand: Transform3D, chest_inv: Transform3D) -> Vector3:
	var line := hand.origin - up.origin
	var mid := up.origin + line * 0.5
	var off := fore.origin - mid
	off -= line.normalized() * off.dot(line.normalized())
	return chest_inv.basis * off.normalized() if off.length() > 1e-5 else chest_inv.basis * Vector3(0, 0, 1)


func _hint_of(src: Dictionary, arm: Dictionary) -> Vector3:
	var up: Transform3D = src[arm["up"]]
	var fore: Transform3D = src[arm["fore"]]
	var hand: Transform3D = src[arm["hand"]]
	return _hint(up, fore, hand, Transform3D.IDENTITY)


## The arm reaching a hand (global pose) with its elbow toward hint: two-bone IK, the forearm taking half
## of the hand's twist so the wrist does not wring (the same as hero_anim.Poser).
static func reach(sk: Skeleton3D, arm: Dictionary, hand: Transform3D, hint: Vector3) -> void:
	var up_b: int = arm["up"]
	var fore_b: int = arm["fore"]
	var hand_b: int = arm["hand"]
	var a: float = arm["a"]
	var b: float = arm["b"]
	var s := sk.get_bone_global_pose(up_b).origin
	var n := hand.origin - s
	var dist := maxf(absf(a - b) + 0.01, minf(a + b - 0.002, n.length()))
	n = n.normalized()
	var p := hint - n * hint.dot(n)
	if p.length() < 1e-4:
		p = Vector3(0.0, 0.0, 1.0) - n * n.z
	p = p.normalized()
	var x := (a * a - b * b + dist * dist) / (2.0 * dist)
	var y := sqrt(maxf(0.0, a * a - x * x))
	var elbow := s + n * x + p * y
	var wrist := s + n * dist
	var hinge := p.cross(n).normalized()
	var rot_up := limb(sk, up_b, fore_b, elbow - s, hinge)
	var rot_fore := limb(sk, fore_b, hand_b, wrist - elbow, hinge)
	var hand_rot := hand.basis.orthonormalized()
	var neutral := rot_fore * sk.get_bone_global_rest(fore_b).basis.inverse() * sk.get_bone_global_rest(hand_b).basis
	var diff := (hand_rot * neutral.inverse()).get_rotation_quaternion()
	var axis := (wrist - elbow).normalized()
	var twist := 2.0 * atan2(Vector3(diff.x, diff.y, diff.z).dot(axis), diff.w)
	twist = atan2(sin(twist), cos(twist))
	rot_fore = Basis(axis, twist * 0.5) * rot_fore
	sk.set_bone_global_pose(up_b, Transform3D(rot_up, s))
	sk.set_bone_global_pose(fore_b, Transform3D(rot_fore, elbow))
	sk.set_bone_global_pose(hand_b, Transform3D(hand_rot, wrist))


## The world turn of a limb bone that points along direction and bends about hinge.
static func limb(sk: Skeleton3D, bone: int, child: int, direction: Vector3, hinge: Vector3) -> Basis:
	var rest_dir := sk.get_bone_global_rest(child).origin - sk.get_bone_global_rest(bone).origin
	var rest_hinge := REST_POLE.cross(rest_dir).normalized()
	var turn := _basis_of(hinge, direction) * _basis_of(rest_hinge, rest_dir).transposed()
	return turn * sk.get_bone_global_rest(bone).basis


## A rotation whose second axis is y and whose first is as close to x as that allows.
static func _basis_of(x: Vector3, y: Vector3) -> Basis:
	var yn := y.normalized()
	var xn := (x - yn * x.dot(yn)).normalized()
	return Basis(xn, yn, xn.cross(yn))
