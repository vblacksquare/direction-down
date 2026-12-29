extends Node
## What a mod can do with movement: change its numbers, for everybody or by a stat, take a whole step over, and add a move of
## its own (tools/tests/mods/example_hook) that server and client agree on however the frames arrive, also after a correction.
## Its keys are in the input frame and on the settings page. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_movement.gd

const DT := NetConst.PHYS_DT
const FRAMES := 600

var _world: World
var _api: ModApi
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var info := ModInfo.from_file("res://tools/tests/mods/example_hook/mod.json")
	Mods._activate(info)
	_api = Mods._instances.back().api
	_check("the example has no problems", Mods.check(), [])
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_keys()
	_check_hook()
	_check_numbers()
	_check_own_step()
	_check_camera()
	print("[test] mod_movement: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_keys() -> void:
	_api.action({"id": "blink", "bind": "X"})
	_api.action({"id": "zoom", "bind": "Space", "hold": true})
	_check("each key has a bit of its own", [ActionDef.bit("blink"), ActionDef.bit("hook"), ActionDef.bit("zoom"),
		ActionDef.bit("nothing")], [256, 512, 1024, 0])
	_check("... above the game's", 255 & NetConst.EDGE_BITS, NetConst.EDGE_BITS)
	_check("only a press counts once", [ActionDef.edge_bits() & 256 != 0, ActionDef.edge_bits() & 512 != 0], [true, false])
	var keys := _frame(1, NetConst.BTN_CROUCH | NetConst.BTN_JUMP)
	_check("a move reads the game's keys by name", [PlayerMotor.down(keys, "crouch"),
		PlayerMotor.down(keys, "jump_pressed"), PlayerMotor.down(keys, "jump"), PlayerMotor.down(keys, "sprint")],
		[true, true, false, false])
	InputSetup.apply()
	InputSetup.apply_mods()
	_check("they are on the settings page", ["mod_hook", "mod_blink"].all(func(a: String) -> bool:
		return a in Binds.rebindable()), true)
	_check("the first gets the key it asks for", Binds.text(Binds.event_of("mod_hook")), "X")
	_check("... the next does not take it, nor the game's", [Binds.event_of("mod_blink"), Binds.event_of("mod_zoom")], [null, null])
	_check("named by the mod's text", Binds.action_name("mod_hook"), "Крюк (удерживать)")
	var client := ModApi.new(_info("client"))
	client.action({"id": "panel", "bind": "O"})
	_check("a client mod's key is not in the frame", ActionDef.bit("panel"), 0)

	var pressed: Array = []
	var note := func(ctx: Dictionary) -> void: pressed.append([ctx.player.id, ctx.action])
	Hooks.on("action.pressed", note)
	var p := _player(1, Vector3(10.0, 0.0, 10.0))
	p.receive_input([_frame(1, ActionDef.bit("blink") | ActionDef.bit("hook"))])
	for i in 3:
		p.server_tick(DT)  # the last frame again, twice
	_check("the server hears of a press once, not of a held key", pressed, [[1, "blink"]])
	_check("a held key stays held", ActionDef.pressed(p._next_frame(), "hook"), true)
	Hooks.off("action.pressed", note)


func _check_hook() -> void:
	var at := Vector3(10.0, 0.0, 10.0)
	var server := _player(1, at)
	var client := _player(2, at)
	var frames: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var held := 0
	for i in FRAMES:
		if i % 60 == 0:
			held = ActionDef.bit("hook") if rng.randf() < 0.7 else 0
		var f := _frame(i + 1, held | (NetConst.BTN_JUMP if i % 45 == 0 else 0))
		f[3] = float(i / 60) * 1.3
		f[4] = -0.15 - 0.1 * float(i / 60 % 3)
		frames.append(f)
	var sent := 0
	var hooked := 0
	var history: Array = frames.duplicate()
	var max_off := 0.0
	while server.last_processed_seq < FRAMES:
		if server.input_queue.size() < 2 and sent < FRAMES:
			var n := rng.randi_range(2, 7)
			server.receive_input(frames.slice(sent, mini(sent + n, FRAMES)))
			sent = mini(sent + n, FRAMES)
		server.server_tick(DT)
		hooked += 1 if server.motor.hooked else 0
		# The client starts over from what the server sends, in the middle of a pull too, and gets to the same place.
		if server.last_processed_seq == FRAMES / 2:
			client.position = server.position
			client.velocity = server.velocity
			PlayerMotor.unpack_state(client.motor, PlayerMotor.pack_state(server.motor))
			history = frames.slice(FRAMES / 2)
	for f: Array in history:
		client._predict(f, DT)
	max_off = client.position.distance_to(server.position)
	_check("the hook pulled for a while", hooked > 60, true)
	_check("the client predicts it", max_off < 0.001, true)
	_check("... with its state", PlayerMotor.pack_state(client.motor), PlayerMotor.pack_state(server.motor))
	_api.motor_state({"grounded": true, "bad": "text"})
	_check("a field of the game's or of no simple type is refused", Mods.problems.slice(-2),
		["example_hook: motor state \"grounded\" is taken", "example_hook: motor state \"bad\" must be a bool, a number or a vector"])


func _check_numbers() -> void:
	var usual := _fall_speed({})
	var usual_jump := _jump_rise()
	_api.movement({"gravity": 12.0, "gravty": 1.0})
	_check("half the gravity, half the speed", snappedf(_fall_speed({}) / usual, 0.01), 0.5)
	_check("a typo is reported", "example_hook: movement: unknown field \"gravty\" (did you mean \"gravity\"?)" in Mods.problems, true)
	_check("a stat of that name wins for its body", snappedf(_fall_speed({"gravity": 48.0}) / usual, 0.01), 2.0)
	_check("a jump still rises as high as its stat says", absf(_jump_rise() - usual_jump) < 0.05, true)
	Content.movement.clear()
	_check("every number that can be changed is one of the game's", PlayerMotor.TUNING.values().all(
		func(v: Variant) -> bool: return v is float), true)


func _check_own_step() -> void:
	var glide := func(ctx: Dictionary) -> void:
		ctx.cancel = true
		ctx.body.velocity = Vector3(3.0, 0.0, 0.0)
		ctx.body.move_and_slide()
	var after: Array = []
	var note := func(ctx: Dictionary) -> void: after.append(ctx.body.position.x)
	Hooks.on("move.before", glide)
	Hooks.on("move.after", note)
	var p := _player(1, Vector3(10.0, 30.0, 10.0))
	p.motor["invuln_time"] = 0.5
	for i in 60:
		p._predict(_frame(i, 0), DT)
	_check("a mod moves the body itself, no gravity in the way", p.position.distance_to(Vector3(13.0, p.position.y, 10.0)) < 0.05
		and p.velocity.y == 0.0, true)
	_check("... the timers run on", p.motor["invuln_time"], 0.0)
	_check("... and those after it hear of each step", after.size(), 60)
	after.clear()
	p.alive = false
	p._fall(DT)
	_check("a dead body only falls", [after.size(), p.velocity.y < 0.0], [0, true])
	Hooks.off("move.before", glide)
	Hooks.off("move.after", note)


func _check_camera() -> void:
	var p := _player(1, Vector3(10.0, 0.0, 10.0))
	p.camera = Camera3D.new()
	p.camera_rig = CameraArm.new(p.camera, Player.CAMERA_DISTANCE, [p.get_rid()])
	p.add_child(p.camera_rig)
	var far := func(ctx: Dictionary) -> void:
		ctx.distance = 9.0
		ctx.fov = 40.0
	Hooks.on("camera.update", far)
	for i in 120:
		p._update_camera(1.0 / 30.0)
	_check("a mod moves the camera away and zooms", [snappedf(p.camera_rig.length, 0.1), p.camera.fov], [9.0, 40.0])
	Hooks.off("camera.update", far)


# --- Helpers -------------------------------------------------------------------

## The speed of a body after falling for a quarter of a second.
func _fall_speed(more: Dictionary) -> float:
	var p := _player(1, Vector3(10.0, 60.0, 10.0))
	p.stats.merge(more, true)
	for i in 15:
		p._predict(_frame(i, 0), DT)
	return -p.velocity.y


func _jump_rise() -> float:
	var p := _player(1, Vector3(10.0, 0.0, 10.0))
	for i in 30:
		p._predict(_frame(i, 0), DT)
	var from := p.position.y
	var top := from
	for i in 120:
		p._predict(_frame(i, NetConst.BTN_JUMP if i == 0 else 0), DT)
		top = maxf(top, p.position.y)
	return top - from


func _frame(seq: int, buttons: int) -> Array:
	return [seq, 0.0, 0.0, 0.0, 0.0, buttons, [], 0]


func _player(id: int, at: Vector3) -> Player:
	if _world.players.has(id):
		_world.players[id].free()
		_world.players.erase(id)
	at.y += _world.level.height_at(at.x, at.z) + 0.1
	var p := _world._create_player(id, "T%d" % id, false, at)
	p.items = Content.innate_items()
	p.recompute_stats()
	p.set_process(false)
	return p


func _info(side: String) -> ModInfo:
	var info := ModInfo.new()
	info.id = "test_" + side
	info.side = side
	info.dir = "res://mods/" + info.id
	return info


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
