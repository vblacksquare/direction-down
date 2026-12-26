extends Node
## The flight between two planets: who is aboard and where, the solid room, the hatch and its countdowns, what the walls
## say, that nothing hurries the players there, the rules and hooks that change it, and that the client's side of it
## puts the compartment up in place of the level and takes it away again. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ship_flight.gd

const DT := NetConst.PHYS_DT * NetConst.ENEMY_TICK_EVERY
const NOBODY := {"kind": "none", "id": 0}
## A hero's body, radius and height.
const BODY := Vector2(0.4, 1.8)
const IN_HATCH := ShipBay.ORIGIN + ShipBay.HATCH + Vector3(0.0, 0.05, 0.0)

var _world: World
var _flight: ShipFlight
var _a: Player
var _b: Player
var _c: Player
var _failed := 0
var _jumped: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("flight.jump", func(ctx: Dictionary) -> void: _jumped.append(ctx.wanted.stage))
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	_run()


func _run() -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_flight = _world.flight
	await _frames(3)
	_a = _join(1)
	_b = _join(2)
	_c = _join(3)
	await _check_boarding()
	await _check_room()
	_check_calm()
	_check_countdown()
	await _check_jump()
	_check_boards()
	await _check_changed()
	await _check_client()
	print("[test] ship_flight: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_boarding() -> void:
	_check("on a planet there is no flight", [_flight.on(), _world.in_flight(), _flight.state().stage], [false, false, "none"])
	_world.enemies.spawn(_world.enemies.defs[0].id, Vector3(20.0, 2.0, 0.0), {}, 1.0)
	_a.hp = 41.0
	_world.on_killed(NOBODY, {"kind": "player", "id": 3}, {})
	_b.alive = false
	_b.waiting = true
	_world.variations.owe({"dead_star_shard": 1})
	_check("a boss's shard waits for the ship", [_a, _b, _c].map(func(p: Player) -> int: return int(p.items.get("dead_star_shard", 0))), [0, 0, 0])
	_world.journey.depart(false)
	_check("the ship has them", [_flight.stage, _world.in_flight()], ["flying", true])
	_check("... all in the room", [_a, _b, _c].all(func(p: Player) -> bool: return ShipBay.inside(p.position)), true)
	_check("... each in a place of their own, off the hatch", [_a, _b, _c].all(func(p: Player) -> bool:
		return not ShipBay.in_hatch(p.position)) and _a.position.distance_to(_b.position) > 1.0
		and _b.position.distance_to(_c.position) > 1.0, true)
	_check("... looking at the window", _a.yaw, 0.0)
	_check("... with the health they had", _a.hp, 41.0)
	_check("... and aboard everybody has one shard, the fallen too, with three abilities offered", [_a, _b, _c].map(
		func(p: Player) -> Array: return [int(p.items.get("dead_star_shard", 0)), p.star_offer.size()]), [[1, 3], [1, 3], [1, 3]])
	_check("the fallen and those who watched are back", [_b.alive, _b.waiting, _c.alive], [true, false, true])
	_check("nothing of the planet came along", _world.enemies.alive_count, 0)
	_check("the evacuation is over", [_world.evacuation.stage, _world.evacuation.saved], ["none", []])
	_check("it knows where from and where to", [_flight.from, _flight.to], ["", _planet(1)])
	var spots: Array = range(ShipBay.SPOTS_IN_ROW * ShipBay.SPOT_ROWS).map(func(n: int) -> Vector3: return ShipBay.spot(n))
	_check("every place is in the room and off the hatch", spots.all(func(at: Vector3) -> bool:
		return absf(at.x) < ShipBay.HALF.x - 0.5 and absf(at.z) < ShipBay.HALF.y - 0.5 and not ShipBay.in_hatch(at)), true)
	await get_tree().physics_frame


## The floor carries, the walls and the ceiling are closed, the hatch too until it opens.
func _check_room() -> void:
	await get_tree().physics_frame
	var middle := ShipBay.ORIGIN + Vector3(0.0, 2.0, 0.0)
	var open: Array = []
	for i in 40:
		for j in 12:
			var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, -PI * 0.5 + PI * j / 11.0).rotated(Vector3.UP, TAU * i / 40.0)
			if _ray(middle, dir * 40.0).is_empty():
				open.append(dir)
	_check("the room is closed all round", open, [])
	var floor_hit := _ray(ShipBay.spot(0) + Vector3.UP, Vector3.DOWN * 5.0)
	_check("the floor is where they stand", floor_hit.get("position", Vector3.ZERO).y, ShipBay.ORIGIN.y + ShipBay.TERRACE, 0.001)
	var uneven: Array = []
	for i in 24:
		for away: float in [2.8, 4.0, 5.4, 6.2, 7.0, 7.6, 10.0, 12.0]:
			var over := ShipBay.ORIGIN + Vector3(away, 2.5, 0.0).rotated(Vector3.UP, TAU * (i + 0.5) / 24.0)
			var hit := _ray(over, Vector3.DOWN * 5.0)
			# The pieces of the floor are flat: in the middle of one the slope lies a little further in.
			if over.distance_to(ShipBay.ORIGIN + ShipBay.TABLE) > ShipBay.TABLE_HALF + 1.5 and absf(hit.get("position", Vector3.ZERO).y
					- ShipBay.ORIGIN.y - ShipBay.floor_at(over)) > 0.05:
				uneven.append([over - ShipBay.ORIGIN, hit.get("position", Vector3.ZERO).y - ShipBay.ORIGIN.y])
	_check("the floor is as high as it says, from the hatch to the walls", uneven, [])
	# Nobody walks through what stands out from the walls: the boards that hang there and the pillars.
	var hung := _flight.boards.size()
	_check("somebody's board hangs there", hung > 0, true)
	var through: Array = []
	var free := ShipBay.RADIUS - BODY.x
	for n in ShipBay.BOARDS.size():
		var reach := _walk_out(ShipBay.BOARDS[n])
		# The chart table stands before the wall at 90 degrees.
		if reach > free - 0.5 if n < hung else absf(reach - free) > 0.06 and ShipBay.BOARDS[n] != 90.0:
			through.append([ShipBay.BOARDS[n], reach])
	_check("a board stops who walks into it, a bare wall only at the wall", through, [])
	var corner := ShipBay.RADIUS / cos(PI / ShipBay.BAYS) - ShipBay.PILLAR - BODY.x
	_check("... and so does a pillar (one is behind the table)", range(ShipBay.BAYS).filter(func(i: int) -> bool:
		return absf(_walk_out((i + 0.5) * 360.0 / ShipBay.BAYS) - corner) > 0.06), [3])
	_check("the hatch is a floor", _ray(IN_HATCH + Vector3.UP, Vector3.DOWN * 5.0).get("position", Vector3.ZERO).y,
		ShipBay.ORIGIN.y, 0.001)
	# A flyer hard up under the ceiling: the eye is then as far below it as the camera's ball is wide.
	var arm := CameraArm.new(Camera3D.new(), Player.CAMERA_DISTANCE, [])
	_world.add_child(arm)
	arm.global_position = ShipBay.ORIGIN + Vector3(0.0, ShipBay.CEILING - CameraArm.RADIUS, 0.0)
	arm.update(null)
	_check("under the ceiling the camera stays behind them", arm.camera.position.z, Player.CAMERA_DISTANCE, 0.001)
	arm.free()
	_a.position = ShipBay.ORIGIN + Vector3(40.0, 1.0, 0.0)
	_step()
	_check("who gets through a wall is put back", ShipBay.inside(_a.position), true)


func _check_calm() -> void:
	var difficulty := _world._compute_difficulty()
	var time := _world.run_time
	for i in 120:
		_world._server_tick(NetConst.PHYS_DT)
	_check("the clock goes on", _world.run_time > time + 1.0, true)
	_check("... and it gets no harder", _world._compute_difficulty(), difficulty, 0.0001)
	_check("... nobody comes, no boss is called", [_world.enemies.alive_count,
		_world.boss_fight.activate({"kind": "player", "id": 1})], [0, false])
	_a.items = {"skill_sprint": 1}
	_check("... nothing is dropped to be left behind", [_world.pickups.drop(_a, "skill_sprint"), _a.items.size(),
		_world.pickups.list.size()], [false, 1, 0])
	_a.items = {}
	_check("the ship waits as long as they like", [_flight.stage, _flight.jumps_at], ["flying", 0.0])


func _check_countdown() -> void:
	_a.teleport(IN_HATCH)
	_step()
	_check("the first on the hatch starts the countdown", _flight.jumps_at - _world.run_time, Dials.of("flight_jump_time"), 0.01)
	var at := _flight.jumps_at
	_step()
	_check("... which runs", _flight.jumps_at, at)
	_a.teleport(_flight.spot(_a))
	_step()
	_check("stepping off stops it", _flight.jumps_at, 0.0)
	_c.alive = false
	_a.teleport(IN_HATCH)
	_b.teleport(IN_HATCH + Vector3(1.0, 0.0, 0.0))
	_step()
	_check("all the living on it: a short one", _flight.jumps_at - _world.run_time, Dials.of("flight_ready_time"), 0.01)
	at = _flight.jumps_at
	_b.teleport(_flight.spot(_b))
	_step()
	_check("... that one more step does not lengthen", _flight.jumps_at, at)
	_b.position = IN_HATCH + Vector3(0.0, ShipBay.HATCH_REACH + 1.0, 0.0)
	_check("high over it is not on it", ShipBay.in_hatch(_b.position), false)
	_c.alive = true


func _check_jump() -> void:
	_b.teleport(_flight.spot(_b))
	_a.teleport(IN_HATCH)
	_world.run_time = _flight.jumps_at
	_flight.step()
	_check("the hatch opens", [_flight.stage, _jumped], ["jumping", [1]])
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("... under who stands on it", _ray(IN_HATCH + Vector3.UP, Vector3.DOWN * 20.0), {})
	_check("... only there", _ray(_b.position + Vector3.UP, Vector3.DOWN * 5.0).is_empty(), false)
	var before := _world.level
	_world._server_tick(NetConst.PHYS_DT)
	_check("they fall for a moment", _world.level == before, true)
	_world.run_time = _flight.jumps_at + 0.01
	_flight.step()
	_flight.step()
	_world._server_tick(NetConst.PHYS_DT)
	await _frames(3)
	_check("then the next planet", [_world.level != before, _world.stages.info.stage, _world.stages.info.planet],
		[true, 1, _planet(1)])
	_check("... with everybody, also from beside the hatch, on its ground", _world.players.values().all(func(p: Player) -> bool:
		return p.alive and absf(p.position.y - _world.level.height_at(p.position.x, p.position.z)) < 3.0), true)
	_check("the flight is over, the room gone", [_flight.on(), _world.get_node_or_null("ShipBay") == null], [false, true])


func _check_boards() -> void:
	var slot := _world.enemies.spawn(_world.enemies.defs[0].id, Vector3(20.0, 2.0, 0.0), {}, 1.0)
	_world.enemies.hp[slot] = 1000.0
	Combat.deal(_world, {"kind": "player", "id": 2}, {"kind": "enemy", "id": slot}, 300.0, "pure", 0.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 100.0, "pure", 0.0)
	_world.give_item(_b, "skill_sprint", 2)
	var add := func(ctx: Dictionary) -> void:
		for entry: Dictionary in ctx.players:
			if entry.peer_id == 1:
				entry.lines.append("hello")
	Hooks.on("flight.boards", add)
	var boards := _world.stats.boards()
	Hooks.off("flight.boards", add)
	_check("a board each, the most damage first", boards.map(func(b: Dictionary) -> int: return b.peer_id), [2, 1, 3])
	_check("... with the damage and its share", [boards[0].damage, boards[1].damage, boards[0].share], [300, 100, 0.75])
	_check("... and a mod's lines", [boards[0].lines, boards[1].lines], [[], ["hello"]])
	var page := FlightBoard.page(boards[0], true)
	add_child(page)
	_check("a board says who, how much and what they carry", [(page.find_child("Player", true, false) as Label).text,
		(page.find_child("Damage", true, false) as Label).text, page.find_child("Items", true, false) != null],
		["T2", "300", not boards[0]["items"].is_empty()])
	page.queue_free()
	_check("numbers are easy to read", [FlightBoard.spaced(5), FlightBoard.spaced(1234), FlightBoard.spaced(1234567)],
		["5", "1 234", "1 234 567"])


func _check_changed() -> void:
	_world.set_rule("flight_allowed", 0.0, "test")
	_world.journey.go_on()
	_check("the rule \"flight_allowed\" 0: straight on", _flight.on(), false)
	_world._server_tick(NetConst.PHYS_DT)
	await _frames(3)
	_check("... to the next planet", _world.stages.info.stage, 2)
	_world.reset_rule("flight_allowed", "test")
	var change := func(ctx: Dictionary) -> void:
		ctx.wanted.planet = ""
		ctx.rules.jump_time = 7.0
	Hooks.on("flight.start", change)
	_world.journey.go_on()
	Hooks.off("flight.start", change)
	_a.teleport(IN_HATCH)
	_step()
	_check("a mod changes where it goes and how long it waits", [_flight.to, roundi(_flight.jumps_at - _world.run_time)], ["", 7])
	var d := _join(4)
	_world._place_new(d, "joined", Vector3.ZERO)
	_check("who joins now comes aboard", ShipBay.inside(d.position), true)
	_check("a second flight does not start in the first", _flight.start({}), false)
	_world._reset_run()
	await _frames(3)
	_check("a new run ends it", [_flight.on(), ShipBay.inside(_a.position), _world.stages.info.stage], [false, false, 0])


## The planet this run has drawn for `stage`.
func _planet(stage: int) -> String:
	return Journey.planet_at(stage, _world.run_seed)


## The client's side, on the same world: it only needs the level, the players and the state.
func _check_client() -> void:
	var view := FlightView.new()
	add_child(view)
	view.setup(_world)
	_world.journey.go_on()
	var state := _flight.state()
	view.apply(state)
	_check("the compartment stands in for the level", [view.bay != null, _world.level.visible], [true, false])
	_check("... with a board for everybody", view.bay.boards.filter(func(b: FlightBoard) -> bool: return b.visible).size(),
		_world.players.size())
	_check("... the blades of the hatch, the rings of the gyroscope", [view.bay._doors.size(), view.bay._rings.size()], [8, 3])
	_check("... and the way of the run in them", [state.route, view.bay._route != null], [{"done": [""],
		"ahead": [_planet(1), _planet(2), _planet(3)]}, true])
	var box := _box_of(view.bay)
	_check("the model has the measures of the solid room (%s)" % box, box.position.x < -ShipBay.HALF.x
		and box.end.x > ShipBay.HALF.x and box.end.y > ShipBay.HEIGHT and box.position.y < -ShipBay.SHAFT + 0.5
		and box.position.z < -ShipBay.HALF.y and box.end.z > ShipBay.HALF.y, true)
	_check("nobody on the hatch: no countdown", [view.time_left(), view.on_hatch()], [-1.0, [0, 4] as Array[int]])
	var bar := FlightBar.new()
	add_child(bar)
	bar.update(view, _a)
	_check("the HUD says where it goes", [bar.visible, bar._title.text, bar._time.visible],
		[true, "КУРС: " + PlanetDef.title_of(Content.planets.get(_planet(1))).to_upper(), false])
	_a.teleport(IN_HATCH)
	_step()
	view.apply(_flight.state())
	view.clock = _world.run_time
	bar.update(view, _a)
	_check("... and how long, and who is on the hatch", [bar._time.visible, bar._about.text], [true, "На люке: 1 из 4"])
	_flight.jump()
	view.apply(_flight.state())
	for i in 40:
		view._process(0.02)
	var in_the_way := 0
	for blade: MeshInstance3D in view.bay._doors:
		for corner: Vector3 in blade.mesh.get_faces():
			if Vector2(corner.x + blade.position.x, corner.z + blade.position.z).length() < ShipBay.HATCH_HALF:
				in_the_way += 1
	_check("the blades slide out of the hatch altogether", in_the_way, 0)
	_check("the picture goes dark on the way down", view._shade > 0.5, true)
	view.level_changed()
	_check("the next level: the room is gone", [view.bay, view.on(), _world.level.visible], [null, false, true])
	# Boards turn over when there are more players than places.
	var many: Array = []
	for i in 13:
		many.append((state.boards[0] as Dictionary).merged({"name": "N%d" % i, "peer_id": 100 + i}, true))
	view.apply(state.merged({"boards": many}, true))
	_check("thirteen players: every place is taken", view.bay.boards.size(), ShipBay.BOARDS.size())
	view.bay._time = ShipBayView.PAGE_TIME
	view.bay.advance(1.0, -1.0, 0.01)
	_check("... and the others follow", view.bay.boards.filter(func(b: FlightBoard) -> bool: return b.visible).size(), 3)
	view.apply(state.merged({"stage": "none"}, true))
	_check("over without a new level: it is seen again", _world.level.visible, true)
	bar.queue_free()
	view.queue_free()
	await _frames(2)


# --- Helpers -------------------------------------------------------------------

func _box_of(root: Node3D) -> AABB:
	var mi := root.find_child("bay", true, false) as MeshInstance3D
	return mi.transform * mi.get_aabb() if mi else AABB()


func _ray(from: Vector3, by: Vector3) -> Dictionary:
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + by, 1))


## How far from the axis a hero's body gets that walks from the terrace straight at the wall there, degrees clockwise.
func _walk_out(degrees: float) -> float:
	var out := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees))
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = BODY.x
	body.height = BODY.y
	query.shape = body
	query.collision_mask = 1
	query.transform.origin = ShipBay.ORIGIN + out * 8.0 + Vector3.UP * (ShipBay.TERRACE + BODY.y * 0.5 + 0.05)
	query.motion = out * 6.0
	return 8.0 + 6.0 * _world.get_world_3d().direct_space_state.cast_motion(query)[0]


func _step() -> void:
	_world.run_time += DT
	_flight.step()


func _join(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	return p


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
