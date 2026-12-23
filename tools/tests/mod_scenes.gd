extends Node
## The server's rules of cutscenes (World.play_scene) and of the mods' pause (World.set_pause), without a network: who
## watches, answers, votes to skip and is kept safe; who may end a pause, and that no pause outlives its run. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_scenes.gd

var _world: World
var _frames := 0
var _failed := 0
var _choices: Array = []
var _ended: Array = []


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	Hooks.on("scene.choice", func(ctx: Dictionary) -> void:
		_choices.append([ctx.player.id, ctx.scene, ctx.name, ctx.step, ctx.choice]))
	Hooks.on("scene.ended", func(ctx: Dictionary) -> void:
		_ended.append([ctx.scene, ctx.skipped, ctx.players]))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_steps()
	_check_scenes()
	_check_pause()
	print("[test] mod_scenes: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_steps() -> void:
	var clean := Scenes.clean([{"camera": {"at": Vector3(0, 10, 0), "look": Vector3.ZERO}, "fov": 40, "tipo": 1},
		"not a step", {"text": "X", "choices": [{"id": "a"}, {"text": "no id"}]}, {}])
	_check("steps: unknown keys and non-steps are left out", [clean.size(), clean[0].keys()], [2, ["camera", "fov"]])
	_check("steps: a camera by point and target, straight down too",
		(clean[0].camera as Transform3D).basis.z.angle_to(Vector3.UP) < 0.01, true)
	_check("steps: a choice needs an id, its text is the id by default", clean[1].choices, [{"id": "a", "text": "a"}])
	_check("options: defaults", Scenes.clean_options({"safe": false}), {"id": "", "skippable": true, "safe": false,
		"letterbox": true, "hide_hud": true, "hide_hero": false})


func _check_scenes() -> void:
	var scenes := _world.scenes
	_check("nobody in the match: nothing plays", _world.play_scene([{"text": "X"}]), 0)
	for peer: int in [5, 6, 7]:
		_world.ready_peers[peer] = true
	var steps := [{"camera": Transform3D.IDENTITY, "time": 2.0},
		{"text": "Q", "choices": [{"id": "yes"}, {"id": "no"}]}]
	var id := _world.play_scene(steps, [5, 6], {"id": "open"})
	_check("a scene for two", [id > 0, scenes.playing(id)], [true, true])
	_check("its watchers are safe, the third is not", [_world.ref_invulnerable(_player(5)), scenes.shields(7)],
		[false, false])  # no such players yet
	_check("... for the scene", [scenes.shields(5), scenes.shields(6)], [true, true])
	_check("an outsider's answer is refused", scenes.take_choice(7, id, 1, "yes"), false)
	_check("an answer that was not offered is refused", scenes.take_choice(5, id, 1, "maybe"), false)
	_check("... so is one for a step without choices", scenes.take_choice(5, id, 0, "yes"), false)
	_check("a watcher answers", scenes.take_choice(5, id, 1, "yes"), true)
	_check("... once", scenes.take_choice(5, id, 1, "no"), false)
	_check("the server's mods hear it", _choices, [[5, id, "open", 1, "yes"]])
	scenes.vote_skip(5, id)
	scenes.vote_skip(7, id)
	_check("one of two votes to skip: it goes on", scenes.playing(id), true)
	scenes.vote_skip(6, id)
	_check("everybody watching votes: it is skipped", [scenes.playing(id), _ended.back()], [false, [id, true, [5, 6]]])
	_check("... and nobody is kept safe", scenes.shields(5), false)

	id = _world.play_scene(steps, {"kind": "player", "id": 5}, {"skippable": false, "safe": false})
	scenes.vote_skip(5, id)
	_check("a scene that cannot be skipped goes on", [scenes.playing(id), scenes.shields(5)], [true, false])
	scenes.finished(5, id)
	_check("watched to the end: over, not skipped", _ended.back(), [id, false, [5]])

	id = _world.play_scene(steps, [5, 6])
	scenes.vote_skip(5, id)
	scenes.peer_left(6)
	_check("the one who did not vote left: the rest decide", _ended.back(), [id, true, [5, 6]])

	var first := _world.play_scene(steps, 5)
	var second := _world.play_scene(steps, 5)
	_check("a new scene takes over", [scenes.playing(first), scenes.playing(second)], [false, true])
	_world.stop_scene()
	_check("stop_scene ends them all", [scenes.playing(second), _ended.back()], [false, [second, true, [5]]])

	id = _world.play_scene([{"text": "X", "time": 1.0}], 5)
	scenes._playing[id].until = Time.get_ticks_msec() - 1
	scenes._physics_process(0.0)
	_check("a scene nobody finishes ends by itself", scenes.playing(id), false)
	id = _world.play_scene(steps)
	_world._clear_level()
	_check("a level takes its scenes with it", scenes.playing(id), false)
	_world.ready_peers.clear()


func _check_pause() -> void:
	var p := Player.new()
	_world.add_child(p)
	p.setup(_world, 1, "T", false, false)
	_check("an empty match is not held", _world.set_pause("talk", true), false)
	_world.players[1] = p
	_check("a mod holds the match", [_world.set_pause("talk", true, "MY_REASON"), _world.paused], [true, true])
	_check("... and another beside it", [_world.set_pause("menu", true), _world.pause_holds.holds],
		[true, {"talk": "MY_REASON", "menu": ""}])
	_world.set_pause("talk", false)
	_check("one lets go: still held", _world.paused, true)
	_check("letting go of nothing", _world.set_pause("talk", false), false)
	_world.set_pause("menu", false)
	_check("the last lets go: the match goes on at once", [_world.paused, _world.resume_in], [false, 0.0])

	# A player's pause and a mod's.
	_world._pause("T", false)
	_world.set_pause("talk", true)
	_world.set_pause("talk", false)
	_check("a mod letting go does not end the players' pause", _world.paused, true)
	_world.set_pause("talk", true)
	_world.resume_in = 0.001
	_world._tick_paused(0.1)
	_check("... and the players' countdown does not end the mod's", [_world.paused, _world.pause_holds.player_paused],
		[true, false])
	_world.pause_holds.lift(1)
	_check("without a host anybody lifts it", [_world.paused, _world.pause_holds.holding()], [false, false])

	# The console's restart of a paused run leaves no player's pause behind.
	_world._pause("T", false)
	_world.paused = false
	_world._reset_run(false)
	_world.set_pause("talk", true)
	_world.set_pause("talk", false)
	_check("a restart forgets the players' pause", _world.paused, false)

	_world.set_pause("talk", true)
	_world.finish_run(false)
	_check("the run's end drops every hold", [_world.pause_holds.holding(), _world.paused, _world.run_over],
		[false, false, true])
	_check("... and none can be taken then", _world.set_pause("talk", true), false)
	_world._reset_run(false)
	_world.set_pause("talk", true)
	_world.remove_players()
	_check("back to the lobby: not held", [_world.pause_holds.holding(), _world.paused], [false, false])


func _player(id: int) -> Dictionary:
	return {"kind": "player", "id": id}


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
