class_name ThrowLayer
extends SkeletonModifier3D
## The hero and his polearms: throws one with the left hand, goes about with empty hands, and takes the next one out of
## the bundle at his waist (WeaponBundle). Everything is laid over what the legs are doing, so he runs, jumps and turns through all of it.
## Posed here, not in clips: each pose is where the upper arm and the forearm of either side point, in the chest's
## space, and how far the torso is turned. Time runs through advance(), driven by PlayerAnimator.
##
## While the hands are empty the polearm is shrunk to nothing inside the hips; the one in the air is ThrownView's.
## weapon_pose() is where it would be.

## The polearm leaves the hand.
signal released

## Seconds from the click to that moment in a throw at its own pace; the server launches it after
## WeaponDef.throw_time, and the throw is sped up or slowed down to match.
const RELEASE := 0.2
const THROW_TIME := 0.52
const THROW_IN := 0.13
const THROW_OUT := 0.2
## Held back (wind_up) the throw waits here, cocked; the longer it is held, the further the torso turns away and leans
## back, degrees, and the arm trembles by up to this much.
const COCKED := 0.13
const STRAIN_TWIST := 12.0
const STRAIN_LEAN := -6.0
const STRAIN_TREMBLE := 0.8
const STRAIN_OUT := 0.07  # gone by the time it lets go, seconds
## Taking the next one, at its own pace (draw() fits it to WeaponDef.draw_time): the hand has it at GRAB.
const DRAW_TIME := 0.62
const GRAB := 0.25
const DRAW_IN := 0.2
const DRAW_OUT := 0.16
## From the place in the bundle to the place in the hand, once it is taken.
const TAKE := 0.08
const CANCEL := 0.1  # a dash or slide takes the body
## How fast the arms come off the shaft and go back to it, seconds, and into the swing of another gait, 1/s.
const EMPTY_FADE := 0.16
const SETTLE := 12.0
## How far the empty left hand opens from the fist that held the shaft.
const OPEN := 0.55
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

## Poses: "L", "R": [upper arm, forearm] directions in the chest's space (-X left, +Y up, -Z forward); twist: the
## torso turned to the left, degrees; lean: forward; pole: which way the blade points in the model's space.
## The throws. All let go at the same moment with the blade forward; they differ in how the arm gets there and
## where it goes after that. Each: cocked, let go, followed through.
const THROWS := [
	{  # over the shoulder
		"cocked": {"L": [Vector3(-0.8, 0.1, 0.55), Vector3(-0.05, 0.95, 0.12)],
			"R": [Vector3(0.35, -0.05, -0.9), Vector3(-0.1, 0.12, -1.0)], "twist": 34.0, "lean": -5.0,
			"pole": Vector3(0.06, 0.08, -1.0)},
		"let_go": {"L": [Vector3(-0.5, 0.5, -0.7), Vector3(-0.02, 0.5, -0.9)],
			"R": [Vector3(0.55, -0.75, 0.2), Vector3(0.0, -0.35, -0.9)], "twist": -22.0, "lean": 13.0,
			"pole": Vector3(0.0, -0.02, -1.0)},
		"followed": {"L": [Vector3(-0.15, -0.45, -0.85), Vector3(0.5, -0.75, -0.5)],
			"R": [Vector3(0.6, -0.75, 0.4), Vector3(0.2, -0.5, -0.8)], "twist": -34.0, "lean": 18.0,
			"pole": Vector3(0.0, -0.3, -1.0)},
	},
	{  # from high overhead, straight down after it
		"cocked": {"L": [Vector3(-0.6, 0.6, 0.45), Vector3(0.1, 0.95, 0.0)],
			"R": [Vector3(0.4, -0.35, -0.8), Vector3(-0.05, 0.3, -1.0)], "twist": 24.0, "lean": -9.0,
			"pole": Vector3(0.04, -0.06, -1.0)},
		"let_go": {"L": [Vector3(-0.3, 0.8, -0.5), Vector3(0.02, 0.5, -0.9)],
			"R": [Vector3(0.6, -0.8, 0.1), Vector3(0.1, -0.5, -0.8)], "twist": -14.0, "lean": 17.0,
			"pole": Vector3(0.0, -0.05, -1.0)},
		"followed": {"L": [Vector3(-0.25, -0.75, -0.6), Vector3(0.1, -0.95, -0.35)],
			"R": [Vector3(0.65, -0.75, 0.3), Vector3(0.25, -0.6, -0.7)], "twist": -22.0, "lean": 26.0,
			"pole": Vector3(0.0, -0.5, -1.0)},
	},
	{  # slung from the side, across the body
		"cocked": {"L": [Vector3(-0.9, -0.2, 0.5), Vector3(-0.55, 0.7, 0.3)],
			"R": [Vector3(0.45, -0.3, -0.8), Vector3(-0.35, 0.05, -0.95)], "twist": 42.0, "lean": 1.0,
			"pole": Vector3(0.1, 0.05, -1.0)},
		"let_go": {"L": [Vector3(-0.85, 0.12, -0.5), Vector3(-0.25, 0.2, -0.95)],
			"R": [Vector3(0.65, -0.65, 0.3), Vector3(0.15, -0.3, -0.9)], "twist": -24.0, "lean": 8.0,
			"pole": Vector3(0.0, 0.0, -1.0)},
		"followed": {"L": [Vector3(-0.1, -0.2, -0.95), Vector3(0.85, -0.3, -0.4)],
			"R": [Vector3(0.7, -0.6, 0.55), Vector3(0.35, -0.45, -0.7)], "twist": -44.0, "lean": 11.0,
			"pole": Vector3(0.2, -0.1, -1.0)},
	},
	{  # a javelin's: the arm far back, the whole body behind it
		"cocked": {"L": [Vector3(-0.7, 0.1, 0.68), Vector3(-0.3, 0.75, 0.42)],
			"R": [Vector3(0.3, 0.2, -0.95), Vector3(0.0, 0.25, -1.0)], "twist": 41.0, "lean": -11.0,
			"pole": Vector3(0.08, 0.2, -1.0)},
		"let_go": {"L": [Vector3(-0.45, 0.65, -0.6), Vector3(0.0, 0.5, -0.9)],
			"R": [Vector3(0.6, -0.7, 0.4), Vector3(0.15, -0.45, -0.75)], "twist": -26.0, "lean": 15.0,
			"pole": Vector3(0.0, 0.02, -1.0)},
		"followed": {"L": [Vector3(-0.1, -0.6, -0.75), Vector3(0.65, -0.7, -0.15)],
			"R": [Vector3(0.65, -0.55, 0.65), Vector3(0.4, -0.65, -0.3)], "twist": -42.0, "lean": 23.0,
			"pole": Vector3(0.1, -0.4, -1.0)},
	},
	{  # a short snap from the ear; the arm stays out after it, pointing
		"cocked": {"L": [Vector3(-0.8, -0.25, 0.3), Vector3(0.05, 1.0, -0.15)],
			"R": [Vector3(0.45, -0.6, -0.55), Vector3(-0.2, 0.2, -0.95)], "twist": 22.0, "lean": -2.0,
			"pole": Vector3(0.05, 0.04, -1.0)},
		"let_go": {"L": [Vector3(-0.5, 0.3, -0.8), Vector3(-0.05, 0.35, -0.95)],
			"R": [Vector3(0.5, -0.8, 0.1), Vector3(0.0, -0.3, -0.9)], "twist": -16.0, "lean": 9.0,
			"pole": Vector3(0.0, -0.02, -1.0)},
		"followed": {"L": [Vector3(-0.35, 0.0, -0.95), Vector3(0.1, -0.15, -1.0)],
			"R": [Vector3(0.55, -0.8, 0.3), Vector3(0.1, -0.45, -0.85)], "twist": -24.0, "lean": 12.0,
			"pole": Vector3(0.0, -0.15, -1.0)},
	},
]
## Taking the next one out of the bundle at the waist, the same for every character that throws. "reach": the left hand
## goes to the weapon in the bundle, wherever that is; grip: 0 the polearm held with the thumb to the butt, 1 to the blade.
const AT_WAIST := {"reach": true, "L": [Vector3(-0.35, -0.85, 0.35), Vector3(-0.05, -0.75, -0.6)],
	"R": [Vector3(0.5, -0.8, 0.3), Vector3(-0.1, -0.35, -0.9)], "twist": 20.0, "lean": 8.0,
	"pole": Vector3(-0.1, -0.4, 0.91), "grip": 0.0}
const PULLED := {"L": [Vector3(-0.5, -0.45, -0.75), Vector3(-0.15, 0.3, -0.95)],
	"R": [Vector3(0.55, -0.8, 0.25), Vector3(0.05, -0.4, -0.9)], "twist": -10.0, "lean": 5.0,
	"pole": Vector3(-0.3, -0.25, 0.9), "grip": 0.0}
## The end of it, by how the clip being played holds the polearm: ready in front, or at the side with the blade behind.
const DRAWN_READY := {"L": [Vector3(-0.5, -0.65, -0.55), Vector3(0.2, 0.2, -0.95)],
	"R": [Vector3(0.45, -0.85, 0.05), Vector3(0.0, -0.4, -0.9)], "twist": 4.0, "lean": 1.0,
	"pole": Vector3(-0.92, 0.3, -0.2), "grip": 1.0}
const DRAWN_CARRIED := {"L": [Vector3(-0.45, -0.85, -0.15), Vector3(-0.1, -0.4, -0.9)],
	"R": [Vector3(0.45, -0.85, 0.05), Vector3(0.0, -0.4, -0.9)], "twist": 0.0, "lean": 3.0,
	"pole": Vector3(-0.15, 0.0, 1.0), "grip": 0.0}
## [seconds, pose]: eased from one to the next. Of a throw the pose is a name in THROWS.
const THROW_KEYS := [[0.0, "cocked"], [0.13, "cocked"], [RELEASE, "let_go"], [0.32, "followed"], [THROW_TIME, "followed"]]
const DRAW_KEYS := [[0.0, AT_WAIST], [GRAB, AT_WAIST], [GRAB + 0.03, AT_WAIST], [0.4, PULLED], [DRAW_TIME, DRAWN_READY]]

## Empty hands by the clip the body plays: arm -> [swing (forward +), held out, elbow bend (degrees), how much of
## the swing and of the bend goes with the step]. An arm not named keeps the clip's own movement.
const GAITS := {
	"idle": {"L": [4.0, 11.0, 20.0, 0.0, 0.0], "R": [4.0, 11.0, 20.0, 0.0, 0.0]},
	"walk": {"L": [0.0, 10.0, 26.0, -20.0, -6.0], "R": [0.0, 10.0, 26.0, 20.0, 6.0]},
	"run": {"L": [-4.0, 14.0, 84.0, -48.0, -16.0]},
	"dash": {"L": [-60.0, 28.0, 30.0, 0.0, 0.0]},
	"jump": {"L": [28.0, 34.0, 58.0, 0.0, 0.0], "R": [10.0, 34.0, 50.0, 0.0, 0.0]},
	"air_jump": {"L": [28.0, 34.0, 58.0, 0.0, 0.0], "R": [10.0, 34.0, 50.0, 0.0, 0.0]},
	"stunned": {"L": [6.0, 12.0, 18.0, 0.0, 0.0]},
	"fall": {"L": [6.0, 58.0, 36.0, 0.0, 0.0], "R": [-6.0, 58.0, 36.0, 0.0, 0.0]},
	"land": {"L": [34.0, 28.0, 44.0, 0.0, 0.0], "R": [30.0, 28.0, 44.0, 0.0, 0.0]},
	"slide": {"L": [46.0, 42.0, 40.0, 0.0, 0.0], "R": [-34.0, 46.0, 30.0, 0.0, 0.0]},
	"crouch": {"L": [14.0, 16.0, 38.0, 0.0, 0.0]},
	"crouch_walk": {"L": [8.0, 16.0, 44.0, -24.0, -10.0]},
}

var _clips: AnimationPlayer
var _arm: Dictionary = {}  # side -> {"shoulder", "up", "fore", "hand": bone, "a", "b": lengths}
var _spine := -1
var _chest := -1
var _neck := -1
var _head := -1
var _hips := -1
var _pole := -1
var _fingers: PackedInt32Array = []  # the left hand's
var _grip := {}  # "guard", "carry": the polearm in the left hand's space, thumb to the blade and to the butt
var _keys: Array = []  # of what is being done, [] for nothing
var _throwing := false
var _bundle: WeaponBundle
var _model := Callable()  # makes one weapon for the bundle
var _stock := -1
var _taken := false  # drawn from the bundle, before the game says it is in the hand
var _shown := {}  # the pose of the last frame, as an entry of the keys
var _from := 0.0  # how far the body followed what this one broke off
var _which := -1  # of THROWS, the last one
var _time := 0.0
var _speed := 1.0  # of the throw: WeaponDef.throw_time and attack speed
var _held := false  # wound up, not let go yet
var _cast := 0.0  # give_way()
var _strain := 0.0  # how far the charge of it has grown, 0 to 1
var _cancel := 0.0
var _fired := false
var _empty := false  # by the game
var _bare := 0.0  # how far the arms are into going empty
var _gait := {}  # side -> what of GAITS is shown now, on its way to the clip's
var _weapon := Transform3D()


## model: makes one weapon for the bundle (Models.polearm).
func setup(sk: Skeleton3D, clips: AnimationPlayer, model: Callable) -> void:
	_model = model
	_bundle = WeaponBundle.new()
	sk.add_child(_bundle)
	_clips = clips
	_spine = sk.find_bone("spine")
	_chest = sk.find_bone("chest")
	_neck = sk.find_bone("neck")
	_head = sk.find_bone("head")
	_hips = sk.find_bone("hips")
	_pole = sk.find_bone("polearm")
	for side: String in ["L", "R"]:
		var up := sk.find_bone("upper_arm." + side)
		var fore := sk.find_bone("forearm." + side)
		var hand := sk.find_bone("hand." + side)
		var at := func(bone: int) -> Vector3: return sk.get_bone_global_rest(bone).origin
		_arm[side] = {"shoulder": sk.find_bone("shoulder." + side), "up": up, "fore": fore, "hand": hand,
			"a": (at.call(up) as Vector3).distance_to(at.call(fore)),
			"b": (at.call(fore) as Vector3).distance_to(at.call(hand))}
		_gait[side] = GAITS["idle"].get(side)
	for finger: String in FINGERS:
		for joint in range(1, 4):
			var bone := sk.find_bone("%s.%02d.L" % [finger, joint])
			if bone >= 0:
				_fingers.append(bone)
	_grip["guard"] = _held_in(sk, clips.get_animation("idle"))
	_grip["carry"] = _held_in(sk, clips.get_animation("run"))


## Starts a throw: released fires when the polearm leaves the hand, `release` seconds from now. which: one of
## THROWS, -1 for any but the last.
## Wound up already, it goes on from there.
func throw(which: int = -1, release: float = RELEASE) -> void:
	if winding():
		_held = false
		_cancel = 0.0
		_speed = (RELEASE - _time) / maxf(release, 0.01)
		return
	_which = AnimStates.another(THROWS.size(), _which) if which < 0 else which
	_begin(THROW_KEYS.map(func(key: Array) -> Array: return [key[0], THROWS[_which][key[1]]]), true)
	_speed = RELEASE / maxf(release, 0.01)


## Draws the arm back for a throw and holds it there until throw() or let_down(). release: seconds an ordinary throw
## takes from the click until it lets go. strain: how far the charge has grown, 0 to 1. Call it every frame.
func wind_up(release: float, strain: float) -> void:
	if not winding():
		_which = AnimStates.another(THROWS.size(), _which)
		_begin(THROW_KEYS.map(func(key: Array) -> Array: return [key[0], THROWS[_which][key[1]]]), true)
		_speed = RELEASE / maxf(release, 0.01)
		_held = true
	_strain = strain


## How far a cast has the right arm and the torso (CastLayer.share), 0 to 1: with nothing in the left hand, or while that
## one takes the next polearm, the other may cast. Call it every frame.
func give_way(to_cast: float) -> void:
	_cast = to_cast


## The arm comes back down without a throw.
func let_down() -> void:
	if winding() and _cancel == 0.0:
		_cancel = 0.001


func winding() -> bool:
	return _held and throwing()


## Takes the next polearm out of the bundle: it is ready in the hand `seconds` from now.
func draw(seconds: float) -> void:
	var keys := DRAW_KEYS.duplicate()
	if PlayerAnimator.hold_of(_clips.assigned_animation) != "guard":
		keys[-1] = [DRAW_TIME, DRAWN_CARRIED]
	_begin(keys, false)
	_taken = false
	_speed = DRAW_TIME / maxf(seconds, 0.01)


## What was going on is left where it is: the first pose is the one shown now.
func _begin(keys: Array, throws: bool) -> void:
	_from = _weight()
	if _from > 0.0 and not _shown.is_empty():
		keys[0] = [0.0, _shown]
	else:
		_from = 0.0
	_keys = keys
	_throwing = throws
	_held = false
	_strain = 0.0
	_time = 0.0
	_speed = 1.0
	_cancel = 0.0
	_fired = false


func throwing() -> bool:
	return _throwing and not _keys.is_empty()


func drawing() -> bool:
	return not _throwing and not _keys.is_empty()


## The polearm is out of the hands (or back in them).
func set_empty(on: bool) -> void:
	_empty = on
	if not on:
		_taken = false


## Nothing is seen in the hand.
func empty() -> bool:
	return _empty and not _taken


## How many polearms the hero has at his waist; below 0: he throws none.
func set_stock(count: int) -> void:
	_stock = count


## Where the polearm that is put into the bundle after `ahead` more goes, in the skeleton's space.
func stow_pose(ahead: int = 0) -> Transform3D:
	return _bundle.slot(_bundle.count() + ahead)


## The higher of the shoulders, in the skeleton's space.
func shoulder_height() -> float:
	var sk := get_skeleton()
	return maxf(sk.get_bone_global_pose(_arm["L"]["up"]).origin.y, sk.get_bone_global_pose(_arm["R"]["up"]).origin.y)


## Lets the body go quickly. A polearm not thrown yet still goes: released fires on time.
func cancel() -> void:
	if not _keys.is_empty() and _cancel == 0.0:
		_cancel = 0.001


func stop() -> void:
	_keys = []
	_held = false
	_from = 0.0


## Where the polearm is, or would be in the left hand if it were not away: in the skeleton's space.
func weapon_pose() -> Transform3D:
	return _weapon


func advance(delta: float) -> void:
	_advance(delta)
	_bundle.show_count(_stock - (1 if _taken and _stock > 0 else 0), _model)
	_bundle.swing(delta)


func _advance(delta: float) -> void:
	_bare = move_toward(_bare, 1.0 if empty() else 0.0, delta / EMPTY_FADE)
	var goal: Dictionary = GAITS.get(_gait_name(), {})
	for side: String in ["L", "R"]:
		if not goal.has(side):
			_gait[side] = null
		elif _gait[side] == null:
			_gait[side] = goal[side]
		else:
			var now: Array = (_gait[side] as Array).duplicate()
			for i in now.size():
				now[i] = lerpf(now[i], goal[side][i], 1.0 - exp(-SETTLE * delta))
			_gait[side] = now
	if _keys.is_empty():
		return
	_time += delta * _speed
	if _held:
		_time = minf(_time, COCKED)
	else:
		_strain = move_toward(_strain, 0.0, delta / STRAIN_OUT)
	if throwing() and not _fired and _time >= RELEASE:
		_fired = true
		released.emit()
	if drawing() and _empty and not _taken and _time >= GRAB and _cancel == 0.0:
		_taken = true
	if _cancel > 0.0:
		_cancel += delta / CANCEL
	if _time >= _length() or (_cancel >= 1.0 and (_fired or _held or not throwing())):
		stop()


func _length() -> float:
	return _keys[-1][0]


## The entry of GAITS for the clip being played: "slide_in", "land_2" go by their first word,
## "weak_run" by its second.
func _gait_name() -> String:
	var clip := String(_clips.assigned_animation)
	clip = clip.trim_prefix("weak_")
	return clip if GAITS.has(clip) else clip.get_slice("_", 0)


## How far the body follows the throw or the draw.
func _weight() -> float:
	if _keys.is_empty():
		return 0.0
	var fades := [THROW_IN, THROW_OUT] if throwing() else [DRAW_IN, DRAW_OUT]
	return lerpf(_from, 1.0, smoothstep(0.0, fades[0], _time)) * (1.0 - smoothstep(_length() - fades[1], _length(), _time)) \
			* (1.0 - smoothstep(0.0, 1.0, _cancel))


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _pole < 0:
		return
	_bundle.place(sk, _hips)
	var weight := _weight()
	if weight <= 0.0 and _bare <= 0.0:
		_weapon = sk.get_bone_global_pose(_pole)
		return
	if _bare > 0.0:
		_go_empty(sk, smoothstep(0.0, 1.0, _bare))
	if weight > 0.0:
		_act(sk, weight)
	if empty():
		_weapon = sk.get_bone_global_pose(_arm["L"]["hand"]) * (_grip["guard"] as Transform3D)
		# Out of sight: to nothing, inside the body.
		sk.set_bone_global_pose(_pole, Transform3D(Basis().scaled(Vector3.ONE * 0.001),
			sk.get_bone_global_pose(_hips).origin))
	else:
		_weapon = sk.get_bone_global_pose(_pole)


## The arms off the shaft, swinging with the steps.
func _go_empty(sk: Skeleton3D, weight: float) -> void:
	var length := _clips.current_animation_length if _clips.current_animation != "" else 1.0
	var phase := _clips.current_animation_position / maxf(length, 0.01) if _clips.current_animation != "" else 0.0
	var step := cos(TAU * (phase - 0.03))  # +1: the left foot is forward
	var turn := _chest_turn(sk)
	for side: String in ["L", "R"]:
		if _gait[side] == null:
			continue
		var g: Array = _gait[side]
		var out := -1.0 if side == "L" else 1.0
		var swing := deg_to_rad(g[0] + g[3] * step)
		var bend := deg_to_rad(g[2] + g[4] * step)
		var share := weight * (1.0 - _cast if side == "R" else 1.0)
		_set_arm(sk, side, turn * _hanging(swing, deg_to_rad(g[1]) * out),
			turn * _hanging(swing + bend, deg_to_rad(g[1]) * 0.3 * out), Transform3D(), Vector3.UP, 0.0, share)
	for bone in _fingers:
		var fist := sk.get_bone_pose_rotation(bone)
		sk.set_bone_pose_rotation(bone, fist.slerp(sk.get_bone_rest(bone).basis.get_rotation_quaternion(), OPEN * weight))


## A limb hanging down, swung forward and held out to the side (+ right), radians.
static func _hanging(swing: float, out: float) -> Vector3:
	return Vector3(sin(out), -cos(out) * cos(swing), -cos(out) * sin(swing))


## The throw or the draw at its time now.
func _act(sk: Skeleton3D, weight: float) -> void:
	var i := 0
	while i < _keys.size() - 2 and _time > _keys[i + 1][0]:
		i += 1
	var a: Dictionary = _keys[i][1]
	var b: Dictionary = _keys[i + 1][1]
	var k := clampf((_time - _keys[i][0]) / maxf(_keys[i + 1][0] - _keys[i][0], 0.001), 0.0, 1.0)
	# The throw itself gathers speed up to the moment it lets go; everything else eases.
	k = k * k if throwing() and i == 1 else smoothstep(0.0, 1.0, k)
	var twist := deg_to_rad(lerpf(a["twist"], b["twist"], k))
	var lean := deg_to_rad(lerpf(a["lean"], b["lean"], k))
	if _strain > 0.0:
		var far := smoothstep(0.0, 1.0, _strain)
		var tremble := STRAIN_TREMBLE * _strain * _strain * sin(Time.get_ticks_msec() * 0.055)
		twist += deg_to_rad(STRAIN_TWIST * far + tremble)
		lean += deg_to_rad(STRAIN_LEAN * far + tremble * 0.5)
	var torso := weight * (1.0 - _cast)
	var held := sk.get_bone_pose(_pole)  # in the hand's space, before the arm moves
	for part: Array in [[_spine, 0.5, 0.5], [_chest, 1.0, 1.0], [_neck, 0.5, 0.3], [_head, 0.1, 0.0]]:
		_turn(sk, part[0], Basis(Vector3.UP, twist * part[1]) * Basis(Vector3.RIGHT, -lean * part[2])
			* sk.get_bone_global_rest(part[0]).basis, torso)
	var turn := _chest_turn(sk)
	var turned := lerpf(a.get("grip", 0.0), b.get("grip", 0.0), k)
	var grip := (_grip["carry"] as Transform3D).interpolate_with(_grip["guard"], turned)
	var pole := _pole_of(a).slerp(_pole_of(b), k).normalized()
	# The left hand has the shaft, unless it is gone already; it closes on the one in the bundle as it gets there.
	var holds := (0.0 if _fired else 1.0) if throwing() else smoothstep(GRAB - 0.1, GRAB, _time)
	_shown = {"twist": rad_to_deg(twist), "lean": rad_to_deg(lean), "pole": pole, "grip": turned}
	for side: String in ["L", "R"]:
		var from := _arm_of(sk, a, side, turn)
		var to := _arm_of(sk, b, side, turn)
		var up := (from[0] as Vector3).slerp(to[0], k).normalized()
		var fore := (from[1] as Vector3).slerp(to[1], k).normalized()
		_shown[side] = [up, fore]
		_set_arm(sk, side, turn * up, turn * fore, grip, pole, holds if side == "L" else 0.0,
			weight if side == "L" else torso)
	if empty():
		return
	# Turned over in the hand on the way up, not cut through the body.
	sk.set_bone_pose(_pole, held.interpolate_with(grip, smoothstep(0.0, 1.0, weight)))
	if drawing() and _time < GRAB + TAKE:
		var lay := _bundle.slot(_bundle.count())
		sk.set_bone_global_pose(_pole, lay.interpolate_with(sk.get_bone_global_pose(_pole), smoothstep(GRAB, GRAB + TAKE, _time)))


## Which way the blade points in a pose.
func _pole_of(pose: Dictionary) -> Vector3:
	return (_next_in_bundle().basis.y if pose.has("reach") else pose["pole"] as Vector3).normalized()


## The one the hand goes for; once it is taken, where it was.
func _next_in_bundle() -> Transform3D:
	return _bundle.slot(_bundle.count() - (0 if _taken else 1))


## An arm of a pose: the directions of the upper arm and the forearm in the chest's space.
func _arm_of(sk: Skeleton3D, pose: Dictionary, side: String, turn: Basis) -> Array:
	var dirs: Array = pose[side]
	if side == "R" or not pose.has("reach"):
		return [(dirs[0] as Vector3).normalized(), (dirs[1] as Vector3).normalized()]
	# Two bones to a point: the elbow goes where the pose points it, back and out.
	var arm: Dictionary = _arm[side]
	var grip: Transform3D = _grip["carry"]
	var lies := _next_in_bundle()
	var hand := facing_hand(lies.basis.y, grip)
	var way := lies.origin - hand * grip.origin - sk.get_bone_global_pose(arm["up"]).origin
	var a: float = arm["a"]
	var b: float = arm["b"]
	var far := clampf(way.length(), absf(a - b) + 0.01, (a + b) * 0.995)
	way = way.normalized()
	var aside := (turn * (dirs[0] as Vector3)).slide(way).normalized()
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	var up := way * cos(bend) + aside * sin(bend)
	var back := turn.inverse()
	return [back * up, (back * (way * far - up * a)).normalized()]


## The hand's turn when it holds the shaft so that the blade points along `pole`; the roll about the shaft is free.
static func facing_hand(pole: Vector3, grip: Transform3D) -> Basis:
	return ThrownView.facing(pole) * grip.basis.orthonormalized().inverse()


## Points an arm: directions in the skeleton's space. holds: how far the hand is turned to have the shaft along `pole`
## (0 to 1), about the shaft as the wrist likes it; otherwise it goes on straight from the forearm.
func _set_arm(sk: Skeleton3D, side: String, up_dir: Vector3, fore_dir: Vector3, grip: Transform3D, pole: Vector3,
		holds: float, weight: float) -> void:
	var arm: Dictionary = _arm[side]
	var hinge := up_dir.cross(fore_dir)
	hinge = hinge.normalized() if hinge.length() > 0.02 else Vector3.RIGHT
	var up := PoseFade.limb(sk, arm["up"], arm["fore"], up_dir, hinge)
	var fore := PoseFade.limb(sk, arm["fore"], arm["hand"], fore_dir, hinge)
	var hand := fore * sk.get_bone_global_rest(arm["fore"]).basis.inverse() * sk.get_bone_global_rest(arm["hand"]).basis
	if holds > 0.0:
		hand = Basis(hand.get_rotation_quaternion().slerp(
			_easiest(facing_hand(pole, grip), hand, grip).get_rotation_quaternion(), holds))
	_turn(sk, arm["up"], up, weight)
	_turn(sk, arm["fore"], fore, weight)
	_turn(sk, arm["hand"], hand, weight)


## `hand` rolled about the shaft it holds to where it is nearest to `neutral`, the unbent wrist.
func _easiest(hand: Basis, neutral: Basis, grip: Transform3D) -> Basis:
	var shaft := (hand * grip.basis.y).normalized()
	# The twist about the shaft of the turn from one to the other.
	var q := (neutral.orthonormalized() * hand.orthonormalized().inverse()).get_rotation_quaternion()
	return Basis(shaft, 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(shaft), q.w)) * hand


## Turns a bone toward a turn in the skeleton's space, by weight; it stays on its parent.
func _turn(sk: Skeleton3D, bone: int, to: Basis, weight: float) -> void:
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var own := parent.inverse() * to.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(own, weight))


func _chest_turn(sk: Skeleton3D) -> Basis:
	return sk.get_bone_global_pose(_chest).basis.orthonormalized() * sk.get_bone_global_rest(_chest).basis.inverse()


## The polearm in the left hand's space at the start of a clip.
func _held_in(sk: Skeleton3D, anim: Animation) -> Transform3D:
	var rest := sk.get_bone_rest(_pole)
	var pos := rest.origin
	var rot := rest.basis.get_rotation_quaternion()
	for i in anim.get_track_count():
		if sk.find_bone(anim.track_get_path(i).get_concatenated_subnames()) != _pole:
			continue
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot = anim.rotation_track_interpolate(i, 0.0)
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			pos = anim.position_track_interpolate(i, 0.0)
	return Transform3D(Basis(rot), pos)
