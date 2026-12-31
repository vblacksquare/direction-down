class_name PlayerMotor
## Player movement step. Runs on the server (authoritative) and on the owning client (prediction),
## so it must depend only on the body state, the input frame and stats, and on the enemies' backs: a
## player lands on them and runs over a crowd as over a floor (BackField).

const GRAVITY := 24.0
const GROUND_ACCEL := 70.0
const AIR_ACCEL := 18.0
const SPRINT_MULT := 1.5
## The walk turns into the run by itself after this long on the move, seconds (the sprint button skips the wait).
const AUTO_RUN_DELAY := 0.7
## Standing still uses that time up this many times faster than moving gains it, so changing keys costs little.
const AUTO_RUN_FORGET := 4.0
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
# The slide ("slide" stat): landing with crouch held turns the fall into speed along the ground. It speeds up
# first, then lasts while crouch stays held and fades to the crouching walk. Its speed outlives it ("carry"):
# a jump takes it into the air, and letting go of crouch runs it out along the ground.
# After a slide the next one has to wait SLIDE_REST, so hopping from slide to slide gains nothing.
# "slide_duration_pct" makes it take that much longer to lose its speed. With "slide_invulnerable" the body is
# invulnerable while it slides, and the next slide then waits at least as long as this one lasted: however
# long the slides get, they never cover more than half of the time.
## Falling at least this fast (m/s) when touching the ground counts as a landing (a 0.33 m drop).
const SLIDE_MIN_FALL := 4.0
## Speed a slide from a standstill reaches, and the most a landing can make of a fall (a faster run keeps its own).
const SLIDE_MIN_SPEED := 9.0
const SLIDE_MAX_SPEED := 16.0
## How much of the fall's speed (m/s) goes into the slide.
const SLIDE_FALL_GAIN := 0.45
## Speed a slide from a standstill starts with; it gains the rest at SLIDE_ACCEL per second.
const SLIDE_START_SPEED := 3.0
const SLIDE_ACCEL := 14.0
## Speed the slide loses per second once it has sped up.
const SLIDE_FRICTION := 3.5
## How fast the movement keys turn a slide, radians per second.
const SLIDE_TURN := 1.6
## Speed per second a slide's speed loses after the slide, while it is above the walking speed: in the air
## and on the ground.
const CARRY_DRAG := 1.5
const CARRY_GROUND_DRAG := 12.0
## No landing starts a slide this long after the last one ended (two plain jumps in a row).
const SLIDE_REST := 1.5
# The bunny hop: a jump right on landing, moving on and not crouched, adds a little speed.
## A jump this long after landing still counts (one pressed up to JUMP_BUFFER before it does too).
const HOP_WINDOW := 0.1
const HOP_GAIN := 1.8
## Hops speed the body up to this many times its walking or sprinting speed; a faster one keeps its own.
const HOP_MAX_MULT := 1.4
## An enemy's back this much higher than the feet is walked onto; a higher one takes a jump.
const BACK_STEP := 0.3
## In the air, moving on, the hero pulls himself up onto a back at most this much higher than his feet (a jump
## reaches a golem's shoulders, not its back), at BACK_CLIMB_SPEED m/s.
const BACK_REACH := 1.05
const BACK_CLIMB_SPEED := 6.0

# Flight ("flight" stat): off the ground the body hangs in the air instead of falling. The jump key held takes it up,
# crouch down; it neither crouches nor slides. A stun drops it.
## How fast it climbs and sinks, m/s, and how fast its speed changes in the air, m/s per second.
const FLIGHT_CLIMB := 6.0
const FLIGHT_SINK := 8.0
const FLIGHT_ACCEL := 30.0
## It climbs no higher than this over what is under it, metres; higher up, or over nothing at all, it sinks slowly.
const FLIGHT_CEILING := 12.0
const FLIGHT_SETTLE := 2.0
## With the "flight_over_land" stat the ceiling is measured from the highest ground of the map instead (motor.land_top,
## buildings do not count). This far over that ceiling is no longer the level but the ship, where it goes by what is under it.
const FLIGHT_ELSEWHERE := 100.0

# The fog past the border of the map: the deeper, the slower, down to 0 at its full depth.
## Heading straight back to the map the fog leaves at least this share of the speed, so nobody gets stuck.
const FOG_RETURN := 0.4
## Fastest anything but a dash moves in the fog, before the fog takes its share (jumps and slides carry speed in).
const FOG_MAX_SPEED := 16.0

## The numbers above that a mod may change: for everybody with ModApi.movement (Content.movement), or for one body with a
## stat of the same name, which then wins. See tuned().
const TUNING := {
	"gravity": GRAVITY, "ground_accel": GROUND_ACCEL, "air_accel": AIR_ACCEL, "sprint_mult": SPRINT_MULT,
	"auto_run_delay": AUTO_RUN_DELAY,
	"flight_climb": FLIGHT_CLIMB, "flight_sink": FLIGHT_SINK, "flight_accel": FLIGHT_ACCEL,
	"flight_ceiling": FLIGHT_CEILING, "crouch_mult": CROUCH_MULT, "coyote_time": COYOTE_TIME, "jump_buffer": JUMP_BUFFER,
	"slide_min_fall": SLIDE_MIN_FALL, "slide_min_speed": SLIDE_MIN_SPEED, "slide_max_speed": SLIDE_MAX_SPEED,
	"slide_fall_gain": SLIDE_FALL_GAIN, "slide_start_speed": SLIDE_START_SPEED, "slide_accel": SLIDE_ACCEL,
	"slide_friction": SLIDE_FRICTION, "slide_turn": SLIDE_TURN, "slide_rest": SLIDE_REST,
	"carry_drag": CARRY_DRAG, "carry_ground_drag": CARRY_GROUND_DRAG,
	"hop_window": HOP_WINDOW, "hop_gain": HOP_GAIN, "hop_max_mult": HOP_MAX_MULT,
}

const _TIMERS := ["stun_time", "slow_time", "burst_time", "invuln_time", "coyote_time", "jump_buffer", "cap_time",
	"slide_rest", "hop_time"]


## Fresh movement state. Everything movement depends on besides position, velocity and stats lives
## here and is replicated, so the owning client predicts stuns, slows and ability moves exactly.
static func new_state() -> Dictionary:
	var state := {
		"grounded": false, "air_jumps": 0,
		"coyote_time": 0.0, "jump_buffer": 0.0,
		"stun_time": 0.0,
		"slow_mult": 1.0, "slow_time": 0.0,
		"burst_time": 0.0, "burst_vel": Vector3.ZERO, "burst_hover": false, "burst_wait": 0.0,
		"invuln_time": 0.0, "cap_speed": 0.0, "cap_time": 0.0,
		# Which blow of the weapon's series was the last (next_blow()); -1 before the first.
		"combo": -1,
		# Horizontal velocity of the slide under way, zero when not sliding; slide_push: speed it has yet to
		# gain; carry: still going with a slide's speed after it (jumped out of it, or let go of crouch).
		"slide_vel": Vector3.ZERO, "slide_push": 0.0, "carry": false,
		# Time until a landing can start a slide again.
		"slide_rest": 0.0,
		# How long the slide under way has lasted.
		"slide_time": 0.0,
		# Time left since the landing in which a jump is a bunny hop.
		"hop_time": 0.0,
		# How long the body has been on the move, up to "auto_run_delay": then it runs.
		"run_time": 0.0,
		# Crouched on the ground this frame (see crouching()): the others' clients draw it, weapons stay quiet.
		"crouching": false,
		# It holds a place of the finale (Evacuation): the keys do nothing to it.
		"holding": false,
		# The share of its speed a drawn weapon leaves (Abilities.move_mult). Set before every step, so never sent.
		"aim_mult": 1.0,
		# The share of its speed the ground leaves (Level.ground_mult: water of a tide). Set before every step as well.
		"ground_mult": 1.0,
		# The highest ground of the map (LevelGenerator.Layout.land_top). Set before every step as well.
		"land_top": 0.0,
		# Carried by a current, m/s (World.current_at). Set before every step, so never sent.
		"drift": Vector3.ZERO,
		# How fast this body's own time runs (Player.time_rate): `delta` is already that much. Set before every step too.
		"time_rate": 1.0,
		# What a body that runs on walls holds on to, and its leap (SurfaceWalk); empty for all others.
		"grip": [],
		"on_back": false,  # it stands on an enemy's back, and is carried along (BackField)
		"back_ride": Vector3.ZERO,  # how that back moves: the body's own velocity is over it
		# On a moving platform, or just off one (PlatformRide); empty for all others.
		"ride": [],
		# The server's clock at the input of the step (Platforms.input_time). Set before every step, so never sent.
		"time": 0.0,
	}
	state.merge(Content.motor_state)
	return state


const _REPLICATED := ["grounded", "air_jumps", "coyote_time", "jump_buffer", "stun_time", "slow_mult",
	"slow_time", "burst_time", "burst_vel", "burst_hover", "burst_wait", "invuln_time", "cap_speed", "cap_time",
	"slide_vel", "slide_push", "slide_rest", "slide_time", "hop_time", "carry", "crouching", "combo", "run_time",
	"grip", "on_back", "back_ride", "ride", "holding"]


## The names of everything replicated: the game's, then what mods added (ModApi.motor_state), by name, so the order the
## mods were loaded in does not matter.
static func _fields() -> Array:
	return _REPLICATED + Content.motor_fields


## One of TUNING for a body with these stats.
static func tuned(stats: Dictionary, key: String) -> float:
	var v := float(stats.get(key, Content.movement.get(key, TUNING[key])))
	return v * Dials.of("gravity") if key == "gravity" else v


## Identifies the replicated layout, for the join handshake: builds that disagree on it would read each
## other's snapshots at the wrong indices. Without the mods' fields: a different mod is told apart by its own check.
static func layout_signature() -> int:
	return hash(_REPLICATED)


static func pack_state(state: Dictionary) -> Array:
	return _fields().map(func(k: String) -> Variant: return state[k])


static func unpack_state(state: Dictionary, packed: Array) -> void:
	var fields := _fields()
	for i in fields.size():
		state[fields[i]] = packed[i]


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


## The keys down() knows, by name.
const KEYS := {"jump": NetConst.BTN_JUMP_HELD, "jump_pressed": NetConst.BTN_JUMP, "sprint": NetConst.BTN_SPRINT,
	"crouch": NetConst.BTN_CROUCH, "reload": NetConst.BTN_RELOAD, "interact": NetConst.BTN_INTERACT_HELD,
	"interact_pressed": NetConst.BTN_INTERACT}


## Whether a key of the game's is down in an input frame: "jump", "sprint", "crouch", "reload", "interact";
## "jump_pressed" and "interact_pressed" only in the frame of the press. A mod's own key: ActionDef.pressed().
static func down(frame: Array, key: String) -> bool:
	if not KEYS.has(key):
		push_error("PlayerMotor.down: no key \"%s\", there are %s" % [key, ", ".join(KEYS.keys())])
		return false
	return int(frame[NetConst.F_BUTTONS]) & int(KEYS[key]) != 0


## Where the frame's movement keys point, or forward when none are pressed.
static func move_direction(frame: Array) -> Vector3:
	var move := Vector2(float(frame[1]), float(frame[2]))
	if move.length_squared() < 0.01:
		move = Vector2(0.0, -1.0)
	return Basis(Vector3.UP, float(frame[3])) * Vector3(move.x, 0.0, move.y).normalized()


## Take-off speed for the "jump_height" stat (metres the feet rise); 0 when jumping is taken away.
static func jump_velocity(stats: Dictionary) -> float:
	return sqrt(2.0 * tuned(stats, "gravity") * maxf(float(stats.get("jump_height", DEFAULT_JUMP_HEIGHT)), 0.0))


## Whether this frame crouches: crouch held on the ground, not stunned and not in a dash. Abilities.activate
## asks it before step() runs the frame (weapon attacks are refused crouched), so both go by the same answer.
## A body that flies never does.
static func crouching(state: Dictionary, frame: Array, stats: Dictionary = {}) -> bool:
	return int(frame[5]) & NetConst.BTN_CROUCH != 0 and not flies(stats) and bool(state.get("grounded", false)) \
		and not state.get("holding", false) and float(state["stun_time"]) <= 0.0 and float(state["burst_time"]) <= 0.0


static func flies(stats: Dictionary) -> bool:
	return float(stats.get("flight", 0.0)) > 0.0


## Vertical speed of a body in flight after this step: the keys take it up and down, without them it holds its height.
static func _fly(body: CharacterBody3D, fall: float, buttons: int, stats: Dictionary, state: Dictionary, delta: float) -> float:
	var goal := 0.0
	if buttons & NetConst.BTN_CROUCH:
		goal = -tuned(stats, "flight_sink")
	elif buttons & NetConst.BTN_JUMP_HELD:
		goal = tuned(stats, "flight_climb")
	if goal >= 0.0 and _too_high(body, stats, state):
		goal = -FLIGHT_SETTLE
	return move_toward(fall, goal, tuned(stats, "flight_accel") * delta)


static func _too_high(body: CharacterBody3D, stats: Dictionary, state: Dictionary) -> bool:
	var ceiling := tuned(stats, "flight_ceiling")
	if float(stats.get("flight_over_land", 0.0)) > 0.0:
		var over := body.position.y - float(state.get("land_top", 0.0)) - ceiling
		if over < FLIGHT_ELSEWHERE:
			return over >= 0.0
	var from := body.position + Vector3.UP * 0.5
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (ceiling + 0.5), 1)
	return body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## state: see new_state(). `backs` returns the enemies' backs (BackField, or null); it is called only while
## the body is off the level's floor or on a back, so a crowd costs nothing to a player walking on the ground
## (but for one that walks on its legs over whatever is there, SurfaceWalk).
## map_half, fog_depth: half the side of the map and how deep the fog past it lets anyone (see fog_share()).
static func step(body: CharacterBody3D, frame: Array, stats: Dictionary, state: Dictionary, delta: float,
		backs: Callable = Callable(), map_half: float = INF, fog_depth: float = 1.0) -> void:
	state["crouching"] = crouching(state, frame, stats)
	# Mods take part with the same arguments: they run on the server and in the owning client's prediction alike. A dead
	# body only falls.
	var hooked: bool = body.get("alive") != false
	# Who holds a place stands as if stunned, and nothing of a mod's moves them either.
	var held: bool = hooked and state.get("holding", false)
	if hooked and not held and Hooks.has_handlers("move.before"):
		var ctx := {"body": body, "frame": frame, "stats": stats, "motor": state, "delta": delta, "cancel": false,
			"time": state.get("time", 0.0)}
		if Hooks.emit("move.before", ctx).cancel:
			_run_timers(state, delta, false)
			_moved(body, frame, stats, state, delta)
			return
	var buttons := int(frame[5])
	var yaw := float(frame[3])
	var move := Vector2(float(frame[1]), float(frame[2])).limit_length(1.0)
	var stunned := float(state["stun_time"]) > 0.0 or held
	if stunned:
		move = Vector2.ZERO
		buttons = 0
		state["burst_time"] = 0.0
		state["burst_wait"] = 0.0
		state["jump_buffer"] = 0.0
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y)
	var aim := Vector2(wish.x, wish.z)
	var grounded: bool = state.get("grounded", false)
	# A stunned or dead body falls like any other.
	var flying := flies(stats) and hooked and not stunned
	var crouch := buttons & NetConst.BTN_CROUCH != 0 and not flies(stats)
	var speed := float(stats.get("move_speed", 5.0)) * (1.0 + float(stats.get("move_speed_pct", 0.0)) / 100.0) \
		* Dials.of("player_speed")
	if crouch and grounded:
		speed *= tuned(stats, "crouch_mult")
	var walk := speed
	var run_delay := tuned(stats, "auto_run_delay")
	var on_the_move := float(state["run_time"]) + (delta if aim != Vector2.ZERO else -delta * AUTO_RUN_FORGET)
	state["run_time"] = clampf(on_the_move, 0.0, run_delay) if not stunned else 0.0
	var running := buttons & NetConst.BTN_SPRINT != 0 or float(state["run_time"]) >= run_delay
	if running and not (crouch and grounded) and float(stats.get("sprint", 0.0)) > 0.0:
		speed *= tuned(stats, "sprint_mult") * (1.0 + float(stats.get("sprint_pct", 0.0)) / 100.0)
	if float(state["slow_time"]) > 0.0:
		speed *= float(state["slow_mult"])
	speed *= float(state.get("aim_mult", 1.0))
	speed *= float(state.get("ground_mult", 1.0))
	# What the legs do with no air speed: with no key held, momentum above it is carried, not braked.
	var legs := speed
	# "air_speed_pct": off the ground the keys carry this much faster. A wall walker on its wall is on the ground.
	if not grounded and not flies(stats):
		speed *= 1.0 + float(stats.get("air_speed_pct", 0.0)) / 100.0
	if float(state["cap_time"]) > 0.0:
		speed = minf(speed, float(state["cap_speed"]))
		legs = minf(legs, float(state["cap_speed"]))
	var unfogged := speed
	speed *= fog_share(body.position, aim, map_half, fog_depth)
	# The walking part of it, slowed down alike.
	walk = minf(walk * float(state["slow_mult"] if float(state["slow_time"]) > 0.0 else 1.0) \
		* float(state.get("aim_mult", 1.0)), speed)
	if SurfaceWalk.step(body, frame, wish, speed, buttons, stats, state, delta, hooked, backs if hooked else Callable()):
		_run_timers(state, delta, false)
		if hooked:
			_moved(body, frame, stats, state, delta)
		return
	grounded = state["grounded"]  # it may have let go of a wall just now

	var bursting := float(state["burst_time"]) > 0.0
	var winding := bursting and float(state["burst_wait"]) > 0.0
	var slide: Vector3 = state["slide_vel"]
	var push := float(state["slide_push"])
	# Letting go of crouch or leaving the ground ends a slide but keeps its speed; a dash takes over.
	if slide != Vector3.ZERO and (not crouch or not grounded or bursting):
		state["carry"] = not bursting
		slide = Vector3.ZERO
	# On the ground a stun stops the body at once, and a weapon swing holds it to a walk.
	if held or (grounded and (stunned or float(state["cap_time"]) > 0.0)):
		state["carry"] = false
	var v := body.velocity
	var horizontal := Vector2(v.x, v.z)
	if slide != Vector3.ZERO:
		var friction := tuned(stats, "slide_friction") / (1.0 + float(stats.get("slide_duration_pct", 0.0)) / 100.0)
		horizontal = _slide(slide, aim, push, friction, stats, delta)
		push = maxf(push - tuned(stats, "slide_accel") * delta, 0.0)
		if push <= 0.0 and horizontal.length() <= speed:
			slide = Vector3.ZERO  # down to the crouching walk
	elif state["carry"] and horizontal.length() > (legs if aim == Vector2.ZERO else unfogged):
		# Above what the legs do without the fog: the fog's share only falls with every metre, so a speed measured
		# against it would stay "carried" for ever and drift a body with no keys held out to the end of the fog.
		# The keys steer the carried speed; the air takes it away slowly, the ground faster.
		var fast := horizontal.length()
		var goal := aim * fast if aim.length_squared() > 0.0001 else horizontal
		var drag := tuned(stats, "carry_ground_drag") if grounded else tuned(stats, "carry_drag")
		horizontal = horizontal.move_toward(goal, (tuned(stats, "ground_accel") if grounded else tuned(stats, "air_accel")) * delta) \
			.limit_length(maxf(fast - drag * delta, speed if aim != Vector2.ZERO else minf(speed, legs)))
	else:
		if grounded:
			state["carry"] = false
		var accel := tuned(stats, "ground_accel") if grounded else tuned(stats, "flight_accel" if flying else "air_accel")
		horizontal = _speed_up(horizontal, aim * speed, walk, accel, float(stats.get("speed_up_time", 0.0)), delta)
	v.x = horizontal.x
	v.z = horizontal.y
	if grounded:
		state["air_jumps"] = 0
		state["coyote_time"] = 0.0 if flying else tuned(stats, "coyote_time")
	elif flying:
		v.y = _fly(body, v.y, buttons, stats, state, delta)
		state["jump_buffer"] = 0.0
	else:
		v.y -= tuned(stats, "gravity") * delta
	var pressed := buttons & NetConst.BTN_JUMP != 0 and (grounded or not flying)
	if pressed:
		state["jump_buffer"] = tuned(stats, "jump_buffer")
	# A hovering burst (dash) holds the height: a jump pressed during it waits in the buffer.
	if (pressed or float(state["jump_buffer"]) > 0.0) and not (bursting and state["burst_hover"]):
		v = _jump(v, pressed, stats, state, grounded)
		if grounded and v.y > 0.0 and float(state["hop_time"]) > 0.0 and not crouch and slide == Vector3.ZERO \
				and aim.dot(horizontal) > 0.0:
			var hop := maxf(minf(horizontal.length() + tuned(stats, "hop_gain"), speed * tuned(stats, "hop_max_mult")), horizontal.length())
			v.x *= hop / horizontal.length()
			v.z *= hop / horizontal.length()
			state["carry"] = true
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
	if hooked and not held and Hooks.has_handlers("move.velocity"):
		v = Hooks.emit("move.velocity", {"body": body, "frame": frame, "stats": stats, "motor": state, "delta": delta,
			"velocity": v, "time": state.get("time", 0.0)}).velocity
	var fall := -v.y
	body.velocity = v
	# Stood on an enemy: it takes the body along first, so that what follows is the body's own movement on it.
	if hooked and backs.is_valid() and state["on_back"]:
		carry(body, backs, delta)
	# move_and_slide snaps to the floor according to where its own previous call ended. A replay
	# after a server correction starts from another state, so go by the replicated one instead:
	# otherwise the first replayed step disagrees with the server and a jump right after it is lost.
	body.floor_snap_length = FLOOR_SNAP if grounded else 0.0
	var start_y := body.position.y
	var was := SurfaceWalk.middle(body)
	# It moves by the engine's own step: a body whose time runs faster or slower covers as much more or less ground.
	var pace := float(state.get("time_rate", 1.0))
	if pace != 1.0:
		body.velocity *= pace
	body.move_and_slide()
	if pace != 1.0:
		body.velocity /= pace
	# A current of the sea carries the body along, beside what it walks: not part of its velocity, so that it neither
	# builds up nor outlives the current. A dash holds against it.
	var drift: Vector3 = state.get("drift", Vector3.ZERO)
	if drift != Vector3.ZERO and not bursting:
		var carried := body.move_and_collide(drift * delta * pace)
		if carried != null:
			body.move_and_collide(carried.get_remainder().slide(carried.get_normal()))
	if grounded and body.velocity.y <= 0.0 and not body.is_on_floor():
		body.apply_floor_snap()
	SurfaceWalk.after_step(body, was, stats, state)
	# Off the floor: onto a back the feet came down on (or stay on, within the snap), or up one whose side they are at.
	var on_back := false
	if backs.is_valid() and not body.is_on_floor():
		var field: BackField = backs.call()
		if field != null:
			var feet := body.position.y
			var top := field.top_at(body.position.x, body.position.z, maxf(start_y, feet) + BACK_REACH)
			var rising := body.velocity.y > 0.0
			if not rising and top <= maxf(start_y, feet) + BACK_STEP and top >= feet - (FLOOR_SNAP if grounded else 0.0):
				body.position.y = top
				body.velocity.y = 0.0
				on_back = true
			# Moving into one the jump alone would not clear, he pulls himself up it.
			elif not grounded and not bursting and aim != Vector2.ZERO and top > feet and top <= feet + BACK_REACH \
					and (not rising or feet + v.y * v.y / (2.0 * maxf(tuned(stats, "gravity"), 0.1)) < top):
				body.velocity.y = 0.0
				body.move_and_collide(Vector3(0.0, minf(top - feet, BACK_CLIMB_SPEED * delta), 0.0))
	_run_timers(state, delta, winding)
	if bursting and float(state["burst_time"]) <= 0.0:
		var after := Vector2(body.velocity.x, body.velocity.z).limit_length(speed)
		body.velocity = Vector3(after.x, body.velocity.y, after.y)
	if slide != Vector3.ZERO:
		# A wall bends or stops it: the slide goes on with the speed it has left.
		slide = Vector3(body.velocity.x, 0.0, body.velocity.z)
		if slide.length() <= (0.1 if push > 0.0 else speed):
			slide = Vector3.ZERO
	if (body.is_on_floor() or on_back) and not grounded:
		state["hop_time"] = tuned(stats, "hop_window")
		if crouch and fall >= tuned(stats, "slide_min_fall") and float(stats.get("slide", 0.0)) > 0.0 \
				and float(state["burst_time"]) <= 0.0 and float(state["slide_rest"]) <= 0.0:
			state["carry"] = false
			slide = _slide_start(body.velocity, aim, yaw, stats)
			push = _slide_push(body.velocity, slide.length(), fall, stats)
			body.velocity = Vector3(slide.x, body.velocity.y, slide.z)
	var slide_time := float(state["slide_time"]) + delta if slide != Vector3.ZERO else 0.0
	state["slide_time"] = slide_time
	if slide != Vector3.ZERO:
		var rest := tuned(stats, "slide_rest")
		if float(stats.get("slide_invulnerable", 0.0)) > 0.0:
			# Lasts until the next step's timers: exactly as long as the body slides.
			state["invuln_time"] = maxf(float(state["invuln_time"]), delta)
			rest = maxf(rest, slide_time)
		state["slide_rest"] = rest  # runs from the slide's last step
	state["slide_vel"] = slide
	state["slide_push"] = push if slide != Vector3.ZERO else 0.0
	state["grounded"] = body.is_on_floor() or on_back
	if backs.is_valid() and (on_back or state["on_back"]):
		step_off_or_on(body, backs, state, on_back)
	if hooked:
		_moved(body, frame, stats, state, delta)


## A body's velocity is over what it stands on: coming onto a back it loses the back's speed, so that it does not run
## on at both, and leaving it (a jump, a walk off the rim) takes that speed along.
static func step_off_or_on(body: CharacterBody3D, backs: Callable, state: Dictionary, on_back: bool) -> void:
	var ride: Vector3 = state["back_ride"]
	if on_back:
		var field: BackField = backs.call()
		ride = field.velocity_at(body.position, BACK_STEP, FLOOR_SNAP) if field != null else Vector3.ZERO
		ride.y = 0.0
		if not state["on_back"]:
			body.velocity -= ride
	else:
		body.velocity += ride
		ride = Vector3.ZERO
	state["on_back"] = on_back
	state["back_ride"] = ride


## Takes a body that stands on an enemy's back along with it for one step.
static func carry(body: CharacterBody3D, backs: Callable, delta: float) -> void:
	var field: BackField = backs.call()
	if field == null:
		return
	var move := field.velocity_at(body.position, BACK_STEP, FLOOR_SNAP) * delta
	if move != Vector3.ZERO:
		body.move_and_collide(move)


## One step from the velocity `from` towards `goal`. With `time` ("speed_up_time" stat) speed is gained gradually: that
## many seconds from a standstill to the `walk`, and as many again from there to the run. Braking and turning stay quick.
static func _speed_up(from: Vector2, goal: Vector2, walk: float, accel: float, time: float, delta: float) -> Vector2:
	var to := from.move_toward(goal, accel * delta)
	var had := from.length()
	if time <= 0.0 or to.length() <= had:
		return to
	var gain := walk if had < walk else goal.length() - walk
	return to.limit_length(had + maxf(gain, 0.0) / time * delta)


static func _run_timers(state: Dictionary, delta: float, winding: bool) -> void:
	for timer: String in _TIMERS:
		# During the push-off its own timer runs instead of the burst's.
		var t := "burst_wait" if winding and timer == "burst_time" else timer
		state[t] = maxf(float(state[t]) - delta, 0.0)


static func _moved(body: CharacterBody3D, frame: Array, stats: Dictionary, state: Dictionary, delta: float) -> void:
	if Hooks.has_handlers("move.after"):
		Hooks.emit("move.after", {"body": body, "frame": frame, "stats": stats, "motor": state, "delta": delta,
			"time": state.get("time", 0.0)})


## Velocity a slide starts with on landing: the way the body was going (else where the keys or the view
## point), at the speed it had.
static func _slide_start(velocity: Vector3, aim: Vector2, yaw: float, stats: Dictionary) -> Vector3:
	var h := Vector2(velocity.x, velocity.z)
	var dir := h.normalized()
	if h.length() < 0.5:
		var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		dir = aim.normalized() if aim.length_squared() > 0.01 else Vector2(forward.x, forward.z)
	return Vector3(dir.x, 0.0, dir.y) * maxf(h.length(), tuned(stats, "slide_start_speed"))


## Speed a slide that starts at `start` has yet to gain: up to the landing speed plus part of the fall.
static func _slide_push(velocity: Vector3, start: float, fall: float, stats: Dictionary) -> float:
	var h := Vector2(velocity.x, velocity.z).length()
	# "slide_speed": the speed a slide from a standstill reaches with its levels; what a landing makes rises as much.
	var more := maxf(float(stats.get("slide_speed", SLIDE_MIN_SPEED)) - SLIDE_MIN_SPEED, 0.0)
	var top := clampf(h + fall * tuned(stats, "slide_fall_gain"), tuned(stats, "slide_min_speed") + more,
		maxf(tuned(stats, "slide_max_speed") + more, h))
	return maxf(top - start, 0.0)


## One step of a slide: it speeds up while `push` is left, then slows down; the movement keys turn it a little.
static func _slide(slide: Vector3, aim: Vector2, push: float, friction: float, stats: Dictionary,
		delta: float) -> Vector2:
	var h := Vector2(slide.x, slide.z)
	var dir := h.normalized()
	if aim.length_squared() > 0.01:
		var turn := tuned(stats, "slide_turn") * delta
		dir = dir.rotated(clampf(dir.angle_to(aim), -turn, turn))
	var gain := minf(push, tuned(stats, "slide_accel") * delta) if push > 0.0 else -friction * delta
	return dir * maxf(h.length() + gain, 0.0)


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


## Shoulder point the camera orbits and shots start from (same on server and client). size: Player.size_scale().
static func aim_origin(pos: Vector3, yaw: float, size: float = 1.0) -> Vector3:
	return pos + (Vector3(0.0, 1.6, 0.0) + Basis(Vector3.UP, yaw) * Vector3(0.6, 0.0, 0.0)) * size


static func aim_dir(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## Yaw that faces from `from` to `to` (forward is -Z).
static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)
