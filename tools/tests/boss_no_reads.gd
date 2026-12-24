extends Node
## A boss comes without a byte read from disk on the main thread: a file read there is a frozen picture. A match with a
## local server, headless: the planet's own boss is called, goes through its phases and dies, on all three planets (each
## later one reached by the way a journey takes, behind its loading screen), and on the first one the second planet's
## boss too, which the match has not loaded yet. Fails if anything is read on the main thread meanwhile
## (tools/tests/lib/load_spy.gd and Perf.read).
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_no_reads.gd
## PORT=... in the environment picks the port of the server.

const Spy := preload("res://tools/tests/lib/load_spy.gd")
## Three planets, each with its loading screen: more than run.gd gives a test by itself.
const TIME_LIMIT := 400.0

var _main: Node
var _failed := 0


func _ready() -> void:
	Spy.install()
	Perf.tracing = true
	Sfx.enabled = true
	Net.args["settings"] = "user://boss_no_reads_settings.cfg"
	Net.args["profile"] = "user://boss_no_reads_profile.json"
	Net.args["no-announce"] = "true"
	Net.args["no-lobby"] = "true"
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	tree.root.add_child(_main)
	await _wait(1.0)
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	var second := Journey.planet_at(1)
	var save := ProjectSettings.globalize_path("user://boss_no_reads_run.json")
	_check("the local server starts", Net.launch_local_server(port, ["--seed=21", "--run-save=%s" % save,
		"--long-ticks=%s" % Net.arg("long-ticks", "0")]), true)
	await _wait(1.0)
	_main._connect("127.0.0.1:%d" % port)
	await _until(_in_match)
	_cmd("director off")
	_cmd("undying on")
	await _wait(1.0)

	await _boss("planet 1, its own boss")
	await _other_boss("planet 1, the other planet's boss", BossFight.bosses(second)[0])

	await _go(second)
	await _boss("planet 2, its own boss")
	await _go(Journey.planet_at(2))
	await _boss("planet 3, its own boss")

	_main._leave_game()
	Net.stop_local_server()
	print("[test] boss_no_reads: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	for path: String in ["user://boss_no_reads_settings.cfg", "user://boss_no_reads_profile.json",
			"user://boss_no_reads_run.json"]:
		DirAccess.remove_absolute(path)
	tree.quit(1 if _failed > 0 else 0)


## The hero is in, the loading screen gone and the effects drawn.
func _in_match() -> bool:
	var world: World = _main.world
	if world == null or world.local_player == null or world.loading_screen != null:
		return false
	return world.get_node_or_null("EffectWarmup") == null


## To a planet by the way a journey takes, behind its loading screen.
func _go(planet: String) -> void:
	_cmd("level %s" % planet)
	await _until(func() -> bool: return _main.world.loading_screen != null)
	await _until(func() -> bool: return _main.world.loading_screen == null)
	await _wait(1.0)
	_cmd("director off")
	_cmd("undying on")


## The boss point's fight, from the call to the death.
func _boss(what: String) -> void:
	var view: BossView = _main.world.boss_view
	_cmd("tp boss")
	await _wait(1.0)
	Perf.take_reads()
	_cmd("boss start")
	await _until(func() -> bool: return view.state.stage == "fight")
	_check("%s: the fight begins" % what, view.state.stage, "fight")
	await _wait(3.0)
	for share: float in [0.62, 0.28]:
		if view.state.stage != "fight":
			break
		_cmd("damage %f enemies pure" % (float(view.state.hp) - float(view.state.max_hp) * share))
		await _wait(2.0)
	_cmd("boss kill")
	await _wait(3.0)
	_check_reads(what)
	_cmd("killall")
	_cmd("despawn")
	await _wait(1.0)


## A boss the level did not expect: called by the console here, by a mod's call_boss in a game.
func _other_boss(what: String, id: String) -> void:
	var view: EnemyView = _main.world.enemy_view
	var type: int = view.types().map(func(def: EnemyDef) -> String: return def.id).find(id)
	Perf.take_reads()
	_cmd("spawn %s 1" % id)
	var anim := EnemyAnim.of(view.types()[type].model)
	await _until(func() -> bool: return anim not in view.waiting_for(Content.planets[Journey.planet_at(1)]), 30.0)
	await _wait(2.0)
	_check_reads(what)
	_cmd("killall")
	await _wait(2.0)


func _check_reads(what: String) -> void:
	var on_main: Array = []
	for read: Array in Perf.take_reads():
		# What the player's own tools write and read (settings, the profile, saves) is not the game's content.
		if read[1] and not str(read[0]).begins_with("user://") and str(read[0]) not in on_main:
			on_main.append(str(read[0]))
	_check("%s: nothing read on the main thread" % what, on_main, [])


func _cmd(line: String) -> void:
	_main.console.submit(line)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable, seconds := 60.0) -> void:
	for i in int(seconds / 0.05):
		if done.call():
			return
		await get_tree().create_timer(0.05, true, false, true).timeout


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("FAILED %s: got %s, expected %s" % [what, got, want])
