class_name CameraArm
extends Node3D
## Client: holds the camera behind the point it turns round (its own origin): `length` metres back, closer when
## something is in the way, and never under the ground.
## Measured anew every frame, after the aim has turned. (A SpringArm3D measures on physics ticks only: between two of
## them a quick turn put the camera under the map.)

## What the camera keeps clear of round itself, metres: more than the corners of its near plane.
const RADIUS := 0.2
## The least height of the eye over the ground, metres.
const CLEARANCE := 0.35
## How far to the side of the hero's middle the arm stands, metres (PlayerMotor.aim_origin).
const SIDE := 0.6
## Seconds the view takes to settle here from where another camera left it (come_from).
const COMING := 1.6
## The longest step of it, seconds: a slow frame must not swallow the way.
const COMING_STEP := 0.05

var length := 0.0
var camera: Camera3D
## The camera whose view this one takes over, until the first update has seen how far off it is.
var _left_by := Transform3D.IDENTITY
var _left_fov := 0.0
## What is left of the way from there: 1 at its beginning, 0 when there is none.
var _coming := 0.0
var _measured := false
## How far off that view was: turned (radians), away from the shoulder as the camera itself sees it (metres), wider.
var _off_turn := Vector3.ZERO
var _off_place := Vector3.ZERO
var _off_fov := 0.0
var _query := PhysicsShapeQueryParameters3D.new()


func _init(p_camera: Camera3D, p_length: float, exclude: Array[RID]) -> void:
	top_level = true
	length = p_length
	camera = p_camera
	add_child(camera)
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	_query.shape = ball
	_query.collision_mask = 1
	_query.exclude = exclude


## The view begins where `other` has it now and glides to its place behind the shoulder, following the aim all the way.
func come_from(other: Camera3D) -> void:
	_left_by = other.global_transform
	_left_fov = other.fov
	_coming = 1.0
	_measured = false


## Whether the view is still on its way.
func coming() -> bool:
	return _coming > 0.0


## Puts the camera where it belongs. Call once the arm stands and is turned for this frame, and the camera has
## its shake offsets, its own turn and its field of view. `layout` may be null (no ground to keep above); `delta`:
## real seconds since the last time.
func update(layout: LevelGenerator.Layout, delta: float = 0.0) -> void:
	# Under a vault the shoulder of a hero against a steep wall is inside the rock, where no ray meets it.
	var inward := _inward() if layout != null and layout.has_vault() else 0.0
	camera.position = Vector3(-inward, 0.0, _free_length(global_position - global_basis.x * inward))
	if _coming > 0.0:
		_come(delta)
	if layout == null:
		return
	# The eye is off the camera by the shake.
	var eye := camera.global_position + global_basis * Vector3(camera.h_offset, camera.v_offset, 0.0)
	var low := _floor_under(layout, eye) - eye.y
	if low > 0.0:
		camera.global_position.y += low


## The least height the eye may have where it is.
static func _floor_under(layout: LevelGenerator.Layout, eye: Vector3) -> float:
	if not layout.has_vault():
		return layout.terrain_at(eye.x, eye.z) + CLEARANCE
	var n := layout.samples()
	var half := layout.outer_half()
	# Never lifted into what is overhead: beside a wall the ground under the eye may be the top of it.
	return minf(LevelTerrain.drawn_height(layout.terrain, n, half, eye.x, eye.z) + CLEARANCE,
		LevelTerrain.drawn_height(layout.vault, n, half, eye.x, eye.z) - CLEARANCE)


## Lays what is left of the way over where the camera belongs. Turn and place shrink together, the place as seen from
## the camera: so it swings round the hero and never through him.
func _come(delta: float) -> void:
	var turn := camera.global_basis.get_euler()
	var place := camera.global_basis.inverse() * (camera.global_position - global_position)
	if not _measured:
		_measured = true
		var from := _left_by.basis.get_euler()
		_off_turn = Vector3(from.x - turn.x, angle_difference(turn.y, from.y), angle_difference(turn.z, from.z))
		_off_place = _left_by.basis.inverse() * (_left_by.origin - global_position) - place
		_off_fov = _left_fov - camera.fov
	else:
		_coming = maxf(_coming - minf(delta, COMING_STEP) / COMING, 0.0)
	var left := smoothstep(0.0, 1.0, _coming)
	var seen := Basis.from_euler(turn + _off_turn * left)
	camera.global_transform = Transform3D(seen, global_position + seen * (place + _off_place * left))
	camera.fov = clampf(camera.fov + _off_fov * left, 1.0, 179.0)


## How far the shoulder has to come in towards the hero's middle to be clear of the rock, metres.
func _inward() -> float:
	var out := global_basis.x * SIDE
	_query.transform = Transform3D(Basis.IDENTITY, global_position - out)
	_query.motion = out
	return SIDE * (1.0 - get_world_3d().direct_space_state.cast_motion(_query)[0])


## How far back the camera can go before it meets the ground or a wall.
func _free_length(from: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var back := global_basis.z * length
	_query.transform = Transform3D(Basis.IDENTITY, from)
	_query.motion = back
	if space.intersect_shape(_query, 1).is_empty():
		var free: float = length * space.cast_motion(_query)[0]
		if free > RADIUS:
			return free
	# The shoulder itself touches a wall, or a ceiling as near over it as the ball is wide (a flyer hard up under one):
	# along a line then, or the camera would sit in the hero's head.
	var ray := PhysicsRayQueryParameters3D.create(from, from + back, 1, _query.exclude)
	var hit := space.intersect_ray(ray)
	return length if hit.is_empty() else maxf(from.distance_to(hit.position) - RADIUS, 0.0)
