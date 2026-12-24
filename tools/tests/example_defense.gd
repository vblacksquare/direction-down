extends Node
## mods_src/example_defense on a server World: the lamp and its pads, a tower bought and raised, waves that walk at
## the lamp, the win after the last one and the loss when the lamp goes out. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_defense.gd

const DT := 1.0 / 60.0

var _world: World
var _p: Player
var _mod: ModBase
var _frames := 0
## [won, wave] of every run that ended.
var _ends: Array = []
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/example_defense/mod.json"))
	_mod = Mods._instances.back()
	GameModeDef.select("example_defense")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ends.append([ctx.won, _mod.get("_wave")]))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_run()


func _run() -> void:
	_check("the mod loaded without problems",
		(Mods.problems + ModCheck.run([])).filter(func(t: String) -> bool: return "example_defense" in t), [])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.5, 4.0))
	_world.set_character(_p, "spearman")
	_step(2)
	var lamp := _one("example_defense_lamp")
	_check("the run puts down the lamp and eight pads",
		[lamp.is_empty(), _all("example_defense_pad").size()], [false, 8])
	_check("the player has gold to begin with", _p.gold >= 60.0, true)
	_check("no director spawns anything", _world.enemies.alive_count, 0)
	var pad: Dictionary = _all("example_defense_pad")[0]
	_p.teleport(pad.position + Vector3(0.5, 0.3, 0.0))
	_p.gold = 100.0
	_check("a tower is bought", [_mod.build(_world, _p, pad.id, "gun"), _p.gold, _all("example_defense_gun").size()],
		[true, 70.0, 1])
	_check("... and raised", [_mod.build(_world, _p, pad.id, "gun"), _p.gold,
		_all("example_defense_gun")[0].state.level], [true, 10.0, 2])
	_check("... not without the gold", [_mod.build(_world, _p, pad.id, "gun"), _p.gold], [false, 10.0])
	_check("... and not as another kind", _mod.build(_world, _p, pad.id, "frost"), false)
	_p.teleport(Vector3(0.0, 0.5, 4.0))
	# The first wave comes when the building time is up.
	_mod.set("_left", 0.1)
	_step(60)
	_check("a wave comes", _world.enemies.alive_count > 0, true)
	var start := _nearest_to(lamp.position)
	_step(600)
	_check("it walks at the lamp", _nearest_to(lamp.position) < start - 10.0, true)
	_clear_wave()
	_step(60)
	_check("the wave done, there is time to build again", _mod.get("_phase"), "build")
	for wave in range(2, 6):
		_mod.set("_left", 0.1)
		_step(60)
		_clear_wave()
		_step(60)
	_check("after the fifth wave the run is won", _ends, [[true, 5]])
	_check_lost()
	print("[test] example_defense: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_lost() -> void:
	_world._reset_run()
	_ends.clear()
	_step(5)
	var lamp := _one("example_defense_lamp")
	_check("a new run has a new lamp", [_world.run_over, lamp.health == lamp.max_health], [false, true])
	_world.entities.hurt(lamp.id, 1e9)
	_step(60)
	_check("the lamp gone, the run is lost", _ends.back()[0], false)


func _clear_wave() -> void:
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 1e9, "pure", 0.0)


func _nearest_to(at: Vector3) -> float:
	var best := INF
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			best = minf(best, _world.enemies.pos[i].distance_to(at))
	return best


func _all(def_id: String) -> Array:
	return _world.entities.list.values().filter(func(e: Dictionary) -> bool: return e.def == def_id)


func _one(def_id: String) -> Dictionary:
	var found := _all(def_id)
	return {} if found.is_empty() else found[0]


func _step(ticks: int) -> void:
	for n in ticks:
		_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
