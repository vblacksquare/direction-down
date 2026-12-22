class_name Tremor
extends SkeletonModifier3D
## A vibration in the hero's right arm, over whatever animation it plays: the elbow buzzes and the hand
## shivers as one piece, fingers still. A hand on the polearm only turns about the shaft and slides along
## it, so it never cuts into the weapon; a free hand shivers every way. The more see-through the hero's ghostly
## parts are, the harder it shakes; while they are solid it is still (see Models.set_ghost_presence).

## Buzzes a second.
const RATE := 13.0
## How far the elbow swings about the line from shoulder to wrist, degrees either way.
const ELBOW := 2.5
## A gripping hand: degrees about the shaft, and metres along it.
const TWIST := 3.0
const SLIDE := 0.0025
## A free hand: metres.
const SHIVER := 0.0035
## The palm is this far from the shaft or nearer when it grips it, and this far or more when it is free.
const HELD := 0.07
const FREE := 0.13
## From the wrist to the middle of the palm, metres.
const PALM := 0.07

## How hard it shakes, 0 (not at all) to 1: how see-through the ghostly parts are.
var strength := 0.5

var _time := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or strength <= 0.0:
		return
	var upper := sk.find_bone("upper_arm.R")
	var hand := sk.find_bone("hand.R")
	var polearm := sk.find_bone("polearm")
	if upper < 0 or hand < 0 or polearm < 0:
		return
	_time += delta
	var swell := strength * (0.85 + 0.25 * sin(TAU * 0.8 * _time) * sin(TAU * 0.31 * _time + 1.0))
	var was := sk.get_bone_global_pose(hand)
	var arm := sk.get_bone_global_pose(upper)
	var line := (was.origin - arm.origin).normalized()
	arm.basis = Basis(line, deg_to_rad(ELBOW) * swell * _buzz(0.0)) * arm.basis
	sk.set_bone_global_pose(upper, arm)

	# The hand stays where the animation put it, apart from its own shiver.
	var shaft := sk.get_bone_global_pose(polearm)
	var along := shaft.basis.y.normalized()
	var palm := was.origin + was.basis.y.normalized() * PALM - shaft.origin
	var held := 1.0 - smoothstep(HELD, FREE, (palm - along * palm.dot(along)).length())
	var turn := Basis(along, deg_to_rad(TWIST) * swell * _buzz(1.7) * held)
	var now := Transform3D(turn * was.basis, shaft.origin + turn * (was.origin - shaft.origin))
	var free := was.basis.x.normalized() * _buzz(3.1) + was.basis.z.normalized() * _buzz(4.6)
	now.origin += (along * SLIDE * _buzz(2.4) * held + free * SHIVER * (1.0 - held)) * swell
	sk.set_bone_global_pose(hand, now)


## -1 to 1, fast and a little uneven; every phase buzzes its own way.
func _buzz(phase: float) -> float:
	var a := TAU * RATE * _time
	return 0.7 * sin(a + phase) + 0.3 * sin(1.43 * a + 2.0 * phase)
