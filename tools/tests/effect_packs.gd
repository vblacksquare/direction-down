extends Node
## The harvest and the brink packs (mods/core) and the triggers items act by (ItemTriggers): the cards and their
## texts, what each does, chances and weapons, enemies carrying them, credit on the end screen, no endless loops,
## a mod's own card, and 300 enemies with every card on every player. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/effect_packs.gd

const DT := 1.0 / 60.0
## A hit's proc that makes every chance card certain.
const SURE := 10.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_cards()
	_check_on_hit()
	_check_on_kill()
	_check_brink()
	_check_enemies()
	_check_loops()
	_check_credit()
	_check_mod_card()
	_check_army_and_camps()
	_check_crowd()
	print("[test] effect_packs: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_cards() -> void:
	for pack: PackDef in Content.packs.values():
		if pack.weight > 0.0 and pack.id != "innate":  # of that one only further copies come
			var cards := PackPicker.by_rarity(pack.id)
			var red := (cards.get("red", []) as Array).size()
			var epic := (cards.get("epic", []) as Array).size()
			_check("%s: at least 23 cards in the chests, 4 to 5 of them legendary and 4 to 6 epic" % pack.id,
				[PackPicker.cards_of(pack.id).size() >= 23, red >= 4 and red <= 5, epic >= 4 and epic <= 6], [true, true, true])
	for pack: String in ["harvest", "brink", "arsenal", "requiem", "bastion", "relics"]:
		var cards := Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack == pack)
		var rarities := {}
		for def: ItemDef in cards:
			rarities[def.rarity] = true
			var wrong: Array = []
			for key: String in [def.name_key, def.short_key, def.desc_key, def.lore_key]:
				if Describe.t(key) == key:
					wrong.append(key)
			for stacks: int in [1, 3]:
				var short := Describe.short(def, stacks)
				var full := Describe.item(def, stacks)
				if "{" in short or "{" in full:
					wrong.append("a number is missing: " + short + " / " + full)
				if RegEx.create_from_string("\\d").search(short) == null:
					wrong.append("the short text has no number: " + short)
			if HudStyle.icon(def.mod_id, def.id) == null:
				wrong.append("icon")
			if not def.chest_allowed:
				wrong.append("not in chests")
			for trigger: String in def.triggers:
				if trigger not in ItemDef.TRIGGERS:
					wrong.append("trigger " + trigger)
			# A later copy adds as much as the first: every number that grows, grows by its first value. Four are held lower:
			# what the first three keep off the hero is worth more with every copy, and the moons hit weaker the more there are.
			for name: String in def.values:
				var v: Array = def.values[name]
				if v[1] != 0.0 and not is_equal_approx(v[0], v[1]) and def.id not in ["mourning_veil", "rivet_hide", "safe_shell", "hungry_moons"]:
					wrong.append("%s does not stack linearly" % name)
			_check(def.id, wrong, [])
		_check("%s: all the standard rarities" % pack, [rarities.has("white"), rarities.has("green"), rarities.has("epic"), rarities.has("red")],
			[true, true, true, true])
		_check("%s: has its own chance and a name" % pack,
			[(Content.packs[pack] as PackDef).weight > 0.0, Describe.t("PACK_" + pack.to_upper()) != "PACK_" + pack.to_upper()],
			[true, true])
	_check("the spear sets items off twice as surely", (Content.abilities.spear_throw as AbilityDef).weapon.proc, 2.0)
	_check("a short text says the total and the step", "12 (+6 за копию)" in Describe.short(Content.items.ember_round, 2), true)


func _check_on_hit() -> void:
	var p := _player(1, {})
	var target := _enemy(Vector3(0.0, 0.0, 6.0))
	for card: Array in [["ember_round", "burn", 1.5], ["venom_gland", "poison", 1.5], ["serrated_edge", "bleed", 5.0 / 3.0],
			["concussion_charge", "stun", 1.0]]:
		_give(p, {card[0]: 1})
		_cure(target)
		_hit(p, target, 5.0, SURE)
		_check("%s puts %s on what is hit" % [card[0], card[1]], _stacks(target, card[1]) > 0, true)
		_check("... with its strength", _power(target, card[1]) / maxi(_stacks(target, card[1]), 1), card[2], 0.001)
	_give(p, {"ember_round": 3})
	_cure(target)
	_hit(p, target, 5.0, SURE)
	_check("three copies burn three times as hard", _power(target, "burn") / _stacks(target, "burn"), 4.5, 0.001)
	_check_piles(p, target)
	_cure(target)
	_hit(p, target, 5.0, 0.0)
	_check("damage that is no attack sets nothing off", _stacks(target, "burn"), 0)
	_give(p, {"frost_needle": 2})
	_cure(target)
	_hit(p, target, 5.0, SURE)
	_check("frost_needle slows, longer with two", [_stacks(target, "slow") > 0, _time(target, "slow") > 0.9], [true, true])

	_give(p, {"carrion_sense": 2})
	_cure(target)
	var clean := _hit(p, target, 100.0, 0.0)
	Effects.apply(_world, _ref(p), target, "poison")
	var sick := _hit(p, target, 100.0, 0.0)
	_check("carrion_sense: +25% a copy on the afflicted", sick / clean, 1.5, 0.001)

	var near := _enemy(Vector3(2.0, 0.0, 6.0))
	var far := _enemy(Vector3(30.0, 0.0, 6.0))
	_give(p, {"arc_coil": 1})
	var before := _hp(near)
	var far_before := _hp(far)
	var dealt := _hit(p, target, 100.0, SURE)
	_check("arc_coil: the lightning deals 160% of the hit to a neighbour", (before - _hp(near)) / dealt, 1.6, 0.05)
	_check("... and not far away", _hp(far), far_before)

	_give(p, {"split_vein": 1, "targeting_module": 30})
	_cure(target)
	_hit(p, target, 5.0, 1.0)
	_check("split_vein: a crit always bleeds", _stacks(target, "bleed"), 1)

	_give(p, {"catalyst": 1})
	_cure(target)
	before = _hp(near)
	_hit(p, target, 5.0, 1.0)
	_check("catalyst: nothing without two effects", _hp(near), before)
	Effects.apply(_world, _ref(p), target, "burn")
	Effects.apply(_world, _ref(p), target, "poison")
	_hit(p, target, 5.0, 1.0)
	_check("... with two it bursts", before - _hp(near), 23.0, 0.5)
	before = _hp(near)
	_hit(p, target, 5.0, 1.0)
	_check("... not twice at once", _hp(near), before)
	_clear()


func _check_on_kill() -> void:
	var p := _player(1, {"bone_ward": 2, "marrow_tap": 2, "mana_siphon": 1})
	p.hp = 50.0
	p.mana = 10.0
	_kill(p, _enemy(Vector3(0.0, 0.0, 6.0), 1.0))
	_tick()
	_check("bone_ward: a barrier for a kill", Barriers.amount(_world, _ref(p), "any"), 5.0)
	_check("marrow_tap: health for a kill", p.hp, 56.0)
	_check("mana_siphon: mana for a kill", p.mana, 11.2, 0.001)
	for i in 20:
		_kill(p, _enemy(Vector3(0.0, 0.0, 6.0), 1.0))
		_tick()
	_check("... the barrier does not pile up past its cap", Barriers.amount(_world, _ref(p), "any"), 40.0)

	_give(p, {"grave_bloom": 2})
	var near := _enemy(Vector3(2.0, 0.0, 8.0))
	var before := _hp(near)
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_check("grave_bloom waits for the next tick", _hp(near), before)
	_tick()
	_check("... then the corpse bursts: 11 a copy", before - _hp(near), 22.0, 0.01)

	_give(p, {"wildfire": 1})
	var dead := _enemy(Vector3(0.0, 0.0, 8.0), 1.0)
	Effects.apply(_world, _ref(p), dead, "burn")
	_cure(near)
	_kill(p, dead)
	_tick()
	_check("wildfire: a burning corpse sets its neighbours alight", _stacks(near, "burn"), 1)
	# The fire passes from corpse to corpse a few times and no further.
	var row: Array[Dictionary] = []
	for i in 6:
		row.append(_enemy(Vector3(-30.0 + i * 5.0, 0.0, 40.0), 1.0))
	Effects.apply(_world, _ref(p), row[0], "burn")
	var lit := 0
	for i in 5:
		_kill(p, row[i])
		_tick()
		lit += int(_stacks(row[i + 1], "burn") > 0)
	_check("... and the chain ends", lit, ItemTriggers.MAX_CHAIN)

	_give(p, {"storm_heart": 6})
	before = _hp(near)
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	_check("storm_heart: lightning from the dead, certain with six", before - _hp(near), 110.0, 0.01)

	_give(p, {"funeral_bell": 1})
	var under := _enemy(Vector3(0.0, 0.0, 4.0))
	before = _hp(under)
	for i in 9:
		_kill(p, _enemy(Vector3(0.0, 0.0, 30.0), 1.0))
	_tick()
	_check("funeral_bell is silent for nine kills", _hp(under), before)
	_kill(p, _enemy(Vector3(0.0, 0.0, 30.0), 1.0))
	_tick()
	_check("... and tolls on the tenth", before - _hp(under), 240.0, 0.01)
	_check("... stunning", _stacks(under, "stun"), 1)
	_clear()


func _check_brink() -> void:
	var p := _player(1, {"last_breath": 2})
	var target := _enemy(Vector3(0.0, 0.0, 6.0))
	var full := _hit(p, target, 100.0, 0.0)
	p.hp = p.stats.max_health * 0.4
	_check("last_breath: +40% a copy under half health", _hit(p, target, 100.0, 0.0) / full, 1.8, 0.001)

	_give(p, {"berserk_core": 1})
	p.hp = p.stats.max_health * 0.55
	_check("berserk_core: +25% per missing 10%", _hit(p, target, 100.0, 0.0) / full, 2.0, 0.001)

	_give(p, {"fever_valve": 2})
	p.hp = p.stats.max_health * 0.4
	_tick(20)
	_check("fever_valve: faster attacks while hurt", p.attack_speed(), 1.8, 0.001)
	p.hp = p.stats.max_health
	_give(p, {"hunter_step": 1})
	p.effects.clear()
	_kill(p, _enemy(Vector3(0.0, 0.0, 6.0), 1.0))
	_tick()
	_check("hunter_step: a kill speeds up", p.motor["slow_mult"] if p.effects.is_empty() else _move_bonus(p), 20.0, 0.001)

	_give(p, {"belly_blade": 1, "skyline_sight": 1, "flywheel": 1})
	p.effects.clear()
	p.motor["grounded"] = true
	_world.run_time += 5.0
	_tick()
	_check("standing still, the movement cards give nothing", _hit(p, target, 100.0, 0.0), full, 0.01)
	p.motor["slide_vel"] = Vector3(6.0, 0.0, 0.0)
	_tick()
	_check("belly_blade: +120% in a slide", _hit(p, target, 100.0, 0.0) / full, 2.2, 0.001)
	p.motor["slide_vel"] = Vector3.ZERO
	_world.run_time += 0.3
	_check("... and a moment after", _hit(p, target, 100.0, 0.0) / full, 2.2, 0.001)
	_world.run_time += 5.0
	p.motor["grounded"] = false
	_tick(20)
	_check("skyline_sight: +50% in the air", _hit(p, target, 100.0, 0.0) / full, 1.5, 0.001)
	p.motor["grounded"] = true
	_world.run_time += 5.0
	p.velocity = Vector3(12.0, 0.0, 0.0)
	_tick()
	_check("flywheel: +50% moving fast", _hit(p, target, 100.0, 0.0) / full, 1.5, 0.001)
	p.velocity = Vector3.ZERO

	_give(p, {"landing_shock": 1})
	var near := _enemy(Vector3(1.5, 0.0, 0.0))
	_world.run_time += 5.0
	var before := _hp(near)
	p.motor["grounded"] = false
	_tick(30)
	p.motor["grounded"] = true
	_tick()
	_check("landing_shock: coming down hurts those round", before - _hp(near) > 30.0, true)

	_give(p, {"dash_ward": 2})
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "dash", "stacks": 1})
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "dash", "stacks": 1})
	_check("dash_ward: a barrier, not a pile of them", Barriers.amount(_world, _ref(p), "any"), 20.0)

	_give(p, {"return_spring": 2})
	p.ability_state["dash"] = [0, 3.0, 1]
	_kill(p, _enemy(Vector3(0.0, 0.0, 30.0), 1.0))
	_tick()
	_check("return_spring: a kill takes 0.7 s a copy off the cooldown", p.ability_state["dash"][1], 1.6, 0.001)

	_give(p, {"blood_price": 1})
	p.hp = 100.0
	before = _hp(near)
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "dash", "stacks": 1})
	_check("blood_price: a spell costs health", p.hp, 96.0, 0.001)
	_check("... and bursts", before - _hp(near), 50.0, 0.5)

	_give(p, {"echo_coil": 1})
	# Luck enough for the 80% to come true every time.
	p.stats["luck"] = 100.0
	var shots: int = _world.counters.shots
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "hand_bolt", "stacks": 1})
	for i in 200:
		_world._run_delayed(DT)
	_check("echo_coil: the spell goes off again, once", _world.counters.shots - shots, 1)
	shots = _world.counters.shots
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "spear_throw", "stacks": 1})
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "dash", "stacks": 1})
	for i in 200:
		_world._run_delayed(DT)
	_check("... neither a spear nor a dash", _world.counters.shots, shots)

	_give(p, {"last_stand": 2})
	p.hp = 20.0
	var attacker := _enemy(Vector3(0.0, 0.0, 6.0))
	Combat.deal(_world, attacker, _ref(p), 1000.0, "pure")
	_check("last_stand: lethal damage leaves 18 a copy", [p.alive, p.hp], [true, 36.0])
	_check("... and a moment of safety", float(p.motor["invuln_time"]), 1.5)
	p.motor["invuln_time"] = 0.0
	Combat.deal(_world, attacker, _ref(p), 1000.0, "pure")
	_check("... once a planet", p.alive, false)
	_revive(p)

	_give(p, {"overload_pact": 2})
	_check("overload_pact: stronger and frailer", [p.stats.damage_pct, p.stats.max_health], [72.0, 70.0])
	_clear()


## Past the cap a stronger application replaces as many stacks as it brings; a weaker one does not prolong the pile.
func _check_piles(p: Player, target: Dictionary) -> void:
	_cure(target)
	Effects.apply(_world, _ref(p), target, "burn", 3.0, 0.2, 5)
	Effects.apply(_world, _ref(p), target, "burn", 3.0, 1.5, 1)
	_check("one strong stack replaces one weak one", _power(target, "burn"), 2.3, 0.001)
	Effects.apply(_world, _ref(p), target, "burn", 10.0, 0.2, 5)
	_check("a weaker pile neither adds nor prolongs", [is_equal_approx(_power(target, "burn"), 2.3), _time(target, "burn") <= 3.0], [true, true])
	Effects.apply(_world, _ref(p), target, "burn", 3.0, 0.8, 5)
	_check("five stronger replace all five, up to their own strength", _power(target, "burn"), 4.0, 0.001)


func _check_enemies() -> void:
	var p := _player(1, {})
	p.hp = p.stats.max_health
	var e := _enemy(Vector3(0.0, 0.0, 3.0), 1.0, {"ember_round": 1})
	Combat.deal(_world, e, _ref(p), 1.0, "physical", SURE)
	var burn := Effects.index_of("burn")
	_check("an enemy's card sets the player alight", p.effects.has(burn), true)
	_check("... at the enemies' share of the strength", p.effects[burn][2] / p.effects[burn][1], 1.5 * 0.35, 0.001)
	var spider := _enemy(Vector3(0.0, 0.0, 3.0), 1.0, {"berserk_core": 1})
	_world.enemies.hp[spider.id] = _world.enemies.max_hp[spider.id] * 0.5
	var before := p.hp
	Combat.deal(_world, spider, _ref(p), 10.0, "pure")
	_check("a hurt enemy with berserk_core hits harder", before - p.hp, 10.0 * (1.0 + 0.25 * 5.0), 0.001)
	var bad := Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.enemy_allowed and d.triggers.keys().any(func(k: String) -> bool:
			return k in ["kill", "ability", "land", "dying"])).map(func(d: ItemDef) -> String: return d.id)
	_check("no enemy gets a card only a player can use", bad, [])
	_clear()


func _check_loops() -> void:
	var all := {}
	for def: ItemDef in Content.items.values():
		if def.pack in ["harvest", "brink"]:
			all[def.id] = 5
	var p := _player(1, all)
	for i in 120:
		_enemy(Vector3((i % 12) * 0.8 - 4.0, 0.0, 8.0 + (i / 12) * 0.8), 1.0)
	var deepest := [0]
	var watch := func(ctx: Dictionary) -> void: deepest[0] = maxi(deepest[0], int(ctx.tags.get("chain_depth", 0)))
	Hooks.on("damage.after", watch)
	var first := {"kind": "enemy", "id": _world.enemies.nearest(Vector3(0.0, 0.0, 8.0), 5.0, 1)[0]}
	_kill(p, first)
	var ticks := 0
	while ticks < 1200 and (ticks < 10 or not _world.item_triggers._kills.is_empty()):
		_tick()
		ticks += 1
	Hooks.off("damage.after", watch)
	_check("a chain of kills dies out", ticks < 1200, true)
	_check("... no deeper than the limit", deepest[0] <= ItemTriggers.MAX_CHAIN, true)
	_check("... having gone somewhere", _world.counters.kills > 1, true)
	_clear()


func _check_credit() -> void:
	_world.stats.clear()
	var p := _player(1, {"grave_bloom": 1, "last_breath": 5})
	p.hp = 10.0
	var near := _enemy(Vector3(2.0, 0.0, 8.0))
	_hit(p, near, 100.0, 0.0)
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	var rec: Dictionary = _world.stats.record_of("T1")
	_check("a card that deals damage is credited", float(rec.sources.get("grave_bloom", 0.0)) >= 6.5, true)
	_check("a card that adds damage gets its share", float(rec.sources.get("last_breath", 0.0)) > 40.0, true)
	_clear()


func _check_mod_card() -> void:
	var info := ModInfo.new()
	info.id = "testmod"
	var api := ModApi.new(info)
	var calls: Array = []
	api.item({"id": "test_echo", "pack": "harvest", "rarity": "white", "values": {"damage": [7.0, 7.0]},
		"triggers": {"hit": func(t: ItemTriggers.Trigger) -> void:
			calls.append(t.stacks)
			t.deal(t.target, t.value("damage"))}})
	var p := _player(1, {"test_echo": 2})
	var target := _enemy(Vector3(0.0, 0.0, 6.0))
	var before := _hp(target)
	_hit(p, target, 1.0, 1.0)
	_check("a mod's card acts on a hit, once", calls, [2])
	_check("... its own damage sets nothing off again", before - _hp(target), 15.0, 0.01)
	var stop := func(ctx: Dictionary) -> void: ctx.cancel = ctx.item == "test_echo"
	Hooks.on("item.trigger", stop)
	_hit(p, target, 1.0, 1.0)
	_check("item.trigger can stop it", calls.size(), 1)
	Hooks.off("item.trigger", stop)
	Content.items.erase("test_echo")
	_clear()


## 300 enemies and four players, each with two of every card, hitting into the crowd through the server's own tick
## while burns tick, shots fly and corpses burst. The same crowd with the stat cards alone is what it is measured by.
## The army and the camps with every card in hand: each of them takes the cards' blows and dies by them, and a camp
## whose guards fall so is cleared.
func _check_army_and_camps() -> void:
	_clear()
	var all := {}
	for def: ItemDef in Content.items.values():
		if def.pack in ["base", "harvest", "brink"]:
			all[def.id] = 3
	var a := _player(1, all)
	var survivors: Array[String] = []
	var tried := 0
	for def: EnemyDef in Content.enemies.values():
		if def.faction != "army" and def.id != "nest_heart":
			continue
		tried += 1
		var foe := _world.enemies.spawn(def.id, Vector3(0.0, _world.level.height_at(0.0, 8.0), 8.0), {}, 1.0)
		for n in 300:
			if not _world.enemies.alive[foe]:
				break
			_revive(a)
			Combat.deal(_world, _ref(a), {"kind": "enemy", "id": foe}, 60.0, "physical", 1.0)
			_tick()
		if _world.enemies.alive[foe]:
			survivors.append(def.id)
		_clear()
	_check("the army's units and the camps' hearts are there to be hit", tried >= 5, true)
	_check("... and all of them die by hand with every card", survivors, [] as Array[String])

	# The first tick with a hero starts the run, which lays out the level's camps.
	_world._server_tick(DT)
	_clear()
	_world.objects.spawn()
	_world.camps.plan()
	var uncleared: Array[String] = []
	for camp: Dictionary in _world.camps.list:
		var home := a.position
		for n in 400:
			if camp.cleared:
				break
			_revive(a)
			a.position = (camp.center as Vector3) + Vector3(3.0, 0.5, 0.0)
			for member: Dictionary in camp.members:
				if _world.enemies.alive[member.slot] and _world.enemies.gen[member.slot] == member.gen:
					Combat.deal(_world, _ref(a), {"kind": "enemy", "id": member.slot}, 400.0, "physical", 1.0)
			_world._server_tick(DT)
			_world.events.clear()
		a.position = home
		if not camp.cleared:
			uncleared.append(camp.kind)
		_clear()
	_check("... and every camp of the level is cleared that way", [_world.camps.list.is_empty(), uncleared],
		[false, [] as Array[String]])
	_world.camps.clear()
	_clear()


func _check_crowd() -> void:
	var plain := _crowd(["base"])
	var full := _crowd(["base", "harvest", "brink"])
	for row: Array in [["stat cards only", plain], ["every card", full]]:
		print("  300 enemies, 4 players, %s: %.1f ms a tick on average, %.1f at worst, %d kills" % [
			row[0], row[1].average, row[1].worst, row[1].kills])
	_check("the server keeps its tick with every card", full.average < 1000.0 / Engine.physics_ticks_per_second, true)


func _crowd(packs: Array) -> Dictionary:
	var all := {}
	for def: ItemDef in Content.items.values():
		if def.pack in packs:
			all[def.id] = 2
	var players: Array[Player] = []
	for k in 4:
		players.append(_player(k + 1, all, Vector3(k * 2.0, 0.0, 0.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spent := 0
	var worst := 0
	var ticks := 600
	var kills: int = _world.counters.kills
	for t in ticks:
		while _world.enemies.alive_count < 300:
			_enemy(Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(4.0, 40.0)), 3.0)
		for p in players:
			p.alive = true
			p.hp = p.stats.max_health
		var start := Time.get_ticks_usec()
		# Eight hits a tick: 480 a second, more than four players can land.
		for h in 8:
			var near := _world.enemies.nearest(Vector3(rng.randf_range(-10.0, 10.0), 0.0, 15.0), 30.0, 1)
			if not near.is_empty():
				Combat.deal(_world, _ref(players[h % 4]), {"kind": "enemy", "id": near[0]}, 30.0, "physical", 1.0)
		_world._server_tick(DT)
		var took := Time.get_ticks_usec() - start
		_world.events.clear()
		spent += took
		worst = maxi(worst, took)
	_clear()
	return {"average": spent / 1000.0 / ticks, "worst": worst / 1000.0, "kills": _world.counters.kills - kills}


# --- Helpers -----------------------------------------------------------------

func _player(peer: int, items: Dictionary, at: Vector3 = Vector3.ZERO) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, at)
	_give(p, items)
	p.motor["grounded"] = true
	p.hp = p.stats.max_health
	return p


## Just these items, and nothing left over from the last check.
func _give(p: Player, items: Dictionary) -> void:
	p.items = items.duplicate()
	p.recompute_stats()
	p.hp = p.stats.max_health
	p.effects.clear()
	p.clear_barriers()
	_world.item_triggers.clear()


func _revive(p: Player) -> void:
	p.alive = true
	p.hp = p.stats.max_health


## A golem that stays where it is put; hp_mult 1000 lives through anything.
func _enemy(at: Vector3, hp_mult: float = 1000.0, items: Dictionary = {}) -> Dictionary:
	at.y = _world.level.height_at(at.x, at.z)
	var id := _world.enemies.spawn("golem", at, items.duplicate(), hp_mult)
	return {"kind": "enemy", "id": id}


func _clear() -> void:
	_world.enemies.clear()
	_world.item_triggers.clear()
	_world._delayed.clear()
	_world.events.clear()
	for p: Player in _world.players.values():
		_revive(p)


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _hit(p: Player, target: Dictionary, amount: float, proc: float) -> float:
	# No crit unless a check gave the player a chance of one.
	var res := Combat.deal(_world, _ref(p), target, amount, "pure", proc)
	return float(res.get("amount", 0.0))


func _kill(p: Player, target: Dictionary) -> void:
	_world.enemies.hp[target.id] = 1.0
	Combat.deal(_world, _ref(p), target, 100.0, "pure", 0.0)


func _tick(n: int = 1) -> void:
	for i in n:
		_world.run_time += DT
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


func _hp(body: Dictionary) -> float:
	return _world.enemies.hp[body.id]


func _stacks(body: Dictionary, effect: String) -> int:
	return Effects.stacks(_world, body, effect)


func _power(body: Dictionary, effect: String) -> float:
	return _world.enemies.fx_power[body.id * Effects.defs().size() + Effects.index_of(effect)]


func _time(body: Dictionary, effect: String) -> float:
	return _world.enemies.fx_time[body.id * Effects.defs().size() + Effects.index_of(effect)]


func _cure(body: Dictionary) -> void:
	_world.enemies._clear_effects(body.id)


func _move_bonus(p: Player) -> float:
	var total := 0.0
	for e: int in p.effects:
		total += Effects.defs()[e].move_speed_pct * int(p.effects[e][1])
	return total


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
