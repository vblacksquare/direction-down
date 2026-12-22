class_name PlayerMotor
## Player movement step. Runs on the server (authoritative) and on the owning client (prediction),
## so it must depend only on the body state, the input frame and stats, and on the enemies' backs: a
## player lands on them and runs over a crowd as over a floor (BackField).

const GRAVITY := 24.0
const GROUND_ACCEL := 70.0
const AIR_ACCEL := 18.0
const SPRINT_MULT := 1.5
const FLOOR_SNAP := 0.3
const WINDUP_SPEED := 4.0  # how fast the hero keeps going while he plants his foot before a burst
## Used when no mod registers the "jump_height" stat.
const DEFAULT_JUMP_HEIGHT := 1.5
## A jump still starts from the ground this long after walking off a ledge.
const COYOTE_TIME := 0.12
## A jump pressed this long before landing happens on landing.
const JUMP_BUFFER := 0.12
## An enemy's back this much higher than the feet is walked onto; a higher one takes a jump.
const BACK_STEP := 0.3

const _TIMERS := ["stun_time", "slow_time", "burst_time", "invuln_time", "coyote_time", "jump_buffer", "cap_time"]


## Fresh movement state. Everything movement depends on besides position, velocity and stats lives
## here and is replicated, so the owning client predicts stuns, slows and ability moves exactly.
static func new_state() -> Dictionary:
	return {
		"grounded": false, "air_jumps": 0,
		"coyote_time": 0.0, "jump_buffer": 0.0,
		"stun_time": 0.0,
		"slow_mult": 1.0, "slow_time": 0.0,
		"burst_time": 0.0, "burst_vel": Vector3.ZERO, "burst_hover": false, "burst_wait": 0.0,
		"invuln_time": 0.0, "cap_speed": 0.0, "cap_time": 0.0,
	}


const _REPLICATED := ["grounded", "air_jumps", "coyote_time", "jump_buffer", "stun_time", "slow_mult",
	"slow_time", "burst_time", "burst_vel", "burst_hover", "burst_wait", "invuln_time", "cap_speed", "cap_time"]


static func pack_state(state: Dictionary) -> Array:
	return _REPLICATED.map(func(k: String) -> Variant: return state[k])


static func unpack_state(state: Dictionary, packed: Array) -> void:
	for i in _REPLICATED.size():
		state[_REPLICATED[i]] = packed[i]


## Holds the walking speed down to at most `speed` for `time` seconds (a weapon swing is made at a walk).
## For AbilityDef.predict.
static func limit_speed(state: Dictionary, speed: float, time: float) -> void:
	state["cap_speed"] = speed
	state["cap_time"] = time


## Forced horizontal movement at `speed` for `time` seconds (dash, slide...); `hover` also
## holds the height. The burst starts after `windup` seconds of a slow step (the push-off). For
## AbilityDef.predict.
static func burst(state: Dictionary, direction: Vector3, speed: float, time: float, hover: bool = false,
		windup: float = 0.0) -> void:
	state["burst_vel"] = Vector3(direction.x, 0.0, direction.z).normalized() * speed
	state["burst_time"] = time
	state["burst_hover"] = hover
	state["burst_wait"] = windup


## Where the frame's movement keys point, or forward when none are pressed.
static func move_direction(frame: Array) -> Vector3:
	var move := Vector2(float(frame[1]), float(frame[2]))
	if move.length_squared() < 0.01:
		move = Vector2(0.0, -1.0)
	return Basis(Vector3.UP, float(frame[3])) * Vector3(move.x, 0.0, move.y).normalized()


## Take-off speed for the "jump_height" stat (metres the feet rise); 0 when jumping is taken away.
static func jump_velocity(stats: Dictionary) -> float:
	return sqrt(2.0 * GRAVITY * maxf(float(stats.get("jump_height", DEFAULT_JUMP_HEIGHT)), 0.0))


## state: see new_state(). `backs` returns the enemies' backs (BackField, or null); it is called only while
## the body is off the level's floor, so a crowd costs nothing to a player walking on the ground.
static func step(body: CharacterBody3D, frame: Array, stats: Dictionary, state: Dictionary, delta: float,
		backs: Callable = Callable()) -> void:
	var buttons := int(frame[5])
	var yaw := float(frame[3])
	var move := Vector2(float(frame[1]), float(frame[2])).limit_length(1.0)
	if float(state["stun_time"]) > 0.0:
		move = Vector2.ZERO
		buttons = 0
		state["burst_time"] = 0.0
		state["burst_wait"] = 0.0
		state["jump_buffer"] = 0.0
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y)
	var speed := float(stats.get("move_speed", 5.0)) * (1.0 + float(stats.get("move_speed_pct", 0.0)) / 100.0)
	if buttons & NetConst.BTN_SPRINT and float(stats.get("sprint", 0.0)) > 0.0:
		speed *= SPRINT_MULT
	if float(state["slow_time"]) > 0.0:
		speed *= float(state["slow_mult"])
	if float(state["cap_time"]) > 0.0:
		speed = minf(speed, float(state["cap_speed"]))

	var grounded: bool = state.get("grounded", false)
	var bursting := float(state["burst_time"]) > 0.0
	var winding := bursting and float(state["burst_wait"]) > 0.0
	var v := body.velocity
	var horizontal := Vector2(v.x, v.z).move_toward(
		Vector2(wish.x, wish.z) * speed, (GROUND_ACCEL if grounded else AIR_ACCEL) * delta)
	v.x = horizontal.x
	v.z = horizontal.y
	if grounded:
		state["air_jumps"] = 0
		state["coyote_time"] = COYOTE_TIME
	else:
		v.y -= GRAVITY * delta
	var pressed := buttons & NetConst.BTN_JUMP != 0
	if pressed:
		state["jump_buffer"] = JUMP_BUFFER
	# A hovering burst (dash) holds the height: a jump pressed during it waits in the buffer.
	if (pressed or float(state["jump_buffer"]) > 0.0) and not (bursting and state["burst_hover"]):
		v = _jump(v, pressed, stats, state, grounded)
	if bursting:
		var burst_vel: Vector3 = state["burst_vel"]
		if winding:
			burst_vel = burst_vel.limit_length(WINDUP_SPEED)
		v.x = burst_vel.x
		v.z = burst_vel.z
		if state["burst_hover"]:
			v.y = 0.0
	body.velocity = v
	# move_and_slide snaps to the floor according to where its own previous call ended. A replay
	# after a server correction starts from another state, so go by the replicated one instead:
	# otherwise the first replayed step disagrees with the server and a jump right after it is lost.
	body.floor_snap_length = FLOOR_SNAP if grounded else 0.0
	var start_y := body.position.y
	body.move_and_slide()
	if grounded and body.velocity.y <= 0.0 and not body.is_on_floor():
		body.apply_floor_snap()
	# Off the floor and not rising: onto a back the feet came down on (or stay on, within the snap).
	var on_back := false
	if backs.is_valid() and body.velocity.y <= 0.0 and not body.is_on_floor():
		var field: BackField = backs.call()
		if field != null:
			var top := field.top_at(body.position.x, body.position.z)
			if top <= maxf(start_y, body.position.y) + BACK_STEP \
					and top >= body.position.y - (FLOOR_SNAP if grounded else 0.0):
				body.position.y = top
				body.velocity.y = 0.0
				on_back = true
	for timer: String in _TIMERS:
		# During the push-off its own timer runs instead of the burst's.
		var t := "burst_wait" if winding and timer == "burst_time" else timer
		state[t] = maxf(float(state[t]) - delta, 0.0)
	if bursting and float(state["burst_time"]) <= 0.0:
		var after := Vector2(body.velocity.x, body.velocity.z).limit_length(speed)
		body.velocity = Vector3(after.x, body.velocity.y, after.y)
	state["grounded"] = body.is_on_floor() or on_back


## Jumps from the ground (or just after leaving it) for a press or a buffered one. Air jumps happen
## only on the press itself: a press that finds no jump left waits in the buffer for the ground.
static func _jump(v: Vector3, pressed: bool, stats: Dictionary, state: Dictionary, grounded: bool) -> Vector3:
	var up := jump_velocity(stats)
	if up <= 0.0:
		state["jump_buffer"] = 0.0
	elif grounded or float(state["coyote_time"]) > 0.0:
		v.y = up
		state["coyote_time"] = 0.0
		state["jump_buffer"] = 0.0
	elif pressed and int(state["air_jumps"]) < int(stats.get("extra_jumps", 0.0)):
		v.y = up
		state["air_jumps"] = int(state["air_jumps"]) + 1
		state["jump_buffer"] = 0.0
	return v


## Shoulder point the camera orbits and shots start from (same on server and client).
static func aim_origin(pos: Vector3, yaw: float) -> Vector3:
	return pos + Vector3(0.0, 1.6, 0.0) + Basis(Vector3.UP, yaw) * Vector3(0.6, 0.0, 0.0)


static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## Yaw that faces from `from` to `to` (forward is -Z).
static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)
