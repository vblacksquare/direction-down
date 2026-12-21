class_name Player
extends CharacterBody3D
## A player character.
## - Server: authoritative; World calls server_tick() every physics tick with queued client input.
## - Owning client: predicted locally (same PlayerMotor), then reconciled with server snapshots:
##   rewind to the server state and replay the inputs the server has not processed yet.
## - Other clients: drawn between two received snapshots (interpolation).

const FIRE_COOLDOWN := 0.2
const KNIFE_COOLDOWN := 0.45
const MOUSE_SENSITIVITY := 0.0025
## Each input packet repeats the last N frames, so a lost packet loses nothing.
const SEND_REDUNDANCY := 4
const MAX_INPUT_QUEUE := 10

var peer_id := 0
var player_name := ""
var world: World
var is_local := false
var items: Dictionary = {}
var stats: Dictionary = {}
var hp := 100.0
var mana := 50.0
var gold := 0.0
var alive := true
var yaw := 0.0
var pitch := 0.0
var motor := {"grounded": false, "air_jumps": 0}

# Server side.
var input_queue: Array = []
var last_received_seq := 0
var last_processed_seq := 0
var last_frame: Array = [0, 0.0, 0.0, 0.0, 0.0, 0]
var fire_cd := 0.0
var knife_cd := 0.0

# Owning client.
var seq := 0
var history: Array = []
var pending_state: Array = []
var local_fire_cd := 0.0
var render_prev := Vector3.ZERO
var render_cur := Vector3.ZERO

# Remote client: [time, position, yaw, pitch]
var snaps: Array = []

var visual: Node3D
var camera_rig: SpringArm3D
var camera: Camera3D

var _bot_timer := 0.0
var _bot_move := Vector2.ZERO
var _bot_interact_cd := 0.0


func setup(p_world: World, p_peer_id: int, p_name: String, p_local: bool, with_visuals: bool) -> void:
	world = p_world
	peer_id = p_peer_id
	player_name = p_name
	is_local = p_local
	name = "P%d" % peer_id
	# Players collide with the level only (not with each other or enemies).
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	set_physics_process(false)
	recompute_stats()
	hp = stats["max_health"]
	mana = stats["max_mana"]
	if with_visuals:
		_build_visual()
		if is_local:
			_build_camera()


func recompute_stats() -> void:
	var old_max := float(stats.get("max_health", 0.0))
	stats = StatBlock.compute({}, items)
	if old_max > 0.0:
		hp = clampf(hp + stats["max_health"] - old_max, 1.0, stats["max_health"])
	mana = minf(mana, stats["max_mana"])


func teleport(pos: Vector3) -> void:
	position = pos
	velocity = Vector3.ZERO
	render_prev = pos
	render_cur = pos
	snaps.clear()


# --- Server ----------------------------------------------------------------

## What a player who reconnects gets back.
func save_state() -> Dictionary:
	return {"items": items.duplicate(), "gold": gold, "hp": hp, "mana": mana, "alive": alive,
		"position": position, "velocity": velocity, "yaw": yaw, "pitch": pitch, "motor": motor.duplicate()}


func restore_state(state: Dictionary) -> void:
	items = state.items.duplicate()
	recompute_stats()
	gold = state.gold
	alive = state.alive
	hp = minf(state.hp, stats["max_health"])
	mana = minf(state.mana, stats["max_mana"])
	teleport(state.position)
	velocity = state.velocity
	yaw = state.yaw
	pitch = state.pitch
	motor = state.motor.duplicate()
	last_frame = [0, 0.0, 0.0, yaw, pitch, 0]


## While paused: input that arrives is dropped (and acknowledged), and nothing is held down on resume.
func discard_input() -> void:
	input_queue.clear()
	last_processed_seq = last_received_seq
	last_frame = [last_processed_seq, 0.0, 0.0, yaw, pitch, 0]


func receive_input(frames: Array) -> void:
	for f in frames:
		if typeof(f) != TYPE_ARRAY or f.size() != 6:
			continue
		var s := int(f[0])
		if s <= last_received_seq:
			continue
		last_received_seq = s
		var yaw_in := float(f[3])
		var pitch_in := float(f[4])
		if not is_finite(yaw_in) or not is_finite(pitch_in):
			continue
		var mv := Vector2(float(f[1]), float(f[2])).limit_length(1.0)
		input_queue.append([s, mv.x, mv.y, wrapf(yaw_in, -PI, PI), clampf(pitch_in, -1.5, 1.5), int(f[5])])
	# Too far behind: drop the oldest frames but keep their "pressed" buttons.
	while input_queue.size() > MAX_INPUT_QUEUE:
		var dropped: Array = input_queue.pop_front()
		input_queue[0][5] = int(input_queue[0][5]) | (int(dropped[5]) & NetConst.EDGE_BITS)


func server_tick(delta: float) -> void:
	# Catch up a little when input piles up (jitter, clock drift).
	var steps := 2 if input_queue.size() > 4 else 1
	for i in steps:
		var frame := _next_frame()
		if alive:
			_apply_frame(frame, delta)
	if alive:
		hp = minf(hp + float(stats["health_regen"]) * delta, stats["max_health"])
		mana = minf(mana + float(stats["mana_regen"]) * delta, stats["max_mana"])


func _next_frame() -> Array:
	if input_queue.is_empty():
		var repeat: Array = last_frame.duplicate()
		repeat[5] = int(repeat[5]) & ~NetConst.EDGE_BITS
		return repeat
	var f: Array = input_queue.pop_front()
	last_processed_seq = int(f[0])
	last_frame = f
	return f


func _apply_frame(frame: Array, delta: float) -> void:
	PlayerMotor.step(self, frame, stats, motor, delta)
	yaw = float(frame[3])
	pitch = float(frame[4])
	var buttons := int(frame[5])
	fire_cd -= delta
	knife_cd -= delta
	if buttons & NetConst.BTN_FIRE and fire_cd <= 0.0:
		fire_cd = FIRE_COOLDOWN
		world.player_shoot(self)
	if buttons & NetConst.BTN_KNIFE and knife_cd <= 0.0:
		knife_cd = KNIFE_COOLDOWN
		world.player_knife(self)
	if buttons & NetConst.BTN_INTERACT:
		world.player_interact(self)


func snapshot() -> Array:
	return [peer_id, position, velocity, yaw, pitch, motor["grounded"], motor["air_jumps"],
		last_processed_seq, hp, mana, gold, alive]


# --- Client ----------------------------------------------------------------

func on_snapshot(s: Array, now: float) -> void:
	hp = s[8]
	mana = s[9]
	gold = s[10]
	alive = s[11]
	if is_local:
		pending_state = s
	else:
		position = s[1]
		snaps.append([now, s[1], s[3], s[4]])
		if snaps.size() > 30:
			snaps.pop_front()


## Owning client: forget unacknowledged input, the server is not going to run it.
func stop_prediction() -> void:
	history.clear()
	render_prev = position
	render_cur = position


## Owning client, every physics tick.
func client_tick(delta: float) -> void:
	var shown := render_cur
	if not pending_state.is_empty():
		_reconcile(pending_state)
		pending_state = []
	if world.paused:
		render_prev = position
		render_cur = position
		return
	var frame := _sample_input(delta)
	yaw = frame[3]
	pitch = frame[4]
	history.append(frame)
	if history.size() > 120:
		history.pop_front()
	world.send_input(history.slice(maxi(0, history.size() - SEND_REDUNDANCY)))
	if alive:
		PlayerMotor.step(self, frame, stats, motor, delta)
		_local_fx(frame, delta)
	render_prev = shown
	render_cur = position


func _reconcile(s: Array) -> void:
	var acked := int(s[7])
	while not history.is_empty() and int(history[0][0]) <= acked:
		history.pop_front()
	var predicted := position
	position = s[1]
	velocity = s[2]
	motor["grounded"] = s[5]
	motor["air_jumps"] = s[6]
	if alive:
		for f in history:
			PlayerMotor.step(self, f, stats, motor, NetConst.PHYS_DT)
	# How far the server's answer moved us from where we had predicted to be.
	Perf.value("prediction_error_cm", predicted.distance_to(position) * 100.0)


func _local_fx(frame: Array, delta: float) -> void:
	local_fire_cd -= delta
	if int(frame[5]) & NetConst.BTN_FIRE and local_fire_cd <= 0.0:
		local_fire_cd = FIRE_COOLDOWN
		world.fx_shot(PlayerMotor.aim_origin(position, yaw), PlayerMotor.aim_dir(yaw, pitch))


func _sample_input(delta: float) -> Array:
	seq += 1
	if world.is_bot:
		return _bot_input(delta)
	var mv := Vector2.ZERO
	var buttons := 0
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_just_pressed("jump"):
			buttons |= NetConst.BTN_JUMP
		if Input.is_action_pressed("sprint"):
			buttons |= NetConst.BTN_SPRINT
		if Input.is_action_pressed("fire"):
			buttons |= NetConst.BTN_FIRE
		if Input.is_action_pressed("knife"):
			buttons |= NetConst.BTN_KNIFE
		if Input.is_action_just_pressed("interact"):
			buttons |= NetConst.BTN_INTERACT
	return [seq, mv.x, mv.y, yaw, pitch, buttons]


## Test bot: walks to affordable chests, otherwise shoots the nearest enemy.
func _bot_input(delta: float) -> Array:
	var buttons := NetConst.BTN_SPRINT
	var mv := Vector2.ZERO
	var b_yaw := yaw
	var b_pitch := 0.0
	_bot_timer -= delta
	_bot_interact_cd -= delta
	if _bot_timer <= 0.0:
		_bot_timer = randf_range(1.0, 3.0)
		_bot_move = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	var chest: Variant = world.bot_find_chest(self)
	var target: Variant = world.bot_find_enemy(position)
	if chest != null:
		b_yaw = PlayerMotor.yaw_to(position, chest)
		mv = Vector2(0.0, -1.0)
		if position.distance_to(chest) < 2.5 and _bot_interact_cd <= 0.0:
			buttons |= NetConst.BTN_INTERACT
			_bot_interact_cd = 0.5
	elif target != null:
		var aim_from := PlayerMotor.aim_origin(position, yaw)
		var aim_at: Vector3 = target + Vector3(0.0, 0.3, 0.0)
		b_yaw = PlayerMotor.yaw_to(aim_from, aim_at)
		var d := aim_at - aim_from
		b_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		buttons |= NetConst.BTN_FIRE
		if position.distance_to(target) < 2.5:
			buttons |= NetConst.BTN_KNIFE
		mv = _bot_move * 0.6
	else:
		mv = _bot_move
		b_yaw += delta
	if randf() < 0.01:
		buttons |= NetConst.BTN_JUMP
	return [seq, mv.x, mv.y, wrapf(b_yaw, -PI, PI), b_pitch, buttons]


func _unhandled_input(event: InputEvent) -> void:
	if not is_local or world == null or world.is_bot:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		yaw = wrapf(yaw - motion.relative.x * MOUSE_SENSITIVITY, -PI, PI)
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENSITIVITY, -1.4, 1.3)
	elif event.is_action_pressed("toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if world == null or world.is_server or visual == null:
		return
	visual.visible = alive
	if is_local:
		# Draw between the last two physics positions so motion is smooth at any frame rate.
		var p := render_prev.lerp(render_cur, Engine.get_physics_interpolation_fraction())
		visual.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
		if camera_rig:
			camera_rig.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), PlayerMotor.aim_origin(p, yaw))
	else:
		_interpolate_remote()


func _interpolate_remote() -> void:
	if snaps.is_empty():
		return
	var t := Time.get_ticks_msec() / 1000.0 - NetConst.INTERP_DELAY
	var p: Vector3 = snaps[-1][1]
	var y: float = snaps[-1][2]
	for i in range(snaps.size() - 1, 0, -1):
		var a: Array = snaps[i - 1]
		var b: Array = snaps[i]
		if a[0] <= t and t <= b[0]:
			var k: float = (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			p = (a[1] as Vector3).lerp(b[1], k)
			y = lerp_angle(a[2], b[2], k)
			break
	visual.global_transform = Transform3D(Basis(Vector3.UP, y), p)


func _build_visual() -> void:
	visual = Node3D.new()
	visual.top_level = true
	add_child(visual)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	body.mesh = capsule
	body.position.y = 0.9
	body.material_override = Palette.solid(Palette.PLAYER_BODY)
	visual.add_child(body)
	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.42, 0.1, 0.12)
	visor.mesh = visor_mesh
	visor.position = Vector3(0.0, 1.55, -0.27)
	visor.material_override = Palette.glow(Palette.PLAYER_NEON, 3.0)
	visual.add_child(visor)
	var stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.05, 1.1, 0.05)
	stripe.mesh = stripe_mesh
	stripe.position = Vector3(0.0, 0.95, 0.31)
	stripe.material_override = Palette.glow(Palette.PLAYER_NEON, 2.0)
	visual.add_child(stripe)
	if not is_local:
		var label := Label3D.new()
		label.text = player_name
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.004
		label.font_size = 48
		label.outline_size = 8
		label.position.y = 2.2
		visual.add_child(label)


func _build_camera() -> void:
	camera_rig = SpringArm3D.new()
	camera_rig.top_level = true
	camera_rig.spring_length = 3.5
	camera_rig.collision_mask = 1
	camera_rig.margin = 0.2
	add_child(camera_rig)
	camera_rig.add_excluded_object(get_rid())
	camera = Camera3D.new()
	camera.fov = 80.0
	camera.far = 400.0
	camera_rig.add_child(camera)
	camera.current = true
