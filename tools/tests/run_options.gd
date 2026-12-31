extends Node
## Difficulties and run modifiers (RunOptions): the settings, the lobby, the end screen and the profile, what each of the
## game's does on a real World, a mod's own, and that the map stays passable without a jump. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/run_options.gd

const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none", "id": 0}
const MODIFIERS := ["ambush", "bloodthirst", "giants", "haste", "hunted", "last_life", "melting_gold", "mindless", "no_jump",
	"rough_land", "swarm", "thin_air", "volatile"]
## A walker without a jump goes up at most this much from one height cell to the next: a 45 degree slope.
const WALK_RISE := Level.HCELL * 1.05

var _world: World
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_run()


func _run() -> void:
	_check_definitions()
	_check_settings()
	_check_story()
	_check_numbers()
	_check_stats()
	_check_screens()
	_check_profile()
	_check_passable()
	await _check_world()
	_check_mod()
	RunOptions.select({})
	Dials.restore()
	print("[test] run_options: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_definitions() -> void:
	_check("five difficulties, easiest first", RunOptions.difficulties().map(func(d: DifficultyDef) -> String: return d.id),
		["calm", "normal", "hard", "merciless", "suffering"])
	var ids := Content.modifiers.keys()
	ids.sort()
	_check("the modifiers", ids, MODIFIERS)
	var untranslated: Array = []
	for def: RefCounted in Content.difficulties.values() + Content.modifiers.values():
		for key: String in [def.name_key, def.desc_key]:
			if tr(key) == key:
				untranslated.append(key)
	_check("all named and described", untranslated, [])
	var plain: DifficultyDef = Content.difficulties.hard
	_check("hard turns nothing", [plain.dials, plain.rules], [{}, {}])
	var growth := RunOptions.difficulties().map(func(d: DifficultyDef) -> float: return d.dials.get("difficulty_growth", 1.0))
	_check("the threat grows faster on each, twice as fast on the last", growth, [0.6, 0.75, 1.0, 1.3, 2.6])


func _check_settings() -> void:
	var s := MatchSettings.new()
	_check("normal without modifiers to begin with", [s.difficulty, s.modifiers], ["normal", []])
	s.merge({"difficulty": "hard", "modifiers": ["volatile", "no_jump", "volatile", "nothing", 7]})
	_check("from a config: known ones, once each", [s.difficulty, s.modifiers], ["hard", ["no_jump", "volatile"]])
	s.merge({"difficulty": "impossible", "max_players": 4})
	_check("an unknown difficulty changes nothing", [s.difficulty, s.modifiers], ["hard", ["no_jump", "volatile"]])
	_check("they are part of the settings", [s.to_dict().difficulty, s.to_dict().modifiers],
		["hard", ["no_jump", "volatile"]])
	var from_args := MatchSettings.new()
	from_args.load_from("res://nothing.cfg", {"difficulty": "calm", "modifiers": "hunted,ambush"})
	_check("from the command line", [from_args.difficulty, from_args.modifiers], ["calm", ["ambush", "hunted"]])


## The story takes a difficulty and no modifiers, however they come: the server's settings, its arguments, a client.
func _check_story() -> void:
	_check("a chapter and a trial", [GameModeDef.of_tab("story").map(func(m: GameModeDef) -> String: return m.id),
		GameModeDef.of_tab("trial").map(func(m: GameModeDef) -> String: return m.id)], [["story"], ["trial"]])
	_check("only the trial takes modifiers", [GameModeDef.takes_modifiers("story"), GameModeDef.takes_modifiers("trial"),
		GameModeDef.takes_modifiers("nothing")], [false, true, false])
	var from_args := MatchSettings.new()
	from_args.load_from("res://nothing.cfg", {"difficulty": "hard", "modifiers": "hunted"})
	_check("--modifiers in the story play nothing", from_args.run_options(), {"difficulty": "hard", "modifiers": [], "packs_off": []})
	from_args = MatchSettings.new()
	from_args.load_from("res://nothing.cfg", {"mode": "trial", "modifiers": "hunted"})
	_check("... and in a trial they play", from_args.run_options().modifiers, ["hunted"])

	var world := World.new()
	add_child(world)
	world.setup_server(1)
	world.set_physics_process(false)
	var lobby := Lobby.new()
	add_child(lobby)
	lobby.setup_server(world, MatchSettings.new(), true, "secret")
	lobby.members[9] = {"character": "", "ready": false, "host": true}
	lobby.change_settings(9, {"modifiers": ["hunted"]})
	_check("a client's modifiers are dropped in the story", [lobby.settings.modifiers, RunOptions.modifiers], [[], []])
	lobby.change_settings(9, {"mode": "trial", "modifiers": ["hunted", "ambush"]})
	_check("in a trial they are played", RunOptions.modifiers, ["ambush", "hunted"])
	lobby.change_settings(9, {"mode": "story"})
	_check("back in the story they are neither played nor shown", [RunOptions.modifiers,
		lobby.current_state().settings.modifiers], [[], []])
	_check("... the difficulty stays", [lobby.change_settings(9, {"difficulty": "hard"}), RunOptions.difficulty],
		[true, "hard"])
	lobby.change_settings(9, {"mode": "trial"})
	_check("... and they wait for the next trial", [RunOptions.modifiers, lobby.current_state().settings.modifiers],
		[["ambush", "hunted"], ["ambush", "hunted"]])
	remove_child(lobby)
	lobby.free()
	remove_child(world)
	world.free()
	Net.player_limit = 0
	GameModeDef.select("story")
	RunOptions.select({})
	Dials.restore()


func _check_numbers() -> void:
	RunOptions.select({"difficulty": "merciless"})
	_check("merciless turns the dials", [Dials.of("spawn_rate"), Dials.of("enemy_damage"), Dials.of("enemy_health"),
		Dials.of("difficulty_growth")], [1.2, 1.15, 1.1, 1.3])
	Dials.set_value("enemy_damage", 2.0, "mod")
	_check("another source multiplies it", Dials.of("enemy_damage"), 2.3)
	Dials.new_run()
	_check("a new run keeps what was chosen", Dials.of("enemy_damage"), 1.15)
	RunOptions.select({"difficulty": "suffering", "modifiers": ["no_jump", "last_life"]})
	_check("rules of the difficulty and of the modifiers", [Dials.of("revive_health"), Dials.of("chests_on_heights"),
		Dials.of("revival_allowed")], [0.3, 0.0, 0.0])
	_check("the card of the hardest says its numbers", LobbyScreen.tier_line(Content.difficulties.suffering),
		"врагов +60% · урон врагов +40% · их здоровье +25% · рост угрозы +160% · подъём с 30% здоровья")
	RunOptions.select({})
	_check("an ordinary run has the numbers of normal and no more", [Dials.of("enemy_damage"), Dials.of("revive_health"),
		Dials.of("chests_on_heights"), Dials.of("revival_allowed")], [0.85, 0.5, 1.0, 1.0])
	_check("... and says nothing", RunOptions.text_of(RunOptions.state()), "")


func _check_stats() -> void:
	var jumper := {"skill_jump": 1}
	var implanted := {"skill_jump": 1, "jump_implant": 2}
	var jump := PlayerMotor.DEFAULT_JUMP_HEIGHT
	RunOptions.select({"modifiers": ["no_jump"]})
	var stats := StatBlock.compute({}, jumper)
	_check("without the jump", [stats.jump_height, PlayerMotor.jump_velocity(stats)], [0.0, 0.0])
	stats = StatBlock.compute({}, implanted)
	_check("an implant gives one back instead of a jump in the air", [stats.jump_height, stats.extra_jumps], [jump, 1.0])
	RunOptions.select({"modifiers": ["bloodthirst"]})
	_check("thirst: a hero does not heal by itself", StatBlock.compute({}, jumper).health_regen, 0.0)
	_check("... an enemy still does", StatBlock.compute({"health_regen": 2.0}, {}, true).health_regen, 2.0)
	RunOptions.select({})
	stats = StatBlock.compute({}, jumper)
	_check("ordinary again", [stats.jump_height, stats.health_regen], [jump, 1.0])


func _check_screens() -> void:
	var lobby := LobbyScreen.new()
	add_child(lobby)
	var sent: Array = []
	lobby.settings_changed.connect(func(values: Dictionary) -> void: sent.append(values))
	var settings := MatchSettings.new()
	settings.merge({"mode": "trial", "difficulty": "hard", "modifiers": ["volatile"]})
	var state := {"open": true, "countdown": 0.0, "settings": settings.to_dict(), "host_known": true,
		"members": [[1, "Host", "", false, true], [2, "Guest", "", false, false]]}
	lobby.show_state(state, 2)
	lobby.modifiers_button.pressed.emit()
	var picker: ModifierPicker = lobby.modifier_picker
	var volatile: CheckButton = picker.checks.volatile
	var chosen := func() -> Array:
		return lobby.difficulty_cards.values().filter(func(c: ChoiceCard) -> bool: return c.chosen)
	var hard: ChoiceCard = lobby.difficulty_cards.hard
	_check("a guest sees what is chosen", [chosen.call(), volatile.button_pressed,
		picker.checks.no_jump.button_pressed], [[hard], true, false])
	_check("... and how many are on", [picker._count.text, lobby.modifiers_button.text],
		[(tr("LOBBY_MODIFIERS_ON") % [1, MODIFIERS.size()]).to_upper(), tr("LOBBY_MODIFIERS_BUTTON").to_upper() + " · 1"])
	_check("... and cannot change it", [hard.disabled, volatile.disabled], [true, true])
	lobby.show_state(state, 1)
	_check("the host can", [hard.disabled, volatile.disabled], [false, false])
	(picker.checks.no_jump as CheckButton).button_pressed = true
	(lobby.difficulty_cards.calm as ChoiceCard).pressed.emit()
	_check("... and says so to the server", sent, [{"modifiers": ["volatile", "no_jump"]}, {"difficulty": "calm"}])
	state.settings.mode = "story"
	state.settings.modifiers = []
	lobby.show_state(state, 1)
	_check("a chapter has no modifiers: the button and the picker go", [lobby.modifiers_button.is_visible_in_tree(),
		lobby.modifier_picker], [false, null])
	lobby.queue_free()

	var label := RunOptions.text_of({"difficulty": "hard", "modifiers": ["volatile"]})
	_check("named for the HUD and the end screen", label, "%s · %s" % [tr("DIFFICULTY_HARD"), tr("MODIFIER_VOLATILE")])
	var screen := RunSummaryScreen.new()
	add_child(screen)
	screen.show_summary({"won": false, "time": 60.0, "difficulty": 2.0, "players": [], "lines": [],
		"options": {"difficulty": "hard", "modifiers": ["volatile"]}})
	_check("the end screen shows them", _says(screen, label.to_upper()), true)
	screen.queue_free()


func _check_profile() -> void:
	var path := "user://test_run_options_%d.json" % OS.get_process_id()
	Profile.load_file(path)
	var record := {"run_id": "a", "played": true, "won": false, "character": "", "difficulty_runs": {"hard": 1},
		"difficulty_wins": {}, "modifier_runs": {"volatile": 1}, "modifier_wins": {}}
	Profile.record_run(record)
	Profile.record_run(record)
	record.merge({"won": true, "difficulty_wins": {"hard": 1}, "modifier_wins": {"volatile": 1}}, true)
	Profile.record_run(record)
	Profile.record_run(record)
	var data := Profile.snapshot()
	_check("the profile counts a run and its win once", [data.difficulty_runs, data.difficulty_wins, data.modifier_runs,
		data.modifier_wins].map(func(d: Dictionary) -> int: return int(d.values()[0])), [1, 1, 1, 1])
	Profile.load_file(path)
	_check("... and keeps it", int(Profile.snapshot().difficulty_wins.get("hard", 0)), 1)
	var page := ProfileScreen.new()
	add_child(page)
	_check("... and shows it", _says(page, tr("DIFFICULTY_HARD")) and _says(page, tr("MODIFIER_VOLATILE")), true)
	page.queue_free()
	Profile.read_only = true
	for suffix: String in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)


## Without a jump the boss site is still a walk away, and no chest waits on a ledge.
func _check_passable() -> void:
	RunOptions.select({"modifiers": ["no_jump"]})
	for at: Array in [["", 1], ["", 4], ["ashen_coast", 2], ["ashen_coast", 11], ["ashen_coast", 29]]:
		var seed_: int = at[1]
		var level := Level.new()
		add_child(level)
		level.build(seed_, false, {"planet": at[0]} if at[0] != "" else {})
		_check("seed %d %s: the boss site is a walk from the landing" % [seed_, at[0]], _walkable(level), true)
		var r := RandomNumberGenerator.new()
		r.seed = seed_
		var high := 0
		for i in 200:
			var p := level.chest_point(r, 1.0)
			if p.y > level.layout.terrain_at(p.x, p.z) + 0.1:
				high += 1
		_check("seed %d: chests stay on the ground" % seed_, high, 0)
		level.queue_free()
	RunOptions.select({})


## Flood fill over the height map from the middle, walking and dropping only, until the target site.
func _walkable(level: Level) -> bool:
	var c := Level.HCELL
	var half := level.map_half
	var n := int(half * 2.0 / c)
	var t := level.target_center()
	var goal := int((t.z + half) / c) * n + int((t.x + half) / c)
	var seen := PackedByteArray()
	seen.resize(n * n)
	var queue: PackedInt32Array = [(n / 2) * n + n / 2]
	seen[queue[0]] = 1
	var i := 0
	while i < queue.size():
		var at := queue[i]
		i += 1
		if at == goal:
			return true
		var ax := at % n
		var az := at / n
		var here := level.height_at(-half + (ax + 0.5) * c, -half + (az + 0.5) * c)
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var x := ax + d.x
			var z := az + d.y
			if x < 0 or z < 0 or x >= n or z >= n or seen[z * n + x]:
				continue
			if level.height_at(-half + (x + 0.5) * c, -half + (z + 0.5) * c) - here <= WALK_RISE:
				seen[z * n + x] = 1
				queue.append(z * n + x)
	return false


func _check_world() -> void:
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	var settings := MatchSettings.new()
	settings.merge({"mode": "trial", "difficulty": "hard", "modifiers": MODIFIERS})
	RunOptions.select({})
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await _frames(3)
	var built := _world.level
	_world.apply_settings(settings)
	var next := _world.stages.choose("run")
	_check("the level says what the run is played with", next.options, {"difficulty": "hard", "modifiers": MODIFIERS,
		"packs_off": []})
	_check("... so it is built anew when that changes", _world.stages.is_current(next), false)
	_world.stages.begin(next)
	await _frames(3)
	_check("built", [_world.level != built, _world.stages.is_current(_world.stages.choose("run"))], [true, true])
	var a := _join(1)
	var b := _join(2)
	_check("both without a jump", [a.stats.jump_height, b.stats.health_regen], [0.0, 0.0])

	# Unstick: crouched and still for five seconds.
	a.teleport(Vector3(60.0, _world.level.height_at(60.0, 60.0), 60.0))
	a.last_frame = [0, 0.0, 0.0, 0.0, 0.0, NetConst.BTN_CROUCH, [], 0]
	_tick(4.0)
	_check("four seconds crouched: not yet", a.position.x > 50.0, true)
	a.hp -= 1.0
	_tick(2.0)
	_check("a hit starts it over", a.position.x > 50.0, true)
	_tick(4.0)
	_check("five seconds: back to where the party landed", absf(a.position.x) <= 4.0 and absf(a.position.z) <= 4.0, true)
	a.last_frame = [0, 0.0, 0.0, 0.0, 0.0, 0, [], 0]

	# Melting gold.
	a.gold = 100.0
	_tick(1.0)
	_check("2% of the gold a second", a.gold, 98.0, 0.1)

	# The dead burst, a kill heals.
	_world.enemies.clear()
	a.hp = 50.0
	var casts := _world.enemy_attacks.casts.size()
	var slot := _world.enemies.spawn(_world.enemies.defs[0].id, Vector3(20.0, _world.level.height_at(20.0, 0.0), 0.0), {}, 1.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, 1.0e7, "pure", 0.0)
	_check("a kill heals 3%", a.hp, 50.0 + a.stats.max_health * 0.03, 0.01)
	_check("the dead body is about to burst", _world.enemy_attacks.casts.size(), casts + 1)
	for i in 30:
		var more := _world.enemies.spawn(_world.enemies.defs[0].id, Vector3(30.0, 2.0, i), {}, 1.0)
		Combat.deal(_world, NOBODY, {"kind": "enemy", "id": more}, 1.0e7, "pure", 0.0)
	_check("a crowd dying at once: not all of them burst", _world.enemy_attacks.casts.size() - casts <= 10, true)
	_world.enemy_attacks.clear()

	# Ambush: a chest calls enemies.
	_world.enemies.clear()
	var chest := ""
	for def: MapObjectDef in Content.map_objects.values():
		if def.group == "chest" and chest == "":
			chest = def.id
	var used := {"world": _world, "def_id": chest, "position": Vector3(10.0, _world.level.height_at(10.0, 10.0), 10.0),
		"won": true}
	Hooks.emit("object.used", used)
	_check("an opened chest is an ambush of four", _world.enemies.alive_count, 4)
	used.def_id = "barrel"
	Hooks.emit("object.used", used)
	_check("... a barrel is not", _world.enemies.alive_count, 4)
	used.def_id = chest
	# Strong enough for soldiers, with the alarm not yet raised.
	var difficulty := _world.difficulty
	_world.difficulty = 3.0
	for i in 25:
		Hooks.emit("object.used", used)
	_check("the army does not come through a chest before its alarm", _soldiers(), 0)
	for alarm: AlarmDef in Content.alarms.values():
		_world.director.alarms.raised.append(alarm.id)
	_world.enemies.clear()
	for i in 25:
		Hooks.emit("object.used", used)
	_check("... and does once it is raised", _soldiers() > 0, true)
	_world.director.alarms.reset()
	_world.difficulty = difficulty

	# The hunt: an elite every 45 seconds.
	_world.enemies.clear()
	Hooks.emit("run.started", {"world": _world})
	Hooks.emit("run.tick", {"world": _world, "delta": 44.0, "time": 44.0})
	_check("no elite yet", _world.enemies.alive_count, 0)
	Hooks.emit("run.tick", {"world": _world, "delta": 1.5, "time": 45.5})
	var elites := 0
	for i in _world.enemies.size:
		if _world.enemies.alive[i] and _world.enemies.elite_of(i) != null:
			elites += 1
	_check("after 45 seconds one comes", [_world.enemies.alive_count, elites], [1, 1])
	_world.enemies.clear()

	# One life.
	_world.on_killed(NOBODY, {"kind": "player", "id": b.peer_id}, {})
	a.teleport(b.position)
	_check("nobody can revive the fallen", Revival.nearest(_world, a), null)
	_world.journey.depart(false)
	_world.journey.arrived()
	a.teleport(b.position)
	_check("... nor does the next planet", b.alive, false)
	RunOptions.select({})
	_check("an ordinary run can", Revival.nearest(_world, a), b)

	# The summary and the players' records say what it was played with.
	RunOptions.select(next.options)
	_world.stats.tick(1.0)
	var record := _world.stats.record_for(1, true, true)
	_check("the record names them", [record.difficulty_runs, record.difficulty_wins, record.modifier_wins.size()],
		[{"hard": 1}, {"hard": 1}, MODIFIERS.size()])
	_check("... and the summary", _world.stats.summary(true).options, next.options)
	_world.queue_free()
	await _frames(3)
	_check("leaving the match leaves them behind", [RunOptions.state(), Dials.of("enemy_damage"),
		StatBlock.compute({}, {"skill_jump": 1}).jump_height],
		[{"difficulty": "normal", "modifiers": [], "packs_off": []}, 1.0, PlayerMotor.DEFAULT_JUMP_HEIGHT])
	GameModeDef.select("story")


func _check_mod() -> void:
	var info := ModInfo.new()
	info.id = "test"
	var api := ModApi.new(info)
	var seen: Array = []
	api.declare("test.bell", "nothing")
	api.difficulty({"id": "nightmare", "order": 5, "dials": {"enemy_damage": 2.0}, "rules": {"revive_time": 9.0}})
	api.modifier({"id": "moon", "dials": {"gravity": 0.4, "enemy_damage": 0.5},
		"hooks": {"test.bell": func(_ctx: Dictionary) -> void: seen.append(true)}})
	Hooks.emit("test.bell", {})
	_check("a mod's modifier is silent while off", seen.size(), 0)
	RunOptions.select({"difficulty": "nightmare", "modifiers": ["moon"]})
	Hooks.emit("test.bell", {})
	_check("on: its handler runs", seen.size(), 1)
	_check("its dials and rules count, multiplied where both turn one", [Dials.of("gravity"), Dials.of("enemy_damage"),
		Dials.of("revive_time")], [0.4, 1.0, 9.0])
	_check("it comes after the game's difficulties", RunOptions.difficulties()[-1].id, "nightmare")


# --- Helpers -------------------------------------------------------------------

## Soldiers of the army on the map.
func _soldiers() -> int:
	var found := 0
	for i in _world.enemies.size:
		if _world.enemies.alive[i] and _world.enemies.defs[_world.enemies.etype[i]].faction == "army":
			found += 1
	return found


func _join(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	return p


## Whether any label under `node` says `text`.
func _says(node: Node, text: String) -> bool:
	for label: Label in node.find_children("*", "Label", true, false):
		if text in label.text:
			return true
	return false


func _tick(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
