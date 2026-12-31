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
	_check_bodies()
	_check_late_pull()
	_check_glass()
	_check_front()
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
	Hooks.emit("flight.look", {"look": look, "from": Site.ID, "to": ""})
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

	var party := _party(["navij", "hex", "ruda"])
	var picture := EndingHold.new(level, party)
	add_child(picture)
	Hole.swallow(1.0)
	picture.open()
	# The camera's air is that of the station held, not of the swallowed one it was opened over.
	_check("the camera is not left in the dark of the swallowed station",
		[is_equal_approx(picture.camera.environment.ambient_light_energy, level.air.ambient_energy),
			picture.camera.environment.ambient_light_sky_contribution > 0.9], [true, true])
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
	_check("... and each is put out once stone", picture._stilled.size(), party.size())
	_check("... the camera drawn back", picture.camera.global_position.z > picture.heroes[0].global_position.z + 10.0, true)
	picture.free()
	_check("with the picture gone the hole is as told", [view.shown(), view.calm], [1.0, 0.0])
	level.free()


func _party(ids: Array) -> Array:
	return range(ids.size()).map(func(i: int) -> Dictionary:
		return {"peer": i + 1, "character": ids[i], "skin": null, "items": {}})


## Every body of the game takes the chain its own way, and one a mod brings without the bones asked for still stands there.
func _check_bodies() -> void:
	var odd := CharacterDef.new()
	odd.id = "test_boneless"
	odd.model = "res://mods/core/models/barrel.glb"
	Content.characters[odd.id] = odd
	var level := _level(true)
	var ids := ["navij", "ruda", "toll", "hex", odd.id]
	var picture := EndingHold.new(level, _party(ids))
	add_child(picture)
	picture.open()
	_check("all of them are there", picture.heroes.size(), ids.size())
	for i in ids.size():
		var rest: EndingHold.Holding = picture._rests[i]
		var grip := rest.grip()
		var feet: Vector3 = (picture.heroes[i].get_parent() as Node3D).global_position
		var hands: bool = ids[i] in ["navij", "ruda", "toll"]
		_check("%s: hands on the chain or the front of the body" % ids[i], [rest.has_hands(), grip.size()],
			[hands, 2 if hands else 1])
		for point in grip:
			_check("%s: the chain leaves from the body" % ids[i],
				[Vector2(point.x - feet.x, point.z - feet.z).length() < 1.6, point.y - feet.y > 0.2,
					point.y - feet.y < 2.6], [true, true, true])
	for id: String in ["ruda", "toll", "hex"]:
		_check("%s is its own model" % id, Models.path_of(id) != Models.PLAYER, true)
	_check("the mage holds as she does everything, in the air", picture._rests[1]._pose, EndingHold.HOLD_RUDA)
	_check("the dead man holds on his feet", picture._rests[2]._pose, EndingHold.HOLD)
	_check("a chain for each", picture._chains.size(), ids.size())
	for i in 100:
		picture.advance(0.2, i * 0.2)
	picture.free()

	# Bones of other names altogether, and arms alone.
	for arms: bool in [false, true]:
		var place := Node3D.new()
		add_child(place)
		var model := Node3D.new()
		place.add_child(model)
		var skeleton := Skeleton3D.new()
		model.add_child(skeleton)
		var names := ["forearm.L", "hand.L", "forearm.R", "hand.R"] if arms else ["limb", "tail"]
		for i in names.size():
			skeleton.add_bone(names[i])
			skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0.1 * i, 0.5 + 0.1 * i, 0.0)))
		skeleton.reset_bone_poses()
		var held := EndingHold.Holding.new(model, {}, 0)
		_check("a body of a mod's own bones holds too", [held.has_hands(), held.grip().size()],
			[arms, 2 if arms else 1])
		place.free()
	level.free()
	Content.characters.erase(odd.id)


## A pull told of before there is anything to show it is shown for what is left of it.
func _check_late_pull() -> void:
	Hole.pull(1.0, 60.0)
	var level := _level(true)
	var view := Hole.current()
	_run_on(view, 1.0)
	_check("a sky made in the middle of a pull is pulling", view.pulling(), 1.0)
	level.free()
	Hole.pull(1.0, 0.0)
	level = _level(true)
	view = Hole.current()
	_run_on(view, 1.0)
	_check("... and not after it", view.pulling(), 0.0)
	level.free()


## The hook "flight.look" may write into what it is handed, and every window a flight may show is drawn by the warm-up.
func _check_glass() -> void:
	Hooks.on("flight.look", func(ctx: Dictionary) -> void:
		ctx.look.window_params["test_param"] = 1.0
		ctx.look.window_approach["test_grows"] = [0.0, 1.0])
	var level := _level(true)
	var bay := ShipBayView.new()
	add_child(bay)
	bay.setup(level, {"from": "frozen_reach", "to": "ashen_coast", "boards": []}, "")
	_check("a mod writes into the looks of a flight",
		[bay.looks().window_params.get("test_param"), bay.looks().window_approach.has("test_grows")], [1.0, true])
	bay.advance(10.0, -1.0, 0.1)
	bay.free()
	bay = ShipBayView.new()
	add_child(bay)
	bay.sample()
	_check("... and of the warm-up's", bay.looks().window_params.get("test_param"), 1.0)
	var drawn: Array = []
	for mesh: MeshInstance3D in bay.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.get_surface_override_material_count():
			var material := mesh.get_surface_override_material(i) as ShaderMaterial
			if material and material.shader:
				drawn.append(material.shader.resource_path)
	_check("the warm-up draws every window", [ShipBayView.LOOK.window in drawn, Hole.APPROACH in drawn,
		Hole.WINDOW in drawn], [true, true, true])
	bay.free()
	level.free()

	var stage := Node3D.new()
	add_child(stage)
	Fx.show("threshold_sky", stage, {"warmup": true})
	_check("... and the sky of the planet", stage.get_child_count(), View.SHADERS.size())
	stage.free()
	stage = Node3D.new()
	add_child(stage)
	Fx.show("threshold_sky", stage, {})
	_check("... which is drawn for nothing else", stage.get_child_count(), 0)
	stage.free()


## Where the way off has no gun the front is drawn by SwallowFront, at the server's own circle; other ends keep VoidFog.
func _check_front() -> void:
	var client := World.new()
	add_child(client)
	client.set_physics_process(false)
	client.set_process(false)
	client.level.build(1, false)
	client.boss_view = BossView.new()
	client.add_child(client.boss_view)
	client.boss_view.world = client
	var view := EvacuationView.new()
	client.add_child(view)
	view.setup(client)
	view.set_process(false)
	view._show_fog()
	_check("an end by fire keeps the void fog", [view.fog is VoidFog, view.fog is SwallowFront], [true, false])
	client.run_time = 100.0
	view.clock = 100.0
	view.state.merge({"stage": "leaving", "end": "swallowed", "center": Vector3.ZERO, "radius": 9.0,
		"fog_start": 200.0, "rush": 1.6, "time": 80.0, "ends_at": 140.0, "leaves_at": 60.0, "poison_time": 20.0}, true)
	view._show_fog()
	var front := view.fog as SwallowFront
	_check("an end that swallows has a front of its own", [front != null, front != null and front.visible], [true, true])
	_check("... where the server has it, within half a metre",
		absf(front._front - Evacuation.fog_radius(view.state, client.run_time)) < 0.5, true)
	front.watch(Vector3(front._front - 2.0, 0.0, 0.0), 1.0)
	_check("nothing for who is inside it", front.beyond, 0.0)
	front.watch(Vector3(front._front + 2.0, 0.0, 0.0), 1.0)
	_check("the screen closes on who is past it", front.beyond, 1.0)
	front.watch(Vector3(front._front + 2.0, 0.0, 0.0), 1.0, false)
	_check("... not on who holds the boss's place", front.beyond, 0.0)
	front.advance(0.1)
	view.state.ends_at = 130.0
	view._show_fog()
	front.advance(1.0)
	_check("it knows how fast the front comes, and keeps its own time", [front._speed > 1.0, front.clock > 1.0],
		[true, true])
	var told := front.clock
	client.paused = true
	front._process(0.5)
	_check("it stands still while the game is paused", front.clock, told)
	client.paused = false
	front._process(0.5)
	_check("... and goes on after it", front.clock > told, true)
	# The ship is away: nothing of the front stays in the pictures of the end.
	var left: Dictionary = view.state.duplicate(true)
	view.state.merge({"stage": "burning", "ends_at": 100.0}, true)
	view._show_fog()
	_check("the ship leaves: the front is still there", view.fog.visible, true)
	view.clock = 100.0 + Evacuation.LIFT + 0.1
	view._show_fog()
	_check("... and gone once it has lifted off", view.fog.visible, false)
	view.state.stage = "over"
	view._show_fog()
	_check("... for good", view.fog.visible, false)
	view.state = left
	view.clock = 100.0
	view.state.stage = "open"
	view._show_fog()
	_check("no front before the countdown", [view.fog is SwallowFront, view.fog.visible], [true, false])
	view.state.end = "fire"
	view._show_fog()
	_check("and the fog is back for another end", [view.fog is VoidFog, view.fog.visible], [true, false])
	client.free()
