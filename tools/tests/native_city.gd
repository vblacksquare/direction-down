extends Node
## The third planet of the base game, the last city of the natives: the planet is registered whole; levels of several
## seeds have canals, bridges, terraces and watchtowers, and everything that matters is walked to from the spawn with
## the default jump; a client builds the same ground. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/native_city.gd

const ID := "native_city"
const CityPlan := preload("res://mods/core/city_plan.gd")
const Watch := preload("res://mods/core/city_watch.gd")
const View := preload("res://mods/core/city_watch_view.gd")
const Lights := preload("res://mods/core/city_lights.gd")
const DT := 1.0 / 30.0
const SEEDS := [2, 11, 29, 47, 131]
const SPOTS := 300

var _world: World
var _frames := 0
var _failed := 0
var _planet: PlanetDef


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_planet = Content.planets[ID]
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEEDS[0])
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEEDS[0])
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_registry()
	for s: int in SEEDS:
		_check_seed(s)
	_check_made_ahead()
	_check_watch()
	_check_quiet_alarm()
	_check_client()
	print("[test] native_city: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The city's alarm goes up with no horn: nothing but that one message says so, so it is not left among a tick's
## events, which may be lost.
func _check_quiet_alarm() -> void:
	_world.ready_peers[99] = true
	_world.director.alarms.raised.erase("natives")
	_world.events.clear()
	_world.director.alarms.raise("natives", true)
	_check("a quiet alarm is not left to the events that may be lost",
		_world.events.filter(func(e: Array) -> bool: return e[0] == "alarm"), [])
	_world.ready_peers.erase(99)


func _check_registry() -> void:
	_check("the mods have no problems", Mods.check(), [])
	_check("it has a name and a line", [PlanetDef.title_of(_planet), PlanetDef.line_of(_planet) != ""], ["Последний Город", true])
	var own := PlanetDef.pieces_of(_planet)
	_check("it is built of its own pieces only", own.all(func(p: LevelPieceDef) -> bool: return p.id.begins_with("nc_")), true)
	_check("... enough of them", own.size() >= 25, true)
	_check("the first planet has none of them",
		PlanetDef.pieces_of(null).any(func(p: LevelPieceDef) -> bool: return p.id.begins_with("nc_")), false)


## The plan is worked out on the level's worker thread, ahead of a journey's arrival, and is the same there.
func _check_made_ahead() -> void:
	var rules := LevelGenerator.planet_rules(_planet)
	LevelPrep.expect({"planet": ID, "seed": SEEDS[0], "stage": 0})
	var ahead := LevelPrep.taken(SEEDS[0], ID, rules)
	_check("the city is made ahead", ahead != null, true)
	if ahead == null:
		return
	ahead.finish()
	var now := Level.own_layout(_planet, SEEDS[0], PlanetDef.pieces_of(_planet), rules)
	_check("... the same as on the spot", [ahead.layout.boxes == now.boxes, ahead.layout.placements.size()],
		[true, now.placements.size()])


## One seed: what the plan puts down, and that all of it can be walked to.
func _check_seed(s: int) -> void:
	var tag := "seed %d: " % s
	var level := Level.new()
	add_child(level)
	var began := Time.get_ticks_usec()
	level.build(s, false, {"planet": ID})
	print("[test] built seed %d in %.2f s" % [s, (Time.get_ticks_usec() - began) / 1e6])
	var layout := level.layout
	var count := {}
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece":
			var piece: LevelPieceDef = Content.level_pieces[pl.id]
			for t: String in piece.tags:
				count[t] = count.get(t, 0) + 1
	_check(tag + "houses, yards and a hall or two", [count.get("city_house", 0) > 100, count.get("city_yard", 0) > 15,
		count.get("city_hall", 0) >= 1], [true, true, true])
	_check(tag + "terraces with walls and stairs", [count.get("city_wall_1", 0) > 20, count.get("city_stair_1", 0) >= 4],
		[true, true])
	_check(tag + "two canals and their bridges", [count.get("city_canal", 0) > 20, count.get("city_bridge", 0) >= 12,
		count.get("city_crossing", 0)], [true, true, 1])
	_check(tag + "watchtowers", count.get("city_watch", 0) >= 6, true)
	_check(tag + "one of each landmark", [count.get("city_belfry", 0), count.get("city_temple", 0),
		count.get("city_granary", 0), count.get("city_gate", 0)], [1, 1, 1, 1])
	_check(tag + "an aqueduct", count.get("city_aqueduct", 0) >= 10, true)
	_check(tag + "streets with stones, washing and carts", [count.get("city_paving", 0) > 150, count.get("city_line", 0) > 8,
		count.get("city_kerb", 0) > 30], [true, true, true])
	_check(tag + "carved lines to the square", [count.get("city_way", 0) >= 8, count.get("city_way_turn", 0) <= 1], [true, true])
	var into_square := layout.placements.filter(func(pl: Dictionary) -> bool:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		return piece != null and (piece.has_tag("city_line") or piece.has_tag("city_kerb") or piece.has_tag("city_aqueduct")) \
			and pl.center.distance_to(Vector3(layout.target_rect.get_center().x, pl.center.y, layout.target_rect.get_center().y)) < 30.0)
	_check(tag + "nothing new on the great square", into_square.size(), 0)
	_check(tag + "the boss's site is far from the spawn", layout.target_rect.get_center().length() >= 130.0, true)
	var flat := true
	var r := layout.target_rect
	var x := r.position.x + 0.5
	while x < r.end.x:
		var z := r.position.y + 0.5
		while z < r.end.y:
			flat = flat and absf(level.height_at(x, z)) < 0.01
			z += 1.0
		x += 1.0
	_check(tag + "... and clear and flat", flat, true)

	var seen := _walk(level)
	_check(tag + "the boss's site is walked to from the spawn", _reached(level, seen, _target(level)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var lost: Array[Vector3] = []
	for i in SPOTS:
		var p := level.chest_point(rng)
		if not _reached(level, seen, p):
			lost.append(p.snappedf(0.1))
	_check(tag + "spots for chests are reached (lost at most 1 in 100)", lost.size() <= SPOTS / 100, true)
	if lost.size() > SPOTS / 100:
		print("    lost: ", lost.slice(0, 12))
	var terraces: Array[Vector3] = []
	for pl: Dictionary in layout.placements:
		if pl.kind == "piece" and Content.level_pieces[pl.id].has_tag("city_stair_1") and absf(pl.center.x) < level.map_half - 10.0 \
				and absf(pl.center.z) < level.map_half - 10.0:
			# The landing at the head of the flight.
			var up: Vector3 = pl.center + Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER) * Vector3(0.0, 0.0, -2.4)
			up.y = level.height_at(up.x, up.z)
			if absf(up.y - CityPlan.TIER) > 0.1 or not _reached(level, seen, up):
				terraces.append(up.snappedf(0.1))
	_check(tag + "every flight leads up to its terrace", terraces, [] as Array[Vector3])
	var back := _walk(level, true)
	var trapped: Array[Vector2] = []
	var side := int(level.map_half * 4.0)
	for k in seen.size():
		if seen[k] == 1 and back[k] == 0:
			trapped.append(Vector2(k % side, k / side) * 0.5 - Vector2.ONE * (level.map_half - 0.25))
	# Cells of half a metre: a few are slivers between a wall and a pot.
	_check(tag + "nowhere to get into and not out of (cells)", trapped.size() <= 40, true)
	print("[test] seed %d: %d cells one cannot walk back from %s" % [s, trapped.size(), trapped.slice(0, 8)])
	level.free()


## On the server: the city's guard is there from the first minute, and the watchtowers see, call and can be put out.
func _check_watch() -> void:
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	p.god = true
	_world.enemies_frozen = true
	_world._physics_process(DT)
	var towers := 0
	for pl: Dictionary in _world.level.layout.placements:
		if pl.kind == "piece" and Content.level_pieces[pl.id].has_tag(Watch.TAG):
			towers += 1
	var lamps := _lamps(Watch.LAMP)
	_check("a lamp on every watchtower", lamps.size(), towers)
	var army := 0
	for i in _world.enemies.alive.size():
		if _world.enemies.alive[i] and _world.enemies.defs[_world.enemies.etype[i]].id.begins_with("army_"):
			army += 1
	_check("the army is there from the start", army >= 6, true)
	_check("... and its alarm is up", _world.director.alarms.raised.has("natives"), true)
	var before_return := _world.enemies.alive_count
	Hooks.emit("run.started", {"world": _world, "seed": _world.run_seed, "resumed": true})
	_check("... and waits for a run gone on with", _world.enemies.alive_count - before_return, 6)
	if lamps.is_empty():
		return

	var e: Dictionary = lamps[0]
	var again: Dictionary = e.state.duplicate(true)
	_check("the same beam for everybody", Watch.spot(again, 77.7), Watch.spot(e.state, 77.7))
	_check("... which moves", Watch.spot(e.state, 1.0).distance_to(Watch.spot(e.state, 5.0)) > 4.0, true)
	var roofed := 0
	var samples := 0
	for lamp: Dictionary in lamps:
		for k in 40:
			var at := Watch.spot(lamp.state, k * 0.45)
			samples += 1
			if _world.level.height_at(at.x, at.z) > 1.5:
				roofed += 1
	_check("the light goes along the streets, not over the houses", roofed < samples / 12, true)

	var tick: Callable = Content.entities[Watch.LAMP].tick
	var saw := _stand_in(p, e, tick, 0.0)
	_check("who stands in the light is seen after a moment", [saw > Watch.NOTICE - 0.1, saw < Watch.NOTICE + 0.3], [true, true])
	_check("... and the light stays there", [Watch.locked(e.state, _world.run_time + 1.0),
		Watch.spot(e.state, _world.run_time + 1.0).distance_to(p.position) < 1.0], [true, true])
	var before := _world.enemies.alive_count
	_stand_in(p, e, tick, Watch.COOLDOWN + 1.0)
	_check("the second time it calls a patrol", _world.enemies.alive_count - before, 2)

	# Away from the light nothing builds up.
	_world.run_time += Watch.COOLDOWN + 2.0
	var lock_at := float(e.state.lock_at)
	for k in 90:
		_world.run_time += DT
		var at := Watch.spot(e.state, _world.run_time) + Vector3(Watch.RADIUS + 2.0, 0.0, Watch.RADIUS + 2.0)
		p.position = Vector3(at.x, _world.level.height_at(at.x, at.z), at.z)
		tick.call(_world, e, DT)
	_check("beside the light one is not seen", float(e.state.lock_at), lock_at)

	var view := View.lamp(e)
	_world.entities.add_child(view)
	view._process(DT)
	view.free()

	var lit := _lamps(Watch.LAMP).size()
	Hooks.emit("boss.killed", {"world": _world, "enemy": 0, "def_id": "a_mini_boss", "fight": 1})
	_check("a mini-boss or a called boss leaves the lamps lit", _lamps(Watch.LAMP).size(), lit)

	_world.entities.hurt(e.id, 10000.0)
	_check("a lamp can be shot out", [_world.entities.info(e.id), _lamps(Watch.DARK).size()], [{}, 1])
	_world.enemies_frozen = false
	Hooks.emit("boss.killed", {"world": _world, "enemy": 0, "def_id": "guardian", "fight": 0})
	_check("... and they all go out as the city's keeper falls", _lamps(Watch.LAMP).size(), 0)


func _lamps(def: String) -> Array:
	return _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == def)


## Keeps the hero in the middle of the lamp's light from `after` seconds on until the tower calls; the seconds it took.
func _stand_in(p: Player, e: Dictionary, tick: Callable, after: float) -> float:
	_world.run_time += after
	var lock_at := float(e.state.get("lock_at", -1.0))
	for k in 300:
		_world.run_time += DT
		var at := Watch.spot(e.state, _world.run_time)
		p.position = Vector3(at.x, _world.level.height_at(at.x, at.z), at.z)
		tick.call(_world, e, DT)
		if float(e.state.get("lock_at", -1.0)) != lock_at:
			return (k + 1) * DT
	return -1.0


func _check_client() -> void:
	_world.objects._clear()
	_world.solids.clear()  # (walkable solids are ground: the sleeping Guardian's, on the server's level only)
	var server := _world.level
	var level := Level.new()
	add_child(level)
	level.build(SEEDS[0], true, {"planet": ID})
	_check("a client builds the same ground", [level.heights == server.heights, level.layout.boxes == server.layout.boxes],
		[true, true])
	# Joined square by square (PlanetDef.merge_pieces): vertices are counted, not meshes.
	var windows := 0
	var lights := 0
	var goods := 0
	var meshes := 0
	var near := 0
	var hidden_too_soon := 0
	for node: MeshInstance3D in level.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for i in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(i) as ShaderMaterial
			if material == null:
				continue
			var path := material.shader.resource_path
			if path.ends_with("city_window.gdshader"):
				windows += node.mesh.surface_get_array_len(i)
			elif path.ends_with("city_glow.gdshader"):
				lights += node.mesh.surface_get_array_len(i)
			elif path.ends_with("city_goods.gdshader"):
				goods += node.mesh.surface_get_array_len(i)
		if node.name.begins_with("Merged") or node.name.begins_with("@MeshInstance3D"):
			meshes += 1
		if node.visibility_range_end > 0.0:
			near += 1
			var radius := node.mesh.get_aabb().size.length() * 0.5
			if node.visibility_range_end < LevelMerge.NEAR_SEEN + radius - 0.01 \
					or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				hidden_too_soon += 1
	_check("small things are only drawn near, without a shadow", near > 100, true)
	_check("... and none goes while any of it could be close", hidden_too_soon, 0)
	_check("its windows are its own to put out", windows > 10000, true)
	_check("... and what they light goes with them", lights > 10000, true)
	_check("what people left is there", goods > 100000, true)
	print("[test] joined meshes: %d, %d of them of small things" % [meshes, near])
	_check("the pieces are joined, and only the small things in small squares", [meshes - near > 40, meshes - near < 600],
		[true, true])
	_check("its shade is not black", [level.air.fill_energy > 0.0, level.air.shadow_opacity < 0.7], [true, true])
	_check("... and they go dark as the run goes on", [Lights.gone(0.0) < 0.25, Lights.gone(300.0) > Lights.gone(100.0),
		Lights.gone(10000.0) < Lights.MOURNING], [true, true, true])
	level.free()


func _target(level: Level) -> Vector3:
	var c := level.target_rect.get_center()
	return Vector3(c.x, level.height_at(c.x, c.y), c.y)


## Cells (0.5 m) walked to from the spawn: up by no more than a step, down by anything. `back`: the cells the spawn
## is walked to from, by the same rule.
func _walk(level: Level, back: bool = false) -> PackedByteArray:
	var side := int(level.map_half * 4.0)
	var half := level.map_half
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = level.height_at(-half + i * 0.5 + 0.25, -half + j * 0.5 + 0.25)
	var seen := PackedByteArray()
	seen.resize(side * side)
	var queue := PackedInt32Array([(side / 2) * side + side / 2])
	seen[queue[0]] = 1
	var at := 0
	while at < queue.size():
		var k := queue[at]
		at += 1
		var i := k % side
		var up := heights[k] + Reachability.STEP
		var down := heights[k] - Reachability.STEP
		for n: int in [k - 1 if i > 0 else -1, k + 1 if i < side - 1 else -1, k - side, k + side]:
			if n < 0 or n >= side * side or seen[n] == 1 or (heights[n] < down if back else heights[n] > up):
				continue
			seen[n] = 1
			queue.append(n)
	return seen


func _reached(level: Level, seen: PackedByteArray, p: Vector3) -> bool:
	var side := int(level.map_half * 4.0)
	var i := clampi(floori((p.x + level.map_half) * 2.0), 0, side - 1)
	var j := clampi(floori((p.z + level.map_half) * 2.0), 0, side - 1)
	for dj in [0, -1, 1]:
		for di in [0, -1, 1]:
			if seen[clampi(j + dj, 0, side - 1) * side + clampi(i + di, 0, side - 1)] == 1:
				return true
	return false


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("    FAIL %s: got %s, want %s" % [what, got, want])
