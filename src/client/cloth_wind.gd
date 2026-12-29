class_name ClothWind
extends SkeletonModifier3D
## The air that chains of CharacterDef.swings hang in ("wind"): it never stands still, so a cloak or a rag stirs on a body
## that does, and flaps on one that runs. The gusts go across the body as a wave, each chain a little after its neighbour.
## Put it before the chains' simulator.

## The wind's slow swells and the shiver on top of them, radians a second.
const SWELL := 2.4
const SHIVER := 6.7
## Radians the wave is late by per metre across the body.
const LATE := 7.0
## The body's own speed: it feels no more of it than MOST, metres a second, SMOOTH seconds late; what is faster than
## TELEPORT is no movement. At MOST the flapping is FLAP times the wind, at FLAP_PACE radians a second.
const MOST := 12.0
const TELEPORT := 45.0
const SMOOTH := 0.15
const FLAP := 1.6
const FLAP_PACE := 17.0

var sim: SpringBoneSimulator3D
## How hard it blows, in the units of the chains' gravity.
var strength := 0.0
var gravity := 0.0
var _places: Array[Vector3] = []
var _time := 0.0
var _flap := 0.0
var _speed := 0.0
var _last := Vector3.INF


## roots: the first bone of each of the simulator's chains.
func setup(sk: Skeleton3D, p_sim: SpringBoneSimulator3D, roots: Array, p_gravity: float, p_strength: float) -> void:
	sim = p_sim
	gravity = p_gravity
	strength = p_strength
	for bone: String in roots:
		_places.append(sk.get_bone_global_rest(sk.find_bone(bone)).origin)
	_time = randf() * 100.0  # two of a kind side by side do not stir as one


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or sim == null or delta <= 0.0:
		return
	var at := sk.global_position
	if _last != Vector3.INF:
		var speed := (at - _last).length() / delta
		if speed < TELEPORT:
			_speed = lerpf(_speed, minf(speed, MOST), 1.0 - exp(-delta / SMOOTH))
	_last = at
	var run := _speed / MOST
	_time += delta
	_flap += delta * FLAP_PACE * (0.6 + 0.4 * run)
	# Where it blows to wanders round by itself.
	var way := _time * 0.23 + sin(_time * 0.37) * 1.4
	var along := Vector3(cos(way), 0.0, sin(way))
	for i in _places.size():
		var late := _places[i].dot(Vector3(LATE, 0.0, LATE)) + i * 0.6
		var swell := 0.45 + 0.55 * sin(_time * SWELL - late) + 0.42 * sin(_time * SHIVER - late * 1.9)
		var side := 0.45 * sin(_time * SWELL * 1.37 - late * 1.3)
		var push := along * swell + along.cross(Vector3.UP) * side
		push += (along.cross(Vector3.UP) * sin(_flap - late * 2.3) + Vector3.UP * 0.5 * sin(_flap * 1.31 - late * 3.1)) * FLAP * run
		var pull := Vector3.DOWN * gravity + push * strength
		var hard := pull.length()
		sim.set_gravity(i, hard)
		if hard > 0.0001:
			sim.set_gravity_direction(i, pull / hard)
