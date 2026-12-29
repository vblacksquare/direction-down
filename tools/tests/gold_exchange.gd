extends Node
## Leftover gold becomes experience as the party leaves a planet: the rate and the most levels, the planet its levels
## count among, the dead, one who is gone for the moment, once only, with a flight and without, the hook, a saved run and
## the line on the HUD. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/gold_exchange.gd

const PRICES := {"gold_to_xp": 1.0, "gold_xp_levels": 3.0, "kill_gold_exponent": 1.0, "xp_first": 80.0, "xp_growth": 0.35,
	"xp_slowdown": 5.0, "xp_slowdown_level": 20.0, "xp_bend_at": 0.0}

var _world: World
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://gold_exchange_test_%d.cfg" % OS.get_process_id())
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.rules", func(ctx: Dictionary) -> void:
		ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	# Prices and a rate of its own, whatever the balance is.
	for id: String in PRICES:
		Dials.set_rule(id, PRICES[id])
	for check: Callable in [_check_rate, _check_most, _check_planet, _check_absent, _check_hook, _check_departure]:
		await check.call()
		_world.events.clear()
		_world.saved_players.clear()
		for p: Player in _world.players.values():
			p.free()
		_world.players.clear()
		_world.difficulty = 1.0
	await _check_view()
	DirAccess.remove_absolute("user://gold_exchange_test_%d.cfg" % OS.get_process_id())
	print("[test] gold_exchange: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_rate() -> void:
	var p := _player()
	p.gold = 50.0
	GoldExchange.depart(_world, 1)
	_check("at the start one gold is one experience", [p.gold, p.xp], [0.0, 50.0])
	_world.difficulty = 4.0
	p.gold = 100.0
	GoldExchange.depart(_world, 1)
	_check("less of it as kills pay more", [p.gold, p.xp], [0.0, 75.0])
	_world.difficulty = 1.0
	GoldExchange.depart(_world, 1)
	_check("an empty purse gives nothing", p.xp, 75.0)
	Dials.set_rule("gold_to_xp", 0.0)
	p.gold = 30.0
	GoldExchange.depart(_world, 1)
	_check("a rate of nothing leaves the gold", [p.gold, p.xp], [30.0, 75.0])
	Dials.set_rule("gold_to_xp", 0.1)
	GoldExchange.depart(_world, 1)
	_check("the rate is a rule", [p.gold, p.xp], [0.0, 78.0])
	Dials.set_rule("gold_to_xp", PRICES.gold_to_xp)


func _check_most() -> void:
	var p := _player()
	p.gold = 1.0e7
	GoldExchange.depart(_world, 1)
	_check("never more than three levels, and the rest is gone", [p.hero_level, p.gold, p.xp < 1.0, p.choices], [4, 0.0, true, 3])
	Dials.set_rule("gold_xp_levels", 1.0)
	p.gold = 1.0e7
	GoldExchange.depart(_world, 1)
	_check("how many is a rule", p.hero_level, 5)
	Dials.set_rule("gold_xp_levels", PRICES.gold_xp_levels)


func _check_planet() -> void:
	var p := _player()
	# At the limit on the planet they leave.
	p.planet_stage = int(_world.stages.info.get("stage", 0))
	p.planet_levels = 5
	p.hero_level = 6
	p.gold = Experience.needed(6) + 1.0
	GoldExchange.depart(_world, p.planet_stage + 1)
	_check("the level counts in full", p.hero_level, 7)
	_check("... among those of the planet flown to", [p.planet_stage, p.planet_levels], [1, 1])
	_world.experience.gain(p, 1.0, "kill")
	_check("a kill before arriving does not start the count again", [p.planet_stage, p.planet_levels, p.xp], [1, 1, 2.0])


func _check_absent() -> void:
	var p := _player()
	p.gold = 150.0
	var state := p.save_state()
	_world.players.erase(p.peer_id)
	_world.saved_players["gone"] = state
	GoldExchange.depart(_world, 1)
	_check("one gone for the moment is paid where they wait", [state.gold, state.hero_level, snappedf(state.xp, 0.01),
		state.choices, state.planet_stage, state.planet_levels], [0.0, 2, 70.0, 1, 1, 1])
	GoldExchange.depart(_world, 1)
	_check("... once", [state.hero_level, snappedf(state.xp, 0.01)], [2, 70.0])
	var entry := RunKeeper.player_entry(state)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(entry)))
	_check("a save made then holds the experience, not the gold", [r.ok, read.gold, read.hero_level, snappedf(read.xp, 0.01)],
		[true, 0.0, 2, 70.0])
	var back := _player()
	back.restore_state(state)
	_check("... and who comes back has both", [back.gold, back.hero_level, back.choices], [0.0, 2, 1])
	p.free()


func _check_hook() -> void:
	var p := _player()
	var seen: Array = []
	var half := func(ctx: Dictionary) -> void:
		seen.append([ctx.gold, ctx.xp])
		ctx.gold = 40.0
		ctx.xp = 7.0
	Hooks.on("gold.exchange", half)
	p.gold = 100.0
	GoldExchange.depart(_world, 1)
	Hooks.off("gold.exchange", half)
	_check("a mod changes what is taken and what it makes", [seen, p.gold, p.xp], [[[100.0, 100.0]], 60.0, 7.0])
	var none := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("gold.exchange", none)
	GoldExchange.depart(_world, 1)
	Hooks.off("gold.exchange", none)
	_check("... or cancels", [p.gold, p.xp], [60.0, 7.0])


## Through Journey.go_on: aboard the ship, with the fallen, and with no flight at all.
func _check_departure() -> void:
	var p := _player()
	var dead := _player()
	dead.alive = false
	p.gold = 30.0
	dead.gold = 20.0
	_world.journey.go_on()
	_check("aboard, the purses are empty and the fallen are paid too", [_world.flight.stage, p.gold, p.xp, dead.gold, dead.xp],
		["flying", 0.0, 30.0, 0.0, 20.0])
	_world.journey.go_on()
	_check("asked again, nothing more", [p.xp, dead.xp], [30.0, 20.0])
	_world.flight.reset()
	Dials.set_rule("flight_allowed", 0.0)
	p.gold = 10.0
	_world.journey.go_on()
	_check("with no flight too", [_world.flight.stage, p.gold, p.xp], ["none", 0.0, 40.0])
	Dials.reset_rule("flight_allowed")
	_world.stages.forget_request()


func _check_view() -> void:
	var view := GoldExchangeView.new()
	add_child(view)
	view.show_exchange(340, 85)
	view.update(true, 1.0)
	_check("nothing over a loading screen", view.visible, false)
	view.update(false, GoldExchangeView.COUNTS * 0.5)
	_check("the number counts up", [view.visible, view.text], [true, "ЗОЛОТО 340 → ОПЫТ 43"])
	view.update(false, GoldExchangeView.COUNTS)
	_check("to the whole of it", view.text, "ЗОЛОТО 340 → ОПЫТ 85")
	view.update(false, GoldExchangeView.STAYS)
	_check("and is gone", view.visible, false)
	view.queue_free()


func _player() -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	return p


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
