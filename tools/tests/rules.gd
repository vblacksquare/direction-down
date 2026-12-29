extends Node
## Rules (Dials.RULES): the plain numbers of the run's rules. What a mod, a mode, server code and the console set, who
## counts when several do, what a new run keeps, and that the game goes by them, on a real server-side World with the
## base game loaded. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/rules.gd

const NOBODY := {"kind": "none", "id": 0}

var _world: World
var _a: Player
var _b: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)
	_world.director.max_enemies = 0
	_a = _player(1, Vector3(0.0, 0.1, 0.0))
	_b = _player(2, Vector3(1.5, 0.1, 0.0))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_table()
	_check_untouched()
	_check_layers()
	_check_mods()
	_check_mode()
	_check_own_rule()
	_check_client()
	_check_console()
	_check_revival()
	_check_game()
	Dials.restore()
	print("[test] rules: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A number as the docs write it, not rounded for a player (Describe.number).
func _exact(v: float) -> String:
	return String.num(v, 4).trim_suffix(".0")


## Every rule has a description, a default within its limits and a row in the docs.
func _check_table() -> void:
	var doc := FileAccess.get_file_as_string("res://docs/modding.md")
	var bad: Array[String] = []
	for id: String in Dials.RULES:
		var r: Array = Dials.RULES[id]
		var key := Dials.rule_desc_key(id)
		if TranslationServer.translate(key) == StringName(key) or r[0] < r[1] or r[0] > r[2] or Dials.GAME.has(id) \
				or not doc.contains("| `%s` | %s | %s-%s |" % [id, _exact(r[0]), _exact(r[1]),
				_exact(r[2])]):
			bad.append(id)
	_check("every rule is described", bad, [])


func _check_untouched() -> void:
	var off: Array = []
	for id: String in Dials.RULES:
		if Dials.of(id) != Dials.RULES[id][0]:
			off.append(id)
	_check("with no mods every rule is at its default", off, [])
	_check("an item's text reads the rules", "8 с" in Describe.item(Content.items["aegis_core"], 1), true)


func _check_layers() -> void:
	_world.set_rule("revive_time", 6.0, "a")
	_world.set_rule("revive_time", 7.0, "b")
	_check("the latest set counts", Dials.of("revive_time"), 7.0)
	_world.set_rule("revive_time", 8.0, "a")
	_check("... also when the earlier one sets again", Dials.of("revive_time"), 8.0)
	_world.reset_rule("revive_time", "a")
	_check("... and the other's is back without it", Dials.of("revive_time"), 7.0)
	_world.set_rule("revive_time", 1000.0, "a")
	_check("within the limits", Dials.of("revive_time"), 60.0)
	_world.set_rule("revive_time", 4.0, "a")
	_check("setting the default is a value like any other", Dials.of("revive_time"), 4.0)
	Dials.set_rule("revive_time", 2.0, "console")
	_world.set_rule("revive_time", 9.0, "a")
	_check("the console is over server code", Dials.of("revive_time"), 2.0)
	_world.set_rule("elite_chance_max", 0.9, "a")
	Dials.new_run()
	_check("a new run keeps only the console's", [Dials.of("revive_time"), Dials.of("elite_chance_max")], [2.0, 0.12])
	Dials.clear("console")
	_check("... until that is cleared", Dials.of("revive_time"), 4.0)


func _check_mods() -> void:
	_api("t_first").rules({"revive_time": 1.0, "revive_health": 0.8})
	_api("t_second").rules({"revive_time": 3.0})
	_check("of two mods the later one counts", [Dials.of("revive_time"), Dials.of("revive_health")], [3.0, 0.8])
	_world.set_rule("revive_time", 5.0, "a")
	_check("server code is over mods", Dials.of("revive_time"), 5.0)
	Dials.new_run()
	_check("mods' rules outlive a run", Dials.of("revive_time"), 3.0)
	var said: int = Mods.problems.size()
	_api("t_wrong").rules({"revive_tme": 1.0, "revive_time": "soon"})
	_check("a wrong id or value is told about", Mods.problems.size() - said, 2)
	Content.rule_base.clear()
	Dials.refresh()


func _check_mode() -> void:
	_api("t_first").rules({"enemy_spawn_near": 10.0})
	_api("t_first").mode({"id": "t_close", "rules": {"enemy_spawn_near": 5.0, "elite_chance_max": 1.0}})
	GameModeDef.select("t_close")
	_check("a mode is over mods", [Dials.of("enemy_spawn_near"), Dials.of("elite_chance_max")], [5.0, 1.0])
	_world.set_rule("enemy_spawn_near", 6.0, "a")
	_check("... and under server code", Dials.of("enemy_spawn_near"), 6.0)
	Dials.new_run()
	_check("... lasts from run to run", Dials.of("enemy_spawn_near"), 5.0)
	GameModeDef.select(GameModeDef.STORY)
	_check("... and goes with the mode", [Dials.of("enemy_spawn_near"), Dials.of("elite_chance_max")], [10.0, 0.12])
	Content.modes.erase("t_close")
	Content.rule_base.clear()
	Dials.refresh()


func _check_own_rule() -> void:
	_api("t_first").dial({"id": "t_meteors", "default": 3.0, "min": 0.0, "max": 10.0})
	_check("a mod's own rule", Dials.of("t_meteors"), 3.0)
	_check("... is no dial", Dials.limits().has("t_meteors"), false)
	_world.set_rule("t_meteors", 7.0, "a")
	_check("... and is set like the game's", Dials.of("t_meteors"), 7.0)
	Dials.restore()
	Content.dials.erase("t_meteors")
	Dials.refresh()


## What a client is sent is what the server has, whatever its own mods say.
func _check_client() -> void:
	_world.set_rule("revive_range", 6.0, "a")
	_world.set_rule("revive_time", 2.0, "a")
	var state: Dictionary = bytes_to_var(var_to_bytes(Dials.state()))
	Dials.restore()
	_api("t_first").rules({"revive_health": 0.1})
	Dials.take_state(state)
	_check("a client takes the server's", [Dials.of("revive_range"), Dials.of("revive_time"), Dials.of("revive_health")],
		[6.0, 2.0, 0.5])
	Dials.set_all_rules({"revive_time": 30.0}, "mode")
	_check("... and keeps to them", Dials.of("revive_time"), 2.0)
	Dials.restore()
	Content.rule_base.clear()
	Dials.refresh()


func _check_console() -> void:
	var console := Console.new()
	add_child(console)
	var run := func(line: String) -> Variant:
		return console.run(Commands.find(Commands.words(line)[0][0]), line, 1)
	run.call("rule revive_time 2")
	_check("the console sets a rule", Dials.of("revive_time"), 2.0)
	run.call("rule revive_time 0")
	_check("... within the limits", Dials.of("revive_time"), 0.1)
	_check("... and lists them", "revive_time 0.1" in Commands.text_of(run.call("rules")), true)
	run.call("rule revive_time reset")
	_check("... and takes it back", Dials.of("revive_time"), 4.0)
	run.call("rule revive_time 9")
	run.call("reset")
	_check("... as the command reset does", Dials.of("revive_time"), 4.0)
	console.queue_free()


func _check_revival() -> void:
	_world.set_rule("revive_range", 10.0)
	_world.set_rule("revive_time", 1.0)
	_world.set_rule("revive_health", 1.0)
	_b.teleport(Vector3(6.0, 0.1, 0.0))
	Combat.deal(_world, NOBODY, _ref(_b), 100000.0, "pure", 0.0)
	_a.last_frame[5] = NetConst.BTN_INTERACT_HELD
	_world.revival.step(0.5)
	_check("reach and time by the rules", _b.revive_progress, 0.5, 0.001)
	var slow := func(ctx: Dictionary) -> void: ctx.time = 2.0
	Hooks.on("revive.compute", slow)
	_world.revival.step(0.5)
	_check("... a hook has the last word", _b.revive_progress, 0.75, 0.001)
	Hooks.off("revive.compute", slow)
	_world.revival.step(0.5)
	_check("... and health", [_b.alive, _b.hp], [true, float(_b.stats.max_health)])
	Combat.deal(_world, NOBODY, _ref(_b), 100000.0, "pure", 0.0)
	_world.revive_player(_ref(_b))
	_check("revive_player takes the rule too", _b.hp, float(_b.stats.max_health))
	_a.last_frame[5] = 0
	Dials.restore()


func _check_game() -> void:
	# Spawn distances: every point the director may take.
	_world.set_rule("enemy_spawn_near", 8.0)
	_world.set_rule("enemy_spawn_far", 9.0)
	_b.teleport(_a.position)
	var far := 0.0
	for i in 20:
		var at: Vector3 = _world.pick_enemy_spawn_point()
		far = maxf(far, Vector2(at.x - _a.position.x, at.z - _a.position.z).length())
	_check("enemies appear as near as told", far <= 9.01, true)
	# Elites.
	_world.difficulty = 5.0
	_world.set_rule("elite_chance_per_difficulty", 0.0)
	var elites := 0
	for i in 100:
		elites += int(_world.director._pick_elite() != null)
	_check("no elites", elites, 0)
	_world.set_rule("elite_chance_per_difficulty", 1.0)
	_world.set_rule("elite_chance_max", 1.0)
	_check("all elites", _world.director._pick_elite() != null, true)
	# Enemy items.
	_world.set_rule("enemy_item_rolls_per_difficulty", 0.0)
	_check("no items for enemies", _world.director._roll_items(), {})
	# The director's income.
	_world.director.max_enemies = 0
	_world.director.credits = 0.0
	_world.set_rule("director_rate_base", 10.0)
	_world.set_rule("director_rate_per_difficulty", 0.0)
	_world.set_rule("director_rate_per_player", 0.0)
	_world.set_rule("calm_time", 0.0)
	_world.set_rule("spawn_wave_every", 0.0)
	_world.director.step(1.0)
	_check("income by the rules", _world.director.credits, 10.0, 0.001)
	# Difficulty: what is changed counts from now on.
	_world.run_time = 60.0
	_world.set_rule("difficulty_per_player", 0.0)
	_world.difficulty_floor = 1.0
	_check("difficulty as usual", _world._compute_difficulty(), 1.15, 0.001)
	_world.set_rule("difficulty_per_minute", 0.3)
	_check("... no jump at the change", _world._compute_difficulty(), 1.15, 0.001)
	# Gold.
	_world.difficulty = 4.0
	_world.set_rule("kill_gold_exponent", 0.5)
	_a.gold = 0.0
	_b.gold = 0.0
	var double := func(ctx: Dictionary) -> void: ctx.amount *= 2.0
	Hooks.on("gold.share", double)
	_world._share_gold(5.0)
	Hooks.off("gold.share", double)
	_check("a hook changes the share", _a.gold, 3.5)
	# Armor and the evacuation.
	_world.set_rule("armor_strength", 0.1)
	_check("armor", StatBlock.armor_reduction(10.0), 0.5, 0.001)
	_world.set_rule("evacuation_radius", 20.0)
	_world.set_rule("evacuation_time", 100.0)
	_world.evacuation.start(_a.position, {"time": 50.0})
	_check("the evacuation: rules, then the boss's", [_world.evacuation.rules.radius, _world.evacuation.rules.time],
		[20.0, 50.0])
	_world.evacuation.reset()
	# Joining late.
	_world.spectators.reset()
	_world.run_time = 0.0
	_world._join_player(6, "First", "")
	_world.run_time = 100.0
	_world.set_rule("late_join_grace", 200.0)
	_check("joins alive within the grace", _world._join_player(7, "Late", "").alive, true)
	_world.set_rule("late_join_grace", 0.0)
	_check("... and watches after it", _world._join_player(8, "Later", "").waiting, true)
	Dials.restore()


# --- Helpers -------------------------------------------------------------------

func _api(id: String) -> ModApi:
	var info := ModInfo.new()
	info.id = id
	info.dir = "res://mods".path_join(id)
	return ModApi.new(info)


## A player standing on the ground.
func _player(peer: int, pos: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, pos)
	p.hp = p.stats.max_health
	for i in 30:
		p.server_tick(NetConst.PHYS_DT)
	return p


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance >= 0.0 \
		else typeof(got) == typeof(want) and got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
