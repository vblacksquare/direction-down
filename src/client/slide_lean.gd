class_name SlideLean
extends SkeletonModifier3D
## Leans a sliding hero into his turns: blends the slide toward its "slide_left" or "slide_right" clip (the same
## moment of the same cycle, see hero_anim._dragging) by how hard he turns. Driven by PlayerAnimator.

## Turning this fast (radians per second) is leaning all the way: as fast as the keys turn a slide.
const FULL := PlayerMotor.SLIDE_TURN
## How fast the lean follows the turn, 1/s.
const FOLLOW := 7.0

var lean := 0.0  # -1 all the way to the left, 1 to the right
var _player: AnimationPlayer
var _tracks: Dictionary = {}  # clip name -> [[bone, track, is it a position], ...]
var _way := Vector3.ZERO


func setup(sk: Skeleton3D, player: AnimationPlayer) -> void:
	_player = player
	for clip: String in ["slide_left", "slide_right"]:
		var anim := player.get_animation(clip)
		var list := []
		for i in anim.get_track_count():
			var bone := sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
			var type := anim.track_get_type(i)
			if bone >= 0 and type in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
				list.append([bone, i, type == Animation.TYPE_POSITION_3D])
		_tracks[clip] = list


## Every frame: whether the hero slides, and the way he goes.
func advance(delta: float, sliding: bool, forward: Vector3) -> void:
	var turn := 0.0
	if sliding and _way != Vector3.ZERO and delta > 0.0:
		turn = clampf(-_way.signed_angle_to(forward, Vector3.UP) / delta / FULL, -1.0, 1.0)
	_way = forward if sliding else Vector3.ZERO
	lean = lerpf(lean, turn, minf(1.0, delta * FOLLOW)) if sliding else 0.0


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or absf(lean) < 0.01 or _player.current_animation != "slide":
		return
	var clip := "slide_right" if lean > 0.0 else "slide_left"
	var anim := _player.get_animation(clip)
	var t := _player.current_animation_position
	for entry: Array in _tracks[clip]:
		var bone: int = entry[0]
		if entry[2]:
			sk.set_bone_pose_position(bone, sk.get_bone_pose_position(bone).lerp(
					anim.position_track_interpolate(entry[1], t), absf(lean)))
		else:
			sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(
					anim.rotation_track_interpolate(entry[1], t), absf(lean)))
