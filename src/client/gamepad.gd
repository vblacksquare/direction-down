class_name Gamepad
extends Node
## The gamepad of this computer: which device was used last, the camera on the right stick, what a screen or the
## ability wheel took for itself, the sprint of a stick click, and a gamepad that went away. The menus (PadNav)
## and the ability wheel (PadWheel) are its children; main.gd adds it on a client.
##
## Movement is not here: the left stick is bound to the movement actions (InputSetup), so the input frame carries
## it as it carries the keys, only shorter than one when the stick is pushed part of the way.

## A stick or trigger pushed this far (and any button) says the gamepad is in use; a mouse moved this far, not.
const AXIS_USED := 0.5
const MOUSE_USED := 3.0
## How fast the camera turns with the stick all the way out and a sensitivity of 1, rad/s.
const YAW_SPEED := 3.2
const PITCH_SPEED := 2.2
## The camera stick has given all it has a little before its rim: worn sticks do not reach 1.
const OUTER := 0.95
## A game without this node (tests of single screens) has no pad in use.
static var instance: Gamepad
## The gamepad was used last: hints name its buttons, menus show their focus.
static var active := false
## Goes up when what hints show changes (the device used last, the glyph style, a lost pad).
static var revision := 0
## The joypad used last.
static var device := 0
static var player: Player
static var sprint_latched := false
## Something else reads the camera stick now (the wheel of phrases).
static var camera_held := false
## The mouse is over an arrow of the open sheet: a click there is not the left button's action as well.
static var click_on_sheet := false
## Gamepad inputs a screen or the wheel used up, until they are let go: token -> physics frame it was let go, or -1.
static var _taken: Dictionary = {}

## The pad in use was unplugged.
signal lost

var nav: PadNav
var wheel: PadWheel
var _moving := false
var _carried := 0
var _triggers: Dictionary = {}


static func ensure_added(parent: Node) -> Gamepad:
	if not is_instance_valid(instance):
		instance = Gamepad.new()
		instance.name = "Gamepad"
		parent.add_child(instance)
	return instance


func _ready() -> void:
	instance = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Before the hero samples its input: the wheel presses actions for it.
	process_physics_priority = -100
	nav = PadNav.new()
	add_child(nav)
	wheel = PadWheel.new()
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	layer.add_child(wheel)
	# Sees every event first, even one a screen is about to use up.
	get_window().window_input.connect(_seen)
	Input.joy_connection_changed.connect(_on_connection)


func _exit_tree() -> void:
	if instance == self:
		instance = null
		set_active(false)
		sprint_latched = false
		camera_held = false
		_taken.clear()


static func set_active(value: bool) -> void:
	if value != active:
		active = value
		revision += 1


func _seen(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed:
			device = event.device
			set_active(true)
			if InputMap.has_action("sprint") and event.is_action_pressed("sprint"):
				sprint_latched = not sprint_latched and bool(Settings.values.pad_sprint_toggle) and controls_hero()
		else:
			_let_go("b%d" % event.button_index)
	elif event is InputEventJoypadMotion:
		var amount := absf(event.axis_value)
		if amount > AXIS_USED:
			device = event.device
			set_active(true)
		if amount < 0.3:
			_let_go("a%d" % event.axis)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed():
		set_active(false)
	elif event is InputEventMouseMotion and event.relative.length() > MOUSE_USED:
		set_active(false)


# --- What a screen or the wheel used up ---------------------------------------

static func token(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return "b%d" % e.button_index
	if e is InputEventJoypadMotion:
		return "a%d" % e.axis
	return ""


## The press is used up: the hero does not get the action bound to it until it is let go.
static func take(e: InputEvent) -> void:
	if e != null:
		_taken[token(e)] = -1


static func _let_go(t: String) -> void:
	if _taken.get(t, 0) == -1:
		_taken[t] = Engine.get_physics_frames()


static func taken(action: String) -> bool:
	# A mod has the hero's input (World.capture_input).
	if InputCapture.blocks(action):
		return true
	if click_on_sheet:
		var bound := Binds.event_of(action) as InputEventMouseButton
		if bound and bound.button_index == MOUSE_BUTTON_LEFT:
			return true
	# On the open sheet the button that drops an item does nothing else.
	if active and is_instance_valid(player) and player.sheet_open and Binds.PAD_CONTEXT.get(action, "") != "sheet" \
			and Binds.same(Binds.pad_of(action), Binds.pad_of("drop_item")):
		return true
	if _taken.is_empty():
		return false
	var t := token(Binds.pad_of(action))
	if not _taken.has(t):
		return false
	var let_go: int = _taken[t]
	# The press that was taken still counts as "just pressed" in the frame after it was let go.
	if let_go >= 0 and Engine.get_physics_frames() > let_go + 1:
		_taken.erase(t)
		return false
	return true


## Input.is_action_just_pressed for the hero's actions.
static func just_pressed(action: String) -> bool:
	return Input.is_action_just_pressed(action) and not taken(action)


static func pressed(action: String) -> bool:
	return Input.is_action_pressed(action) and not taken(action)


# --- The hero ------------------------------------------------------------------

## Whether the gamepad plays the hero now: it was used last and no menu is over the match.
static func controls_hero() -> bool:
	return active and is_instance_valid(instance) and instance.nav.top() == null


## The stick `look` (else the walking one), y down, without a dead zone.
static func stick(look: bool) -> Vector2:
	var right := look != bool(Settings.values.pad_swap_sticks)
	var x := JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X
	return Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, x + 1))


## A stick after its dead zone and response curve: 0 inside `dead`, 1 from OUTER on, `curve` 1 is linear.
static func shape(v: Vector2, dead: float, curve: float) -> Vector2:
	var t := clampf((v.length() - dead) / (OUTER - dead), 0.0, 1.0)
	return v.normalized() * pow(t, curve) if t > 0.0 else Vector2.ZERO


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree() or player.world == null \
			or player.world.is_bot or not controls_hero() or wheel.is_open() or camera_held:
		return
	# A pause stops the engine's time and a dial slows it: the camera turns in real seconds.
	var real := MatchClock.real_delta(delta) if Engine.time_scale == 0.0 else delta / Engine.time_scale
	turn_camera(minf(real, 0.1))


func turn_camera(delta: float) -> void:
	var v := shape(stick(true), float(Settings.values.pad_deadzone_right), float(Settings.values.pad_curve))
	var turn := -v.x * YAW_SPEED * float(Settings.values.pad_sens_x) * (-1.0 if Settings.values.pad_invert_x else 1.0)
	var tilt := -v.y * PITCH_SPEED * float(Settings.values.pad_sens_y) * (-1.0 if Settings.values.pad_invert_y else 1.0)
	var walking := stick(false).length() > float(Settings.values.pad_deadzone_left)
	var assist := AimAssist.for_player(player, walking or v != Vector2.ZERO, delta)
	var move := Vector2(turn, tilt) * float(assist.scale) * delta + (assist.pull as Vector2)
	if move != Vector2.ZERO:
		player.turn_by(move.x, move.y)


func _physics_process(_delta: float) -> void:
	# The stick let go ends a run a click of it started.
	var moving := stick(false).length() > float(Settings.values.pad_deadzone_left)
	if sprint_latched and _moving and not moving:
		sprint_latched = false
	_moving = moving
	if is_instance_valid(player) and player.ability_state.size() > 0:
		var carried: Array = player.ability_state.keys()
		if carried.hash() != _carried:
			_carried = carried.hash()
			AbilityBinds.settle(carried)


## The shoulders and triggers change whom a spectator watches.
func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player) or player.world == null or player.world.spectator == null \
			or not player.world.spectator.active() or not controls_hero():
		return
	var step := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			step = 1
		elif event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			step = -1
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var down: bool = event.axis_value > AXIS_USED
		if down and not _triggers.get(event.axis, false):
			step = 1 if event.axis == JOY_AXIS_TRIGGER_RIGHT else -1
		_triggers[event.axis] = down
	if step != 0:
		player.world.spectator.cycle(step)
		get_viewport().set_input_as_handled()


func _on_connection(id: int, connected: bool) -> void:
	if connected or id != device or not active:
		return
	sprint_latched = false
	set_active(false)
	lost.emit()
