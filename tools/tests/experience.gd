extends Node
## The hero's own level (Experience) on a real server-side World and on a client's HUD: what a kill gives and to whom,
## when a level comes, what it offers, that a choice raises that ability and no other, that choices queue, are saved and
## end where nothing is left to raise, the hooks, and the cards with their keys. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/experience.gd

const HEROES := ["navij", "ruda", "hex"]

var _world: World
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://experience_test_%d.cfg" % OS.get_process_id())
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	for check: Callable in [_check_curve, _check_kill, _check_groups, _check_levels, _check_choice, _check_decline, _check_stats, _check_rarities, _check_queue, _check_end,
			_check_other_hero, _check_saved, _check_limit, _check_hooks, _check_new_run, _check_cards]:
		await check.call()
		_world.enemies.clear()
		_world.events.clear()
		for p: Player in _world.players.values():
			p.free()
		_world.players.clear()
	DirAccess.remove_absolute("user://experience_test_%d.cfg" % OS.get_process_id())
	print("[test] experience: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- Earning it --------------------------------------------------------------------

func _check_curve() -> void:
	var plain := func(n: int) -> float: return 21.0 * (1.0 + 0.15 * (n - 1))
	_check("the first level comes soon", Experience.needed(1), 25.0)
	_check("the steep start begins at nothing and ends at eight", [1, 4, 5, 90].map(Experience.slowdown), [1.0, 8.0, 8.0, 8.0])
	var rises := range(1, 60).all(func(n: int) -> bool:
		return Experience.needed(n + 1) > Experience.needed(n) and Experience.slowdown(n + 1) >= Experience.slowdown(n))
	_check("... each level takes more than the last", rises, true)
	_check("... and the bend doubles it twenty levels on", is_equal_approx(Experience.needed(21), 25.0 * 8.0 * 2.0), true)
	_check("... the second under three times the first", Experience.needed(2) < 3.0 * Experience.needed(1), true)
	Dials.set_rule("xp_first", 21.0)
	Dials.set_rule("xp_growth", 0.15)
	Dials.set_rule("xp_slowdown", 1.0)
	Dials.set_rule("xp_bend_at", 0.0)
	_check("without start and bend each level grows by the same", [1, 2, 3, 40].map(Experience.needed), [1, 2, 3, 40].map(plain))
	Dials.set_rule("xp_slowdown", 3.0)
	Dials.set_rule("xp_slowdown_level", 2.0)
	_check("how much and from where by rules", [1, 2, 9].map(Experience.slowdown), [1.0, 3.0, 3.0])
	Dials.reset_rule("xp_slowdown_level")
	Dials.set_rule("xp_first", 10.0)
	Dials.set_rule("xp_growth", 0.0)
	Dials.set_rule("xp_slowdown", 1.0)
	_check("both by rules", [1, 9].map(func(n: int) -> float: return Experience.needed(n)), [10.0, 10.0])
	for rule: String in ["xp_first", "xp_growth", "xp_slowdown", "xp_bend_at"]:
		Dials.reset_rule(rule)


func _check_kill() -> void:
	var p := _player("navij")
	var spider: EnemyDef = Content.enemies.spider
	_check("an enemy is worth its gold", [spider.xp, EnemyDef.new({"id": "x", "gold": 7.0}).xp, EnemyDef.new({"id": "x", "gold": 7.0, "xp": 3.0}).xp],
		[spider.gold, 7.0, 3.0])
	_kill(p)
	_check("killing one gives it", p.xp, spider.xp)
	_check("... and the client is told", p.snapshot().slice(-2), [1, spider.xp])
	p.xp = 0.0
	_kill(p, Content.elites.keys()[0])
	_check("an elite gives more", p.xp, spider.xp * (Content.elites.values()[0] as EliteDef).xp_mult)
	Dials.set_value("xp", 2.0, "console")
	p.xp = 0.0
	_kill(p)
	Dials.set_value("xp", 1.0, "console")
	_check("the dial multiplies it", p.xp, spider.xp * 2.0)
	p.alive = false
	_kill(p)
	_check("the dead get none", p.xp, spider.xp * 2.0)


func _check_groups() -> void:
	var a := _player("navij")
	var b := _player("hex")
	_kill(a)
	var worth := (Content.enemies.spider as EnemyDef).xp
	_check("two get the same, whoever killed, and share it out", [a.xp, b.xp], [worth / 2.0, worth / 2.0])
	Dials.set_rule("xp_split", 0.0)
	a.xp = 0.0
	_kill(a)
	Dials.reset_rule("xp_split")
	_check("... each the whole by the rule", a.xp, worth)
	a.xp = 0.0
	var spider: EnemyDef = Content.enemies.spider
	_world.experience.killed(spider, null, "", 0.5)
	_check("one the waves sent in a big crowd is worth as little as its gold", a.xp, worth / 4.0)
	var level := a.hero_level
	Dials.set_value("xp", 100.0, "console")
	_world.experience.killed(spider, null)
	Dials.set_value("xp", 1.0, "console")
	_check("one kill never brings more than one level", a.hero_level, level + 1)


## The experience it takes to get from the first level to this one.
func _to(level: int) -> float:
	var sum := 0.0
	for l in range(1, level):
		sum += Experience.needed(l)
	return sum


# --- Levels and choices ----------------------------------------------------------------

func _check_levels() -> void:
	for hero: String in HEROES:
		var p := _player(hero)
		_gain(p, _to(2) - 1.0)
		_check("%s: not yet" % hero, [p.hero_level, p.choices, p.offer], [1, 0, []])
		_gain(p, 6.0)
		_check("... a level, the rest goes on", [p.hero_level, p.choices, snappedf(p.xp, 0.001)], [2, 1, 5.0])
		_check("... three to choose from, all different", [p.offer.size(), _distinct(p.offer)], [3, 3])
		var seen := {}
		for i in 300:
			p.choices = 1
			_world.experience._offer(p)
			for id: String in p.offer:
				seen[id] = true
		var open: Array = p.items.keys().filter(func(id: String) -> bool: return _world.builds.grows(p, Content.items[id]))
		_check("... every ability of his comes up", [seen.size(), seen.has("skill_jump")], [open.size(), hero != "ruda"])


func _check_choice() -> void:
	var p := _player("navij")
	_gain(p, _to(2))
	p.offer = ["skill_dash", "spear", "ghost_grasp"]
	var before := p.items.duplicate()
	var number := p.offer_number
	_world.events.clear()
	_check("not one that is not there", [_world.experience.choose(p, number, 3), _world.experience.choose(p, number, -1),
		_world.experience.choose(p, number - 1, 0), _world.experience.choose(null, number, 0)], [false, false, false, false])
	p.offer_stats = ["distance", "damage", "radius"]
	p.offer_rarities = ["white", "white", "white"]
	_check("the second is taken", _world.experience.choose(p, number, 1), true)
	before["spear"] = 2
	_check("... it alone has risen", [p.items, p.level_of("spear_throw")], [before, 2])
	_check("... in the number offered and no other", ["damage", "reload", "charged_damage", "chain_damage"].map(func(stat: String) -> int:
		return p.level_of("spear_throw", stat)), [2, 1, 1, 1])
	_check("... the choice is used up", [p.choices, p.offer, p.hero_level], [0, [], 2])
	_check("... the player sees what he took", _world.events.filter(func(e: Array) -> bool: return e[0] == "pickup"), [["pickup", p.peer_id, "spear"]])
	_check("an offer that is gone is not declined", _world.experience.decline(p, number), false)
	_check("the same press again does nothing", [_world.experience.choose(p, number, 1), p.items.spear], [false, 2])


func _check_queue() -> void:
	var p := _player("hex")
	_gain(p, _to(4))
	_check("three levels at once: three choices", [p.hero_level, p.choices, p.offer.size()], [4, 3, 3])
	var first := p.offer.duplicate()
	_gain(p, Experience.needed(4))
	_check("one more meanwhile leaves the cards as they are", [p.choices, p.offer], [4, first])
	var points := 0
	for i in 4:
		points += StatLevels.points(p.offer_rarities[0])
		_check("choice %d" % (i + 1), _world.experience.choose(p, p.offer_number, 0), true)
	_check("all used", [p.choices, p.offer], [0, []])
	var raised := 0
	for id: String in p.items:
		raised += int(p.items[id]) - 1
	_check("four levels in the abilities, each worth its rarity", raised, points)
	_gain(p, INF)
	_check("nonsense gives nothing", p.hero_level, 5)
	_gain(p, 1.0e12)
	_check("a mountain of it does not hang the server", p.hero_level, 5 + Experience.MOST_AT_ONCE)


func _check_end() -> void:
	var p := _player("navij")
	for id: String in p.items.keys():
		if id not in ["skill_jump", "ghostliness"]:
			p.items.erase(id)
	p.recompute_stats()
	_gain(p, _to(2))
	_check("with two left there are two cards", p.offer.size(), 2)
	p.items.skill_jump = 21
	_check("one that has reached its end meanwhile is not taken", _world.experience.choose(p, p.offer_number, p.offer.find("skill_jump")), false)
	_check("... another offer comes instead", [p.offer, p.choices], [["ghostliness"], 1])
	p.items.ghostliness = 21
	_world.experience.renew(p)
	_check("nothing left: no choice hangs about", [p.offer, p.choices], [[], 0])
	_gain(p, Experience.needed(2))
	_check("... levels still come", [p.hero_level, p.offer], [3, []])


func _check_other_hero() -> void:
	var p := _player("navij")
	_gain(p, _to(2))
	p.offer = ["spear", "ghost_hand", "ghost_grasp"]
	_world.set_character(p, "hex")
	_check("another hero is offered his own", [p.offer.size(), p.offer.all(func(id: String) -> bool: return p.items.has(id)), p.choices], [3, true, 1])


func _check_saved() -> void:
	var p := _player("navij")
	_gain(p, _to(3) + 7.0)
	var state := p.save_state()
	var back := _player("navij")
	back.restore_state(state)
	_check("who comes back has his level and his cards", [back.hero_level, snappedf(back.xp, 0.001), back.choices, back.offer, back.offer_rarities],
		[3, 7.0, 2, p.offer, p.offer_rarities])
	var entry := RunKeeper.player_entry(state)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("a saved run keeps them", [r.ok, read.hero_level, snappedf(read.xp, 0.001), read.choices, read.offer, read.offer_rarities],
		[true, 3, 7.0, 2, p.offer, p.offer_rarities])
	for key: String in ["hero_level", "xp", "choices"]:
		entry.erase(key)
	r = RunSave.Reader.new()
	read = RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("one from before levels begins at the first", [r.ok, read.hero_level, read.xp, read.choices], [true, 1, 0.0, 0])
	var again := _player("navij")
	again.choices = 1
	_world.experience.entered(again)
	_check("choices saved without their cards get new ones", again.offer.size(), 3)


## A level of one stat: what it raises, what is offered, and that it lasts.
func _check_stats() -> void:
	var p := _player("navij")
	var def: ItemDef = Content.items.spear
	_check("the numbers of an inborn item", StatLevels.stats_of(def),
		["damage", "reload", "charge_time", "charged_damage", "mana_hit"] as Array[String])
	_check("... a passive's are its stats and values", StatLevels.stats_of(Content.items.ghostliness),
		["resist", "stacks", "magic", "slow"] as Array[String])
	_gain(p, _to(2))
	_check("every card names one that can grow", range(p.offer.size()).all(func(i: int) -> bool:
		return p.offer_stats[i] in StatLevels.open(Content.items[p.offer[i]], int(p.items[p.offer[i]]), {},
			StatLevels.points(p.offer_rarities[i]))), true)
	var seen := {}
	for i in 400:
		p.choices = 1
		_world.experience._offer(p)
		for k in p.offer.size():
			if p.offer[k] == "spear":
				seen[p.offer_stats[k]] = true
	_check("... any of them", seen.size(), 5)
	p.offer = ["spear"]
	p.offer_stats = ["reload"]
	p.offer_rarities = ["white"]
	var damage := (Content.abilities.spear_throw as AbilityDef).upgrade("damage", p.level_of("spear_throw", "damage"))
	_world.experience.choose(p, p.offer_number, 0)
	_check("the reload alone grows", [p.items.spear, p.raised.spear, p.level_of("spear_throw", "reload"), p.level_of("spear_throw", "damage")],
		[2, {"reload": 1}, 2, 1])
	_check("... the blow is as it was", (Content.abilities.spear_throw as AbilityDef).upgrade("damage", p.level_of("spear_throw", "damage")), damage)
	_world.give_item(p, "spear", 1)
	_check("a copy given whole raises all", [p.level_of("spear_throw"), p.level_of("spear_throw", "reload"), p.level_of("spear_throw", "damage")], [3, 3, 2])
	var state := p.save_state()
	var back := _player("navij")
	back.restore_state(state)
	_check("who comes back has it", [back.raised, back.level_of("spear_throw", "reload")], [{"spear": {"reload": 1}}, 3])
	var entry := RunKeeper.player_entry(state)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("a saved run keeps it", [r.ok, read.raised], [true, {"spear": {"reload": 1}}])
	entry.erase("raised")
	r = RunSave.Reader.new()
	read = RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("one from before loads with every number raised", [r.ok, read.raised], [true, {}])
	var other: ItemDef = Content.items.ghost_hand
	_check("what a variation lacks is dealt out to what it has", StatLevels.carried({"reload": 2, "damage": 1}, other),
		{"damage": 2, "chain_damage": 1})
	_world.experience.new_run()
	_check("a new run forgets it", p.raised, {})


## The rarity of a card: the points it gives, what it may come in, and what a save of before rarities is worth.
func _check_rarities() -> void:
	_check("what each rarity gives", StatLevels.RARITIES.map(StatLevels.points), [1, 2, 4, 10])
	var p := _player("navij")
	for rarity: String in ["white", "green", "epic"]:
		Dials.set_rule("upgrade_%s_weight" % rarity, 0.0)
	_gain(p, _to(2))
	_check("the weights decide how rare a card is", p.offer_rarities.filter(func(r: String) -> bool: return r == "red").size() >= 2, true)
	for rarity: String in ["white", "green", "epic"]:
		Dials.reset_rule("upgrade_%s_weight" % rarity)
	p.offer = ["spear"]
	p.offer_stats = ["damage"]
	p.offer_rarities = ["red"]
	_world.experience.choose(p, p.offer_number, 0)
	_check("a legendary card gives ten copies, all to its number", [p.items.spear, p.raised.get("spear", {}),
		p.level_of("spear_throw", "damage"), p.level_of("spear_throw", "reload")], [11, {"damage": 10}, 11, 1])
	_check("... the reload ends too soon to take so many", StatLevels.takes(Content.items.spear, "reload", 1,
		StatLevels.points("red")), false)
	var jump: ItemDef = Content.items.skill_jump
	_check("what would be cut by its end is not offered", StatLevels.rarities(jump, 1, {}, 20), ["white", "green", "epic"] as Array[String])
	_check("... such a card comes a rarity lower", _world.experience._fitted(p, "skill_jump", "red"), "epic")
	var wave: ItemDef = Content.items.stomp_wave
	_check("nor what a whole number would lose in rounding down", [1, 2, 4].map(func(n: int) -> bool:
		return StatLevels.takes(wave, "count", 1, n)), [false, false, true])
	for rarity: String in ["white", "green", "epic"]:
		Dials.set_rule("upgrade_%s_weight" % rarity, 0.0)
	p.items.spear = 1
	p.raised.clear()
	_check("an item without the rarity rolled is passed over", _world.experience._deal(p, ["skill_jump", "spear"]), [1, "red"])
	_check("... unless no other is left", _world.experience._deal(p, ["skill_jump"]), [0, "epic"])
	for rarity: String in ["white", "green", "epic"]:
		Dials.reset_rule("upgrade_%s_weight" % rarity)
	var slow := ItemDef.new({"id": "t", "levels": true, "values": {"jumps": [2.0, 0.17, "#", 6.0]}}, "test")
	_check("the last whole step before an end is still to be had", [1, 2, 4, 10].map(func(n: int) -> bool:
		return StatLevels.takes(slow, "jumps", 19, n)), [false, false, false, true])
	_check("another mod's variation counts whole levels, and back", [StatLevels.recounted(11, {"reload": 10}, true),
		StatLevels.recounted(6, {"reload": 5}, false), StatLevels.recounted(4, {"reload": 1, "damage": 1}, true)],
		[[6, {"reload": 5}], [11, {"reload": 10}], [3, {"damage": 1}]])
	var entry := RunKeeper.player_entry(p.save_state())
	entry.items = {"spear": 3, "armor_plate": 2}
	entry.raised = {"spear": {"reload": 1}}
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	RunSave._to_points(read)
	_check("a level of a run saved before is two copies", [read.items, read.raised], [{"spear": 5, "armor_plate": 2}, {"spear": {"reload": 2}}])


func _check_limit() -> void:
	var p := _player("navij")
	_check("the limit of a planet", Dials.of("xp_planet_levels"), 12.0)
	# Dear levels and few of them, so that the amounts below cross none by themselves.
	var dear := {"xp_planet_levels": 5.0, "xp_first": 80.0, "xp_growth": 0.35, "xp_slowdown": 5.0, "xp_slowdown_level": 20.0,
		"xp_bend_at": 0.0}
	for rule: String in dear:
		Dials.set_rule(rule, dear[rule])
	var give := func(amount: float) -> void: _world.experience.gain(p, amount, "kill")
	give.call(_to(5))
	_check("four levels on the planet", [p.hero_level, p.planet_levels], [5, 4])
	give.call(Experience.needed(5))
	_check("... the fifth at the full pace", [p.hero_level, p.planet_levels, snappedf(p.xp, 0.01)], [6, 5, 0.0])
	give.call(100.0)
	_check("after it a tenth counts", snappedf(p.xp, 0.01), 10.0)
	_gain(p, 100.0)
	_check("... but all that a mod or the console gives", snappedf(p.xp, 0.01), 110.0)
	var told: Array = []
	var see := func(ctx: Dictionary) -> void: told.append(snappedf(ctx.amount, 0.01))
	Hooks.on("xp.gain", see)
	give.call(100.0)
	Hooks.off("xp.gain", see)
	_check("... the hook sees what counts", told, [10.0])
	var state := p.save_state()
	var back := _player("navij")
	back.restore_state(state)
	_world.experience.gain(back, 100.0, "kill")
	_check("who comes back to the planet is still at its limit", [back.planet_levels, snappedf(back.xp, 0.01)], [5, 130.0])
	var entry := RunKeeper.player_entry(state)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("a saved run keeps the count", [r.ok, read.planet_levels, read.planet_stage], [true, 5, p.planet_stage])
	entry.erase("planet_levels")
	entry.erase("planet_stage")
	r = RunSave.Reader.new()
	read = RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("one from before the limit loads", [r.ok, read.planet_levels], [true, 0])
	var info := _world.stages.info
	_world.stages.info = info.merged({"stage": int(info.get("stage", 0)) + 1}, true)
	p.xp = 0.0
	give.call(Experience.needed(6))
	_check("the next planet starts the count anew", [p.hero_level, p.planet_levels], [7, 1])
	_world.stages.info = info
	_world.experience.new_run()
	var over := _to(6)
	give.call(over + 1000.0)
	_check("one great gain does not jump the limit", [p.hero_level, snappedf(p.xp, 0.01)], [6, 100.0])
	_world.experience.new_run()
	_check("a new run starts the count anew", p.planet_levels, 0)
	Dials.set_rule("xp_planet_levels", 0.0)
	give.call(_to(9))
	_check("no limit by the rule", p.hero_level, 9)
	Dials.set_rule("xp_planet_levels", 5.0)
	Dials.set_rule("xp_over_share", 1.0)
	_world.experience.new_run()
	give.call(_to(9))
	_check("... or nothing taken from what is past it", p.hero_level, 9)
	Dials.reset_rule("xp_over_share")
	for rule: String in dear:
		Dials.reset_rule(rule)


func _check_hooks() -> void:
	var p := _player("navij")
	var told: Array = []
	var double := func(ctx: Dictionary) -> void: ctx.amount *= 2.0
	var level := func(ctx: Dictionary) -> void: told.append([ctx.player.id, ctx.level, ctx.gained])
	var offer := func(ctx: Dictionary) -> void: ctx.items = ["armor_plate", "no_such_item"]
	Hooks.on("xp.gain", double)
	Hooks.on("level.gained", level)
	Hooks.on("level.offer", offer)
	_gain(p, 20.0)
	Hooks.off("xp.gain", double)
	Hooks.off("level.gained", level)
	Hooks.off("level.offer", offer)
	_check("a mod changes the gain and hears of the level", told, [[p.peer_id, 2, 1]])
	_check("... and puts a card of its own there", p.offer, ["armor_plate"])
	_check("... which is taken like the rest", [_world.experience.choose(p, p.offer_number, 0), p.items.armor_plate], [true, 1])
	var no := func(ctx: Dictionary) -> void: ctx.cancel = ctx.reason == "level"
	_gain(p, Experience.needed(2))
	Hooks.on("item.before_take", no)
	_check("one a mod forbids is not taken, the choice stays", [_world.experience.choose(p, p.offer_number, 0), p.choices, p.offer.size()], [false, 1, 3])
	Hooks.off("item.before_take", no)


func _check_new_run() -> void:
	var p := _player("navij")
	_gain(p, 200.0)
	_world.experience.new_run()
	_check("a new run begins at the first level", [p.hero_level, p.xp, p.choices, p.offer], [1, 0.0, 0, []])


## None of the three: the level is his, but raises nothing, and the next offer comes.
func _check_decline() -> void:
	var p := _player("navij")
	_world.experience.gain(p, Experience.needed(1) + Experience.needed(2) + 1.0)
	var held := p.items.duplicate()
	var left := [p.choices, p.hero_level]
	var number := p.offer_number
	_check("an offer can be declined", _world.experience.decline(p, number), true)
	_check("... it raises nothing, and the next one stands", [p.items, p.choices, p.hero_level, p.offer.size(), p.offer_number != number],
		[held, left[0] - 1, left[1], 3, true])
	_world.experience.decline(p, p.offer_number)
	_check("... until none is left", [p.items, p.choices, p.offer.size(), _world.experience.decline(p, p.offer_number)], [held, 0, 0, false])


# --- The cards ---------------------------------------------------------------------------

func _check_cards() -> void:
	var window := get_window().size
	get_window().size = Vector2i(1152, 648)
	var me := _player("navij", 1)
	_world.local_player = me
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	hud.refresh_items()
	var cards: LevelCards = hud._level_cards
	var show_offer := func(number: int, offer: Array, waiting: int) -> void:
		_world.experience.number = number
		_world.experience.offer = offer
		_world.experience.offer_stats = offer.map(func(id: String) -> String: return StatLevels.stats_of(Content.items[id])[0])
		_world.experience.offer_rarities = offer.map(func(_id: String) -> String: return "white")
		_world.experience.waiting = waiting
		for i in 3:
			hud._process(0.016)
			await get_tree().process_frame
	await show_offer.call(0, [], 0)
	_check("nothing to choose: no cards", cards.visible, false)
	me.hero_level = 4
	me.xp = Experience.needed(4) * 0.25
	await show_offer.call(1, ["spear", "ghost_grasp", "skill_jump"], 2)
	_check("the bar says how far the next level is", [hud._xp_label.text, hud._xp_bar.ratio], ["Ур. 4", 0.25])
	_check("three cards", [cards.visible, cards._rows.size()], [true, 3])
	_check("... whose level it is and how many wait", cards._head.text, "УРОВЕНЬ 3: УЛУЧШИТЕ ОДНО · ЕЩЁ 1")
	_check("... their keys", cards._keys.map(func(l: Label) -> String: return l.text), ["1", "2", "3"])
	var words := _words(cards._rows[0])
	_check("... the name with the level it will be", words[1], "КОПЬЁ · УР. 2")
	var thrown := Content.abilities.spear_throw as AbilityDef
	_check("... how rare the card is, and the one number that rises", [words[2], words[3].replace("\u00a0", " ")],
		["ОБЫЧНАЯ", "Урон %d → %d" % [thrown.upgrade("damage", 1), thrown.upgrade("damage", 1 + StatLevels.points("white"))]])
	_check("... and the power it adds", words[4], "Сила +0.5")
	me.stats.damage_pct = 50.0
	await show_offer.call(1, ["spear", "ghost_grasp", "skill_jump"], 2)
	_check("... with his damage bonus", _words(cards._rows[0])[3].begins_with("Урон\u00a090"), true)
	for canvas: Vector2i in [Vector2i(1152, 648), Vector2i(1355, 762), Vector2i(960, 540)]:
		get_window().size = canvas
		get_window().content_scale_size = canvas
		# The longest there are.
		await show_offer.call(1, ["spear", "ghost_hand", "ghost_grasp"], 1)
		var bar: Rect2 = hud._abilities.get_global_rect()
		var map: Rect2 = hud._minimap.get_global_rect()
		var mine := cards.get_global_rect()
		_check("%s: over the abilities, under the map, inside the screen" % canvas,
			[mine.end.y <= bar.position.y, mine.position.y >= map.end.y, mine.end.x <= hud._root.size.x], [true, true, true])
		_check("... clear of the crosshair", mine.position.x > hud._root.size.x * 0.5 + 40.0, true)
		var hint: Rect2 = hud._first_hints.get_global_rect()
		_check("... and of the newcomer's hint", not hud._first_hints.visible or not hint.intersects(mine), true)
	get_window().size = Vector2i(1152, 648)
	get_window().content_scale_size = Vector2i(1152, 648)
	hud._sheet_on = true
	hud.menu_open = true
	await show_offer.call(1, ["spear", "ghost_grasp", "ghost_tide"], 1)
	_check("not under a menu", cards.visible, false)
	hud.menu_open = false
	await show_offer.call(2, ["spear", "ghost_grasp", "ghost_tide"], 1)
	cards._guard = LevelCards.GUARD
	_check("a press meant for the last cards takes nothing", cards.take(0), false)
	_check("the last line wants none of them", [cards._none_key.text, _words(cards._none)[1], cards.refuse()], ["4", "ОТКАЗАТЬСЯ ОТ УЛУЧШЕНИЯ", false])
	_check("the keys are his to bind", (LevelCards.ACTIONS + [LevelCards.DECLINE]).all(func(a: String) -> bool: return a in InputSetup.rebindable()), true)
	await _check_shard(hud, me)
	hud.queue_free()
	_world.local_player = null
	get_window().size = window


## What he holds a shard of a dead star for: three variations of his abilities, in the place of the cards.
func _check_shard(hud: Hud, me: Player) -> void:
	var cards: LevelCards = hud._level_cards
	var frames := func(offer: Array) -> void:
		_world.experience.offer = offer
		for i in 3:
			hud._process(0.016)
			await get_tree().process_frame
	_world.give_item(me, "dead_star_shard", 1)
	var offered := me.star_offer.duplicate()
	await frames.call(["spear", "ghost_grasp", "ghost_tide"])
	_check("a level comes before a shard", [cards.visible, cards._rows.size(), cards._open], [true, 3, [] as Array[String]])
	await frames.call([])
	_check("then the three variations the shard offers", [cards.visible, cards._rows.size(), Array(cards._open)],
		[true, 3, Array(offered)])
	_check("... under its name, not in the look of a level", [_words(cards._star_head), cards._head.visible, cards.size.x > LevelCards.WIDTH],
		[["ОСКОЛОК МЁРТВОЙ ЗВЕЗДЫ", "Выберите одно улучшение: остальные пропадут"], false, true])
	_check("... each with its key", cards._keys.map(func(l: Label) -> String: return l.text), ["1", "2", "3"])
	var first: ItemDef = Content.items[offered[0]]
	var has: ItemDef = Content.items[Content.root_of(first.id)]
	_check("... its name, whose place it takes, all it does and what it is worth", _words(cards._rows[0]).slice(1),
		[Describe.label(first.name_key, first.id).to_upper(), "вместо «%s»" % Describe.label(has.name_key, has.id),
		Describe.plain(Describe.item_text(first, 1)),
		"Сила %s → %s" % [Describe.power(Power.of_def(has)), Describe.power(Power.of_def(first))]])
	# Four points on the damage of the spear, none on anything else.
	me.items["spear"] = 5
	me.raised["spear"] = {"damage": 4}
	me.star_offer.assign(["spear_rain", "jump_double"])
	await frames.call([])
	var words := _words(cards._rows[0])
	var had := Power.of_item(Content.items["spear"], 5, "navij")
	_check("the levels he has count in both powers", [had > Power.of_def(Content.items["spear"]), words[4]],
		[true, "Сила %s → %s" % [Describe.power(had), Describe.power(Power.of_item(Content.items["spear_rain"], 5, "navij"))]])
	var rain: ItemDef = Content.items["spear_rain"]
	var by := StatLevels.of_item(rain, 5, {"spear_rain": StatLevels.carried({"damage": 4}, rain)})
	_check("... and in its numbers, each at its own level", [words[3], words[3] != Describe.plain(Describe.item_text(rain, 5))],
		[Describe.plain(Describe.item_text(rain, 5, by)), true])
	me.items["power_cell"] = 3
	await frames.call([])
	_check("... and so do the items he has", _words(cards._rows[0])[4], "Сила %s → %s" % [Describe.power(had + 3.0),
		Describe.power(Power.of_item(rain, 5, "navij") + 3.0)])
	me.items.erase("power_cell")
	await frames.call([])
	words = _words(cards._rows[0])
	var told: String = words[4]
	_world.variations.vary(me, "spear", "spear_rain")
	_check("... which is what he gets", [told.ends_with("→ " + Describe.power(Power.of_item(rain, int(me.items["spear_rain"]), "navij"))),
		StatLevels.of_item(rain, int(me.items["spear_rain"]), me.raised)], [true, by])
	# The longest there are, of three abilities.
	var longest := _longest(me)
	for canvas: Vector2i in [Vector2i(1152, 648), Vector2i(1355, 762), Vector2i(960, 540)]:
		get_window().size = canvas
		get_window().content_scale_size = canvas
		me.star_offer.assign(longest)
		await frames.call([])
		var mine := cards.get_global_rect().grow(LevelCards.PLATE)
		var timer: Rect2 = (hud.part("timer").control as Control).get_global_rect()
		_check("%s: the cards are over the abilities, under the clock, inside the screen: %s" % [canvas, mine],
			[mine.end.y <= hud._abilities.get_global_rect().position.y, mine.position.y >= timer.end.y, mine.end.x <= hud._root.size.x], [true, true, true])
		_check("... clear of the crosshair", mine.position.x > hud._root.size.x * 0.5 + 20.0, true)
		_check("... the map steps aside if they need its place", hud._minimap.modulate.a,
			0.0 if mine.intersects(hud._minimap.get_global_rect()) else 1.0)
		# The plate of the shard just picked up stands beside its cards, not on them.
		hud.pickup(Content.items["dead_star_shard"])
		await frames.call([])
		_check("... the plate of the pickup leaves them free", [hud._pickup.visible, Rect2(hud._pickup.position, hud._pickup.size).intersects(mine)], [true, false])
	get_window().size = Vector2i(1152, 648)
	get_window().content_scale_size = Vector2i(1152, 648)
	cards._guard = LevelCards.STAR_GUARD
	_check("a press meant for something else takes nothing", cards.give(0), false)
	_check("the last line wants none of them", [cards._none_key.text, _words(cards._none)[1]], ["4", "ОТКАЗАТЬСЯ, ОСКОЛОК ПРОПАДЁТ"])
	var became := _world.variations.change(me, longest[1])
	await frames.call([])
	_check("used up, the cards go", [became, cards.visible, cards._open], [longest[1], false, [] as Array[String]])
	await frames.call(["spear", "ghost_grasp", "ghost_tide"])
	_check("a level looks as ever after them", [cards._head.visible, cards._star_head, cards.size.x], [true, null, LevelCards.WIDTH])
	var next := Content.variations(Content.root_of(became)).filter(func(id: String) -> bool: return id != became)[0] as String
	_world.give_item(me, "dead_star_shard", 1)
	me.star_offer.assign([next])
	await frames.call([])
	_check("the next one names what he has now", _words(cards._rows[0])[2],
		"вместо «%s»" % Describe.label((Content.items[became] as ItemDef).name_key, became))
	_check("the shard has a picture", HudStyle.icon("core", "dead_star_shard") != null, true)
	var icon := HudStyle.icon("core", became)
	_check("... with a picture of its own", [icon != null, icon != HudStyle.icon("core", Content.root_of(became))], [true, true])


## The variations with the most to say, of three different abilities of his.
func _longest(p: Player) -> Array:
	var all: Array = []
	for has: String in Variations.open_to(p):
		all.append_array(Content.variations(Content.root_of(has)))
	all.sort_custom(func(a: String, b: String) -> bool:
		return Describe.item_text(Content.items[a], 1).length() > Describe.item_text(Content.items[b], 1).length())
	var out: Array = []
	for id: String in all:
		if out.size() < 3 and out.all(func(other: String) -> bool: return Content.root_of(other) != Content.root_of(id)):
			out.append(id)
	return out


# --- Helpers ---------------------------------------------------------------------------

func _player(character: String, peer: int = 0) -> Player:
	_peers += 1
	if peer == 0:
		peer = _peers
	var p := _world._create_player(peer, "T%d" % peer, peer == 1, Vector3(0.0, 300.0, 0.0))
	_world.set_character(p, character)
	return p


func _gain(p: Player, amount: float) -> void:
	_world.experience.gain(p, amount)


func _kill(by: Player, elite: String = "") -> void:
	var id: int = _world.enemies.spawn("spider", Vector3(0.0, 300.0, 0.0), {}, 0.0, elite)
	_world.on_killed({"kind": "player", "id": by.peer_id}, {"kind": "enemy", "id": id}, {})


func _distinct(list: Array) -> int:
	var out := {}
	for v: Variant in list:
		out[v] = true
	return out.size()


## The texts of a card from left to right, top to bottom.
func _words(node: Node) -> Array:
	var out: Array = [node.text] if node is Label else []
	for c in node.get_children():
		out.append_array(_words(c))
	return out


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok and got is Array and want is Array and got.size() == want.size():
		ok = range(want.size()).all(func(i: int) -> bool:
			return got[i] == want[i] or (got[i] is float and want[i] is float and absf(got[i] - want[i]) < 0.001))
	elif not ok and got is float and want is float:
		ok = absf(got - want) < 0.001
	print("%s %s%s" % ["  ok  " if ok else "FAILED", what, "" if ok else " (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
