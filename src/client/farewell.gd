class_name Farewell
extends RefCounted
## Client, looks only: a death worth a moment's look. Whoever draws it (a character's aura, say) hangs one on Player.farewell
## and moves it on; until it is over the fallen player's own camera, the ending of a lost run (EndingWorld) and the switch to
## a living teammate (Spectator) wait for it, and the view glides up to what there is to see.

## Seconds before the camera sets out, and seconds it takes, unless a farewell says otherwise.
const HOLDS := 1.0
const GLIDES := 2.6

var holds := HOLDS
var glides := GLIDES
var time := 0.0
## Seconds it lasts in all.
var length := 0.0
## What there is to see, and where the eye comes to rest, in global space.
var at := Vector3.ZERO
var eye := Vector3.ZERO


func _init(p_length: float) -> void:
	length = p_length


func over() -> bool:
	return time >= length


## The view on the way there from where the camera would stand without it. `calm`: it is there at once (no menu motion).
func view(from: Transform3D, calm: bool = false) -> Transform3D:
	var along := 1.0 if calm else smoothstep(holds, holds + glides, time)
	if along <= 0.0 or eye.is_equal_approx(at):
		return from
	var look := Basis.looking_at(at - eye).get_rotation_quaternion()
	return Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(look, along)), from.origin.lerp(eye, along))
