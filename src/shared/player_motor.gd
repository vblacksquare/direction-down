class_name PlayerMotor
## Player movement step. Runs on the server (authoritative) and on the owning client (prediction),
## so it must depend only on the body state, the input frame and stats, and on the enemies' backs: a
## player lands on them and runs over a crowd as over a floor (BackField).

const GRAVITY := 24.0
const GROUND_ACCEL := 70.0
const AIR_ACCEL := 18.0
const SPRINT_MULT := 1.5
## Walking speed while crouching.
const CROUCH_MULT := 0.5
const FLOOR_SNAP := 0.3
const WINDUP_SPEED := 4.0  # how fast the hero keeps going while he plants his foot before a burst
## Used when no mod registers the "jump_height" stat.
const DEFAULT_JUMP_HEIGHT := 1.5
## A jump still starts from the ground this long after walking off a ledge.
const COYOTE_TIME := 0.12
## A jump pressed this long before landing happens on landing.
const JUMP_BUFFER := 0.12
# The slide ("slide" stat): landing with crouch held turns the fall into speed along the ground. It lasts
# while crouch stays held and fades to the crouching walk; a jump out of it carries the speed into the air.
# No cooldown: every landing can start one.
## Falling at least this fast (m/s) when touching the ground counts as a landing (a 0.33 m drop).
const SLIDE_MIN_FALL := 4.0
## Speed of a slide from a standstill, and the most a landing can make of a fall (a faster run keeps its own).
const SLIDE_MIN_SPEED := 9.0
const SLIDE_MAX_SPEED := 16.0
## How much of the fall's speed (m/s) goes into the slide.
const SLIDE_FALL_GAIN := 0.35
## Speed the slide loses per second.
const SLIDE_FRICTION := 6.0
## How fast the movement keys turn a slide, radians per second.
const SLIDE_TURN := 1.6
## Speed per second a jump out of a slide loses in the air while it is above the walking speed.
const CARRY_DRAG := 3.0
## An enemy's back this much higher than the feet is walked onto; a higher one takes a jump.
const BACK_STEP := 0.3

# The fog past the border of the map: the deeper, the slower, down to 0 at its full depth.
## Heading straight back to the map the fog leaves at least this share of the speed, so nobody gets stuck.
const FOG_RETURN := 0.4
## Fastest anything but a dash moves in the fog, before the fog takes its share (jumps and slides carry speed in).
const FOG_MAX_SPEED := 16.0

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
		# Which blow of the weapon's series was the last (next_blow()); -1 before the first.
		"combo": -1,
		# Horizontal velocity of the slide under way, zero when not sliding; carry: in the air with a
		# slide's speed (a jump out of it, or off a ledge).
		"slide_vel": Vector3.ZERO, "carry": false,
		# Crouched on the ground this frame (see crouching()): the others' clients draw it, weapons stay quiet.
		"crouching": false,
	}


const _REPLICATED := ["grounded", "air_jumps", "coyote_time", "jump_buffer", "stun_time", "slow_mult",
	"slow_time", "burst_time", "burst_vel", "burst_hover", "burst_wait", "invuln_time", "cap_speed", "cap_time",
	"slide_vel", "carry", "crouching", "combo"]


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


## Counts a weapon's combo: "combo" becomes the number of this blow (0 to `blows` - 1). The series only ever
## goes on to the next blow: no pause, miss, jump or dash starts it over. For AbilityDef.predict.
static func next_blow(state: Dictionary, blows: int) -> void:
	state["combo"] = (int(state["combo"]) + 1) % blows


## Forced horizontal movement at `speed` for `time` seconds (dash, slide...); `hover` also
## holds the height. The burst starts after `windup` seconds of a slow step (the push-off). For
## AbilityDef.predict.
static func burst(state: Dictionary, direction: Vector3, speed: float, time: float, hover: bool = false,
		windup: float = 0.0) -> void:
	state["burst_vel"] = Vector3(direction.x, 0.0, direction.z).normalized() * speed
	state["burst_time"] = time
	state["burst_hover"] = hover
	state["burst_wait"] = windup


## A dash or a slide carries the body: it has no hands for a swing (AbilityDef.swing).
static func carried(state: Dictionary) -> bool:
	return float(state["burst_time"]) > 0.0 or state["slide_vel"] != Vector3.ZERO


## Where the frame's movement keys point, or forward when none are pressed.
static func move_direction(frame: Array) -> Vector3:
	var move := Vector2(float(frame[1]), float(frame[2]))
	if move.length_squared() < 0.01:
		move = Vector2(0.0, -1.0)
	return Basis(Vector3.UP, float(frame[3])) * Vector3(move.x, 0.0, move.y).normalized()


## Take-off speed for the "jump_height" stat (metres the feet rise); 0 when jumping is taken away.
static func jump_velocity(stats: Dictionary) -> float:
	return sqrt(2.0 * GRAVITY * maxf(float(stats.get("jump_height", DEFAULT_JUMP_HEIGHT)), 0.0))


## Whether this frame crouches: crouch held on the ground, not stunned and not in a dash. Abilities.activate
## asks it before step() runs the frame (weapon attacks are refused crouched), so both go by the same answer.
static func crouching(state: Dictionary, frame: Array) -> bool:
	return int(frame[5]) & NetConst.BTN_CROUCH != 0 and bool(state.get("grounded", false)) \
		and float(state["stun_time"]) <= 0.0 and float(state["burst_time"]) <= 0.0


## state: see new_state(). `backs` returns the enemies' backs (BackField, or null); it is called only while
## the body is off the level's floor, so a crowd costs nothing to a player walking on the ground.
## map_half, fog_depth: half the side of the map and how deep the fog past it lets anyone (see fog_share()).
static func step(body: CharacterBody3D, frame: Array, stats: Dictionary, state: Dictionary, delta: float,
		backs: Callable = Callable(), map_half: float = INF, fog_depth: float = 1.0) -> void:
	state["crouching"] = crouching(state, frame)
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
	var aim := Vector2(wish.x, wish.z)
	var grounded: bool = state.get("grounded", false)
	var crouch := buttons & NetConst.BTN_CROUCH != 0
	var speed := float(stats.get("move_speed", 5.0)) * (1.0 + float(stats.get("move_speed_pct", 0.0)) / 100.0)
	if crouch and grounded:
		speed *= CROUCH_MULT
	elif buttons & NetConst.BTN_SPRINT and float(stats.get("sprint", 0.0)) > 0.0:
		speed *= SPRINT_MULT
	if float(state["slow_time"]) > 0.0:
		speed *= float(state["slow_mult"])
	if float(state["cap_time"]) > 0.0:
		speed = minf(speed, float(state["cap_speed"]))
	speed *= fog_share(body.position, aim, map_half, fog_depth)

	var bursting := float(state["burst_time"]) > 0.0
	var winding := bursting and float(state["burst_wait"]) > 0.0
	var slide: Vector3 = state["slide_vel"]
	# Letting go of crouch ends a slide; a jump or a ledge takes its speed into the air, a dash takes over.
	if slide != Vector3.ZERO and (not crouch or not grounded or bursting):
		state["carry"] = not grounded and not bursting
		slide = Vector3.ZERO
	var v := body.velocity
	var horizontal := Vector2(v.x, v.z)
	if slide != Vector3.ZERO:
		horizontal = _slide(slide, aim, delta)
		if horizontal.length() <= speed:
			slide = Vector3.ZERO  # down to the crouching walk
	elif state["carry"] and not grounded and horizontal.length() > speed:
		# The keys steer the carried speed, the air takes it away slowly.
		var fast := horizontal.length()
		var goal := aim * fast if aim.length_squared() > 0.0001 else horizontal
		horizontal = horizontal.move_toward(goal, AIR_ACCEL * delta).limit_length(maxf(fast - CARRY_DRAG * delta, speed))
	else:
		horizontal = horizontal.move_toward(aim * speed, (GROUND_ACCEL if grounded else AIR_ACCEL) * delta)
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
	# Speed the body brought along (a dash, a slide, a jump) does not carry it through the fog either.
	var going := Vector2(v.x, v.z)
	var share := fog_share(body.position, going, map_half, fog_depth)
	if share < 1.0:
		going = going * share if bursting else going.limit_length(FOG_MAX_SPEED * share)
		v.x = going.x
		v.z = going.y
	var fall := -v.y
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
	if slide != Vector3.ZERO:
		# A wall bends or stops it: the slide goes on with the speed it has left.
		slide = Vector3(body.velocity.x, 0.0, body.velocity.z)
		if slide.length() <= speed:
			slide = Vector3.ZERO
	if (body.is_on_floor() or on_back) and not grounded:
		state["carry"] = false
		if crouch and fall >= SLIDE_MIN_FALL and float(stats.get("slide", 0.0)) > 0.0 \
				and float(state["burst_time"]) <= 0.0:
			slide = _slide_start(body.velocity, fall, aim, yaw)
			body.velocity = Vector3(slide.x, body.velocity.y, slide.z)
	state["slide_vel"] = slide
	state["grounded"] = body.is_on_floor() or on_back


## Velocity of a slide that starts on landing: the way the body was going (else where the keys or the
## view point), as fast as it went plus part of the fall.
static func _slide_start(velocity: Vector3, fall: float, aim: Vector2, yaw: float) -> Vector3:
	var h := Vector2(velocity.x, velocity.z)
	var dir := h.normalized()
	if h.length() < 0.5:
		var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		dir = aim.normalized() if aim.length_squared() > 0.01 else Vector2(forward.x, forward.z)
	var fast := clampf(h.length() + fall * SLIDE_FALL_GAIN, SLIDE_MIN_SPEED, maxf(SLIDE_MAX_SPEED, h.length()))
	return Vector3(dir.x, 0.0, dir.y) * fast


## One step of a slide: it slows down, and the movement keys turn it a little.
static func _slide(slide: Vector3, aim: Vector2, delta: float) -> Vector2:
	var h := Vector2(slide.x, slide.z)
	var dir := h.normalized()
	if aim.length_squared() > 0.01:
		var turn := SLIDE_TURN * delta
		dir = dir.rotated(clampf(dir.angle_to(aim), -turn, turn))
	return dir * maxf(h.length() - SLIDE_FRICTION * delta, 0.0)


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


## The share of its speed the fog leaves a body at `pos` moving along `dir` (x, z): 1 inside the map, less with
## every metre past its border, 0 from `depth` metres on. Towards the map it is at least FOG_RETURN.
static func fog_share(pos: Vector3, dir: Vector2, map_half: float, depth: float) -> float:
	var out := Vector2(signf(pos.x) * maxf(absf(pos.x) - map_half, 0.0), signf(pos.z) * maxf(absf(pos.z) - map_half, 0.0))
	var outside := out.length()
	if outside <= 0.0:
		return 1.0
	var share := clampf(1.0 - outside / depth, 0.0, 1.0)
	var back := maxf(-dir.normalized().dot(out / outside), 0.0)
	return lerpf(share, maxf(share, FOG_RETURN), back)


## Shoulder point the camera orbits and shots start from (same on server and client).
static func aim_origin(pos: Vector3, yaw: float) -> Vector3:
	return pos + Vector3(0.0, 1.6, 0.0) + Basis(Vector3.UP, yaw) * Vector3(0.6, 0.0, 0.0)


static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## Yaw that faces from `from` to `to` (forward is -Z).
static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)
