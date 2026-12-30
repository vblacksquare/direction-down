extends Node3D
## The last look at the mage (Farewell): while she sits down, lays her head on her knees and goes out, the camera comes round
## from behind her to her side, a little to the front, and stays until her light is gone. Killed in the air she is
## followed down first. It stays with her figure, like her wake (ruda_wake.gd). Clients only.

## Seconds one looks, from the blow or, if she still had to fall, from the ground: her death lasts 4.6.
const LOOK := 5.0
## Seconds before the camera sets out and seconds it takes: it is there before her head comes down.
const HOLDS := 0.35
const GLIDES := 2.3
## The same after one who falls: at once, or she is out of the picture before it has turned.
const DIVES := 1.3
## No fall is waited for longer, seconds: there may be no ground.
const FALL_MOST := 8.0
## What is looked at over her feet, and where from as seen from there: aside, up, and ahead of her; metres.
const MIDDLE := 0.45
const ASIDE := 1.5
const UP := 0.42
const AHEAD := 0.75
## Kept off what stands in the way, as a share of the distance.
const SHORT := 0.2

var player: Player
var _side := 0.0  # 1 her right, -1 her left, 0: she lives
var _time := 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(player) or player.visual == null or (player.world and player.world.paused):
		return
	if player.alive or player.waiting:
		if _side != 0.0:
			_side = 0.0
			player.farewell = null
		return
	if _side == 0.0:
		_begin()
	var look := player.farewell
	if look == null or look.over():
		return  # seen, or seen enough (Spectator)
	_time += delta
	look.time += delta
	if player.animator and player.animator.falling_dead() and _time < FALL_MOST:
		look.length = look.time + LOOK
		look.holds = 0.0
		look.glides = DIVES
	_frame()


func _begin() -> void:
	_time = 0.0
	_side = _pick_side()
	player.farewell = Farewell.new(LOOK)
	player.farewell.holds = HOLDS
	player.farewell.glides = GLIDES
	_frame()


## The side with more room, where she will lie; of two as good the one the camera is on already.
func _pick_side() -> float:
	var camera := get_viewport().get_camera_3d()
	var off := (camera.global_position - _middle()).dot(_facing().x) if camera else 0.0
	var near := 1.0 if off >= 0.0 else -1.0
	var lies := _middle()
	var hit := _ray(lies, lies + Vector3.DOWN * 200.0)
	if hit:
		lies = hit.position + Vector3.UP * MIDDLE * _size()
	return -near if _room(lies, -near) > _room(lies, near) + 0.1 else near


func _frame() -> void:
	player.farewell.at = _middle()
	player.farewell.eye = _eye(_middle(), _side)


func _middle() -> Vector3:
	return player.visual.global_position + Vector3.UP * MIDDLE * _size()


func _size() -> float:
	return player.visual.global_basis.get_scale().y


## How she is turned, upright: she may lie on a slope.
func _facing() -> Basis:
	return Basis(Vector3.UP, player.visual.global_rotation.y)


## From where one looks at `middle`, short of what stands in the way.
func _eye(middle: Vector3, side: float) -> Vector3:
	var eye := middle + _facing() * Vector3(ASIDE * side, UP, -AHEAD) * _size()
	var hit := _ray(middle, eye)
	return (hit.position as Vector3).lerp(middle, SHORT) if hit else eye


func _room(middle: Vector3, side: float) -> float:
	return middle.distance_to(_eye(middle, side))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
