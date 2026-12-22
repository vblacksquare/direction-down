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

var length := 0.0
var camera: Camera3D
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


## Puts the camera where it belongs. Call once the arm stands and is turned for this frame, and the camera has
## its shake offsets. `layout` may be null (no ground to keep above).
func update(layout: LevelGenerator.Layout) -> void:
	camera.position = Vector3(0.0, 0.0, _free_length())
	if layout == null:
		return
	# The eye is off the camera by the shake.
	var eye := camera.global_position + global_basis * Vector3(camera.h_offset, camera.v_offset, 0.0)
	var low := layout.terrain_at(eye.x, eye.z) + CLEARANCE - eye.y
	if low > 0.0:
		camera.global_position.y += low


## How far back the camera can go before it meets the ground or a wall.
func _free_length() -> float:
	var space := get_world_3d().direct_space_state
	var back := global_basis.z * length
	_query.transform = Transform3D(Basis.IDENTITY, global_position)
	_query.motion = back
	if space.intersect_shape(_query, 1).is_empty():
		return length * space.cast_motion(_query)[0]
	# The shoulder itself touches a wall: along a line then, or the camera would sit in the hero's head.
	var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + back, 1, _query.exclude)
	var hit := space.intersect_ray(ray)
	return length if hit.is_empty() else maxf(global_position.distance_to(hit.position) - RADIUS, 0.0)
