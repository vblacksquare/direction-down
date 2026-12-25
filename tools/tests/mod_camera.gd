extends Node
## A mod's camera and what goes with it (hook "camera.update"): the transform it sets stands over the game's, the hero
## can be hidden, the aim follows a point, a direction or the cursor while the movement keys go by the screen; and the
## input a mod takes (World.capture_input). Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_camera.gd

const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0
var _say: Dictionary = {}


func _ready() -> void:
	InputSetup.apply()
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_camera()
	_check_example()
	print("[test] mod_camera: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_camera() -> void:
	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", true, true)
	p.set_process(false)
	p.teleport(Vector3(10.0, 50.0, 10.0))
	p.render_prev = p.position
	p.render_cur = p.position
	_world.players[1] = p
	_world.local_player = p
	_world.is_server = false  # the player draws itself on a client only
	_world.spectator = Spectator.new(_world)

	p._process(DT)
	var usual := p.camera.global_transform
	_check("without a mod the camera hangs behind", usual.origin.distance_to(p.eye()) < 6.0, true)

	var handler := func(ctx: Dictionary) -> void: ctx.merge(_say, true)
	Hooks.on("camera.update", handler)
	var above := Scenes.looking(p.position + Vector3(0.0, 20.0, 6.0), p.position)
	_say = {"transform": above, "hide_hero": true}
	p._process(DT)
	_check("the mod's transform stands", p.camera.global_transform.is_equal_approx(above), true)
	_check("... and the hero is hidden", p.visual.visible, false)
	p._process(DT)
	_check("... frame after frame", [p.visual.visible, p.camera.global_transform.is_equal_approx(above)], [false, true])

	var target := p.position + Vector3(8.0, 0.0, -3.0)
	_say = {"transform": above, "hide_hero": false, "aim": target}
	p._process(DT)
	var from := p.eye()
	_check("aim: the hero shows again", p.visual.visible, true)
	_check("aim: it points at the target",
		PlayerMotor.aim_dir(p.yaw, p.pitch).angle_to((target - from).normalized()) < 0.01, true)
	_check("aim: the movement keys go by the screen", is_equal_approx(p.move_yaw, ViewControl.heading(above.basis)), true)

	# W walks up the screen, whatever the aim.
	InputCapture.take("top", {"cursor": true})
	_world.autoplay = false
	Input.action_press("move_forward")
	var frame := p._sample_input(DT)
	var walks := Basis(Vector3.UP, float(frame[3])) * Vector3(frame[1], 0.0, frame[2])
	var up := Basis(Vector3.UP, ViewControl.heading(above.basis)) * Vector3.FORWARD
	_check("W goes up the screen while the hero aims aside", walks.angle_to(up) < 0.01, true)
	_check("... at full speed", is_equal_approx(walks.length(), 1.0), true)

	InputCapture.take("talk", {"move": true, "actions": true, "look": true})
	Input.action_press("jump")
	Input.action_press("interact")
	frame = p._sample_input(DT)
	_check("input taken: no walking, jumping or using", [frame[1], frame[2], frame[5], frame[6]], [0.0, 0.0, 0, []])
	var yaw := p.yaw
	p.look(Vector2(300.0, 0.0))
	_check("... and the camera does not turn", p.yaw, yaw)
	_check("... but pause and the menu stay the player's",
		[InputCapture.blocks("pause"), InputCapture.blocks("toggle_mouse"), InputCapture.blocks("chat")],
		[false, false, false])
	InputCapture.release("talk")
	_check("given back, what another holds stays", [InputCapture.holds("move"), InputCapture.holds("cursor")], [false, true])
	p.look(Vector2(300.0, 0.0))
	_check("... the camera turns again", p.yaw != yaw, true)
	InputCapture.take("a", {"move": true})
	InputCapture.clear()
	_check("a level or a run gives everything back", [InputCapture.holds("move"), InputCapture.holds("cursor")],
		[false, false])
	Input.action_release("move_forward")
	Input.action_release("jump")
	Input.action_release("interact")

	_say = {"transform": above, "aim_dir": Vector3(0.0, 0.0, 1.0)}
	p._process(DT)
	_check("aim_dir: the hero looks that way", PlayerMotor.aim_dir(p.yaw, p.pitch).angle_to(Vector3(0, 0, 1)) < 0.05, true)

	_say = {"transform": above, "aim": target, "move_yaw": 0.5}
	p._process(DT)
	_check("move_yaw: the mod's own word", p.move_yaw, 0.5)

	# The cursor of a headless run sits at the corner: the ray through it meets the ground somewhere.
	_say = {"transform": above, "aim_cursor": true}
	var yaw_before := p.yaw
	p._process(DT)
	var ray := ViewControl.cursor_ray(p.camera.get_viewport(), above, p.camera.fov)
	var hit: Variant = ViewControl.ground_hit(_world, above.origin, ray, p.position.y)
	_check("aim_cursor: at chest height over the ground under it", hit != null and PlayerMotor.aim_dir(p.yaw, p.pitch) \
		.angle_to((hit + Vector3.UP - p.eye()).normalized()) < 0.02, true)
	_check("... which turned the hero", p.yaw != yaw_before, true)

	# A gamepad: the right stick aims its way on the screen.
	var ctx := {"transform": above, "aim_cursor": true, "pad": true, "stick": Vector2(1.0, 0.0)}
	ViewControl.apply(p, p, ctx)
	var right := above.basis.x
	_check("gamepad: the stick pushed right aims right of the screen",
		PlayerMotor.aim_dir(p.yaw, p.pitch).angle_to(Vector3(right.x, 0.0, right.z).normalized()) < 0.1, true)
	ctx = {"transform": above, "aim_cursor": true, "pad": true, "stick": Vector2(0.0, -1.0), "placing": true}
	ViewControl.apply(p, p, ctx)
	_check("gamepad: a zone is chosen on the ground that way", p.pitch < 0.0, true)

	_world.paused = true
	yaw = p.yaw
	_say = {"transform": above, "aim": p.position + Vector3(-5.0, 0.0, 0.0)}
	p._process(DT)
	_check("paused: the aim stays", [p.yaw, is_nan(p.move_yaw)], [yaw, true])
	_world.paused = false

	Hooks.off("camera.update", handler)
	p._process(DT)
	_check("the handler gone, the game's camera is back", [p.camera.global_position.distance_to(p.eye()) < 6.0,
		p.visual.visible, is_nan(p.move_yaw)], [true, true, true])
	_world.players.erase(1)
	_world.local_player = null
	_world.is_server = true


## tools/tests/mods/example_topdown: what it registers holds up, its camera hangs above, a run opens with its scene and the
## answer moves the camera.
func _check_example() -> void:
	var before := Mods.problems.size()
	var info := ModInfo.from_file("res://tools/tests/mods/example_topdown/mod.json")
	info.dir = "res://tools/tests/mods/example_topdown"
	Mods._activate(info)
	_check("the example loads without a complaint", [Mods.problems.slice(before), ModCheck.run([])], [[], []])
	var mode: GameModeDef = Content.modes.get("example_topdown")
	_check("its mode with an option on the card", mode.options if mode else [], ["example_topdown.height"])
	GameModeDef.select("example_topdown")

	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", true, true)
	p.set_process(false)
	p.teleport(Vector3(10.0, 50.0, 10.0))
	p.render_prev = p.position
	p.render_cur = p.position
	_world.players[1] = p
	_world.local_player = p
	_world.is_server = false
	p._process(DT)
	_check("the camera hangs above the hero", p.camera.global_position.y - p.position.y > 12.0, true)
	_check("... and the mouse is a cursor", [InputCapture.holds("cursor"), InputCapture.holds("look")], [true, true])
	_world.is_server = true

	_world.ready_peers[1] = true
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	var id: int = _world.scenes._playing.keys().back() if not _world.scenes._playing.is_empty() else 0
	_check("a run opens with its scene", id > 0, true)
	_check("the answer is taken", _world.scenes.take_choice(1, id, 3, "far"), true)
	_check("... and lifts the camera", ModSettings.value("example_topdown.height"), 20.0)
	_world.stop_scene()
	_world.ready_peers.clear()
	_world.players.erase(1)
	_world.local_player = null
	InputCapture.clear()
	GameModeDef.select(GameModeDef.STORY)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
