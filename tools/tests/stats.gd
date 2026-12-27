extends Node
## Stat and damage checks on a real server-side World with the base game loaded: stacking and caps,
## armor, magic resist, pure damage, crits, evasion, barriers, both kinds of lifesteal, attack speed,
## item numbers and descriptions. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/stats.gd

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Content.register_item(ItemDef.new({"id": "test_haste", "stats": {"attack_speed_pct": 100.0}}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no enemy AI, no snapshots.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_stat_block()
	_check_defences()
	_check_crits_and_evasion()
	_check_barriers()
	_check_lifesteal()
	_check_attack_speed()
	_check_descriptions()
	print("[test] stats: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_stat_block() -> void:
	var s := StatBlock.compute({}, {"armor_plate": 3, "targeting_module": 2})
	_check("defaults", s.max_health, 100.0)
	_check("armor stacks linearly", s.armor, 12.0)
	_check("crit chance stacks linearly", s.crit_chance, 20.0)
	_check("evasion is capped", StatBlock.compute({"evasion": 200.0}, {}).evasion, 75.0)
	_check("magic resist is capped", StatBlock.compute({"magic_resist": 120.0}, {}).magic_resist, 90.0)
	_check("blood circuit gives both lifesteals", StatBlock.compute({}, {"blood_circuit": 2}).spell_lifesteal, 24.0)


func _check_defences() -> void:
	var p := _player(1, {})
	p.stats.armor = 30.0
	var me := _ref(p)
	_hit(me, 100.0, "physical")
	_check("30 armor blocks 64%", 100.0 - p.hp, 100.0 * (1.0 - 1.8 / 2.8), 0.01)
	_heal(p)
	p.stats.magic_resist = 25.0
	_hit(me, 40.0, "magical")
	_check("25% magic resist", 100.0 - p.hp, 30.0, 0.01)
	_heal(p)
	_hit(me, 40.0, "pure")
	_check("pure ignores armor and magic resist", 100.0 - p.hp, 40.0, 0.01)


func _check_crits_and_evasion() -> void:
	var a := _player(2, {})
	a.stats.crit_chance = 250.0
	var e := _enemy({})
	var ctx := Combat.deal(_world, _ref(a), e, 10.0, "physical")
	_check("crit chance above 200% crits at least twice", ctx.crits >= 2, true)
	_check("each crit adds crit_mult - 1", ctx.amount, 10.0 * (1.0 + ctx.crits), 0.001)
	ctx = Combat.deal(_world, _ref(a), e, 10.0, "physical", 0.0)
	_check("item damage (proc 0) never crits", ctx.crits, 0)

	_world.invulnerable = true
	var t := _player(3, {})
	t.stats.evasion = 75.0
	var evaded := {"physical": 0, "magical": 0, "pure": 0}
	for dtype: String in evaded:
		for i in 400:
			if Combat.deal(_world, e, _ref(t), 1.0, dtype).evaded:
				evaded[dtype] += 1
	_check("75% evasion dodges about 3 of 4 attacks", evaded.physical / 400.0, 0.75, 0.07)
	_check("magical damage is never evaded", evaded.magical, 0)
	_check("pure damage is never evaded", evaded.pure, 0)
	_world.invulnerable = false


func _check_barriers() -> void:
	var p := _player(4, {})
	var me := _ref(p)
	Barriers.add(_world, me, 50.0)
	var ctx := _hit(me, 30.0, "physical")
	_check("an 'any' barrier takes the whole hit", p.hp, 100.0)
	_check("absorbed is reported", ctx.absorbed, 30.0, 0.001)
	_check("the barrier is used up by that much", Barriers.amount(_world, me), 20.0, 0.001)

	p.clear_barriers()
	Barriers.add(_world, me, 20.0, "physical")
	Barriers.add(_world, me, 20.0, "any")
	_hit(me, 30.0, "magical")
	_check("magical damage skips a physical barrier", Barriers.amount(_world, me, "physical"), 20.0, 0.001)
	_check("then goes through 'any' and into health", p.hp, 90.0, 0.001)
	_heal(p)
	Barriers.add(_world, me, 10.0, "any")
	_hit(me, 15.0, "physical")
	_check("physical damage hits its own barrier first", Barriers.amount(_world, me, "physical"), 5.0, 0.001)
	_check("... and leaves 'any' alone", Barriers.amount(_world, me, "any"), 10.0, 0.001)
	_hit(me, 12.0, "pure")
	_check("pure damage only meets 'any'", Barriers.amount(_world, me, "physical"), 5.0, 0.001)
	_check("... and the rest goes to health", p.hp, 98.0, 0.001)

	p.clear_barriers()
	Barriers.add(_world, me, 10.0, "any", 1.0)
	p.server_tick(0.6)
	_check("a barrier lasts its time", Barriers.amount(_world, me), 10.0, 0.001)
	p.server_tick(0.6)
	_check("then it is gone", Barriers.amount(_world, me), 0.0)

	var e := _enemy({})
	Barriers.add(_world, e, 25.0, "magical")
	Combat.deal(_world, {"kind": "none", "id": 0}, e, 40.0, "magical", 0.0)
	_check("enemies have barriers too", _world.enemies.hp[e.id], 985.0, 0.001)

	var cancel := func(c: Dictionary) -> void: c.cancel = c.type == "magical"
	Hooks.on("barrier.add", cancel)
	_check("barrier.add can cancel", Barriers.add(_world, me, 10.0, "magical"), false)
	Hooks.off("barrier.add", cancel)


func _check_lifesteal() -> void:
	var a := _player(5, {})
	a.hp = 50.0
	a.stats.lifesteal = 50.0
	var e := _enemy({})
	Dials.set_rule("lifesteal_cap", 0.0)
	Combat.deal(_world, _ref(a), e, 20.0, "physical")
	_check("lifesteal heals from attacks", a.hp, 60.0, 0.001)
	Combat.deal(_world, _ref(a), e, 20.0, "magical", 0.0)
	_check("... but not from other damage", a.hp, 60.0, 0.001)
	a.stats.spell_lifesteal = 25.0
	Combat.deal(_world, _ref(a), e, 20.0, "magical", 0.0)
	_check("spell lifesteal heals from other damage", a.hp, 65.0, 0.001)
	Dials.reset_rule("lifesteal_cap")
	a.hp = 50.0
	Combat.deal(_world, _ref(a), e, 20.0, "physical")
	_check("lifesteal has an end a second", a.hp, 53.0, 0.001)
	Combat.deal(_world, _ref(a), e, 20.0, "magical", 0.0)
	_check("... for both kinds together", a.hp, 53.0, 0.001)
	_world.run_time += 1.0
	Combat.deal(_world, _ref(a), e, 20.0, "physical")
	_check("... which fills up again", a.hp, 56.0, 0.001)
	_world.run_time -= 1.0


func _check_attack_speed() -> void:
	var e := _enemy({"test_haste": 1})
	_check("attack speed stat speeds enemies up", _world.enemies.fx_attack[e.id], 2.0, 0.001)
	Effects.apply(_world, {"kind": "none", "id": 0}, e, "slow")
	_check("... and adds up with slowing effects", _world.enemies.fx_attack[e.id], 1.85, 0.001)


func _check_descriptions() -> void:
	var ember: ItemDef = Content.items["ember_heart"]
	_check("item numbers grow per copy", ember.value("power", 3), 150.0)
	var text := Describe.item(ember, 3)
	_check("description shows the numbers for the copies held", "150% (+25% за копию)" in text, true)
	var plate := Describe.item(Content.items["armor_plate"], 3)
	_check("stat bonuses describe themselves", plate.begins_with("Броня +12 (+4 за копию)"), true)
	_check("no untranslated keys", "ITEM_" in plate or "STAT_" in plate, false)


# --- Helpers -------------------------------------------------------------------

func _player(peer: int, items: Dictionary) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(peer * 3.0, 0.0, 0.0))
	p.items = items
	p.recompute_stats()
	_heal(p)
	return p


## A spider with a lot of health, so hits never kill it.
func _enemy(items: Dictionary) -> Dictionary:
	var i := _world.enemies.spawn("spider", Vector3(0.0, 0.0, 20.0), items, 25.0)
	return {"kind": "enemy", "id": i}


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _heal(p: Player) -> void:
	p.hp = p.stats.max_health


func _hit(target: Dictionary, amount: float, dtype: String) -> Dictionary:
	return Combat.deal(_world, {"kind": "none", "id": 0}, target, amount, dtype, 0.0)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
