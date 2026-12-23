class_name FlightLean
extends SkeletonModifier3D
## A body that hangs in the air leans into the way it goes: the torso first, the legs after it like a pendulum, both on
## springs, so it swings through when it stops or turns back. It banks in a turn, dives and climbs with its chest. The neck
## and the head stay level and follow the look. The clips (hover, fly...) say how it holds its limbs, this how it is carried.
## The numbers are CharacterDef.lean. Driven by PlayerAnimator.

## CharacterDef.lean: degrees of lean at `speed` metres a second forward, backwards and sideways; how many more in a turn at
## full speed (bank) and in a dive, as many fewer in a climb (climb); how much of all that is left on the ground; how far
## the head follows the look up and down.
const DEFAULTS := {"forward": 35.0, "back": 15.0, "side": 20.0, "bank": 14.0, "climb": 10.0, "speed": 6.0, "ground": 0.5,
	"look": 0.5}
## The springs: how fast they swing (radians a second) and how much of a swing is damped, 1: all of it.
const BODY := Vector2(8.5, 0.72)
const LEGS := Vector2(5.5, 0.5)
## The chest is ahead of the hips by this part of what they still have to lean.
const CHEST_LEADS := 0.35
## The neck and the head take back this part of the lean.
const LEVEL := {"neck": 0.35, "head": 0.4}
## Turning this fast (radians a second) is banking all the way, and climbing this fast (metres a second) climbing so.
const FULL_TURN := 2.5
const FULL_CLIMB := 6.0
## How fast the bank follows the turn, 1/s: a hand on a mouse is not steady.
const TURN_FOLLOW := 7.0
## A longer step than this is a jump to another place, seconds of the springs are cut to it.
const LONGEST := 0.05

## Set every frame: metres a second in the model's own directions (+X right, -Z forward), its yaw, how far up it looks,
## radians, and whether it is on the ground.
var speed := Vector3.ZERO
var facing := 0.0
var look := 0.0
var grounded := false
var _spec: Dictionary = DEFAULTS
var _goal := Vector2.ZERO  # x: to the right, y: forward, radians
var _body := Vector2.ZERO
var _body_speed := Vector2.ZERO
var _legs := Vector2.ZERO
var _legs_speed := Vector2.ZERO
var _faced := INF
var _turning := 0.0  # radians a second to the right
var _on_ground := 0.0
var _looking := 0.0
var _bones: Dictionary = {}


static func fits(sk: Skeleton3D) -> bool:
	return sk.find_bone("hips") >= 0


func setup(sk: Skeleton3D, spec: Dictionary) -> void:
	_spec = DEFAULTS.merged(spec, true)
	for bone_name: String in ["hips", "chest", "neck", "head", "thigh.L", "thigh.R"]:
		if sk.find_bone(bone_name) >= 0:
			_bones[bone_name] = sk.find_bone(bone_name)


## How far the body leans now: x to the right, y forward, radians.
func leaning() -> Vector2:
	return _body


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_on_ground = move_toward(_on_ground, 1.0 if grounded else 0.0, delta * 4.0)
	var flat := Vector2(speed.x, -speed.z) / float(_spec.speed)
	flat = flat.limit_length(1.0)
	var most := Vector2(_spec.side, _spec.forward if flat.y > 0.0 else _spec.back)
	var turned := -wrapf(facing - _faced, -PI, PI) / delta if _faced != INF else 0.0
	_faced = facing
	_turning = lerpf(_turning, clampf(turned, -FULL_TURN, FULL_TURN), 1.0 - exp(-delta * TURN_FOLLOW))
	_goal = flat * Vector2(most.x, most.y)
	_goal.x += _turning / FULL_TURN * float(_spec.bank) * maxf(flat.y, 0.0)
	_goal.y -= clampf(speed.y / FULL_CLIMB, -1.0, 1.0) * float(_spec.climb) * flat.y
	_goal *= deg_to_rad(1.0) * lerpf(1.0, _spec.ground, _on_ground)
	_looking = lerpf(_looking, clampf(look, -1.0, 1.0) * float(_spec.look), 1.0 - exp(-delta * 12.0))
	var left := minf(delta, LONGEST)
	while left > 0.0:  # small steps: the springs must not depend on the frame rate
		var step := minf(left, 1.0 / 120.0)
		left -= step
		_body_speed += ((_goal - _body) * BODY.x * BODY.x - _body_speed * 2.0 * BODY.x * BODY.y) * step
		_body += _body_speed * step
		_legs_speed += ((_body - _legs) * LEGS.x * LEGS.x - _legs_speed * 2.0 * LEGS.x * LEGS.y) * step
		_legs += _legs_speed * step


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _bones.is_empty():
		return
	_tilt(sk, "hips", _body)
	_tilt(sk, "chest", (_goal - _body) * CHEST_LEADS)
	for bone_name: String in LEVEL:
		_tilt(sk, bone_name, -_body * float(LEVEL[bone_name]) + Vector2(0.0, -_looking * 0.5))
	for bone_name: String in ["thigh.L", "thigh.R"]:
		_tilt(sk, bone_name, _legs - _body)


## Turns a bone, with all it carries, so that what is above it goes `way` (x right, y forward, radians).
func _tilt(sk: Skeleton3D, bone_name: String, way: Vector2) -> void:
	if not _bones.has(bone_name) or way.length_squared() < 0.000001:
		return
	var bone: int = _bones[bone_name]
	var axis := Vector3(-way.y, 0.0, -way.x)
	var turned := Quaternion(axis.normalized(), axis.length()) * sk.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var parent := sk.get_bone_parent(bone)
	var carried := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bone, carried.inverse() * turned)
