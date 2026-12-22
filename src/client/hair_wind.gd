class_name HairWind
extends SkeletonModifier3D
## The air the hero moves through, for the swinging hair. The hair's simulator works relative to the chest
## (so running at full speed does not fling it up), and this pushes it back against the way the hero goes,
## so it trails behind in a run and swings over in a turn. Put it before the hair's simulator.

## Push per metre a second of speed (the simulator's own units, like its gravity).
const PUSH := 0.12
## Seconds the speed takes to catch up, so a start, a stop or a turn sways the hair instead of snapping it.
const SMOOTH := 0.12
## The hair feels no more speed than this; faster than TELEPORT (a respawn, a correction from the server) is ignored.
const MAX_SPEED := 14.0
const TELEPORT := 45.0

var sim: SpringBoneSimulator3D
var _last := Vector3.ZERO
var _velocity := Vector3.ZERO
var _primed := false


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or sim == null or delta <= 0.0:
		return
	var at := sk.global_position
	if _primed:
		var v := (at - _last) / delta
		if v.length() <= TELEPORT:
			_velocity = _velocity.lerp(v.limit_length(MAX_SPEED), 1.0 - exp(-delta / SMOOTH))
	_primed = true
	_last = at
	# the simulator takes the push in its centre's frame (the chest), not the world's
	var centre := sk.find_bone(sim.get_center_bone_name(0))
	var frame := sk.global_basis.orthonormalized()
	if centre >= 0:
		frame = frame * sk.get_bone_global_pose(centre).basis.orthonormalized()
	sim.set_external_force(frame.inverse() * (-_velocity * PUSH))
