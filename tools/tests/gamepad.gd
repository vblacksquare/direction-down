extends Node
## Playing with a gamepad, through the real input path: the stick walks as far as it is pushed, the other one
## turns the camera (dead zone, curve, sensitivity, inversion), the buttons make the input frame a key would,
## abilities have no limit (the wheel), bindings change and survive, hints name the device used last, rumble,
## a pad unplugged, aim assist. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/gamepad.gd

var _world: World
var _me: Player
var _pad: Gamepad
var _frames := 0
var _failed := 0
var _path := "user://gamepad_test_%d.cfg" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file(_path)
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	TestPad.plug()
	_pad = Gamepad.ensure_added(self)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	Net.accepted_peers[1] = "Me"
	_me = _world._create_player(1, "Me", true, _world.level.player_spawn_point(_world.rng))
	_world.set_character(_me, "spearman")
	_world.local_player = _me
	_me.hp = _me.stats["max_health"]
	await _check_walk()
	_check_camera()
	await _check_buttons()
	await _check_sprint()
	_check_hints()
	await _check_wheel()
	await _check_sheet()
	_check_bindings()
	_check_rumble()
	await _check_disconnect()
	_check_aim_assist()
	DirAccess.remove_absolute(_path)
	print("[test] gamepad: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_walk() -> void:
	TestPad.axis(JOY_AXIS_LEFT_Y, -0.1)
	await _tick()
	_check("inside the dead zone nobody walks", _frame()[2], 0.0)
	_check("... and a drifting stick is not a gamepad in use", Gamepad.active, false)
	TestPad.axis(JOY_AXIS_LEFT_Y, -0.6)
	await _tick()
	var half: float = _frame()[2]
	_check("half a push walks slower", half < -0.3 and half > -0.7, true)
	_check("... and the pad is in use", Gamepad.active, true)
	TestPad.axis(JOY_AXIS_LEFT_Y, -1.0)
	await _tick()
	var frame := _frame()
	_check("all the way walks at full speed", [frame[1], frame[2]], [0.0, -1.0])
	var from := _me.position
	for i in 30:
		_me.receive_input([_frame()])
		_me.server_tick(1.0 / 60.0)
		await get_tree().physics_frame
	_check("the server walks him", from.distance_to(_me.position) > 0.5, true)
	TestPad.axis(JOY_AXIS_LEFT_Y, 0.0)
	await _tick()


func _check_camera() -> void:
	_me.yaw = 0.0
	_me.pitch = 0.0
	Settings.values.pad_aim_assist = 0.0
	TestPad.axis(JOY_AXIS_RIGHT_X, 1.0)
	_pad.turn_camera(0.1)
	_check("the right stick turns", snappedf(_me.yaw, 0.001), -0.32)
	_me.yaw = 0.0
	Settings.values.pad_invert_x = true
	Settings.values.pad_sens_x = 2.0
	_pad.turn_camera(0.1)
	_check("... inverted and twice as fast if set so", snappedf(_me.yaw, 0.001), 0.64)
	Settings.values.pad_invert_x = false
	Settings.values.pad_sens_x = 1.0
	TestPad.axis(JOY_AXIS_RIGHT_X, 0.0)
	TestPad.axis(JOY_AXIS_RIGHT_Y, -1.0)
	_me.yaw = 0.0
	_pad.turn_camera(0.1)
	_check("... and looks up", snappedf(_me.pitch, 0.001), 0.22)
	_me.pitch = 0.0
	TestPad.axis(JOY_AXIS_RIGHT_Y, 0.0)
	_check("nothing inside the dead zone", Gamepad.shape(Vector2(0.1, 0.0), 0.15, 1.8), Vector2.ZERO)
	_check("the rim gives it all", Gamepad.shape(Vector2(0.97, 0.0), 0.15, 1.8), Vector2.RIGHT)
	_check("the curve is finer near the middle",
		Gamepad.shape(Vector2(0.55, 0.0), 0.15, 1.8).x < Gamepad.shape(Vector2(0.55, 0.0), 0.15, 1.0).x, true)


func _check_buttons() -> void:
	for pair: Array in [[JOY_BUTTON_A, NetConst.BTN_JUMP, "A jumps"], [JOY_BUTTON_B, NetConst.BTN_CROUCH, "B crouches"],
			[JOY_BUTTON_X, NetConst.BTN_INTERACT, "X interacts"], [JOY_BUTTON_RIGHT_STICK, NetConst.BTN_RELOAD, "R3 reloads"]]:
		TestPad.button(pair[0], true)
		await get_tree().physics_frame
		_check(pair[2], int(_frame()[NetConst.F_BUTTONS]) & int(pair[1]), int(pair[1]))
		TestPad.button(pair[0], false)
		await _tick()
	TestPad.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await get_tree().physics_frame
	var frame := _frame()
	_check("the right trigger attacks", Abilities.index_of("spear_throw") in frame[NetConst.F_ABILITIES], true)
	var before: int = _world.counters.abilities.get("spear_throw", 0)
	_me.receive_input([frame])
	_me.server_tick(1.0 / 60.0)
	TestPad.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _tick()
	# The spear leaves the hand after its wind-up.
	for i in 90:
		_me.receive_input([_frame()])
		_me.server_tick(1.0 / 60.0)
	_check("... and the server throws", _world.counters.abilities.get("spear_throw", 0), before + 1)


func _check_sprint() -> void:
	TestPad.axis(JOY_AXIS_LEFT_Y, -1.0)
	await _tick()
	TestPad.tap(JOY_BUTTON_LEFT_STICK)
	await _tick()
	_check("a click of the stick keeps running", int(_frame()[NetConst.F_BUTTONS]) & NetConst.BTN_SPRINT, NetConst.BTN_SPRINT)
	TestPad.axis(JOY_AXIS_LEFT_Y, 0.0)
	await _tick()
	await _tick()
	_check("... until the stick is let go", int(_frame()[NetConst.F_BUTTONS]) & NetConst.BTN_SPRINT, 0)


func _check_hints() -> void:
	TestPad.tap(JOY_BUTTON_Y)
	_check("hints name the pad's button", Binds.hint("interact"), "X")
	var revision := Gamepad.revision
	TestPad.key(KEY_Z)
	_check("... and the key as soon as the keyboard is used", [Binds.hint("interact"), Gamepad.revision > revision], ["E", true])
	TestPad.tap(JOY_BUTTON_Y)
	Settings.values.pad_glyphs = 2
	_check("... in PlayStation's names", [Binds.hint("interact"), Binds.hint("zone_confirm")], ["□", "R2"])
	Settings.values.pad_glyphs = 0
	_check("an ability's tip names it too", AbilityBinds.key_text("spear_throw"), "RT")


## A ghostly-hand hero with more abilities than buttons: what is left over is on the wheel.
func _check_wheel() -> void:
	AbilityBinds.ensure("spear_throw")
	for id: String in _me.ability_state:
		AbilityBinds.ensure(id)
	var dash := AbilityBinds.action("dash")
	_check("the movement skill is on the right bumper", PadGlyphs.text(Binds.pad_of(dash)), "RB")
	Binds.rebind_pad(dash, null)
	_check("... and can be put on the wheel", AbilityBinds.tag_text("dash"), PadGlyphs.WHEEL_TAG)
	var wheel := _pad.wheel
	TestPad.button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _tick()
	_check("LB opens the wheel", wheel.is_open(), true)
	_check("... what has no button first", wheel.entries[0], dash)
	_check("... and the match goes on", [get_tree().paused, _world.paused], [false, false])
	TestPad.axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _drawn()
	_check("the stick points at it", wheel.pointed, 0)
	var yaw := _me.yaw
	TestPad.axis(JOY_AXIS_RIGHT_Y, 0.0)
	TestPad.button(JOY_BUTTON_LEFT_SHOULDER, false)
	# In a game the wheel runs before the hero samples his input in the same tick.
	wheel._physics_process(1.0 / 60.0)
	var frame := _frame()
	_check("letting LB go uses it", Abilities.index_of("dash") in frame[NetConst.F_ABILITIES], true)
	_check("... without turning the camera", _me.yaw, yaw)
	await _tick()
	await _tick()
	await _tick()
	_check("... and lets it go again", Input.is_action_pressed(dash), false)

	TestPad.button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _tick()
	TestPad.axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _drawn()
	TestPad.button(JOY_BUTTON_Y, true)
	await get_tree().physics_frame
	var grasp := AbilityBinds.action("ghost_grasp")
	_check("a slot button on the wheel moves the ability there", PadGlyphs.text(Binds.pad_of(dash)), "Y")
	_check("... and what had it goes to the wheel", Binds.pad_of(grasp), null)
	_check("... without using anything", _frame()[NetConst.F_ABILITIES], [])
	TestPad.button(JOY_BUTTON_Y, false)
	TestPad.axis(JOY_AXIS_RIGHT_Y, 0.0)
	TestPad.tap(JOY_BUTTON_B)
	TestPad.button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _tick()
	_check("B puts the wheel away", [wheel.is_open(), Input.is_action_pressed(dash)], [false, false])
	_check("nine abilities and more fit: eight a page", PadWheel.PAGE, 8)
	Binds.rebind_pad(dash, Binds.pad_named("rb"))
	Binds.rebind_pad(grasp, Binds.pad_named("y"))


## The character sheet: View opens it, the d-pad goes over what has a tip, X drops the item under the cursor
## (and does not interact), B closes it.
func _check_sheet() -> void:
	_world.give_item(_me, "armor_plate")
	_me.hp = _me.stats["max_health"]
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	var dropped: Array = []
	hud._sheet.drop_requested.connect(func(id: String) -> void: dropped.append(id))
	TestPad.button(JOY_BUTTON_BACK, true)
	await _drawn()
	TestPad.button(JOY_BUTTON_BACK, false)
	await _drawn()
	_check("View opens the sheet", hud._sheet.visible, true)
	_check("... with a cursor on something", hud._tip.visible, true)
	var found := false
	var seen := {}
	for dir: JoyButton in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP,
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
		for i in 12:
			if found:
				break
			TestPad.tap(dir)
			await _drawn()
			seen[hud._pad.current] = true
			found = hud._sheet.hovered_item() == "armor_plate"
	_check("the d-pad goes from entry to entry", seen.size() > 3, true)
	_check("... and reaches the items", found, true)
	TestPad.button(JOY_BUTTON_X, true)
	await get_tree().physics_frame
	_check("X drops it", dropped, ["armor_plate"])
	_check("... and interacts with nothing", int(_frame()[NetConst.F_BUTTONS]) & NetConst.BTN_INTERACT, 0)
	TestPad.button(JOY_BUTTON_X, false)
	await _tick()
	TestPad.tap(JOY_BUTTON_B)
	await _drawn()
	_check("B closes the sheet", hud._sheet.visible, false)
	_me.sheet_open = false
	hud.queue_free()
	await _drawn()


func _check_bindings() -> void:
	var other := Binds.rebind_pad("jump", Binds.pad_named("b"))
	_check("a pad button swaps like a key", [other, PadGlyphs.text(Binds.pad_of("jump")),
		PadGlyphs.text(Binds.pad_of("crouch"))], ["crouch", "B", "A"])
	_check("... the key stays", Binds.text(Binds.event_of("jump")), "Space")
	Binds.rebind("jump", Binds.named("J"))
	_check("... and a new key keeps the pad button", PadGlyphs.text(Binds.pad_of("jump")), "B")
	Settings.load_file(_path)
	InputSetup.apply()
	InputSetup.apply_mods()
	_check("both survive a restart", [PadGlyphs.text(Binds.pad_of("jump")), Binds.text(Binds.event_of("jump"))], ["B", "J"])
	InputSetup.reset()
	_check("defaults come back", [PadGlyphs.text(Binds.pad_of("jump")), PadGlyphs.text(Binds.pad_of("crouch"))], ["A", "B"])
	Settings.set_value("pad_swap_sticks", true)
	_check("the sticks swap", (Binds.pad_of("move_forward") as InputEventJoypadMotion).axis, JOY_AXIS_RIGHT_Y)
	Settings.set_value("pad_swap_sticks", false)
	var info := ModInfo.new()
	info.id = "padtest"
	var api := ModApi.new(info)
	api.action({"id": "hook", "bind": "X", "pad": "dpad_right", "name_key": "PADTEST_HOOK"})
	api.action({"id": "other", "bind": "B", "name_key": "PADTEST_OTHER", "pad": "a"})
	InputSetup.apply_mods()
	var ids := Content.actions.keys().filter(func(id: String) -> bool: return id.ends_with("hook") or id.ends_with("other"))
	var hook := (Content.actions[ids[0]] as ActionDef).action()
	var extra := (Content.actions[ids[1]] as ActionDef).action()
	_check("a mod's action takes the button it asks for", PadGlyphs.text(Binds.pad_of(hook)), "D-pad →")
	_check("... or a free one of the d-pad when that is taken", PadGlyphs.text(Binds.pad_of(extra)), "D-pad ←")
	_check("... and is on the wheel", extra in PadWheel.entries_of(_me), true)
	for id: String in ids:
		Content.actions.erase(id)
		Content.shared_actions.erase(id)


func _check_rumble() -> void:
	TestPad.tap(JOY_BUTTON_Y)
	Rumble.last = []
	Rumble.play("hurt")
	_check("a hurt shakes the pad", Rumble.last.size() > 0 and Input.get_joy_vibration_strength(0).x > 0.0, true)
	Rumble.last = []
	Settings.values.pad_rumble = false
	Rumble.play("hurt")
	_check("... unless switched off", Rumble.last, [])
	Settings.values.pad_rumble = true
	Settings.values.pad_rumble_strength = 0.5
	Rumble.play("quake")
	_check("... as strong as set", snappedf(Rumble.last[2], 0.001), 0.425)
	Settings.values.pad_rumble_strength = 1.0
	var calm := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("pad.rumble", calm)
	Rumble.last = []
	Rumble.play("hurt")
	_check("... and a mod can stop it", Rumble.last, [])
	Hooks.off("pad.rumble", calm)
	Rumble.last = []
	TestPad.key(KEY_Z)
	Rumble.play("hurt")
	_check("... and not for a keyboard", Rumble.last, [])


func _check_disconnect() -> void:
	TestPad.tap(JOY_BUTTON_Y)
	var lost := [0]
	_pad.lost.connect(func() -> void: lost[0] += 1)
	Input.joy_connection_changed.emit(0, false)
	await get_tree().process_frame
	_check("a pad unplugged is told of", [lost[0], Gamepad.active], [1, false])


func _check_aim_assist() -> void:
	var from := Vector3.ZERO
	var ahead := [Vector3(0.0, 0.0, -10.0), 0.5]
	var aside := [Vector3(1.2, 0.0, -10.0), 0.5]
	var behind := [Vector3(0.0, 0.0, 10.0), 0.5]
	_check("an enemy under the crosshair is taken", AimAssist.pick(from, 0.0, 0.0, [behind, ahead]), ahead)
	_check("one behind is not", AimAssist.pick(from, 0.0, 0.0, [behind]), [])
	var on := AimAssist.assist(from, 0.0, 0.0, ahead, 1.0, true, 0.1)
	_check("on it the camera turns slower", on.scale < 0.6, true)
	var near := AimAssist.assist(from, 0.0, 0.0, aside, 1.0, true, 0.1)
	_check("near it, walking, it is pulled that way", near.pull.x < 0.0 and near.pull.length() <= 0.0351, true)
	_check("standing still it is not", AimAssist.assist(from, 0.0, 0.0, aside, 1.0, false, 0.1).pull, Vector2.ZERO)
	_check("weaker at half strength", AimAssist.assist(from, 0.0, 0.0, ahead, 0.5, true, 0.1).scale > on.scale, true)
	Settings.values.pad_aim_assist = 0.0
	_check("off at 0", AimAssist.for_player(_me, true, 0.1), {"scale": 1.0, "pull": Vector2.ZERO})


func _frame() -> Array:
	return _me._sample_input(1.0 / 60.0)


## Past a drawn frame: process_frame comes before the nodes' _process.
func _drawn() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Lets a press become old: "just pressed" lasts one physics frame.
func _tick() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] gamepad: %s: got %s, want %s" % [what, got, want])
