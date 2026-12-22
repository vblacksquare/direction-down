extends Node
## While paused the mouse turns only the camera, around a player who stands still; by the end of the
## countdown the camera is back at the aim. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pause_camera.gd

const DT := 1.0 / 60.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_pause()
	print("[test] pause_camera: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_pause() -> void:
	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", true, true)
	p.set_process(false)
	p.teleport(Vector3(10.0, 50.0, 10.0))
	_world.is_server = false  # the player draws itself on a client only

	p.look(Vector2(100.0, 20.0))
	p._process(DT)
	var yaw := p.yaw
	var pitch := p.pitch
	var body := p.visual.global_transform
	var view := p.camera_rig.global_transform
	_check("running: the mouse turns the player", yaw != 0.0 and pitch != 0.0)
	_check("running: the camera looks along the aim", view.basis.is_equal_approx(_aim(p)))

	_world.paused = true
	p.look(Vector2(700.0, 60.0))
	p.client_tick(DT)
	p._process(DT)
	_check("paused: the aim stays", p.yaw == yaw and p.pitch == pitch)
	_check("paused: the body stays", p.visual.global_transform.is_equal_approx(body))
	_check("paused: no input is made", p.history.is_empty() and p.seq == 0)
	var turned := p.camera_rig.global_transform
	_check("paused: the camera turns", not turned.basis.is_equal_approx(view.basis))
	_check("paused: it keeps its distance to the player",
		is_equal_approx(turned.origin.distance_to(p.position), view.origin.distance_to(p.position)))
	p.look(Vector2(0.0, 100000.0))
	_check("paused: the tilt is limited", is_equal_approx(p.pitch + p.orbit.y, -1.4))

	_world.resume_in = 3.0
	var before := p.orbit
	p._process(DT)
	_check("countdown: the camera stays turned at first", p.orbit == before)
	_world.resume_in = Player.ORBIT_RETURN_TIME
	while _world.resume_in > 0.01:
		p._process(DT)
		_world.resume_in = maxf(_world.resume_in - DT, 0.01)
	p._process(DT)
	_check("countdown: the camera is back at its end", p.camera_rig.global_transform.is_equal_approx(view))

	_world.resume_in = 0.0
	p.look(Vector2(300.0, 0.0))
	_world.paused = false
	p._process(DT)
	_check("resumed: the camera looks along the aim", p.camera_rig.global_basis.is_equal_approx(_aim(p)) and p.yaw == yaw)
	_world.is_server = true


func _aim(p: Player) -> Basis:
	return Basis.from_euler(Vector3(p.pitch, p.yaw, 0.0))


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["  ok  " if ok else "FAILED", what])
	if not ok:
		_failed += 1
