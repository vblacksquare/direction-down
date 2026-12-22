extends Node
## The camera never gets under the ground, however fast the aim turns, on slopes, in shake, in a pause and when the
## shoulder is in a hillside; on open ground it hangs at its full distance. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/camera_ground.gd

const DT := 1.0 / 240.0
const SPOTS := 400

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_ground()
	print("[test] camera_ground: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_ground() -> void:
	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", true, true)
	p.set_process(false)
	_world.is_server = false  # the player draws itself on a client only
	var layout := _world.level.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lowest := INF
	var pulled_in := 0
	var full := 0
	for i in SPOTS:
		var x := rng.randf_range(-1.0, 1.0) * _world.level.map_half
		var z := rng.randf_range(-1.0, 1.0) * _world.level.map_half
		p.teleport(Vector3(x, layout.terrain_at(x, z), z))
		# All within one physics tick: a new direction every frame.
		for k in 8:
			p.yaw = rng.randf_range(-PI, PI)
			p.pitch = rng.randf_range(-1.4, 1.3)
			p.shake = 1.0 if k % 2 == 0 else 0.0
			p._process(DT if k < 6 else 0.0)  # the last two as in a pause: the camera still turns
			var c := p.camera
			var eye := c.global_position + p.camera_rig.global_basis * Vector3(c.h_offset, c.v_offset, 0.0)
			lowest = minf(lowest, eye.y - layout.terrain_at(eye.x, eye.z))
			var away := c.global_position.distance_to(p.camera_rig.global_position)
			if away > Player.CAMERA_DISTANCE - 0.01:
				full += 1
			else:
				pulled_in += 1
	print("  lowest eye %.3f m over the ground; %d views at full distance, %d closer" % [lowest, full, pulled_in])
	_check("the eye stays over the ground", lowest > CameraArm.CLEARANCE - 0.01)
	_check("the camera hangs back where nothing is in the way", full > SPOTS * 2)
	_check("... and comes closer where something is", pulled_in > SPOTS)
	_world.is_server = true


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["  ok  " if ok else "FAILED", what])
	if not ok:
		_failed += 1
