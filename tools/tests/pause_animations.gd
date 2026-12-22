extends Node
## A pause holds everything drawn: the hero's pose (hair and trembling too), tweens and the match's clock, while
## real time goes on for what needs it. Leaving the match lets time run again. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pause_animations.gd

var _failed := 0
var _hero: Node3D
var _skeleton: Skeleton3D
var _animator: PlayerAnimator
var _running := false


func _ready() -> void:
	Mods.load_all("client")
	var world := World.new()
	add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.enemy_view = EnemyView.new()
	world.add_child(world.enemy_view)
	_hero = Models.player(Palette.solid(Color.WHITE), Palette.glow(Color.WHITE, 1.0), Models.path_of(""))
	add_child(_hero)
	_skeleton = _hero.find_children("*", "Skeleton3D", true, false)[0]
	_animator = PlayerAnimator.new(Models.animation_player(_hero))
	_running = true
	await _frames(40)
	var moving := _pose()
	await _frames(5)
	_check("running: the hero moves", _pose() != moving)

	var slider := Node3D.new()
	add_child(slider)
	slider.create_tween().tween_property(slider, "position:x", 1000.0, 1000.0)
	await _frames(3)
	world._s_pause(true, "A", false, 0.0)
	_running = false
	await _frames(2)
	var pose := _pose()
	var x := slider.position.x
	var now := MatchClock.now()
	var ticks := Engine.get_physics_frames()
	var real := 0.0
	var started := Time.get_ticks_usec()
	for i in 30:
		await get_tree().process_frame
		real += MatchClock.real_delta(get_process_delta_time())
		_animate()
	var passed := (Time.get_ticks_usec() - started) / 1e6
	_check("paused: the hero stands still, hair and all", _pose() == pose)
	_check("paused: tweens wait", slider.position.x == x)
	_check("paused: the match's clock stands", MatchClock.now() == now)
	_check("paused: real time goes on", real > 0.0 and absf(real - passed) < 0.1)
	_check("paused: physics ticks (the network) go on", Engine.get_physics_frames() > ticks)

	world._s_pause(true, "A", false, 3.0)
	_check("countdown: still held", Engine.time_scale == 0.0)
	world._process(0.0)
	_check("countdown: it counts", world.resume_in < 3.0)
	world._s_pause(false, "A", false, 0.0)
	_running = true
	await _frames(10)
	_check("resumed: the hero moves", _pose() != pose)
	_check("resumed: tweens go on", slider.position.x > x)
	_check("resumed: the clock goes on without a jump", MatchClock.now() > now and MatchClock.now() - now < passed + 0.5)

	world._s_pause(true, "A", false, 0.0)
	world.free()
	_check("left while paused: time runs", Engine.time_scale == 1.0)
	print("[test] pause_animations: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
		_animate()


## Runs forward while time goes on, as World's players do.
func _animate() -> void:
	var delta := get_process_delta_time()
	if _running:
		_hero.position.z -= 5.0 * delta
	_animator.update(delta, _hero.position, Vector3.FORWARD, true)


func _pose() -> Array:
	var out := []
	for bone in _skeleton.get_bone_count():
		out.append(_skeleton.get_bone_global_pose(bone))
	return out


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["  ok  " if ok else "FAILED", what])
	if not ok:
		_failed += 1
