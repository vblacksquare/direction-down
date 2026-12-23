extends Node
## The way into a match (RunEntrance): nothing asks for the hero before everything is loaded and the world has been left
## to itself for a moment; then it asks once. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_entrance.gd

const DT := 1.0 / 60.0

var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	var world := World.new()
	world.set_process(false)
	world.set_physics_process(false)
	add_child(world)
	var warmup := EffectWarmup.new()
	add_child(warmup)
	warmup.set_process(false)
	var way := RunEntrance.new()
	way.setup(world, warmup)
	world.add_child(way)
	way.set_process(false)
	world.loading_screen = LoadingScreen.new()
	world.add_child(world.loading_screen)
	way.loaded.connect(world._uncover)
	var asked := [0]
	way.finished.connect(func() -> void: asked[0] += 1)
	_run(way, 5.0)
	_check("it waits for what is being prepared", [way.phase, world.loading_screen != null], [RunEntrance.Phase.LOADING, true])
	warmup.free()
	way._process(0.4)
	way._process(DT)
	_check("... and for even frames", way.phase, RunEntrance.Phase.LOADING)
	_run(way, 0.3)
	_check("then the world is there", way.phase, RunEntrance.Phase.CALM)
	_run(way, RunEntrance.CALM - 0.4)
	_check("... seen, without the hero", [world.loading_screen != null, asked[0]], [false, 0])
	_run(way, 1.0)
	_check("then the hero is asked for, once", asked[0], 1)
	var slow := RunEntrance.new()
	slow.setup(world, null)
	world.add_child(slow)
	slow.set_process(false)
	for i in 200:
		slow._process(0.1)
	_check("a slow computer gets in too", slow.phase, RunEntrance.Phase.DONE)
	world._entrance = way
	var seen := way.camera.global_transform
	world._s_spawn_player(multiplayer.get_unique_id(), "Hero", {}, Vector3.ZERO, 0.0, 0.0, "spearman")
	_check("the hero is there: the entrance goes", [world._entrance, way.is_queued_for_deletion()], [null, true])
	_check("... and the view is his", get_viewport().get_camera_3d() == world.local_player.camera, true)
	_check_takeover(world, seen)
	world.free()
	print("[test] run_entrance: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The view glides from the entrance's to the hero's own: no jump at either end, nor on the way.
func _check_takeover(world: World, seen: Transform3D) -> void:
	var p := world.local_player
	p.set_process(false)
	p.yaw = 2.5  # as one who comes back: he looks elsewhere
	p._process(DT)
	_check("it begins where the entrance left it", p.camera.global_transform.is_equal_approx(seen), true)
	_check("... as wide", is_equal_approx(p.camera.fov, RunEntrance.FOV), true)
	var before := p.camera.global_transform
	var step := 0.0
	var turn := 0.0
	var nearest := INF
	var frames := 0
	while p.camera_rig.coming() and frames < 600:
		frames += 1
		p._process(DT)
		var now := p.camera.global_transform
		step = maxf(step, now.origin.distance_to(before.origin))
		turn = maxf(turn, now.basis.get_rotation_quaternion().angle_to(before.basis.get_rotation_quaternion()))
		nearest = minf(nearest, now.origin.distance_to(p.camera_rig.global_position))
		before = now
	_check("it gets there in time", absf(frames * DT - CameraArm.COMING) < 0.1, true)
	_check("... without a jump: %.2f m, %.3f rad a frame" % [step, turn], step < 0.5 and turn < 0.05, true)
	_check("... round the hero, not through him: %.2f m" % nearest, nearest > Player.CAMERA_DISTANCE - 0.5, true)
	_check("... and stays behind him", [p.camera.position.is_equal_approx(Vector3(0.0, 0.0, Player.CAMERA_DISTANCE)),
		is_equal_approx(p.camera.fov, float(Settings.values.fov))], [true, true])


func _run(way: RunEntrance, seconds: float) -> void:
	for i in roundi(seconds / DT):
		way._process(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
