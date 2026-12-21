class_name PlayerMotor
## Player movement step. Runs on the server (authoritative) and on the owning client (prediction),
## so it must depend only on the body state, the input frame and stats.

const GRAVITY := 24.0
const JUMP_VELOCITY := 8.5
const GROUND_ACCEL := 70.0
const AIR_ACCEL := 18.0
const SPRINT_MULT := 1.5


## state: {"grounded": bool, "air_jumps": int}, replicated along with position and velocity.
static func step(body: CharacterBody3D, frame: Array, stats: Dictionary, state: Dictionary, delta: float) -> void:
	var buttons := int(frame[5])
	var yaw := float(frame[3])
	var move := Vector2(float(frame[1]), float(frame[2])).limit_length(1.0)
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y)
	var speed := float(stats.get("move_speed", 5.0)) * (1.0 + float(stats.get("move_speed_pct", 0.0)) / 100.0)
	if buttons & NetConst.BTN_SPRINT and float(stats.get("sprint", 0.0)) > 0.0:
		speed *= SPRINT_MULT

	var grounded: bool = state.get("grounded", false)
	var v := body.velocity
	var horizontal := Vector2(v.x, v.z).move_toward(
		Vector2(wish.x, wish.z) * speed, (GROUND_ACCEL if grounded else AIR_ACCEL) * delta)
	v.x = horizontal.x
	v.z = horizontal.y
	if grounded:
		state["air_jumps"] = 0
	else:
		v.y -= GRAVITY * delta
	if buttons & NetConst.BTN_JUMP:
		if grounded:
			v.y = JUMP_VELOCITY
		elif int(state.get("air_jumps", 0)) < int(stats.get("extra_jumps", 0.0)):
			v.y = JUMP_VELOCITY
			state["air_jumps"] = int(state.get("air_jumps", 0)) + 1
	body.velocity = v
	body.move_and_slide()
	state["grounded"] = body.is_on_floor()


## Shoulder point the camera orbits and shots start from (same on server and client).
static func aim_origin(pos: Vector3, yaw: float) -> Vector3:
	return pos + Vector3(0.0, 1.6, 0.0) + Basis(Vector3.UP, yaw) * Vector3(0.6, 0.0, 0.0)


static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## Yaw that faces from `from` to `to` (forward is -Z).
static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)
