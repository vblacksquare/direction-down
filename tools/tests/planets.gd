extends Node
## Planets of mods (ModApi.planet), with tools/tests/mods/example_ice_planet: the server names the planet of a level; it has air,
## rules, pieces and dressing of its own; its generator gives server and client the same ground, on which a run can be
## played; a broken one is reported and replaced. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/planets.gd

const DRAWN_START := true
const SMALL := {"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}

var _world: World
var _api: ModApi
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("client")
	Mods._activate(ModInfo.from_file("res://tools/tests/mods/example_ice_planet/mod.json"))
	_api = Mods._instances.back().api
	_api.on("level.rules", func(ctx: Dictionary) -> void: ctx.rules.merge(SMALL, true))
	_check("the example has no problems", Mods.check(), [])
	_world = World.new()
	add_child(_world)
	GameModeDef.select("ice")
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_world()
	_check_client()
	_check_choice()
	_check_dress()
	_check_bad()
	print("[test] planets: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_world() -> void:
	var level := _world.level
	_check("the mode's runs begin on its planet", [_world.stages.info.planet, PlanetDef.current.id], ["ice", "ice"])
	_check("the ground is the mod's", level.layout.drawn_boxes.size() > 10 and level.layout.placements.is_empty(), true)
	_check("spawn and boss's site are level", [_relief(level, level.spawn_rect), _relief(level, level.target_rect)], [0.0, 0.0])
	_check("... and there are dunes between them", _relief(level, Rect2(-60.0, -60.0, 120.0, 120.0)) > 2.0, true)
	var box: Array = level.layout.boxes[0]
	_check("pillars are in the way of enemies", level.height_at(box[0], box[2]) > level.layout.terrain_at(box[0], box[2]) + 0.5, true)
	_check("the map has its objects", _world.objects.list.size() > 10, true)
	var p := _world._join_player(1, "A", "")
	p.set_process(false)
	for i in 60:
		_world._server_tick(NetConst.PHYS_DT)
	_check("a player stands on it", p.is_on_floor() and absf(p.position.y) < 0.2, true)
	p.position = Vector3(box[0], box[1] + box[4] * 0.5 + 1.0, box[2])
	for i in 60:
		_world._server_tick(NetConst.PHYS_DT)
	_check("... and on a pillar", p.position.y > box[1] + box[4] * 0.5 - 0.1, true)
	_check("the boss can come", _world.boss_fight.activate({"kind": "none", "id": 0}), true)


func _check_client() -> void:
	# The bodies of the structures are part of the ground as well; a client puts them there with the objects.
	_world.objects._clear()
	var seen := {}
	var redden := func(ctx: Dictionary) -> void:
		seen.merge(ctx)
		ctx.air.sun_energy = 3
		ctx.air.fog_max = "thick"
	Hooks.on("level.atmosphere", redden)
	var level := _build(true, _world.stages.info)
	Hooks.off("level.atmosphere", redden)
	_check("a client builds the same ground", [level.heights == _world.level.heights, level.layout.boxes == _world.level.layout.boxes],
		[true, true])
	_check("its air is the planet's", [level._env.fog_light_color, level._sky_mat.get_shader_parameter("horizon_color"),
		level._sky_mat.get_shader_parameter("planet_radius")], [Color(0.62, 0.55, 0.6), Color(0.7, 0.5, 0.5), 0.0])
	_check("... what it does not say is the first one's", snappedf(level._env.adjustment_contrast, 0.01), 1.04)
	_check("a client mod has the last word", [level._sun.light_energy, seen.planet], [3.0, "ice"])
	_check("... unless it is nonsense", level.air.fog_max, LevelAtmosphere.DEFAULTS.fog_max)
	level.free()
	level = _build(true, {})
	_check("the first planet is as it was", [level._env.fog_light_color, snappedf(level._sun.light_energy, 0.01), level.layout.placements.is_empty()],
		[LevelAtmosphere.DEFAULTS.fog_color, 1.6, false])
	level.free()


func _check_choice() -> void:
	_check("the next level stays on the planet", _world.stages.choose("next").planet, "ice")
	_check("... unless a mod says otherwise", _world.stages.choose("next", {"planet": ""}).planet, "")
	GameModeDef.select("story")
	var first: String = _world.stages.choose("run").planet
	_check("the story begins on a green planet (%s)" % first, first == "" or (Content.planets[first] as PlanetDef).green, true)


func _check_dress() -> void:
	var flat: Array = []
	flat.resize((LevelPieceDef.STEPS + 1) * (LevelPieceDef.STEPS + 1))
	flat.fill(0.0)
	_api.level_piece({"id": "ice_arch", "heights": flat, "planets": ["ice"]})
	var has := func(planet: Variant) -> bool:
		return PlanetDef.pieces_of(planet).any(func(p: LevelPieceDef) -> bool: return p.id == "ice_arch")
	_check("a piece of the planet is found there only", [has.call(Content.planets.ice), has.call(null)], [true, false])
	_api.planet({"id": "bare", "common_pieces": false, "rules": {"river": false}})
	_check("a planet without common pieces takes the plain ones", PlanetDef.pieces_of(Content.planets.bare).size(),
		LevelBuiltinPieces.all().size())
	var level := _build(false, {"planet": "bare"})
	_check("it has its own rules", [level.rules.river, level.layout.rivers.size()], [false, 0])
	level.free()

	Content.register_level_textures({"terrain": {"grass": {"albedo": "snow.png"}}}, "ice")
	Content.register_level_scatter("bush", ["ice_bush.glb"], "ice")
	Content.register_level_vista({"path": "ice_peak.glb"}, "ice")
	PlanetDef.current = Content.planets.ice
	_check("its own ground, the rest from the first planet", [PlanetDef.dress("textures").terrain.grass.albedo,
		PlanetDef.dress("textures").terrain.has("rock")], ["snow.png", Content.level_textures.terrain.has("rock")])
	_check("its own bushes and horizon", [PlanetDef.dress("scatter").bush, PlanetDef.dress("vista").size()], [["ice_bush.glb"], 1])
	PlanetDef.current = null
	_check("the first planet keeps its own", [PlanetDef.dress("textures"), PlanetDef.dress("vista")],
		[Content.level_textures, Content.level_vista])


func _check_bad() -> void:
	_api.planet({"id": "typo", "atmosphere": {"fog_colour": Color.RED, "fog_end": "far"}, "rules": {"rivr": true}, "textures": "nowhere"})
	_check("mistakes are reported", Mods.problems.slice(-4), [
		"example_ice_planet: planet typo: atmosphere: unknown field \"fog_colour\" (did you mean \"fog_color\"?)",
		"example_ice_planet: planet typo: atmosphere: fog_end has the wrong type",
		"example_ice_planet: planet typo: rules: unknown field \"rivr\" (did you mean \"river\"?)",
		"example_ice_planet: planet typo: nothing found in nowhere"])
	_api.planet({"id": "half", "generator": func(_s: int, _p: Array[LevelPieceDef], _r: Dictionary) -> LevelGenerator.Layout:
		return LevelGenerator.Layout.new()})
	var level := _build(false, {"planet": "half"})
	_check("a generator without a level is reported", Mods.problems.back().begins_with("example_ice_planet: planet half: the generator"), true)
	_check("... and the game's steps in", level.layout.placements.is_empty(), false)
	level.free()


# --- Helpers -------------------------------------------------------------------

func _build(visuals: bool, info: Dictionary) -> Level:
	var level := Level.new()
	add_child(level)
	level.build(int(info.get("seed", 1)), visuals, info)
	return level


## Highest less lowest ground in `r`.
func _relief(level: Level, r: Rect2) -> float:
	var low := INF
	var high := -INF
	for i in 21:
		for j in 21:
			var y := level.layout.terrain_at(lerpf(r.position.x, r.end.x, i / 20.0), lerpf(r.position.y, r.end.y, j / 20.0))
			low = minf(low, y)
			high = maxf(high, y)
	return snappedf(high - low, 0.01)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
