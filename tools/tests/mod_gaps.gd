extends Node
## What a mod can do with definitions and hooks alone: a damage type of its own, a planet's bosses, boss phases that
## are not skipped, objectives, a currency and prices in it, a page of its own, a part of the HUD, stats in
## definitions, passing items, the end screen; and the two example mods that do it (tools/tests/mods/example_relay and
## example_echoes). The server's side on a world of its own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_gaps.gd

const DRAWN_START := true
const TestBoss := preload("res://tools/tests/lib/test_boss.gd")

var _world: World
var _frames := 0
var _failed := 0
var _api: ModApi
## The example mods: their handlers die with them.
var _mods: Array[ModBase] = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	InputSetup.apply()
	TestBoss.install()
	_api = _mod("test_gaps")
	_register()
	_example("example_relay")
	_example("example_echoes")
	GameModeDef.now().planet = "example_relay"
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


## A mod of the test's own.
func _mod(id: String) -> ModApi:
	var info := ModInfo.new()
	info.id = id
	info.dir = "res://tools/tests/mods".path_join(id)
	return ModApi.new(info)


func _example(id: String) -> void:
	var info := ModInfo.from_file("res://tools/tests/mods/%s/mod.json" % id)
	info.dir = "res://tools/tests/mods/" + id
	var api := ModApi.new(info)
	Mods._load_translations(info)
	var mod: ModBase = load(info.dir.path_join(info.entry)).new()
	mod.info = info
	mod.api = api
	mod._mod_init()
	_mods.append(mod)


func _register() -> void:
	var texts := Translation.new()
	texts.locale = "ru"
	for key: String in ["ABILITY_TEST_TICK_NAME", "DAMAGE_TYPE_FROST", "CURRENCY_SHARD"]:
		texts.add_message(key, key.to_lower())
	TranslationServer.add_translation(texts)
	_api.stat({"id": "frost_resist", "default": 0.0, "max": 100.0})
	_api.damage_type({"id": "frost", "color": Color(0.5, 0.8, 1.0), "resist_stat": "frost_resist"})
	_api.currency({"id": "shard", "start": 5.0, "keep": false})
	_api.enemy({"id": "frost_golem", "health": 100.0, "stats": {"frost_resist": 50.0}, "weight": 0.0})
	_api.ability({"id": "test_tick", "tick": func(motor: Dictionary, _frame: Array, held: bool, delta: float, _p: Player) -> void:
		motor["test_held"] = float(motor.get("test_held", 0.0)) + (delta if held else 0.0)})
	_api.screen({"id": "test_page", "title_key": "SETTINGS_TITLE",
		"build": func(box: VBoxContainer, data: Dictionary, _screen: ModScreen) -> void:
			var b := Button.new()
			b.name = "Pick"
			b.text = str(data.get("what", ""))
			box.add_child(b)})


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check("the mods have no problems", Mods.check().filter(func(line: String) -> bool:
		return line.begins_with("test_gaps") or line.begins_with("example_")), [])
	_check_damage_type()
	_check_boss()
	_check_currency()
	_check_objectives()
	_check_items()
	await _check_screen()
	await _check_relay()
	_check_echoes()
	print("[test] mod_gaps: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _enemy(id: String) -> Dictionary:
	var at := Vector3(20, 0, 20)
	at.y = _world.level.height_at(at.x, at.z)
	return {"kind": "enemy", "id": _world.enemies.spawn(id, at, {}, 1.0)}


func _player(peer: int) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, Vector3.ZERO)
		_world.set_character(p, "navij")
	return p


func _check_damage_type() -> void:
	var golem := _enemy("frost_golem")
	_check("a definition's own stats", _world.ref_stats(golem).frost_resist, 50.0)
	var dealt := Combat.deal(_world, {"kind": "none", "id": 0}, golem, 20.0, "frost", 0.0)
	_check("a mod's damage type is resisted by its own stat", dealt.amount, 10.0)
	var stage := Node3D.new()
	add_child(stage)
	var number: Label3D = Fx.draw_builtin("damage_number", stage, {"amount": 10.0, "type": "frost"})
	_check("... and its numbers have its colour", Color(number.modulate, 1.0), Color(0.5, 0.8, 1.0))


func _check_boss() -> void:
	var fight := _world.boss_fight
	_check("a planet may have no boss point", [PlanetDef.current.id, BossFight.bosses(PlanetDef.current.id), BossFight.has_point()],
		["example_relay", [] as Array[String], false])
	var relay := PlanetDef.current
	PlanetDef.current = null
	_world.stages.info["planet"] = ""
	_check("... elsewhere every boss comes", "test_boss" in BossFight.bosses(), true)
	var def: EnemyDef = Content.enemies.test_boss
	var phases: Array = def.boss.phases.duplicate(true)
	def.boss.phases[1].merge({"gate": true, "immune": 2.0, "attacks": []}, true)
	var started: Array = []
	var on_started := func(ctx: Dictionary) -> void: started.append(ctx.phase)
	Hooks.on("boss.phase_started", on_started)
	fight.activate({"kind": "none", "id": 0})
	fight.step(60.0)
	var boss := {"kind": "enemy", "id": fight.slot}
	var max_hp: float = _world.enemies.max_hp[fight.slot]
	Combat.deal(_world, {"kind": "none", "id": 0}, boss, max_hp * 10.0, "pure", 0.0)
	var edge: float = max_hp * float(def.boss.phases[1].below)
	_check("one great blow stops at a gated phase", [_world.enemies.alive[fight.slot] == 1,
		absf(_world.enemies.hp[fight.slot] - edge) < max_hp * 0.001], [true, true])
	fight.step(0.1)
	_check("... which begins, with its own attacks and a moment nothing hurts", [fight.phase,
		_world.enemy_attacks.attacks_of(fight.slot), fight.shielded(boss),
		Combat.deal(_world, {"kind": "none", "id": 0}, boss, 10.0, "pure", 0.0)], [2, [] as Array[String], true, {}])
	fight.step(2.5)
	_check("... that passes and is told", [fight.shielded(boss), started], [false, [2]])
	Hooks.off("boss.phase_started", on_started)
	def.boss.phases = phases
	fight.reset()
	_world.enemies.clear()
	PlanetDef.current = relay
	_world.stages.info["planet"] = relay.id


func _check_currency() -> void:
	var a := _player(1)
	var b := _player(2)
	var money := _world.currencies
	_check("a currency starts with what it says", money.of(a, "shard"), 5.0)
	var halve := func(ctx: Dictionary) -> void: ctx.amount *= 0.5
	Hooks.on("currency.gain", halve)
	_check("... is paid through a hook", [money.add(a, "shard", 8.0), money.of(a, "shard")], [4.0, 9.0])
	Hooks.off("currency.gain", halve)
	_check("... and spent only if there is enough", [money.spend(a, "shard", 20.0), money.spend(a, "shard", 4.0),
		money.of(a, "shard"), money.of(b, "shard")], [false, true, 5.0, 5.0])
	money.add(a, "shard", 5.0)
	money.clear(false)
	_check("one not kept is left at the planet", money.of(a, "shard"), 5.0)

	_api.map_object({"id": "shard_box", "cost": 8.0, "currency": "shard", "count": 0, "rarities": {"green": 1.0}})
	var box: Dictionary = _world.objects.list[_world.objects.add("shard_box", Vector3(0, 0, 8))]
	a.position = box.pos
	b.position = box.pos
	a.gold = 0.0
	_world.objects.use(a, box)
	_check("an object may cost a currency", [box.used, money.of(a, "shard")], [false, 5.0])
	var split := func(ctx: Dictionary) -> void:
		ctx.payers = [{"peer": 1, "amount": ctx.price / 2}, {"peer": 2, "amount": ctx.price - ctx.price / 2}]
	Hooks.on("object.pay", split)
	_world.objects.use(a, box)
	_check("... and be paid by several", [box.used, money.of(a, "shard"), money.of(b, "shard")], [true, 1.0, 1.0])
	Hooks.off("object.pay", split)
	var free := func(ctx: Dictionary) -> void: ctx.price = 0
	Hooks.on("object.price", free)
	_check("a hook says what it costs", _world.objects.price_of(a, box).price, 0)
	Hooks.off("object.price", free)
	var count := _world.objects.list.size()
	_world.objects.remove(box.id)
	_check("an object can be taken away again", [_world.objects.list.size(), _world.objects.list.has(box.id)],
		[count - 1, false])


func _check_objectives() -> void:
	var goals := _world.objectives
	goals.clear()
	var done: Array = []
	var on_done := func(ctx: Dictionary) -> void: done.append(ctx.id)
	Hooks.on("objective.done", on_done)
	goals.set_objective("b", {"text": "EXAMPLE_RELAY_POINT", "values": [2], "order": 1, "progress": 0.333333})
	goals.set_objective("a", {"text": "EXAMPLE_RELAY_SHIP", "order": 2})
	_check("objectives keep their order and words", [goals.sorted(), goals.text_of("b"), goals.list.b.progress],
		[["b", "a"] as Array[String], "Маяк 2", 0.33])
	goals.set_objective("b", {"done": true})
	goals.set_objective("b", {"done": true})
	_check("... are done once", [done, goals.list.b.text], [["b"], "EXAMPLE_RELAY_POINT"])
	goals.remove("a")
	_check("... and removed", goals.list.keys(), ["b"])
	goals.clear()
	Hooks.off("objective.done", on_done)


func _check_items() -> void:
	var a := _player(1)
	var b := _player(2)
	var found: Array = []
	var on_found := func(ctx: Dictionary) -> void: found.append(ctx.item)
	var item: String = Content.items.keys().filter(func(id: String) -> bool:
		return Content.items[id].chest_allowed and not Content.items[id].hidden)[0]
	_world.give_item(a, item, 2)
	Hooks.on("item.picked", on_found)
	var had := int(a.items[item])
	_check("an item passed on is no find", [_world.pass_item(a, b, item), a.items.get(item, 0), b.items.get(item, 0), found],
		[true, had - 1, 1, []])
	_check("... and only what one has", _world.pass_item(a, b, item, 99), false)
	Hooks.off("item.picked", on_found)

	var p := _player(1)
	var frame: Array = [1, 0, 0, 0.0, 0.0, 0, [Abilities.index_of("test_tick")]]
	p.ability_state["test_tick"] = [1, 0.0, 1]
	Abilities.activate(p, frame)
	Abilities.activate(p, [2, 0, 0, 0.0, 0.0, 0, []])
	_check("an ability hears its key held, every frame", [p.motor.get("test_held", 0.0) > 0.0,
		Abilities.held(frame, "test_tick")], [true, true])
	p.ability_state.erase("test_tick")

	var title := func(ctx: Dictionary) -> void:
		ctx.title = "SETTINGS_TITLE"
		ctx.facts.append("волна 3")
	Hooks.on("run.summary", title)
	_world.currencies.add(a, "shard", 3.0)
	var summary: Dictionary = _world.stats.summary(false)
	_check("the end screen takes a mod's title, facts and currencies", [summary.title, summary.facts, summary.mode],
		["SETTINGS_TITLE", ["волна 3"], "story"])
	Hooks.off("run.summary", title)


func _check_screen() -> void:
	var page := ModScreen.open("test_page", {"what": "раз"})
	await get_tree().process_frame
	_check("a mod's page opens with its controls", [page != null, page.find_child("Pick", true, false).text], [true, "раз"])
	_check("... a gamepad reaches them by focus", PadNav.focusables(page).map(func(c: Control) -> String: return str(c.name)),
		["Pick", "Close"])
	page.refresh({"what": "два"})
	_check("... is built again with new data", page.find_child("Pick", true, false).text, "два")
	page.pad_back()
	await get_tree().process_frame
	_check("... and B closes it", ModScreen.find("test_page"), null)


func _check_relay() -> void:
	var beacons: Array = _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == "example_beacon")
	_check("the relay planet has its beacons", beacons.size(), 3)
	var p := _player(1)
	p.alive = true
	_world._run_begun = true
	Hooks.emit("run.started", {"world": _world, "seed": 1})
	_check("... each an objective", _world.objectives.list.size(), 3)
	_world.enemies.clear()
	for beacon: Dictionary in beacons:
		p.position = beacon.pos
		for i in 100:
			_world._run_delayed(0.25)
	_check("holding all three calls the ship", [_world.objectives.list.has("relay_ship"),
		_world.evacuation.stage != "none"], [true, true])


func _check_echoes() -> void:
	var a := _player(1)
	var chest: Dictionary = {}
	for o: Dictionary in _world.objects.list.values():
		if MapObjects.def_of(o).group == "chest":
			chest = o
			break
	a.gold = 0.0
	_check("a chest costs gold", _world.objects.price_of(a, chest).currency, "")
	_world.currencies.add(a, "example_echo", 100.0)
	_check("... or echoes, to one short of gold", _world.objects.price_of(a, chest).currency, "example_echo")
	var well: MapObjectDef = Content.map_objects.example_echo_well
	_check("the well sells for echoes", [well.currency, well.cost > 0.0], ["example_echo", true])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
