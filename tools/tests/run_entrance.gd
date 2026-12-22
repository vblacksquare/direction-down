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
	world._s_spawn_player(multiplayer.get_unique_id(), "Hero", {}, Vector3.ZERO, 0.0, 0.0, "spearman")
	_check("the hero is there: the entrance goes", [world._entrance, way.is_queued_for_deletion()], [null, true])
	_check("... and the view is his", get_viewport().get_camera_3d() == world.local_player.camera, true)
	world.free()
	print("[test] run_entrance: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _run(way: RunEntrance, seconds: float) -> void:
	for i in roundi(seconds / DT):
		way._process(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
