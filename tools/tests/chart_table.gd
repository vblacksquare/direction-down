extends Node
## The chart table of the ship's compartment (ChartTable): the level it shows is the one the journey builds next, its
## land comes from that level's heights without taking them from the level, its words from the planet and the mood, a
## planet without a mood or one that cannot be made ahead still has them, and the table stands clear of the players.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chart_table.gd

const BARE := "test_bare"
const OWN := "test_own_generator"

var _world: World
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# Planets of a mod: one with nothing but an id, one whose generator has to run on the main thread.
	Content.planets[BARE] = PlanetDef.new({"id": BARE}, "test")
	Content.planets[OWN] = PlanetDef.new({"id": OWN, "generator": func(_s: int, _p: Array, _r: Dictionary) -> Variant:
		return null}, "test")
	_run()


func _run() -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await get_tree().process_frame
	_check_next()
	_check_words()
	_check_room_for_it()
	await _check_land()
	await _check_table()
	await _check_room()
	LevelPrep.drop_all()
	print("[test] chart_table: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## What the client works out is what the server then chooses.
func _check_next() -> void:
	var info := _world.level_info()
	var to := Journey.planet_at(int(info.stage) + 1, _world.run_seed)
	var next := ChartTable.next_level(info, to)
	var chosen := _world.stages.choose("next", {"planet": to})
	_check("the next level's planet, seed and mood are the server's", next,
		{"planet": chosen.planet, "seed": chosen.seed, "mood": chosen.mood})


func _check_words() -> void:
	_check("the first planet under a mood: name, mood, the mood's line",
		ChartTable.words({"planet": "", "mood": "plains_mist"}).map(func(t: String) -> bool: return t != ""),
		[true, true, true])
	_check("... its name", ChartTable.words({"planet": "", "mood": ""})[0], "Тихие Равнины")
	_check("without a mood the planet's own line", ChartTable.words({"planet": "ashen_coast", "mood": ""}),
		["Пепельное Взморье", "", "Море ушло из гаваней. Оно ещё возвращается."] as Array[String])
	_check("a mood of another planet is none", ChartTable.words({"planet": "ashen_coast", "mood": "plains_mist"})[1], "")
	_check("a mod's planet with no texts still has a name", ChartTable.words({"planet": BARE, "mood": ""}),
		["Test Bare", "", ""] as Array[String])


func _check_room_for_it() -> void:
	var at := ShipBay.TABLE
	var half := ShipBay.TABLE_HALF
	_check("the table is in the room", absf(at.x) + half < ShipBay.HALF.x - 0.5 and absf(at.z) + half < ShipBay.HALF.y, true)
	_check("... off the hatch", at.x - half > ShipBay.HATCH.x + ShipBay.HATCH_HALF + 0.6, true)
	var spots: Array = range(ShipBay.SPOTS_IN_ROW * ShipBay.SPOT_ROWS).map(func(n: int) -> Vector3:
		return ShipBay.spot(n) - ShipBay.ORIGIN)
	_check("... and nobody appears in it", spots.all(func(s: Vector3) -> bool:
		return absf(s.x - at.x) > half + 0.4 or absf(s.z - at.z) > half + 0.4), true)
	var room := ShipBay.body()
	_check("it is solid", room.get_children().any(func(c: Node) -> bool:
		var shape := c as CollisionShape3D
		return shape != null and shape.position.is_equal_approx(at + Vector3(0.0, ShipBay.TABLE_TOP * 0.5, 0.0))), true)
	room.free()


## The heights of the level made ahead, read for the table and left for the level.
func _check_land() -> void:
	for id: String in ["", "ashen_coast", "native_city"]:
		var info := {"planet": id, "seed": 4242}
		LevelPrep.expect(info)
		var layout: LevelGenerator.Layout = null
		while layout == null:
			await get_tree().process_frame
			layout = LevelPrep.expected_layout(4242, id)
		var rows := ChartTable.CELLS + 1
		var values := PackedFloat32Array()
		values.resize(rows * rows * 2)
		ChartTable.read_rows(layout, values, 0, rows)
		var whole := values.duplicate()
		values.fill(0.0)
		for part in ChartTable.PARTS:
			ChartTable.read_rows(layout, values, rows * part / ChartTable.PARTS, rows * (part + 1) / ChartTable.PARTS)
		_check("'%s': read in parts it is the same land" % id, values == whole, true)
		var span := ChartTable.level_values(values)
		var low := 1.0
		var high := 0.0
		for k in range(0, values.size(), 2):
			low = minf(low, values[k])
			high = maxf(high, values[k])
		_check("'%s': the land has a shape (%.1f m), as shares of it" % [id, span], [span > 1.0, low, high], [true, 0.0, 1.0])
		var planet: PlanetDef = Content.planets.get(id)
		var stones := ChartTable.stones_of(layout, PlanetDef.pieces_of(planet), values, 0.3)
		_check("'%s': its structures stand on the table (%d)" % [id, stones.size()], stones.size() > 0 and stones.all(
			func(s: Array) -> bool: return absf(s[0].x) <= ChartTable.SIDE * 0.5 and absf(s[0].z) <= ChartTable.SIDE * 0.5),
			true)
		_check("'%s': the layout stays for the level to take" % id,
			LevelPrep.taken(4242, id, LevelGenerator.planet_rules(planet)) != null, true)
		LevelPrep.drop_all()
	_check("nothing is there for a level nobody expects", LevelPrep.expected_layout(4242, ""), null)


## The node: flat until the heights are there, then the land rises.
func _check_table() -> void:
	var table := ChartTable.new()
	add_child(table)
	table.setup(ShipBayView.LOOK.duplicate(), {"planet": "ashen_coast", "seed": 7, "mood": "coast_storm"})
	_check("flat before the heights", table._rise, 0.0)
	_check("... with the words up", (table.get_node("Planet") as Label3D).text, "Пепельное Взморье")
	var waited := 0
	while table._rise < 1.0 and waited < 2000:
		table._process(0.1)
		await get_tree().process_frame
		waited += 1
	_check("the land rises", [table._rise, table._ground.get_shader_parameter("rise")], [1.0, 1.0])
	_check("... from a picture of the heights", table._ground.get_shader_parameter("map") is Texture2D, true)
	_check("... no higher than the table allows",
		float(table._ground.get_shader_parameter("height")) <= ChartTable.HIGHEST, true)
	table.free()
	var other := ChartTable.new()
	add_child(other)
	other.setup(ShipBayView.LOOK.duplicate(), {"planet": OWN, "seed": 7, "mood": ""})
	for i in 40:
		other._process(0.5)
	_check("a generator of the main thread is not run ahead: the table stays flat",
		[other._rise, other._layout == null], [0.0, true])
	other.free()
	LevelPrep.drop_all()


## In the room: the table and its chart with a flight, neither on the way home, and a mod may leave it bare.
func _check_room() -> void:
	var next := {"planet": "", "seed": 7, "mood": "plains_mist"}
	var with := _bay(next)
	await get_tree().process_frame
	_check("a flight has the table and its chart", [_stone(with).visible, with.has_node("ChartTable")], [true, true])
	with.free()
	var home := _bay({})
	_check("the way home has neither", [_stone(home).visible, home.has_node("ChartTable")], [false, false])
	home.free()
	Hooks.on("flight.look", func(ctx: Dictionary) -> void: ctx.look.chart = false)
	var bare := _bay(next)
	_check("'flight.look' may leave the table bare", [_stone(bare).visible, bare.has_node("ChartTable")], [true, false])
	bare.free()
	LevelPrep.drop_all()


func _bay(next: Dictionary) -> ShipBayView:
	var bay := ShipBayView.new()
	add_child(bay)
	bay.setup(_world.level, {"from": "", "boards": []}, "", next)
	return bay


func _stone(bay: ShipBayView) -> Node3D:
	return bay.find_child("table", true, false) as Node3D


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		print("[test] ok: %s" % what)
	else:
		_failed += 1
		print("[test] FAILED: %s: got %s, want %s" % [what, got, want])
