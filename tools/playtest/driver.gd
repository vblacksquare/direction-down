extends Node
## One playtest run: a server's World with bots for players, stepped by the engine like any server. Every tick each
## bot's input frame goes in first, the way a client's arrives, then the world takes its own step.

const Bot := preload("res://tools/playtest/bot.gd")
const Senses := preload("res://tools/playtest/senses.gd")
const Nav := preload("res://tools/playtest/nav.gd")
const Recorder := preload("res://tools/playtest/recorder.gd")
## A run nobody moves or fights in for this long is broken off, seconds.
const STUCK := 240.0
## Nor is one whose flight between planets takes this long.
const LONG_FLIGHT := 120.0
## Metres under the ground with nothing left to stand on: that body has fallen through. The height map alone does not
## say so: under an arch, in a building or in a tunnel it is far above the floor.
const UNDER := 4.0

var world: World
var bots: Array = []
var recorder: Recorder
var options := {"seed": 1, "team": ["spearman"], "skill": "middling", "difficulty": "normal", "modifiers": [],
	"planets": 5, "minutes": 60.0, "give": [], "rules": [], "dials": [], "more": [], "out": "", "trace": false,
	"reaction": -1.0, "aim": -1.0, "planet-minutes": 25.0}
var _senses: Senses
var _team: Dictionary = {}
var _level_n := -1
var _progress := 0.0
var _kills := 0
var _places: Array = []
var _trace_wait := 0.0
var _done := false
## Where each bot was in the last few seconds, told when something is wrong with a place.
var _past: Array = []
var _past_wait := 0.0
var _look_wait := 0.0
## Enemy slot -> gen of those found somewhere no body can be at the last look.
var _lost: Dictionary = {}
var _level_start := 0.0
var _flight_start := -1.0
var _beat_wait := 0.0
## Why the run was broken off, "" while nothing is wrong.
var why := ""


static func parse(args: PackedStringArray, into: Dictionary) -> Dictionary:
	for arg in args:
		var key := arg.trim_prefix("--").get_slice("=", 0)
		var value := arg.get_slice("=", 1) if "=" in arg else "true"
		match key:
			"seed", "planets":
				into[key] = int(value)
			"minutes", "reaction", "aim", "planet-minutes":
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
		bots.append(Bot.new(world, player, _senses, options.skill, _team, hash([options.seed, peer, "bot"]),
			options.reaction, options.aim))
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
	_beat_wait -= delta
	if _beat_wait <= 0.0:
		_beat_wait = 30.0
		# What watches this process from outside takes silence for a hang.
		print("[playtest] beat t=%.0f stage=%d kills=%d enemies=%d" % [world.run_time, int(world.stages.info.stage),
			world.counters.kills, world.enemies.alive_count])
	if not world.stages.loading.is_empty():
		return ""
	_senses.record()
	for bot: Bot in bots:
		bot.p.receive_input([bot.frame()])
	recorder.step(delta)
	_watch(delta)
	_places_check(delta)
	if why != "":
		return "broken"
	if world.run_time - _progress > STUCK:
		why = "nothing died and nobody moved for %d s" % roundi(STUCK)
	elif world.run_time - _level_start > float(options["planet-minutes"]) * 60.0:
		why = "one planet for %d minutes" % roundi(float(options["planet-minutes"]))
	elif _flight_start >= 0.0 and world.run_time - _flight_start > LONG_FLIGHT:
		why = "the flight did not end"
	return "stuck" if why != "" else ""


## Bodies where no body can be: under the ground, or far off the map. A bot there breaks the run off; enemies seen
## there twice in a row are written into the record.
func _places_check(delta: float) -> void:
	var flying := world.flight.on()
	if not flying:
		_flight_start = -1.0
	elif _flight_start < 0.0:
		_flight_start = world.run_time
	_past_wait -= delta
	if _past_wait <= 0.0:
		_past_wait = 0.25
		_past.append(bots.map(func(b: Bot) -> String: return _describe(b)))
		if _past.size() > 24:
			_past.pop_front()
	for bot: Bot in bots:
		var at: Vector3 = bot.p.position
		if not bot.p.alive or flying:
			continue
		var fallen := _fallen_through(at)
		var out := world.level.distance_outside(at)
		# The fog lets a hero go on this far past the border and no further.
		if fallen or out > world.level.fog_depth() + 2.0 or at.y > 300.0:
			why = "%s %s at (%.0f, %.0f, %.0f) on level %d (%s)" % [bot.p.character,
				"fell through the ground" if fallen else "off the map", at.x, at.y, at.z, _level_n,
				str(world.stages.info.get("planet", ""))]
			for moment: Array in _past:
				print("[playtest] before: %s" % " | ".join(PackedStringArray(moment)))
			return
	_look_wait -= delta
	if _look_wait > 0.0 or flying:
		return
	_look_wait = 10.0
	var found: Dictionary = {}
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 0 or world.boss_fight.is_boss(i):
			continue
		var at := e.pos[i]
		var fallen := _fallen_through(at)
		var out := world.level.distance_outside(at)
		if fallen or out > 60.0:
			found[i] = e.gen[i]
			if _lost.get(i, -1) == e.gen[i]:
				recorder.odd({"what": "enemy %s" % ("fell through the ground" if fallen else "off the map"),
					"id": (e.defs[e.etype[i]] as EnemyDef).id, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1),
					snappedf(at.z, 0.1)], "planet": str(world.stages.info.planet)}, "enemy%d.%d" % [i, e.gen[i]])
	_lost = found


func _fallen_through(at: Vector3) -> bool:
	if world.level.height_at(at.x, at.z) - at.y <= UNDER:
		return false
	var from := at + Vector3.UP * 0.5
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 100.0, 1)
	return world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _describe(bot: Bot) -> String:
	var p: Player = bot.p
	var at := p.position
	return "t=%.2f %s (%.1f,%.1f,%.1f) over %.1f grounded=%s wall=%s goal=%s" % [world.run_time, p.character, at.x, at.y,
		at.z, at.y - world.level.height_at(at.x, at.z), p.motor["grounded"], SurfaceWalk.normal(p.motor),
		bot.goal.get("key", "-")]


func _new_level() -> void:
	_level_n = int(world.stages.info.n)
	_level_start = world.run_time
	_past.clear()
	_lost.clear()
	var climb := clampf(float(bots[0].p.stats.get("jump_height", 1.5)) * 0.9, 0.35, 2.0)
	var nav := Nav.new(world.level, climb)
	_senses.clear()
	var minutes: Vector2 = Bot.skill_of(Bot.level_of(options.skill)).boss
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
			print("[bot] t=%.0f diff=%.2f %s hp=%.0f/%.0f mana=%.0f gold=%.0f at=(%.0f,%.0f,%.0f) over=%.1f goal=%s dist=%.0f target=%s enemies=%d kills=%d evac=%s speed=%.1f of %.1f" % [
				world.run_time, world.difficulty, p.character, p.hp, p.stats.max_health, p.mana, p.gold, p.position.x,
				p.position.y, p.position.z, p.position.y - world.level.height_at(p.position.x, p.position.z),
				bot.goal.get("key", "-"),
				p.position.distance_to(bot.goal.get("pos", p.position)), bot.target.def.id if not bot.target.is_empty() else "-",
				world.enemies.alive_count, world.counters.kills, world.evacuation.stage,
				Vector2(p.velocity.x, p.velocity.z).length(), p.stats.move_speed])


func _finish(outcome: String) -> void:
	_done = true
	if why != "":
		for bot: Bot in bots:
			print("[playtest] stuck: %s hp=%.0f boss=%s evac=%s enemies=%d" % [_describe(bot), bot.p.hp,
				world.boss_fight.stage, world.evacuation.stage, world.enemies.alive_count])
	var data := recorder.finish(outcome)
	data.merge({"why": why,"seed": options.seed, "team": options.team, "skill": options.skill, "difficulty": options.difficulty,
		"modifiers": options.modifiers, "give": options.give, "rules": options.rules, "dials": options.dials,
		"more": options.more, "planets_cap": options.planets}, true)
	var line := JSON.stringify(data)
	if options.out == "":
		print(line)
	else:
		var file := FileAccess.open(options.out, FileAccess.WRITE)
		file.store_line(line)
		file.close()
	print("[playtest] %s after %.1f min, planets cleared %d%s" % [outcome, world.run_time / 60.0, world.journey.cleared,
		": " + why if why != "" else ""])
	get_tree().quit()
