extends Node
## The difficulty as the HUD tells it: stages of threat that are data, the stroke to the next one, the pace of growth
## with players, journey stages and a chosen difficulty, and the tip over it, in the HUD and on the character sheet.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/threat.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	_check_stages()
	_check_pace()
	_check_numbers()
	_check_tip()
	await _check_hud()
	print("[test] threat: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_stages() -> void:
	var ids := Threat.stages().map(func(d: ThreatDef) -> String: return d.id)
	_check("six stages, the calmest first", ids, ["quiet", "wary", "danger", "hunt", "onslaught", "doom"])
	_check("every stage has a name", Threat.stages().all(func(d: ThreatDef) -> bool: return tr(d.name_key) != d.name_key), true)
	_check("a stage begins at its difficulty", [Threat.stage_at(1.0), Threat.stage_at(1.49), Threat.stage_at(1.5),
		Threat.stage_at(100.0)], [0, 0, 1, 5])
	_check("the stroke fills towards the next", [Threat.progress(1.0), Threat.progress(1.25), Threat.progress(7.0)],
		[0.0, 0.5, 1.0])
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	api.threat({"id": "wary", "from": 1.2, "color": Color.GREEN})
	_check("a mod moves a stage", [Threat.stage_at(1.25), Content.threats.wary.color], [1, Color.GREEN])
	api.threat({"id": "wary", "from": 1.5})


func _check_pace() -> void:
	var base := 0.15 / 60.0
	_check("alone", is_equal_approx(Threat.rule_rate(1, 0), base), true)
	_check("with three", is_equal_approx(Threat.rule_rate(3, 0), base * 1.2), true)
	RunOptions.select({"difficulty": "merciless"})
	_check("on a harder difficulty", is_equal_approx(Threat.rule_rate(1, 0), base * 1.3), true)
	RunOptions.select({"difficulty": "hard"})
	_check("on a later planet", is_equal_approx(Threat.rule_rate(1, 2), base * (1.4 if Journey.on() else 1.0)), true)
	# What the server works out itself matches it.
	_world.run_time = 600.0
	_world.difficulty_floor = 1.0
	var me := _player(1)
	var at_ten := _world._compute_difficulty()
	_world.run_time = 660.0
	_check("the server grows as fast as said", snappedf(_world._compute_difficulty() - at_ten, 0.0001),
		snappedf(Threat.rule_rate(1, 0) * 60.0, 0.0001))
	me.free()
	_world.players.clear()

	var watch := Threat.new()
	for t in 20:
		watch.observe(100.0 + t, 2.0, base)
	_check("a difficulty that stands is seen to", watch.rate(base), 0.0)
	watch = Threat.new()
	for t in 40:
		watch.observe(100.0 + t, 2.0 + t * base * 2.0, base * 2.0)
	_check("... and one that grows, at its pace", snappedf(watch.rate(base), 0.00001), snappedf(base * 2.0, 0.00001))
	watch.observe(140.0, 4.0, base)
	_check("a jump throws the measure away", watch.rate(0.5), 0.5)


func _check_numbers() -> void:
	_check("nothing is added at the start", [Threat.enemy_health(1.0), Threat.director_income(1.0),
		Threat.elite_chance(1.0), Threat.enemy_items(1.0), Threat.prices(1.0)], [1.0, 1.0, 0.0, 0.0, 1.0])
	_check("health as the director gives it", Threat.enemy_health(3.0), Dials.enemy_health_growth(3.0))
	_check("... 2.8 times after one point of difficulty, ten times after four", [snappedf(Threat.enemy_health(2.0), 0.01),
		snappedf(Threat.enemy_health(5.0), 0.01)], [snappedf(2.8, 0.01), snappedf(9.86, 0.01)])
	_check("blows grow too", [Threat.enemy_damage(1.0), snappedf(Threat.enemy_damage(3.0), 0.01)], [1.0, 1.44])
	_check("no threat in units at the start, then it grows", [Threat.power(1.0), roundi(Threat.power(2.0)),
		roundi(Threat.power(9.0))], [0.0, 38, 170])
	_check("... and each of three heroes meets less of it", roundi(Threat.power(1.8, 3)), 7)
	_check("fewer bodies than a straight line brings pay more each", [Dials.director_scarcity(1.0),
		snappedf(Dials.director_scarcity(5.0), 0.01)], [1.0, 1.55])
	_check("prices as containers ask", roundi(25.0 * Threat.prices(2.0)), MapObjects.price(25.0, 2.0))
	_check("no elite before the first kind of one", [Threat.elite_chance(1.2), snappedf(Threat.elite_chance(2.0), 0.01),
		snappedf(Threat.elite_chance(9.0), 0.01)], [0.0, 0.05, 0.12])
	var planet: String = PlanetDef.current.id if PlanetDef.current else ""
	var names := func(from: float, to: float, raised: Array) -> Array:
		return Threat.joining(planet, from, to, raised).map(func(d: EnemyDef) -> String: return d.id)
	_check("enemies join by their difficulty", names.call(1.0, 1.5, []).has("wisp"), true)
	_check("the natives come with their alarm", [names.call(1.5, 2.1, []).has("army_bulwark"),
		names.call(2.0, 2.2, []).has("army_bulwark")], [false, true])
	_check("... and are no news once it is up", names.call(2.0, 2.2, ["natives"]).has("army_bulwark"), false)


func _check_tip() -> void:
	var state := {"difficulty": 1.8, "players": 1, "alive": 1, "journey_stage": 0, "raised": [],
		"planet": PlanetDef.current.id if PlanetDef.current else "", "rate": 0.01, "options": {}}
	var tip := Threat.tip(state)
	var next: PackedStringArray = tip.upgrades
	_check("named for the stage", [tip.title, tip.kind], ["Настороже", "Сложность 1.80"])
	_check("what it does now", tip.stats[0], "Здоровье врагов: +139%")
	_check("... and its power in units", tip.foot, "Сила врагов: 33")
	_check("... and the next one, with the time to it", tip.next_title, "Дальше «Опасно» — меньше чем через минуту")
	_check("... health then", next[0], "Здоровье врагов: +139% → +222%")
	_check("... and the alarm", Array(next).any(func(l: String) -> bool: return l.begins_with("Планета поднимает тревогу")), true)
	state.rate = 0.0025
	_check("in minutes", Threat.tip(state).next_title, "Дальше «Опасно» — через ≈3 мин")
	state.rate = 0.0
	_check("standing", Threat.tip(state).next_title, "Дальше «Опасно» — угроза пока не растёт")
	state.alive = 3
	_check("others bring more", Array(Threat.tip(state).stats).has("Живых игроков 3: врагов ещё +50%"), true)
	RunOptions.select({"difficulty": "suffering"})
	state.options = RunOptions.state()
	var hard := Threat.tip(state)
	_check("a chosen difficulty shows", [hard.kind, hard.stats[0], str(hard.stats[1]).begins_with("Урон врагов: +69%")],
		["Сложность 1.80 · В один конец", "Здоровье врагов: +199%", true])
	RunOptions.select({})
	state.difficulty = 9.0
	_check("past the last there is no next", Threat.tip(state).next_title, "Это последний этап")


func _check_hud() -> void:
	var me := _player(1)
	_world.local_player = me
	_world.difficulty = 2.5
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.set_process(false)
	await get_tree().process_frame
	hud._process(0.016)
	_check("the HUD names the stage in its colour", [hud._difficulty_label.text,
		hud._difficulty_label.get_theme_color("font_color")], ["ОПАСНО", Content.threats.danger.color])
	_check("... with the stroke part of the way", hud._difficulty_bar.ratio > 0.3 and hud._difficulty_bar.ratio < 0.45, true)
	await get_tree().process_frame
	await get_tree().process_frame
	var danger: Control = hud.part("difficulty").control
	_check("pointing at it tells about it", hud.tip_at(danger.get_global_rect().get_center()).get("title"), "Опасно")
	_check("... a gamepad's cursor goes there", hud._pad_entries().has(danger), true)
	Input.action_press("stat_sheet")
	await get_tree().process_frame
	hud._process(0.016)
	await get_tree().process_frame
	await get_tree().process_frame
	hud._process(0.016)
	var row: Label = hud._sheet._difficulty
	_check("on the sheet too", [hud._sheet.visible, row.text, hud.tip_at(row.get_global_rect().get_center()).get("title")],
		[true, "ОПАСНО", "Опасно"])
	_check("... also for a gamepad", hud._sheet.entries().has(row), true)
	Input.action_release("stat_sheet")
	hud.queue_free()


func _player(peer: int) -> Player:
	Net.accepted_peers[peer] = "p%d" % peer
	var p := _world._create_player(peer, "p%d" % peer, true, Vector3(0.0, 0.1, 0.0))
	p.hp = p.stats["max_health"]
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("[test] FAILED %s: got %s, want %s" % [what, got, want])
