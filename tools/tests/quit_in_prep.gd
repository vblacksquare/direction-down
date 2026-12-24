extends Node
## Leaving while the next level is still being made on its thread (LevelPrep): every way out waits for it, so that
## nothing is freed under its feet. Each case is a process of its own, which makes a server, has the next level of one
## of the planets begun as a journey would (Stages, and the one made ahead) and quits at once, or while that level is
## being put together over frames; it has to end with code 0, with no script error and no thread left behind.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/quit_in_prep.gd

## What the engine writes of a thread nobody waited for, and of a crash.
const BAD := ["SCRIPT ERROR", "Thread object is being destroyed", "Thread destroyed without", "handle_crash", "ERROR:"]

var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--child="):
			_leave_mid_way(arg.trim_prefix("--child="), "--building" in OS.get_cmdline_user_args())
			return
	for stage in Journey.route().size():
		_check_planet(Journey.planet_at(stage), false)
	_check_planet("native_city", true)
	print("[test] quit_in_prep: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The child: the next level of `planet` under way, and out. `building`: its ground is made, and the server is putting
## the level together.
func _leave_mid_way(planet: String, building: bool) -> void:
	var world := World.new()
	add_child(world)
	world.setup_server(1)
	world.set_physics_process(false)
	var info := {"planet": planet, "seed": 11, "stage": 1, "data": {}}
	PlanetDef.current = Content.planets.get(planet)
	world.stages._prep = LevelPrep.of_level(info)
	if building:
		world.stages.info = info
		world.stages._prep.finish()
		LevelPrep.expect({"planet": planet, "seed": 12})
		world.stages._arrive()
		await get_tree().process_frame
		print("[test] in the middle: %s" % [world.stages._putting])
	else:
		LevelPrep.expect({"planet": planet, "seed": 12})
		print("[test] in the middle: %s" % [not world.stages._prep.done()])
	get_tree().quit()


func _check_planet(planet: String, building: bool) -> void:
	var out: Array = []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/tests/run.gd",
		"--", "res://tools/tests/quit_in_prep.gd", "--child=" + planet]
	if building:
		args.append("--building")
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	var text := "\n".join(PackedStringArray(out))
	var bad := BAD.filter(func(word: String) -> bool: return word in text)
	var name := planet if planet != "" else "plains"
	_check("%s: quit while the level was being %s" % [name, "put together" if building else "made"],
		"in the middle: true" in text, true)
	_check(name + ": ... ends well", [code, bad], [0, []])
	if not bad.is_empty() or code != 0:
		print(text.right(2000))


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok:
		_failed += 1
	print("  %s %s (got %s, want %s)" % ["ok  " if ok else "FAIL", what, got, want])
