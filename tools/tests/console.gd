extends Node
## The console: how a line is read and completed, what every command of the server does to a real server-side World, and
## the window. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/console.gd

const DT := 1.0 / 60.0

var _world: World
var _console: Console
var _frames := 0
var _failed := 0
var _used: Dictionary = {}


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["settings"] = OS.get_temp_dir().path_join("dd_console_%d.cfg" % OS.get_process_id())
	Settings.load_file()
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)  # ticked by hand
	_console = Console.new()
	add_child(_console)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		set_physics_process(false)
		_run()


func _run() -> void:
	var a := _world._join_player(1, "Anna", "")
	_world._join_player(2, "Big Bob", "")
	_tick(5)
	_check_reading()
	_check_completion()
	_check_permission()
	Net.args["cheats"] = "true"
	_check("--cheats leaves eval to the host", _failed_with("eval 1"), "CONSOLE_DENIED")
	_be_host()
	_check_players(a)
	_check_flight(a)
	_check_items(a)
	_check_enemies(a)
	_check_map(a)
	_check_run(a)
	_check_boss(a)
	_check_mods()
	_check_texts()
	await _check_window()
	Cheats.restore()
	DirAccess.remove_absolute(Net.args.settings)
	print("[test] console: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_reading() -> void:
	_check("; separates commands, not in quotes", Commands.split("a 1; b \"x; y\";;"), PackedStringArray(["a 1", "b \"x; y\""]))
	_check("quotes keep a name together", Commands.words("tp \"Big Bob\"  x"), [["tp", 0], ["Big Bob", 3], ["x", 14]])
	_check("numbers", [Commands.amount("5", 10.0), Commands.amount("+5", 10.0), Commands.amount("-5", 10.0),
		Commands.amount("full", 10.0, 30.0)], [5.0, 15.0, 5.0, 30.0])
	_check("a usage", Commands.find("give").usage(), "give <item> [count=1] [player=me]")
	_check("a full id wins over longer ones", Commands._pick("x", "ab", ["abc", "ab"] as Array[String]), "ab")
	_check("a beginning is enough", Commands._pick("x", "SPI", ["spider", "wisp"] as Array[String]), "spider")
	_check("not for two", Commands._pick("x", "sp", ["spider", "spore"] as Array[String]) is Dictionary, true)


func _check_completion() -> void:
	_check("a command", Commands.complete("nocool", _world), {"from": 0, "options": ["nocooldowns"] as Array[String]})
	_check("an argument, after ;", Commands.complete("heal; spawn spid", _world).from, 12)
	_check("... of its kind", "spider" in Commands.complete("spawn ", _world).options, true)
	_check("a player", "Big Bob" in Commands.complete("kill b", _world).options, true)
	_check("nothing past the last", Commands.complete("pos x", _world).options.size(), 0)


func _check_permission() -> void:
	_check("nobody commands a server without a host", _failed_with("god on"), "CONSOLE_DENIED")


func _be_host() -> void:
	Net.args.erase("cheats")
	var lobby := Lobby.new()
	add_child(lobby)
	lobby.setup_server(_world, MatchSettings.new(), true, "s")
	lobby.open = false
	lobby.members[1] = {"character": "", "ready": false, "host": true}
	lobby.members[2] = {"character": "", "ready": false, "host": false}
	_check("the host's friend does not command", (_console.command("god on", 2) as Dictionary).error[0], "CONSOLE_DENIED")


func _check_players(a: Player) -> void:
	var b: Player = _world.players[2]
	var me := {"kind": "player", "id": 1}
	_ok("god on")
	Combat.deal(_world, {"kind": "none"}, me, 1e6, "pure")
	_check("god: nothing hurts", a.hp, a.stats["max_health"])
	_ok("god")
	_check("... a second time: off", a.god, false)
	_ok("undying on")
	Combat.deal(_world, {"kind": "none"}, me, 1e6, "pure")
	_check("undying: one health is left", [a.alive, a.hp], [true, 1.0])
	_ok("hp 40")
	_ok("hp +5")
	_check("hp", a.hp, 45.0)
	_ok("heal")
	_check("heal", a.hp, a.stats["max_health"])
	_ok("mana 3 \"Big Bob\"")
	_check("of another", b.mana, 3.0)
	_ok("gold 500 all")
	_ok("gold -100")
	_check("gold", [a.gold, b.gold], [400.0, 500.0])
	_ok("xp 30")
	_ok("xp 200 \"Big Bob\"")
	_check("experience, and the level it makes", [a.xp, b.hero_level, b.choices], [30.0, 3, 2])
	a.items["spear"] = 1
	a.recompute_stats()
	_ok("vary spear_rain")
	_check("the variation asked for", a.variation_of("spear"), "spear_rain")
	_ok("stat max_health 777")
	_ok("give armor_plate")
	_check("a stat holds whatever the items say", a.stats["max_health"], 777.0)
	_ok("stat max_health reset")
	_check("... until it is given back", a.stats["max_health"] != 777.0, true)
	_ok("tp boss")
	_check("tp boss", a.position.distance_to(_world.boss_fight.point()) < 5.0, true)
	_ok("tp 10 12")
	_check("tp x z", [a.position.x, a.position.z], [10.0, 12.0])
	_ok("bring big")
	_check("bring", b.position, a.position)
	_ok("tp spawn")
	_ok("tp aim")
	_ok("tp big")
	_check("tp to a player", a.position, b.position)
	_check("tp nowhere", _failed_with("tp nobody_there"), "CONSOLE_NO_SUCH")
	_ok("kill big")
	_check("kill, past undying", b.alive, false)
	_ok("revive big")
	_check("revive", [b.alive, b.hp], [true, b.stats["max_health"]])
	_ok("undying off")
	_ok("character archer")
	_check("character", [a.character, a.items.has("bow")], ["archer", true])
	_ok("character navij")
	_check("the heroes are called by their names", ["navij", "hex", "ruda"].all(func(id: String) -> bool:
		return id in Commands.options("character", _world)), true)
	for line in ["players", "pos", "kick me"]:
		_ok(line)


func _check_flight(a: Player) -> void:
	_ok("tp spawn")
	_ok("fly 20")
	var from := a.position
	for i in 30:
		a.receive_input([[a.last_received_seq + 1, 0.0, -1.0, 0.0, PI / 2.0 - 0.1, 0, [], 0]])
		_tick(1)
	_check("fly: up where one looks", a.position.y - from.y > 8.0, true)
	var high := a.position.y
	for i in 30:
		a.receive_input([[a.last_received_seq + 1, 0.0, 0.0, 0.0, 0.0, 0, [], 0]])
		_tick(1)
	_check("... and hovers", absf(a.position.y - high) < 0.7, true)
	_ok("walk")
	_tick(60)
	_check("walk: falls", a.position.y < high - 2.0, true)


func _check_items(a: Player) -> void:
	_ok("clearitems")
	_ok("give armor_plate 3")
	_check("give", a.items.armor_plate, 3)
	_ok("take armor_plate 2")
	_check("take", a.items.armor_plate, 1)
	_check("give something unknown", _failed_with("give no_such_thing"), "CONSOLE_NO_SUCH")
	_check("too few words", _failed_with("give"), "CONSOLE_USAGE")
	_check("too many", _failed_with("pos 1"), "CONSOLE_USAGE")
	_check("no number", _failed_with("give armor_plate x"), "CONSOLE_NOT_NUMBER")
	_ok("giveall")
	_check("giveall", a.items.size() > 10, true)
	_ok("clearitems")
	_check("clearitems", a.items.has("armor_plate"), false)
	_ok("loot armor_plate 2")
	_check("loot", _world.pickups.list.size(), 2)
	_ok("nocooldowns on")
	_ok("infinitemana on")
	_check("the switches of the abilities", [Abilities.no_cooldowns, Abilities.infinite_mana], [true, true])
	_ok("effect burn 5 2")
	_check("effect", Effects.stacks(_world, {"kind": "player", "id": 1}, "burn"), 2)
	_ok("cleareffects")
	_check("cleareffects", a.effects.size(), 0)
	_ok("barrier 50")
	_check("barrier", a.barrier[Barriers.ANY], 50.0)


func _check_enemies(a: Player) -> void:
	_ok("despawn")
	_ok("spawn spider 7")
	_ok("spawn golem 2 shielded 3")
	_check("spawn", _world.enemies.alive_count, 9)
	_ok("enemies")
	_ok("freeze on")
	_tick(4)
	var was := _world.enemies.pos.duplicate()
	_tick(30)
	var moved := 0.0
	for i in _world.enemies.size:
		moved = maxf(moved, Vector2(was[i].x - _world.enemies.pos[i].x, was[i].z - _world.enemies.pos[i].z).length())
	print("       frozen enemies moved at most %.2f m" % moved)
	_check("freeze: nobody comes nearer", moved < 1.5, true)
	_ok("effect burn 5 1 enemies")
	_ok("cleareffects enemies")
	_check("effects of enemies", _world.enemies.fx_mask.count(0), _world.enemies.size)
	var gold := a.gold
	_ok("damage 100000 enemies")
	_check("damage", _world.enemies.alive_count, 0)
	_ok("spawn spider 3")
	_ok("spawn wisp 2")
	_ok("killall spider")
	_check("killall of a kind", _world.enemies.alive_count, 2)
	_check("... pays", a.gold > gold, true)
	_ok("despawn wisp")
	_check("despawn", _world.enemies.alive_count, 0)
	_ok("freeze off")
	_ok("director off")
	_world.director.credits = 0.0
	_tick(60)
	_check("director off: saves up nothing", _world.director.credits, 0.0)
	_ok("maxenemies 20")
	_check("maxenemies", _world.director.max_enemies, 20)


func _check_map(_a: Player) -> void:
	var kind: String = Content.map_objects.keys()[0]
	var before := _world.objects.list.size()
	_ok("object %s 3" % kind)
	_check("object", _world.objects.list.size(), before + 3)
	_ok("refill")
	_check("refill", _world.objects.list.size() < before + 3, true)
	var n: int = _world.stages.info.n
	_ok("level - 42 5")
	_tick(2)
	_check("level", [_world.stages.info.n, _world.stages.info.seed, _world.stages.info.stage], [n + 1, 42, 5])


func _check_run(a: Player) -> void:
	_ok("status")
	_ok("time 600")
	_ok("time +60")
	_check("time", _world.run_time, 660.0)
	_ok("time 0")
	_tick(1)
	# The level asked for above is a later stage of the journey, which is harder by itself.
	var at_start := 1.1 * (1.0 + Dials.of("difficulty_per_stage") * int(_world.stages.info.stage))
	_check("back in time: the difficulty too", _world.difficulty < at_start, true)
	_ok("difficulty 9")
	_tick(1)
	_check("difficulty", _world.difficulty, 9.0)
	_ok("difficulty auto")
	_tick(1)
	_check("... by itself again", _world.difficulty < at_start, true)
	_ok("speed 2")
	_check("speed", Engine.time_scale, 2.0)
	_ok("speed")
	_check("... as usual", Engine.time_scale, 1.0)
	_ok("dials")
	_ok("rules")
	_ok("rule revive_time 2")
	_ok("rule revive_time reset")
	_ok("dial enemy_size 2")
	_check("dial", Dials.of("enemy_size"), 2.0)
	_ok("dial enemy_size reset")
	_check("... taken back", Dials.of("enemy_size"), 1.0)
	_ok("size 2 me")
	_ok("pace 0.5 me")
	_check("size and pace of a body", [a.own_size, a.own_time], [2.0, 0.5])
	_ok("size 1 me")
	_ok("pace 1 me")
	_ok("weather storm")
	_check("weather", [_world.level.weather.at(5.0).weather, _world.level.weather.at(5000.0).weather], ["storm", "storm"])
	_ok("weather auto")
	_check("... as it comes", _world.level.weather.at(5.0), WeatherClock.new(_world.stages.info.seed, _world.stages.info).at(5.0))
	_ok("weather")
	_ok("pause")
	_check("pause", _world.paused, true)
	_ok("resume")
	_tick(1)
	_check("resume at once", _world.paused, false)
	_ok("friendlyfire on")
	_check("friendlyfire", _world.friendly_fire, true)
	_ok("movement gravity 5")
	_check("movement", PlayerMotor.tuned({}, "gravity"), 5.0)
	_check("eval", _console.command("eval 2 + players.size()", 1), "4")
	_ok("eval me.set(\"gold\", 7.0)")
	_check("... changes the match", a.gold, 7.0)
	_check("... and tells what is wrong", _failed_with("eval nothing_like_it(1)"), "CONSOLE_EVAL")
	_ok("reset")
	_check("reset", [PlayerMotor.tuned({}, "gravity"), Abilities.no_cooldowns, _world.director.enabled],
		[PlayerMotor.GRAVITY, false, true])
	_ok("lose")
	_check("lose", _world.run_over, true)
	_check("... only once", _failed_with("win"), "CONSOLE_RUN_OVER")
	_ok("restart")
	_check("restart", [_world.run_over, _world.run_time], [false, 0.0])
	_ok("win")
	_check("win", [_world.run_over, _world.run_summary.won], [true, true])
	_ok("mode %s" % GameModeDef.STORY)
	_check("mode: a new run", _world.run_over, false)


func _check_boss(_a: Player) -> void:
	_check("no boss to kill", _failed_with("boss kill"), "CONSOLE_BOSS")
	_ok("boss")
	_ok("god on all")
	for i in 1200:
		if _world.boss_fight.stage == "fight":
			break
		_tick(1)
	_check("boss", _world.boss_fight.stage, "fight")
	_ok("boss reset")
	_check("boss reset", [_world.boss_fight.stage, _world.enemies.alive_count], ["idle", 0])
	_ok("boss start")
	for i in 1200:
		if _world.boss_fight.stage == "fight":
			break
		_tick(1)
	_ok("boss kill")
	_check("boss kill opens the way off the planet", [_world.run_over, _world.evacuation.stage], [false, "charge"])
	_ok("flight")
	_check("flight: aboard the ship", _world.flight.stage, "flying")
	_ok("flight")
	_check("flight: again opens the hatch", _world.flight.stage, "jumping")
	_ok("restart")
	_ok("lobby")
	_check("lobby", [_world.lobby.open, _world.players.size()], [true, 0])


func _check_mods() -> void:
	var api := ModApi.new(ModInfo.new())
	api.command({"id": "test_twice", "args": "n:int", "side": "client", "run": func(ctx: Dictionary) -> String: return str(ctx.args.n * 2)})
	var said: Array = []
	var hear := func(text: String, failed: bool) -> void: said.append([text, failed])
	_console.answered.connect(hear)
	_console.submit("test_twice 21; test_twice x; no_such_command")
	_check("a mod's command", said, [["42", false], ["«x» — не подходящее число", true], ["Нет команды «no_such_command»", true]])
	said.clear()
	for line in ["help", "help give", "list item", "list enemy spid", "fps", "set fov 90"]:
		_console.submit(line)
	_check("the client's commands answer", said.filter(func(s: Array) -> bool: return s[1] or s[0] == "").size(), 0)
	_check("set", Settings.values.fov, 90.0)
	_console.answered.disconnect(hear)
	Content.commands.erase("test_twice")


## Every command was tried here and is described, every answer has its text.
func _check_texts() -> void:
	var untried: Array = []
	var silent: Array = []
	for def: CommandDef in Commands.all().values():
		if def.side == "server" and not _used.has(def.id):
			untried.append(def.id)
		if tr(def.desc_key) == def.desc_key:
			silent.append(def.id)
	_check("every command of the server was tried", untried, [])
	_check("every command is described", silent, [])
	var missing := {}
	for path in ["res://src/shared/commands.gd", "res://src/server/console_server_commands.gd", "res://src/client/console_client_commands.gd",
			"res://src/client/console_window.gd", "res://src/game/console.gd"]:
		for m in RegEx.create_from_string("\"(CONSOLE_[A-Z_]+)\"").search_all(FileAccess.get_file_as_string(path)):
			if tr(m.get_string(1)) == m.get_string(1):
				missing[m.get_string(1)] = true
	_check("every answer has a text", missing.keys(), [])


func _check_window() -> void:
	var window := ConsoleWindow.new(_console)
	add_child(window)
	_press(KEY_QUOTELEFT)
	await get_tree().process_frame
	_check("the key opens it", window.is_open(), true)
	_check("... with the caret in it", get_viewport().gui_get_focus_owner(), window._line)
	_check("... and the key itself is not typed", window._line.text, "")
	window._put("givea")
	_press(KEY_TAB)
	_check("Tab completes", window._line.text, "giveall ")
	window._put("spawn ")
	_press(KEY_TAB)
	var first := window._line.text
	_press(KEY_TAB)
	_check("... and goes on to the next", window._line.text != first and window._line.text.begins_with("spawn "), true)
	window._enter("help give")
	_check("the answer is shown", "give <item>" in window._log.get_parsed_text(), true)
	_press(KEY_UP)
	_check("up: the line before", window._line.text, "help give")
	window._enter("clear")
	_check("clear", window._log.get_parsed_text(), "")
	_press(KEY_ESCAPE)
	_check("Esc closes it", window.is_open(), false)
	var field := LineEdit.new()
	add_child(field)
	field.grab_focus()
	_press(KEY_QUOTELEFT)
	_check("in another text field the key is a letter", window.is_open(), false)
	field.free()
	window.free()


# --- Helpers -------------------------------------------------------------------

func _press(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	get_viewport().push_input(e)


## The command is not refused.
func _ok(line: String) -> void:
	_used[line.get_slice(" ", 0)] = true
	var reply: Variant = _console.command(line, 1)
	if reply is Dictionary:
		_check("\"%s\" is taken" % line, Commands.text_of(reply.error), "")


func _failed_with(line: String) -> String:
	var reply: Variant = _console.command(line, 1)
	return reply.error[0] if reply is Dictionary else "taken: %s" % [reply]


func _tick(count: int) -> void:
	for i in count:
		_world._server_tick(DT)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
