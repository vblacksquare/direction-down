extends Node
## The black hole over the Threshold: the planet has its air; a server takes the calls and draws nothing; a client's level
## gets the hole with what moves and hangs round it; what was said before the view was there is shown at once; the station
## is only swallowed further, a pull sets in within half a second and lets go, a pause holds the picture, and the next run
## comes to a whole station; the pictures of both ways out are built, and those who hold stop the hole. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threshold_hole.gd

const Hole := preload("res://mods/core/threshold_hole.gd")
const View := preload("res://mods/core/threshold_hole_view.gd")
const Vista := preload("res://mods/core/threshold_hole_vista.gd")
const Air := preload("res://mods/core/threshold_air.gd")
const Site := preload("res://mods/core/threshold_site.gd")

const SEED := 29
const STEP := 1.0 / 30.0

var _failed := 0
var _frames := 0
var _world: World


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = Site.ID
		ctx.seed = SEED)
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	_check_without_picture()
	_check_picture()
	_check_endings()
	print("[test] threshold_hole: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	printerr("[test] FAILED: %s: got %s, want %s" % [what, got, want])


func _level(visuals: bool) -> Level:
	var level := Level.new()
	add_child(level)
	level.build(SEED, visuals, {"planet": Site.ID})
	return level


func _run_on(view: View, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		view.advance(STEP)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("the planet has the air of the hole", Content.planets[Site.ID].atmosphere, Air.AIR)
	_check("the hole hangs over the horizon to the north",
		[Site.HOLE_DIR.y > 0.1, Site.HOLE_DIR.z < 0.0], [true, true])


## A server: the calls only take note.
func _check_without_picture() -> void:
	var level := _level(false)
	_check("a server draws no hole", Hole.current(), null)
	Hole.pull(1.0, 2.0)
	Hole.swallow(0.4)
	_check("... and keeps what it was told", Hole.swallowed(), 0.4)
	Hole.swallow(3.0)
	_check("... within 0 and 1", Hole.swallowed(), 1.0)
	var grown := [Hole.grown(0.0), Hole.grown(1.0)]
	_check("the hole grows from its size to three of them", grown, [1.0, Hole.GROWN])
	var last := 0.0
	var steady := true
	for i in 101:
		steady = steady and Hole.grown(i / 100.0) >= last
		last = Hole.grown(i / 100.0)
	_check("... and never shrinks on the way", steady, true)
	level.free()


func _check_picture() -> void:
	# Said before the level is there, as to who joins late in the finale.
	Hole.swallow(0.6)
	var level := _level(true)
	var view := Hole.current()
	_check("a client's level has the hole", view != null and view.get_parent() == level, true)
	if view == null:
		return
	_check("... shown as far swallowed as it is, at once", view.shown(), 0.6)
	_check("... with its sky", view.get_node_or_null("Sky") is MeshInstance3D, true)
	var vista := view.get_node_or_null("Vista3D")
	_check("... what hangs far off, all of it", vista.get_child_count(), Vista.PIECES.size() + 1)
	_check("... and what falls into it", view.get_node("Debris").get_child_count() > 2, true)
	_check("no far land is left", (level.get_node_or_null("Vista") as Node3D) == null
		or not (level.get_node("Vista") as Node3D).visible, true)

	# The station is swallowed further step by step, as the finale says it.
	_run_on(view, 2.0)
	var shown := view.shown()
	var steady := true
	for i in 41:
		var share := 0.6 + i * 0.01
		Hole.swallow(share)
		for f in 15:
			view.advance(STEP)
			steady = steady and view.shown() >= shown and view.shown() <= share + 0.001
			shown = view.shown()
	_run_on(view, 4.0)
	_check("what is shown only goes on, and not past what was said", steady, true)
	_check("... to the end", view.shown(), 1.0)

	Hole.swallow(0.0)
	_check("a leap is taken at once", view.shown(), 0.0)

	# A pull: there within half a second, gone again after it.
	Hole.pull(1.0, 1.0)
	_run_on(view, 0.5)
	_check("a pull sets in within half a second", view.pulling(), 1.0)
	_run_on(view, 3.0)
	_check("... and lets go", view.pulling(), 0.0)

	# A pause holds it.
	_world.paused = true
	Hooks.emit("client.tick", {"world": _world, "delta": 0.0})
	var clock := view.clock
	view._process(1.0)
	_check("a pause holds the picture", view.clock, clock)
	_world.paused = false
	Hooks.emit("client.tick", {"world": _world, "delta": STEP})
	view._process(1.0)
	_check("... and it goes on after it", view.clock > clock, true)

	Hole.swallow(0.8)
	Hooks.emit("client.run_started", {"world": _world, "joined": true})
	_check("who joins keeps what was said", Hole.swallowed(), 0.8)
	Hooks.emit("client.run_started", {"world": _world, "joined": false})
	_check("the next run comes to a whole station", [Hole.swallowed(), view.shown()], [0.0, 0.0])

	level.free()
	_check("the level takes its hole with it", Hole.current(), null)
	Hole.pull(0.5, 1.0)
	Hole.swallow(0.2)
	_check("... and the calls are still safe", Hole.swallowed(), 0.2)


## The pictures of the two ways out: the hole in the ship's glass, and those who hold.
func _check_endings() -> void:
	var level := _level(true)
	var view := Hole.current()
	var look := ShipBayView.LOOK.duplicate(true)
	Hooks.emit("flight.look", {"look": look})
	_check("the ship shows the hole from here", [look.window, load(str(look.window)) is Shader],
		[Hole.WINDOW, true])
	_check("... and its light goes out on their backs", look.ending_light_to < look.ending_light_from, true)

	# The way here: told apart by where the ship flies, whatever planet it leaves.
	var there := ShipBayView.LOOK.duplicate()
	Hooks.emit("flight.look", {"look": there, "from": "green", "to": Site.ID})
	_check("on the way here the hole is ahead", [there.window, load(str(there.window)) is Shader],
		[Hole.APPROACH, true])
	var growth: Array = there.window_approach.radius
	_check("... and grows as the ship comes near", float(growth[0]) < float(growth[1]), true)
	_check("... with a light of its own", float(there.ahead_energy) > 0.0, true)
	var other := ShipBayView.LOOK.duplicate()
	Hooks.emit("flight.look", {"look": other, "from": "green", "to": "ice"})
	_check("no other flight is touched", other, ShipBayView.LOOK)

	var party := [{"peer": 1, "character": "main", "skin": null, "items": {}},
		{"peer": 2, "character": "hex_guns", "skin": null, "items": {}},
		{"peer": 3, "character": "ruda_fire", "skin": null, "items": {}}]
	var picture := EndingHold.new(level, party)
	add_child(picture)
	Hole.swallow(1.0)
	picture.open()
	_check("those who stayed are all there", picture.heroes.size(), party.size())
	_check("... the first of them in the middle",
		absf(picture.heroes[0].global_position.x - Site.ANCHOR.x) < 0.5, true)
	_check("... at the far end of the station", picture.heroes[0].global_position.z < Site.ANCHOR.y - 30.0, true)
	_check("the watch holds the hole back at once", view.shown(), Hole.HELD)
	for i in 300:
		Hole.swallow(1.0)
		picture.advance(0.1, i * 0.1)
		view.advance(0.1)
	_check("... for all the finale's clock may say", view.shown(), Hole.HELD)
	_check("... and it grows quiet", view.calm, 1.0)
	_check("... the camera drawn back", picture.camera.global_position.z > picture.heroes[0].global_position.z + 10.0, true)
	picture.free()
	_check("with the picture gone the hole is as told", [view.shown(), view.calm], [1.0, 0.0])
	level.free()
