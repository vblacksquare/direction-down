extends Node
## One playtest run: a server's World with bots for players, stepped by the engine like any server. Every tick each
## bot's input frame goes in first, the way a client's arrives, then the world takes its own step.

const Bot := preload("res://tools/playtest/bot.gd")
const Senses := preload("res://tools/playtest/senses.gd")
const Nav := preload("res://tools/playtest/nav.gd")
const Recorder := preload("res://tools/playtest/recorder.gd")
## A run nobody moves or fights in for this long is broken off, seconds.
const STUCK := 240.0

var world: World
var bots: Array = []
var recorder: Recorder
var options := {"seed": 1, "team": ["spearman"], "skill": "middling", "difficulty": "normal", "modifiers": [],
	"planets": 5, "minutes": 60.0, "give": [], "rules": [], "dials": [], "more": [], "out": "", "trace": false}
var _senses: Senses
var _team: Dictionary = {}
var _level_n := -1
var _progress := 0.0
var _kills := 0
var _places: Array = []
var _trace_wait := 0.0
var _done := false


static func parse(args: PackedStringArray, into: Dictionary) -> Dictionary:
	for arg in args:
		var key := arg.trim_prefix("--").get_slice("=", 0)
		var value := arg.get_slice("=", 1) if "=" in arg else "true"
		match key:
			"seed", "planets":
				into[key] = int(value)
			"minutes":
				into[key] = float(value)
			"team", "modifiers", "give", "rules", "dials", "more":
				into[key] = Array(value.split(",", false))
			"skill", "difficulty", "out":
				into[key] = value
			"trace":
				into[key] = value == "true"
	return into


func _ready() -> void:
	process_physics_priority = -100
	parse(OS.get_cmdline_user_args(), options)
	Mods.load_all("server")
	seed(options.seed)
	start()


## Makes the server, its world and the bots. A test calls it with options of its own.
func start() -> void:
	GameModeDef.select(GameModeDef.STORY)
	RunOptions.select({"difficulty": options.difficulty, "modifiers": options.modifiers})
	world = World.new()
	world.name = "World"
	add_child(world)
	# To try other numbers without touching the game: "id:value" each.
	for rule: String in options.rules:
		Dials.set_rule(rule.get_slice(":", 0), float(rule.get_slice(":", 1)), "console")
	for dial: String in options.dials:
		Dials.set_value(dial.get_slice(":", 0), float(dial.get_slice(":", 1)), "console")
	# "group:count": a map object group of that many instead.
	for more: String in options.more:
		var group: Dictionary = Content.map_object_groups[more.get_slice(":", 0)]
		group.count = int(more.get_slice(":", 1))
	world.setup_server(options.seed)
	# A busy machine must not change the run.
	world.load_control.set_budget(0.0)
	recorder = Recorder.new(world)
	_senses = Senses.new(world)
	var peer := 2
	for character: String in options.team:
		var player := world._join_player(peer, "Bot%d" % (peer - 1), character)
		for card: String in options.give:
			world.give_item(player, card.get_slice(":", 0), maxi(int(card.get_slice(":", 1)), 1))
		bots.append(Bot.new(world, player, _senses, options.skill, _team, hash([options.seed, peer, "bot"])))
		peer += 1


func _physics_process(delta: float) -> void:
	if _done or world == null:
		return
	var outcome := step(delta)
	if outcome != "":
		_finish(outcome)


## One tick before the world's own. Returns how the run has ended, "" while it goes on.
func step(delta: float) -> String:
	if world.run_over:
		return "home" if recorder.world.run_summary.get("won", false) else "dead"
	if int(world.stages.info.n) != _level_n:
		_new_level()
	if int(world.stages.info.stage) >= options.planets:
		return "cap"
	if world.run_time >= options.minutes * 60.0:
		return "time"
	if not world.stages.loading.is_empty():
		return ""
	_senses.record()
	for bot: Bot in bots:
		bot.p.receive_input([bot.frame()])
	recorder.step(delta)
	_watch(delta)
	return "stuck" if world.run_time - _progress > STUCK else ""


func _new_level() -> void:
	_level_n = int(world.stages.info.n)
	var climb := clampf(float(bots[0].p.stats.get("jump_height", 1.5)) * 0.9, 0.35, 2.0)
	var nav := Nav.new(world.level, climb)
	_senses.clear()
	var minutes: Vector2 = Bot.SKILLS[options.skill].boss
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([options.seed, _level_n, "boss"])
	_team.merge({"boss_after": rng.randf_range(minutes.x, minutes.y) * 60.0, "level_start": world.run_time,
		"seen": {}, "visited": {}, "claims": {}}, true)
	for bot: Bot in bots:
		bot.new_level(nav)


func _watch(delta: float) -> void:
	if world.counters.kills != _kills:
		_kills = world.counters.kills
		_progress = world.run_time
	if _places.size() != bots.size():
		_places = bots.map(func(b: Bot) -> Vector3: return b.p.position)
	for i in bots.size():
		if bots[i].p.position.distance_to(_places[i]) > 15.0:
			_places[i] = bots[i].p.position
			_progress = world.run_time
	_trace_wait -= delta
	if options.trace and _trace_wait <= 0.0:
		_trace_wait = float(OS.get_environment("TRACE_EVERY")) if OS.get_environment("TRACE_EVERY") != "" else 10.0
		for bot: Bot in bots:
			var p: Player = bot.p
			print("[bot] t=%.0f diff=%.2f %s hp=%.0f mana=%.0f gold=%.0f at=(%.0f,%.0f,%.0f) goal=%s dist=%.0f target=%s enemies=%d kills=%d evac=%s" % [
				world.run_time, world.difficulty, p.character, p.hp, p.mana, p.gold, p.position.x, p.position.y,
				p.position.z, bot.goal.get("key", "-"),
				p.position.distance_to(bot.goal.get("pos", p.position)), bot.target.def.id if not bot.target.is_empty() else "-",
				world.enemies.alive_count, world.counters.kills, world.evacuation.stage])


func _finish(outcome: String) -> void:
	_done = true
	var data := recorder.finish(outcome)
	data.merge({"seed": options.seed, "team": options.team, "skill": options.skill, "difficulty": options.difficulty,
		"modifiers": options.modifiers, "give": options.give, "rules": options.rules, "dials": options.dials,
		"more": options.more, "planets_cap": options.planets}, true)
	var line := JSON.stringify(data)
	if options.out == "":
		print(line)
	else:
		var file := FileAccess.open(options.out, FileAccess.WRITE)
		file.store_line(line)
		file.close()
	print("[playtest] %s after %.1f min, planets cleared %d" % [outcome, world.run_time / 60.0, world.journey.cleared])
	get_tree().quit()
