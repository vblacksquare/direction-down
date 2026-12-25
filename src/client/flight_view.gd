class_name FlightView
extends Node3D
## Client: the flight between two planets (ShipFlight.state()): puts up the ship's hall (ShipBay, ShipBayView) in
## place of the level while it lasts, dims the picture on the way in and through the hatch, and tells the HUD
## (FlightBar) what to say. A test bot has the solid room and draws nothing.

## Under the HUD, over the world.
const CURTAIN_LAYER := 0
## Seconds: the picture comes up once the player stands in the room, or after this long at most.
const COME := 1.1
const COME_AT_MOST := 1.5
## The picture goes dark on the way down: from when, seconds after the hatch has opened.
const GO_AT := 0.45
const CLOCK_JUMP := 0.5

var world: World
## As ShipFlight.state().
var state := {"stage": "none", "started_at": 0.0, "jumps_at": 0.0, "from": "", "to": "", "boards": [], "route": {}}
## The room as it is seen; null for a bot and outside a flight.
var bay: ShipBayView
## World.run_time, running on evenly between the snapshots.
var clock := 0.0
var _room: StaticBody3D
var _curtain: ColorRect
var _shade := 0.0
var _waited := 0.0
var _hum: AudioStreamPlayer
## The camera that looks through the room's own environment.
var _camera: Camera3D


func setup(p_world: World) -> void:
	world = p_world


func on() -> bool:
	return state.stage != "none"


func apply(p_state: Dictionary) -> void:
	var before: String = state.stage
	state = p_state
	if state.stage == before:
		return
	print("[client] flight: %s" % state.stage)
	if state.stage == "none":
		_leave()
		return
	if _room == null:
		_enter()
	if state.stage == "jumping":
		ShipBay.open_hatch(_room, true)
		if bay:
			bay.open_hatch()
			Sfx.play_at("hatch_open", ShipBay.ORIGIN + ShipBay.HATCH)


## Another level has been built: the players stand on it.
func level_changed() -> void:
	if on():
		state = state.merged({"stage": "none"}, true)
	_leave()


## Seconds until the hatch opens, -1 while nobody stands on it.
func time_left() -> float:
	return maxf(state.jumps_at - clock, 0.0) if state.stage == "flying" and state.jumps_at > 0.0 else -1.0


## [living players on the hatch, living players].
func on_hatch() -> Array[int]:
	var out: Array[int] = [0, 0]
	for p: Player in world.players.values():
		if p.alive:
			out[1] += 1
			if ShipBay.in_hatch(p.position):
				out[0] += 1
	return out


func _enter() -> void:
	clock = world.run_time
	_room = ShipBay.body(state.boards.size())
	add_child(_room)
	if world.is_bot:
		return
	bay = ShipBayView.new()
	add_child(bay)
	bay.setup(world.level, state, world.local_player.player_name if world.local_player else "",
		ChartTable.next_level(world.level_info(), str(state.to)))
	world.level.visible = false
	var screen := CanvasLayer.new()
	screen.layer = CURTAIN_LAYER
	add_child(screen)
	_curtain = ColorRect.new()
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.color = Color(Ink.INK, 1.0)
	screen.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = 1.0
	_waited = 0.0
	_hum = Sfx.loop("ship_hum", screen) as AudioStreamPlayer


func _leave() -> void:
	if _room == null:
		return
	_room.queue_free()
	_room = null
	if bay == null:
		return
	bay.queue_free()
	bay = null
	_curtain.get_parent().queue_free()  # with the hum
	_curtain = null
	_hum = null
	if is_instance_valid(_camera):
		_camera.environment = null
	_camera = null
	if is_instance_valid(world.level):
		world.level.visible = true


func _process(delta: float) -> void:
	if not on() or bay == null:
		return
	clock += delta
	if absf(clock - world.run_time) > CLOCK_JUMP:
		clock = world.run_time
	else:
		clock = lerpf(clock, world.run_time, 1.0 - exp(-4.0 * delta))
	_look_through(world.local_player.camera if world.local_player else null)
	var left := time_left()
	bay.advance(clock - float(state.started_at), -1.0 if left < 0.0 else left, delta)
	_draw_curtain(delta)


func _look_through(camera: Camera3D) -> void:
	if camera == _camera or camera == null:
		return
	_camera = camera
	camera.environment = bay.environment


func _draw_curtain(delta: float) -> void:
	_waited += delta
	var viewer := world.view_player()
	if state.stage == "jumping":
		var since: float = clock - (float(state.jumps_at) - ShipFlight.FALL)
		_shade = maxf(_shade, smoothstep(GO_AT, ShipFlight.FALL - 0.1, since))
	elif _waited >= COME_AT_MOST or (viewer and ShipBay.inside(viewer.position)):
		_shade = move_toward(_shade, 0.0, delta / COME)
	_curtain.color.a = smoothstep(0.0, 1.0, _shade)
