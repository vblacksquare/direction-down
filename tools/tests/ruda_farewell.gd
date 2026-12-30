extends Node
## The last look at Ruda (mods/core/ruda_farewell.gd): the camera comes round to her side while she dies, follows her down
## first if she was killed in the air, and is given back at once if she is raised. The rise over a lost run and the switch to
## a living teammate wait for it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ruda_farewell.gd

const Last := preload("res://mods/core/ruda_farewell.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _player: Player
var _model: Node3D
var _last: Node3D
var _camera: Camera3D


func _ready() -> void:
	Mods.load_all("client")
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()
	_wall(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))
	_model = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("ruda"))
	add_child(_model)
	_player = Player.new()  # only what the look reads of her
	_player.visual = _model
	_player.animator = PlayerAnimator.new(Models.animation_player(_model), "ruda")
	_check_hung()
	_last = Last.new()
	_last.player = _player
	_model.add_child(_last)
	_last.set_process(false)
	await _physics()
	_check_ground()
	_check_raised()
	_check_air()
	_check_skipped()
	await _check_wall()
	_check_run_over()
	_player.free()
	print("[test] ruda_farewell: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Her own look brings it along.
func _check_hung() -> void:
	Fx.show(Content.characters["ruda"].aura, _model, {"player": _player})
	var hung := _model.get_node_or_null("RudaFarewell")
	_check("it comes with her figure", hung != null and hung.player == _player, true)
	if hung:
		hung.free()


## Dies where she stands, the camera behind her at this side; `air`: not on the ground.
func _die(side: float, air := false) -> void:
	_camera.global_position = _model.global_position + Vector3(side, 1.8, 3.5)
	_player.alive = false
	_player.animator._was_grounded = not air
	_player.animator.die()
	_advance(STEP)


func _raise() -> void:
	_player.alive = true
	_player.animator.revive()
	_advance(STEP)


func _advance(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_last._process(STEP)


func _view() -> Transform3D:
	return _player.farewell.view(_camera.global_transform)


func _check_ground() -> void:
	_advance(0.5)
	_check("alive there is nothing to see", _player.farewell == null, true)
	_die(0.6)
	_check("dead there is", _player.farewell != null, true)
	_check("the camera sets out from where it was", _view().is_equal_approx(_camera.global_transform), true)
	_advance(3.0)
	var eye := _view().origin
	_check("it is there before her head is down", eye.is_equal_approx(_player.farewell.eye), true)
	_check("... at her side, a little to the front", [eye.x > 1.0, eye.z < 0.0], [true, true], eye)
	_check("... close, and over the ground", [eye.length() < 2.2, eye.y > 0.5], [true, true], eye)
	_check("... looking at her", (-_view().basis.z).angle_to(Vector3(0.0, 0.45, 0.0) - eye) < 0.05, true)
	_advance(1.6)
	_check("it stays until her light is gone", _player.farewell.over(), false, _player.farewell.time)
	_advance(1.0)
	_check("... and then it is over", _player.farewell.over(), true)
	_raise()
	_die(-0.6)
	_advance(3.0)
	_check("from the other side if the camera was there", _view().origin.x < -1.0, true, _view().origin)
	_raise()


func _check_raised() -> void:
	_die(0.6)
	_advance(2.0)
	_raise()
	_check("raised in the middle of it: the camera is given back", _player.farewell == null, true)
	_die(0.6)
	_check("... and she can die again", _player.farewell != null and _player.farewell.time < 0.1, true)
	_raise()


func _check_air() -> void:
	_model.position.y = 12.0
	_die(0.6, true)
	_check("in the air she falls first", _player.animator.falling_dead(), true)
	_advance(1.3)
	_check("the camera is after her at once", _view().origin.is_equal_approx(_player.farewell.eye), true)
	for i in 180:
		_model.position.y = maxf(_model.position.y - 0.1, 0.0)
		_advance(STEP)
	var low := _view().origin.y
	_check("the camera comes down with her", low < 1.5, true, low)
	_check("... her whole death still ahead", _player.farewell.length - _player.farewell.time > 4.6, true)
	_player.animator._fall_dead(true)
	_check("on the ground the fall is over", _player.animator.falling_dead(), false)
	_advance(4.6)
	_check("... and she is looked at till the end", _player.farewell.over(), false)
	_advance(0.6)
	_check("... of it", _player.farewell.over(), true)
	_raise()
	_die(0.6, true)
	_advance(14.0)
	_check("a fall with no ground is not waited for", _player.farewell.over(), true)
	_raise()


## A teammate lives: the spectator waits, and a press ends the wait for good.
func _check_skipped() -> void:
	var world := World.new()
	world.teams = Teams.new()
	var mate := Player.new()
	mate.peer_id = 2
	world.players = {1: _player, 2: mate}
	world.local_player = _player
	_die(0.6)
	var view := Spectator.new(world)
	view.update()
	_check("the teammate waits", view.target_id, 0)
	view.cycle(1)
	_advance(0.2)
	view.update()
	_check("... until a press", [_player.farewell.over(), view.target_id], [true, 2])
	_raise()
	mate.free()
	world.free()


func _check_wall() -> void:
	var wall := _wall(Vector3(1.1, 1.5, 0.0), Vector3(0.4, 3.0, 8.0))
	await _physics()
	_die(0.6)
	_advance(3.0)
	_check("a wall at that side: the other", _view().origin.x < -1.0, true, _view().origin)
	_raise()
	var other := _wall(Vector3(-1.1, 1.5, 0.0), Vector3(0.4, 3.0, 8.0))
	await _physics()
	_die(0.6)
	_advance(3.0)
	_check("walls at both: this side of them", absf(_view().origin.x) < 0.9, true, _view().origin)
	_raise()
	wall.free()
	other.free()
	await _physics()


## The one who falls alone: the picture and its length wait, for a fall too.
func _check_run_over() -> void:
	_model.position.y = 12.0
	_die(0.6, true)
	var world := World.new()
	var facts := {"won": false, "last": "", "players": 1, "planet": "", "lost": [], "planets": 0, "burned": [],
		"time": 100.0, "journey": true, "teams": false, "mode": "story"}
	var ending := RunEnding.new()
	ending.world = world
	ending.screen = EndingScreen.new(EndingDef.choose(Content.endings.values(), facts), facts)
	add_child(ending.screen)
	ending.screen.set_process(false)
	var rise := EndingWorld.new(null, _camera, Vector3.ZERO)
	ending.picture = rise
	add_child(rise)
	ending._opened = true
	ending._part(_player)
	var over := [-1.0]
	ending.screen.finished.connect(func() -> void: over[0] = ending.time)
	var landed := 0.0
	var ended := -1.0
	for i in 900:
		if ending.time >= 1.5 and landed == 0.0:
			landed = ending.time
			_model.position.y = 0.0
			_player.animator._fall_dead(true)
		_advance(STEP)
		if over[0] < 0.0:
			ending.advance(STEP)
		if ended < 0.0 and _player.farewell.over():
			ended = ending.time
			_check("the camera has not risen till then", rise.camera.global_position.y < 1.5, true, rise.camera.global_position)
	_check("5 seconds from the ground", ended - landed, Last.LOOK, null, 0.1)
	_check("then it rises for a while before the results", over[0] - ended, RunEnding.AFTER_FAREWELL, null, 0.1)
	_check("... and has risen", rise.camera.global_position.y > 3.0, true, rise.camera.global_position)
	_raise()
	_model.position.y = 0.0
	rise.free()
	ending.free()
	world.free()


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)
	return body


func _physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _check(what: String, got: Variant, wanted: Variant, seen: Variant = null, by := 0.0) -> void:
	var same: bool = absf(float(got) - float(wanted)) <= by if by > 0.0 else got == wanted
	if not same:
		_failed += 1
		printerr("[test] FAILED %s: %s, not %s%s" % [what, got, wanted, "" if seen == null else " (%s)" % seen])
