extends "res://tools/tests/new_packs.gd"
## The rest of the cards that fill the packs up to fifteen, on the same world as new_packs: what each does and what it
## does not, the vows among them. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pack_cards.gd

var _p: Player


func _checks() -> void:
	_p = _player(1, {})
	_check_more_arsenal()
	_check_more_requiem()
	_check_more_bastion()
	_check_more_relics()
	_check_vows()


func _check_more_arsenal() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	var near := _enemy(Vector3(2.0, 0.0, 5.0))
	_give(_p, {"hot_shell": 2})
	var before := _hp(near)
	_hit(_p, foe, 1.0, 1.0)
	_check("hot_shell: a hit bursts", before - _hp(near), 40.0 * _through(near), 0.5)
	before = _hp(near)
	_hit(_p, foe, 1.0, 1.0)
	_check("... not again at once", _hp(near), before)

	_give(_p, {"dead_drop": 1})
	var close := _enemy(Vector3(1.0, 0.0, 0.0))
	before = _hp(close)
	_struck(_p, foe, 5.0)
	_check("dead_drop waits for its fuse", _hp(close), before)
	_wait(0.8)
	_check("... and goes off", before - _hp(close), 25.0 * _through(close), 0.5)

	_give(_p, {"bounty_fuse": 1})
	_world.events.clear()
	_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_wait(1.0)
	_check("bounty_fuse: nothing for a common enemy", _sent("seeker_rocket"), 0)
	var elite := _enemy(Vector3(0.0, 0.0, 8.0), 1.0)
	_world.enemies.elite[elite.id] = 1
	_kill(_p, elite)
	_wait(1.5)
	_check("... eight rockets for an elite", _sent("seeker_rocket"), 8)

	_give(_p, {"cluster_charge": 1})
	before = _hp(foe)
	var dealt := _hit(_p, foe, 50.0, 1.0)
	_wait(1.0)
	_check("cluster_charge: nothing without a crit", before - _hp(foe), dealt, 0.5)
	_give(_p, {"cluster_charge": 1, "targeting_module": 30})
	before = _hp(foe)
	dealt = _hit(_p, foe, 50.0, 1.0)
	_wait(1.0)
	_check("... 66% of a crit more about it", (before - _hp(foe)) / dealt, 1.66, 0.07)

	_give(_p, {"sky_battery": 1})
	_world.events.clear()
	_hit(_p, foe, 1.0, 1.0)
	_check("sky_battery: nothing on the ground", _sent("seeker_rocket"), 0)
	_p.motor["grounded"] = false
	_wait(0.4)
	_hit(_p, foe, 1.0, 1.0)
	_hit(_p, foe, 1.0, 1.0)
	_check("... a rocket in the air, one a second", _sent("seeker_rocket"), 1)
	_p.motor["grounded"] = true
	_wait(2.0)

	_clear()
	var weak := _enemy(Vector3(-15.0, 0.0, 0.0), 50.0)
	var tough := _enemy(Vector3(15.0, 0.0, 0.0), 1000.0)
	_give(_p, {"doomsday_clock": 1})
	var had := [_hp(weak), _hp(tough)]
	_wait(1.5)
	_check("doomsday_clock ticks first", [_hp(weak), _hp(tough)], had)
	_wait(1.0)
	_check("... for the one with the most health", [_hp(weak) == had[0], snappedf((had[1] - _hp(tough)) / _through(tough), 1.0)], [true, 280.0])
	_clear()


func _check_more_requiem() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	var plain := _plain(foe)
	_give(_p, {"bone_whistle": 1})
	_check("bone_whistle: nothing before a kill", _hit(_p, foe, 100.0, 1.0) / plain, 1.0, 0.001)
	_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	_hit(_p, foe, 1.0, 0.0)
	_check("... the next attack is stronger", _hit(_p, foe, 100.0, 1.0) / plain, 1.25, 0.001)
	_check("... one", _hit(_p, foe, 100.0, 1.0) / plain, 1.0, 0.001)

	_give(_p, {"ill_inheritance": 1})
	_cure(foe)
	var sick := _enemy(Vector3(0.0, 0.0, 7.0), 1.0)
	Effects.apply(_world, _ref(_p), sick, "poison", -1.0, 1.0, 3)
	_kill(_p, sick)
	_tick()
	_check("ill_inheritance: what ailed the dead goes on", _stacks(foe, "poison"), 3)

	_give(_p, {"long_vigil": 1})
	_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	_check("long_vigil: nothing right after a kill", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)
	_wait(6.1)
	_check("... stronger after six seconds", _hit(_p, foe, 100.0, 0.0) / plain, 1.35, 0.001)

	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"restless_spirit": 1})
	var before := _hp(foe)
	_wait(3.0)
	_check("restless_spirit strikes by itself", before - _hp(foe), 35.0 * _resisted(foe), 0.5)

	_give(_p, {"gravediggers_spade": 1})
	_world.enemies.hp[foe.id] = _world.enemies.max_hp[foe.id] * 0.3
	_hit(_p, foe, 1.0, 1.0)
	_check("gravediggers_spade: not at 30%", _world.ref_alive(foe), true)
	_world.enemies.hp[foe.id] = _world.enemies.max_hp[foe.id] * 0.25
	_hit(_p, foe, 1.0, 1.0)
	_check("... at 25% it is over", _world.ref_alive(foe), false)

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"dirge": 1})
	for i in 5:
		_hit(_p, foe, 1.0, 1.0)
	_check("dirge: five hits on one, +75%", _hit(_p, foe, 100.0, 1.0) / plain, 1.75, 0.001)
	for i in 20:
		_hit(_p, foe, 1.0, 1.0)
	_check("... +120% at most", _hit(_p, foe, 100.0, 1.0) / plain, 2.2, 0.001)
	_check("... from the start on another", _hit(_p, _enemy(Vector3(5.0, 0.0, 5.0)), 100.0, 1.0) / plain, 1.0, 0.001)

	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"open_grave": 1})
	before = _hp(foe)
	_kill(_p, _enemy(Vector3(0.0, 0.0, 7.0), 1.0))
	_wait(5.0)
	_check("open_grave: eight times 24", (before - _hp(foe)) / _resisted(foe), 192.0, 2.0)
	_clear()


func _check_more_bastion() -> void:
	var foe := _enemy(Vector3(2.0, 0.0, 0.0))
	var plain := _plain(foe)
	_give(_p, {"stubborn_stone": 2})
	var armor: float = _world.ref_effect_armor(_ref(_p))
	_struck(_p, foe, 5.0)
	_check("stubborn_stone: armor after a wound", _world.ref_effect_armor(_ref(_p)) - armor, 16.0)
	_struck(_p, foe, 5.0)
	_check("... it does not pile up", _world.ref_effect_armor(_ref(_p)) - armor, 16.0)

	_give(_p, {"rally_drum": 1})
	_enemy(Vector3(-2.0, 0.0, 0.0))
	_enemy(Vector3(0.0, 0.0, 30.0))
	_wait(0.5)
	_check("rally_drum: +8% for each of the two about", _hit(_p, foe, 100.0, 0.0) / plain, 1.16, 0.001)

	_give(_p, {"iron_rations": 1})
	_p.hp = 30.0
	_open_chest(_p)
	_check("iron_rations: a find heals and wards", [_p.hp, Barriers.amount(_world, _ref(_p), "any")], [45.0, 10.0])

	_give(_p, {"proud_shield": 1})
	_check("proud_shield: nothing without a barrier", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)
	Barriers.add(_world, _ref(_p), 10.0, "any", 5.0)
	_check("... stronger behind one", _hit(_p, foe, 100.0, 0.0) / plain, 1.45, 0.001)

	_give(_p, {"heavy_stance": 1})
	_p.velocity = Vector3(4.0, 0.0, 0.0)
	_wait(1.0)
	var walking := _struck(_p, foe, 20.0)
	_p.velocity = Vector3.ZERO
	_wait(1.5)
	_check("heavy_stance: 79% less for who stands", _struck(_p, foe, 20.0) / walking, 0.21, 0.001)
	_give(_p, {"heavy_stance": 9})
	_wait(1.5)
	_check("... 85% at most", _struck(_p, foe, 20.0) / walking, 0.15, 0.001)

	_give(_p, {"citadel": 1})
	_cure(foe)
	_wait(0.5)
	_check("citadel: nothing while unhurt", Barriers.amount(_world, _ref(_p), "any"), 0.0)
	_p.hp = 30.0
	_wait(0.5)
	_check("... below 60% it rises and stuns", [Barriers.amount(_world, _ref(_p), "any"), _stacks(foe, "stun")], [120.0, 1])
	_clear()


func _check_more_relics() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	var plain := _plain(foe)
	_give(_p, {"grave_coin": 1})
	_p.gold = 0
	for i in 200:
		_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_tick()
	var kills := _p.gold
	_give(_p, {})
	_p.gold = 0
	for i in 200:
		_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_tick()
	_check("grave_coin: some of the dead pay more", kills > _p.gold, true)

	_give(_p, {"crooked_die": 1})
	_wait(0.5)
	_check("crooked_die: one gift of three", [["grief", 15], ["fervor", 3], ["haste", 3]].filter(func(g: Array) -> bool:
		return _stacks(_ref(_p), g[0]) == g[1]).size(), 1)

	_give(_p, {"treasure_compass": 1})
	for i in 2:
		_open_chest(_p)
	_check("treasure_compass: +1.5% a find", _hit(_p, foe, 100.0, 0.0) / plain, 1.03, 0.001)

	_give(_p, {"sand_clock": 1})
	_cure(foe)
	_hit(_p, foe, 1.0, 1.0)
	_check("sand_clock freezes", _stacks(foe, "freeze"), 1)
	_cure(foe)
	_hit(_p, foe, 1.0, 1.0)
	_check("... not again at once", _stacks(foe, "freeze"), 0)

	_give(_p, {"twin_idol": 1, "armor_plate": 2, "leg_servos": 3, "vitality_gel": 1})
	_wait(0.5)
	_check("twin_idol: +7.5% for each card with a twin", _hit(_p, foe, 100.0, 0.0) / plain, 1.15, 0.001)

	_give(_p, {"beggars_crown": 1})
	_p.gold = 0
	_hit(_p, foe, 1.0, SURE)
	_check("beggars_crown: hits pay", _p.gold > 0, true)
	_p.gold = 1000
	_struck(_p, foe, 5.0)
	_check("... wounds cost", _p.gold, 980)

	_give(_p, {"torn_page": 1, "armor_plate": 1})
	Hooks.emit("level.changed", {"world": _world, "stage": 1, "seed": 1, "planet": "", "data": {}})
	_check("torn_page: a new planet copies a card, never itself", _p.items, {"torn_page": 1, "armor_plate": 2})
	_clear()


func _check_vows() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	var far := _enemy(Vector3(0.0, 0.0, 20.0))
	var plain := _plain(foe)
	_give(_p, {"vow_silence": 1})
	_check("vow_silence: stronger while silent", _hit(_p, foe, 100.0, 0.0) / plain, 1.6, 0.001)
	_use("spear_throw")
	_check("... a throw is no word", _hit(_p, foe, 100.0, 0.0) / plain, 1.6, 0.001)
	for attack: String in BASIC_ATTACKS:
		_use(attack)
		_check("... nor is %s" % attack, _hit(_p, foe, 100.0, 0.0) / plain, 1.6, 0.001)
	_use("ghost_grasp")
	_check("... a spell is", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)

	_give(_p, {"vow_hunger": 1})
	_p.hp = 30.0
	_kill(_p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	_check("vow_hunger: a kill feeds, the body is thinner", [_p.hp, float(_p.stats.max_health)], [34.0, 85.0])

	_give(_p, {"vow_distance": 1})
	_check("vow_distance: strong from afar, weak near", [_ratio(far, plain), _ratio(foe, plain)], [1.35, 0.9])
	_give(_p, {"vow_closeness": 1})
	_check("vow_closeness: the other way round", [_ratio(far, plain), _ratio(foe, plain)], [0.9, 1.485])

	_give(_p, {"vow_stillness": 1})
	_p.velocity = Vector3.ZERO
	_wait(1.5)
	_check("vow_stillness: stronger for who stands", _ratio(foe, plain), 3.5, 0.001)

	_give(_p, {"vow_open_wound": 1, "targeting_module": 30})
	_hit(_p, foe, 1.0, 1.0)
	_check("vow_open_wound: a crit costs a point", float(_p.stats.max_health) - _p.hp, 1.0)
	_p.hp = 1.0
	_hit(_p, foe, 1.0, 1.0)
	_check("... never the last", [_p.hp, _p.alive], [1.0, true])

	_give(_p, {"vow_poverty": 1})
	_p.gold = 0
	_check("vow_poverty: stronger with an empty purse", _ratio(foe, plain), 1.6, 0.001)
	_p.gold = 100000
	_check("... not with a full one", _ratio(foe, plain), 1.0)
	var stage: Variant = _world.stages.info.get("stage", 0)
	_world.stages.info.stage = 4
	_p.gold = 95
	_check("... the sum grows with the planet's prices (40 × 2.4)", _ratio(foe, plain), 1.6, 0.001)
	_check("... and its text names it", "96" in Describe.item_text(Content.items["vow_poverty"], 1), true)
	_world.stages.info.stage = stage

	_give(_p, {"vow_storm": 1})
	var before := _hp(foe)
	_use("spear_throw")
	_check("vow_storm: nothing for a throw", _hp(foe), before)
	for attack: String in BASIC_ATTACKS:
		_use(attack)
		_check("... nothing for %s" % attack, _hp(foe), before)
	before = _hp(foe)
	_use("ghost_grasp")
	_check("... lightning for a spell", before - _hp(foe), 56.0 * _resisted(foe), 0.5)
	_check("the last day leaves a hero 55 health", StatBlock.compute({}, {"vow_last_day": 1}).max_health, 55.0)
	_clear()


## What 100 of pure damage does with no cards.
func _plain(foe: Dictionary) -> float:
	_give(_p, {})
	return _hit(_p, foe, 100.0, 0.0)


func _ratio(foe: Dictionary, plain: float) -> float:
	return snappedf(_hit(_p, foe, 100.0, 0.0) / plain, 0.001)


func _use(ability: String) -> void:
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(_p), "ability": ability, "stacks": 1})
