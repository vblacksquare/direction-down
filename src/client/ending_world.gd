class_name EndingWorld
extends Node3D
## Client, looks only: a lost run (EndingScreen). The camera leaves the one who fell last and rises slowly over them;
## the world goes on: the enemies walk off (EnemyLeaving) and the colour drains towards the cold.

## Seconds of the rise, how high and how far back it gets, and how fast it goes on rising after, metres a second.
const RISE := 7.0
const UP := 7.5
const BACK := 8.5
## It looks past them by so much: they lie low in the picture, the land and what walks on it above.
const PAST := 6.0
const ON_AFTER := 0.22
## Round the fallen as it rises, radians.
const ROUND := 0.28
## The share of the colour that is left.
const COLOUR_LEFT := 0.6
## Kept this far off what stands in the way, metres.
const CLEAR := 0.6

var camera: Camera3D
## Without "menu motion" the camera stands where it would end up.
var calm := false
var time := 0.0
## What there is to see of the last death: the rise waits for it.
var farewell: Farewell
var _level: Level
## Where the fallen one lies.
var _body := Vector3.ZERO
var _from := Transform3D.IDENTITY
var _fov := 75.0
var _saturation := 1.0


## `from`: the camera as it stands, `body`: where the last fallen lies.
func _init(level: Level, from: Camera3D, body: Vector3) -> void:
	name = "EndingWorld"
	_level = level
	_body = body
	_from = from.global_transform
	_fov = from.fov
	camera = Camera3D.new()
	camera.near = from.near
	camera.far = from.far
	camera.cull_mask = from.cull_mask
	add_child(camera)


func open() -> void:
	var env: Environment = _level.surroundings() if _level else null
	if env:
		camera.environment = env.duplicate()
		camera.environment.adjustment_enabled = true
		_saturation = camera.environment.adjustment_saturation
	camera.make_current()
	advance(0.0, 0.0)


func advance(delta: float, _ending_time: float) -> void:
	if farewell and not farewell.over():
		camera.global_transform = farewell.view(_from, calm)
		return
	if farewell:
		_from = camera.global_transform
		time = 0.0
		farewell = null
	time += delta
	# Away at once, and ever more gently.
	var x := 1.0 if calm else clampf(time / RISE, 0.0, 1.0)
	var along := 1.0 - pow(1.0 - x, 2.2)
	var back := _from.origin - _body
	back.y = 0.0
	back = back.normalized() if back.length_squared() > 0.04 else _from.basis.z * Vector3(1.0, 0.0, 1.0)
	back = back.rotated(Vector3.UP, ROUND * along)
	var over := _body + back * BACK + Vector3.UP * (UP + (0.0 if calm else maxf(time - RISE, 0.0) * ON_AFTER))
	var eye := _from.origin.lerp(_free(over), along)
	var ahead := _body - back * PAST * along
	var look := Basis.looking_at(ahead + Vector3.UP * 0.4 - eye)
	var turn := _from.basis.get_rotation_quaternion().slerp(look.get_rotation_quaternion(),
		1.0 if calm else smoothstep(0.0, 0.55, x))
	camera.global_transform = Transform3D(Basis(turn), eye)
	camera.fov = lerpf(_fov, 62.0, along)
	if camera.environment:
		camera.environment.adjustment_saturation = lerpf(_saturation, _saturation * COLOUR_LEFT, smoothstep(0.0, 0.8, x))


## The wanted place, or short of what is in the way of it.
func _free(wanted: Vector3) -> Vector3:
	if not is_inside_tree():
		return wanted
	var start := _body + Vector3.UP * 1.6
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, wanted, 1))
	if hit.is_empty():
		return wanted
	var at: Vector3 = hit.position
	return at - (wanted - start).normalized() * CLEAR
