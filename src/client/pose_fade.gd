class_name PoseFade
extends SkeletonModifier3D
## Cross-fades onto and off the polearm in a slide. The animation player's own cross-fade would swing the
## polearm over the head: it hangs off the left hand, whose turn and its own do not add up to a straight
## path. So the player switches animations at once and this fades instead, the polearm in the model's space.

const ARC := 0.22  # how far out to the side the polearm swings on its way, metres

var _from: Array[Transform3D] = []
var _last: Array[Transform3D] = []
var _from_polearm: Transform3D
var _last_polearm: Transform3D
var _length := 0.0
var _time := 0.0


## Fades from the pose shown last to whatever the animation shows from now on.
func start(length: float) -> void:
	if _last.is_empty():
		return
	_from = _last.duplicate()
	_from_polearm = _last_polearm
	_length = length
	_time = 0.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	var polearm := sk.find_bone("polearm")
	if polearm < 0:
		return
	if _time < _length:
		_time += delta
		var w := smoothstep(0.0, _length, _time)
		var target := sk.get_bone_global_pose(polearm)  # before the arm holding it is changed
		for i in sk.get_bone_count():
			if i != polearm:
				sk.set_bone_pose(i, _from[i].interpolate_with(sk.get_bone_pose(i), w))
		var pole := _from_polearm.interpolate_with(target, w)
		pole.origin.x += signf(_from_polearm.origin.x + target.origin.x) * ARC * sin(PI * w)
		sk.set_bone_global_pose(polearm, pole)
	_last.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		_last[i] = sk.get_bone_pose(i)
	_last_polearm = sk.get_bone_global_pose(polearm)
