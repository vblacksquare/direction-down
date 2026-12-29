extends "res://tools/tests/bigger_packs.gd"
## The chancery, sideshow and clockwork packs on a real World: their texts, what each card does and what it does not, how
## the new things are drawn, and what a horde costs with all of it in play. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/absurd_packs.gd

const PropLooks := preload("res://mods/core/prop_looks.gd")
const NEW_PACKS: Array[String] = ["chancery", "sideshow", "clockwork"]
const DASH := "dash"

## An ability that is no weapon and no movement.
var _spell := ""


func _checks() -> void:
	_p = _player(1, {})
	Hooks._handlers.erase("director.spawn")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_step(0.1)  # the run has begun
	for def: AbilityDef in Content.abilities.values():
		if def.weapon == null and not def.movement and def.use.is_valid() and def.id not in BASIC_ATTACKS:
			_spell = def.id
			break
	_clear()
	for part: Callable in [_check_texts, _check_filed, _check_money, _check_office, _check_red_tape, _check_slapstick, _check_luck,
			_check_size, _check_big_top, _check_winding, _check_hours, _check_late, _check_grand, _check_prop_looks]:
		part.call()
		_clear()
		_world._delayed.clear()
		_world.projectiles.count = 0
	_world.ready_peers.clear()
	_check_new_crowd()


# --- Texts -------------------------------------------------------------------

func _check_texts() -> void:
	var digit := RegEx.create_from_string("\\d")
	for locale: String in ["ru", "en"]:
		TranslationServer.set_locale(locale)
		for pack: String in NEW_PACKS:
			var wrong: Array = []
			for key: String in ["PACK_" + pack.to_upper(), "PACK_%s_DESC" % pack.to_upper()]:
				if Describe.t(key) == key:
					wrong.append(key)
			var cards := Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack == pack)
			for def: ItemDef in cards:
				var keys := [def.name_key, def.short_key, def.lore_key]
				if not def.triggers.is_empty():
					keys.append(def.desc_key)
				for key: String in keys:
					if Describe.t(key) == key:
						wrong.append(key)
				for stacks: int in [1, 3]:
					var short := Describe.short(def, stacks)
					if "{" in short or "{" in Describe.item(def, stacks):
						wrong.append("%s: a number is missing" % def.id)
					if digit.search(short) == null:
						wrong.append("%s: no number in the short text" % def.id)
				if def.power <= 0.0 or not def.chest_allowed or def.enemy_allowed:
					wrong.append("%s: power, chests or enemies" % def.id)
				for trigger: String in def.triggers:
					if trigger not in ItemDef.TRIGGERS:
						wrong.append("%s: trigger %s" % [def.id, trigger])
				for name: String in def.values:
					var v: Array = def.values[name]
					# The union's first copy is worth two.
					if v[1] != 0.0 and not is_equal_approx(v[0], v[1]) and def.id != "trade_union":
						wrong.append("%s: %s does not stack linearly" % [def.id, name])
			_check("%s, %s: 23 cards with every text" % [pack, locale], [cards.size(), wrong], [23, []])
	TranslationServer.set_locale("ru")


# --- Chancery ----------------------------------------------------------------

func _check_filed() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"rubber_stamp": 1})
	var plain := Combat.deal(_world, _ref(_p), foe, 100.0, "physical", 0.0).amount as float
	_hit(_p, foe, 1.0, SURE)
	_check("rubber_stamp: no more than 15 stamps", _stacks(foe, "filed"), 15)
	_check("... and a blow gets through", Combat.deal(_world, _ref(_p), foe, 100.0, "physical", 0.0).amount > plain * 1.2, true)
	_cure(foe)

	_give(_p, {"carbon_copy": 2})
	_slay(1, Vector3(0.0, 0.0, 6.0))
	_check("carbon_copy: the nearest gets 8", _stacks(foe, "filed"), 8)
	_cure(foe)

	_give(_p, {"case_closed": 1})
	for i in 5:
		_hit(_p, foe, 10.0, 1.0)
	_check("case_closed: five hits, five stamps", _stacks(foe, "filed"), 5)
	var before := _hp(foe)
	_hit(_p, foe, 10.0, 1.0)
	_check("... the sixth is 700% stronger", before - _hp(foe), 80.0, 1.0)
	_step(0.2)
	_check("... and the file is gone", _stacks(foe, "filed"), 0)
	# Another card's stamp in the same blow begins a new file, in either order.
	for bag: Dictionary in [{"case_closed": 1, "rubber_stamp": 1}, {"rubber_stamp": 1, "case_closed": 1}]:
		_give(_p, bag)
		_cure(foe)
		var strong := 0
		for i in 12:
			strong += int(_loss(foe, func() -> void: _hit(_p, foe, 10.0, 1.0)) > 50.0)
			_step(0.1)
		_check("... with %s first a file is closed again and again, not at every hit" % bag.keys()[0], strong >= 2 and strong <= 4, true)
	_clear()

	_give(_p, {"collective_liability": 1})
	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	var other := _enemy(Vector3(2.0, 0.0, 4.0))
	_hit(_p, foe, 1.0, SURE)
	var stamps := _stacks(foe, "filed")
	before = _hp(other)
	_kill(_p, foe)
	_tick()
	_check("collective_liability: 11 for each stamp of the dead", (before - _hp(other)) / _resisted(other), 11.0 * stamps, 1.0)

	_give(_p, {"commissioners_seal": 1})
	var bare := _hit(_p, other, 100.0, 0.0)
	_hit(_p, other, 1.0, SURE)
	_check("commissioners_seal: 45% a stamp, of eight at most", _hit(_p, other, 100.0, 0.0) / bare, 1.0 + 0.45 * 8.0, 0.05)
	_cure(other)

	_give(_p, {"writ_of_execution": 1})
	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	_hit(_p, foe, 1.0, 1.0)
	_check("writ_of_execution: the healthy live", _world.enemies.alive[foe.id], 1)
	_world.enemies.hp[foe.id] = _world.enemies.max_hp[foe.id] * 0.25
	_hit(_p, foe, 1.0, 1.0)
	_check("... below 30% with two stamps they do not", _world.enemies.alive[foe.id], 0)


func _check_money() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"gold_reserve": 1})
	_p.gold = 0.0
	var bare := _hit(_p, foe, 100.0, 0.0)
	_p.gold = MapObjects.card_gold(10.0, _world) * 3.0 + 1.0
	_check("gold_reserve: 8% for each ten", _hit(_p, foe, 100.0, 0.0) / bare, 1.24, 0.01)
	_p.gold = 1.0e6
	_check("... 60% at most", _hit(_p, foe, 100.0, 0.0) / bare, 1.6, 0.01)

	_give(_p, {"insurance_policy": 1})
	_p.gold = 0.0
	_struck(_p, foe, 10.0)
	_check("insurance_policy: a scratch is not insured", _p.gold, 0.0)
	_struck(_p, foe, float(_p.stats.max_health) * 0.7)
	_step(0.5)
	_check("... a wound is, once", _p.gold > 0.0 or _world.pickups.list.size() > 0, true)

	_give(_p, {"golden_parachute": 1})
	_p.gold = MapObjects.card_gold(60.0, _world) + 5.0
	_struck(_p, foe, 10000.0)
	_check("golden_parachute: alive, with 40% and 5 gold", [_p.alive, roundi(_p.hp / float(_p.stats.max_health) * 100.0), roundi(_p.gold)], [true, 40, 5])
	_give(_p, {"golden_parachute": 1})
	_p.gold = 1.0
	_struck(_p, foe, 10000.0)
	_check("... the poor die", _p.alive, false)
	_revive(_p)
	_world.run_over = false  # nobody was left alive; a chest opens only in a run

	_give(_p, {"tax_refund": 15})
	var drops := _drops()
	_open_chest(_p)
	_check("tax_refund: a sure refund leaves the purse as it was, and the card", [roundi(_p.gold), _drops() - drops], [100000, 1])

	_world.item_triggers.clear()
	_p.gold = 0.0
	Hooks.emit("object.used", {"world": _world, "player": _ref(_p), "id": 0, "def_id": "altar_chance", "position": _p.position,
		"cost": 30, "item": "armor_plate", "won": true, "rarities": {}})
	_check("... an altar gives nothing back", _p.gold, 0.0)

	_give(_p, {"confiscation": 1})
	_world.pickups.list.clear()
	_slay(59, Vector3(20.0, 0.0, 20.0))
	_check("confiscation: 59 kills are not enough", _drops(), 0)
	_slay(1, Vector3(20.0, 0.0, 20.0))
	_check("... the 60th gives a card", _drops(), 1)
	_world.pickups.list.clear()


func _check_office() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	var far := _enemy(Vector3(0.0, 0.0, 12.0))
	_give(_p, {"queue_ticket": 1})
	_tick(20)
	_check("queue_ticket: the nearest only", _hit(_p, foe, 100.0, 0.0) / _hit(_p, far, 100.0, 0.0), 1.22, 0.01)

	_clear()
	for i in 70:
		_enemy(Vector3(-20.0 + 0.5 * i, 0.0, 30.0))
	foe = _enemy(Vector3(0.0, 0.0, 2.0))
	_give(_p, {"queue_ticket": 1})
	_tick(20)
	_check("... behind however many others", _hit(_p, foe, 100.0, 0.0), 122.0, 0.5)
	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 4.0))

	_give(_p, {"late_fee": 1})
	var bare := _hit(_p, foe, 100.0, 1.0)
	_wait(3.0)
	_check("late_fee: nothing within four seconds", _hit(_p, foe, 100.0, 1.0) / bare, 1.0, 0.01)
	_wait(1.2)
	_check("... then half as much again", _hit(_p, foe, 100.0, 1.0) / bare, 1.5, 0.01)

	_give(_p, {"sick_leave": 1})
	_p.hp = 20.0
	_hit(_p, foe, 1.0, 1.0)
	_wait(2.5)
	var hp := _p.hp
	_wait(2.5)
	_check("sick_leave: heals only the idle", [is_equal_approx(hp, 20.0), _p.hp > 28.0], [true, true])

	_give(_p, {"tea_break": 1})
	_wait(1.5)
	_check("tea_break: 30% to who stands", _own(_p, "fervor"), 6)

	_give(_p, {"counterclaim": 1})
	_struck(_p, foe, 5.0)
	_check("counterclaim: a stun and three stamps", [_stacks(foe, "stun") > 0, _stacks(foe, "filed")], [true, 3])
	_cure(foe)

	_give(_p, {"overtime": 1})
	_tick(20)
	bare = _hit(_p, foe, 100.0, 0.0)
	_world.run_time += 120.0
	_check("overtime: 3% a minute", _hit(_p, foe, 100.0, 0.0) / bare, 1.06, 0.005)

	_give(_p, {"performance_review": 1})
	_tick(20)
	bare = _hit(_p, foe, 100.0, 0.0)
	_slay(8, Vector3(20.0, 0.0, 20.0))
	_check("performance_review: not before the term is over", _hit(_p, foe, 100.0, 0.0) / bare, 1.0, 0.005)
	_world.run_time += 30.0
	_tick(20)
	_check("... then 42%", _hit(_p, foe, 100.0, 0.0) / bare, 1.42, 0.005)
	_world.run_time += 30.0
	_tick(20)
	_check("... and nothing for an idle one", _hit(_p, foe, 100.0, 0.0) / bare, 1.0, 0.005)


func _check_red_tape() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"triplicate": 1})
	var before := _hp(foe)
	_world.rng.seed = 5
	_hit(_p, foe, 10.0, 4.0)
	_wait(1.0)
	_check("triplicate: a sure hit lands twice more at 140%", before - _hp(foe), 38.0, 0.5)

	_give(_p, {"surprise_inspection": 1})
	_wait(0.5)
	_check("surprise_inspection: stunned, five stamps", [_stacks(foe, "stun") > 0, _stacks(foe, "filed")], [true, 5])
	_cure(foe)

	_give(_p, {"eviction_notice": 1})
	before = _hp(foe)
	_use(DASH)
	_check("eviction_notice: a dash is no notice", _hp(foe), before)
	_use(_spell)
	_check("... an ability is: 160, three stamps, and out", [before - _hp(foe) > 155.0 * _resisted(foe), _stacks(foe, "filed"),
		_world.enemies.tossed[foe.id] > 0], [true, 3, true])
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"scapegoat": 1})
	before = _hp(foe)
	_check("scapegoat: 35 of 100 reach the hero", _struck(_p, foe, 100.0), 35.0, 0.5)
	_check("... and the nearest pays 2000% of the rest", (before - _hp(foe)) / _resisted(foe), 1300.0, 15.0)

	_check("trade_union: 10% for each common copy", _stat({"trade_union": 1, "tea_break": 3, "case_closed": 2}, "damage_pct"), 30.0, 0.01)
	_check("... 30 of them at most", _stat({"trade_union": 1, "tea_break": 50}, "damage_pct"), 300.0, 0.01)
	_check("... 15% with the second", _stat({"trade_union": 2, "tea_break": 2}, "damage_pct"), 30.0, 0.01)


# --- Sideshow ----------------------------------------------------------------

func _check_slapstick() -> void:
	_give(_p, {"banana_peel": 1})
	_p.position = Vector3(0.0, _world.level.height_at(0.0, 0.0), 0.0)
	_world.events.clear()
	_use(DASH)
	_check("banana_peel: one lies there", _sent("banana_peel"), 1)
	_wait(1.0)
	var foe := _enemy(Vector3(0.3, 0.0, 0.0))
	var second := _enemy(Vector3(-0.3, 0.0, 0.0))
	var whole := _hp(foe) + _hp(second)
	_wait(0.6)
	_check("... one enemy slips on it, once", [_world.enemies.tossed[foe.id] > 0, _world.enemies.tossed[second.id] > 0].count(true), 1)
	_check("... it hurts, and the peel is gone", [whole - _hp(foe) - _hp(second) > 0.0, _sent("banana_gone")], [true, 1])
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"big_shoe": 1})
	var before := _hp(foe)
	_hit(_p, foe, 10.0, 1.0)
	_check("big_shoe: a kick, 260% more", [_world.enemies.tossed[foe.id] > 0, snappedf(before - _hp(foe), 0.1)], [true, 36.0])
	_give(_p, {"heckler": 1})
	_check("heckler: 80% more to who is off his feet", _hit(_p, foe, 10.0, 0.0), 18.0, 0.1)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"magic_hat": 2})
	_world.events.clear()
	before = _hp(foe)
	_use(_spell)
	_check("magic_hat: two doves", _sent("seeker_soul"), 2)
	_wait(2.0)
	_check("... 18 each", (before - _hp(foe)) / _resisted(foe), 36.0, 0.5)

	_give(_p, {"trampoline": 1})
	_fall(1.0)
	_check("trampoline: 22% after the landing", _hit(_p, foe, 100.0, 0.0), 122.0, 0.5)
	_wait(4.2)
	_check("... for four seconds", _hit(_p, foe, 100.0, 0.0), 100.0, 0.5)

	_give(_p, {"domino": 5})
	before = _hp(foe)
	_slay(1, Vector3(1.0, 0.0, 4.0))
	_check("domino: a sure one topples the neighbour", [_world.enemies.tossed[foe.id] > 0, before > _hp(foe)], [true, true])
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	var other := _enemy(Vector3(1.5, 0.0, 4.0))
	_give(_p, {"juggler": 1})
	for i in 7:
		_hit(_p, foe if i % 2 else other, 1.0, 1.0)
	_check("juggler: 60% at most for changing targets", _hit(_p, foe, 100.0, 0.0), 160.0, 0.5)
	_wait(3.3)
	_check("... gone after a pause", _hit(_p, foe, 100.0, 0.0), 100.0, 0.5)


func _check_luck() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"rubber_duck": 100})
	_check("rubber_duck: 1000% when it squeaks", _hit(_p, foe, 10.0, 1.0), 110.0, 1.0)

	_give(_p, {"slot_machine": 25})
	_slay(1, Vector3(20.0, 0.0, 20.0))
	_check("slot_machine: a sure jackpot", [_own(_p, "grief"), _own(_p, "fervor")], [70, 14])

	_give(_p, {"twenty_sided": 1})
	var low := INF
	var high := 0.0
	for i in 200:
		var dealt := _hit(_p, foe, 100.0, 0.0)
		low = minf(low, dealt)
		high = maxf(high, dealt)
	_check("twenty_sided: from 17% to 340% more", [roundi(low), roundi(high)], [117, 440])

	_give(_p, {"wheel_of_fortune": 1})
	var gifts := {}
	for i in 40:
		_p.effects.clear()
		_p.clear_barriers()
		_world.enemies.tossed[foe.id] = 0
		_wait(0.5)
		gifts[[_own(_p, "grief") > 0, _own(_p, "fervor") > 0, _own(_p, "haste") > 0]] = true
		_world.run_time += 20.0
	_check("wheel_of_fortune: strength, hands, feet, and neither", gifts.size(), 4)


func _check_size() -> void:
	_check("strongman: 3.5% for each 1% of size", _stat({"strongman": 1, "stilts": 1}, "damage_pct"), 175.0, 0.01)
	_give(_p, {"cotton_candy": 1, "strongman": 1})
	var bare := float(_p.stats.damage_pct)
	_slay(4, Vector3(20.0, 0.0, 20.0))
	_check("cotton_candy: 1% a kill, and the strongman counts its size", float(_p.stats.damage_pct) - bare, 4.0 + 2.0 * 3.5, 0.01)
	_slay(60, Vector3(20.0, 0.0, 20.0))
	_check("... 60 kills at most", float(_p.stats.damage_pct) - bare, 60.0 + 30.0 * 3.5, 0.01)
	_new_planet()
	_check("... all gone on a new planet", float(_p.stats.damage_pct), bare, 0.01)


func _check_big_top() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 6.0))
	_give(_p, {"falling_piano": 1})
	_world.events.clear()
	var before := _hp(foe)
	_wait(0.5)
	_check("falling_piano: it is on its way", [_sent("falling_piano"), _hp(foe)], [1, before])
	_wait(1.0)
	_check("... and lands", (before - _hp(foe)) / _through(foe), 140.0, 2.0)

	_give(_p, {"rubber_chicken": 1})
	for i in 7:
		_hit(_p, foe, 10.0, 1.0)
	before = _hp(foe)
	_check("rubber_chicken: not the seventh", _world.enemies.tossed[foe.id], 0)
	_hit(_p, foe, 10.0, 1.0)
	_check("... the eighth", _world.enemies.tossed[foe.id] > 0, true)
	_wait(1.0)
	_check("... 200% where it lands", before - _hp(foe), 30.0, 0.5)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"flying_circus": 1})
	before = _hp(foe)
	_wait(0.5)
	_check("flying_circus: up", _world.enemies.hold_time[foe.id] > 0.0, true)
	_wait(2.5)
	_check("... and down: 140", (before - _hp(foe)) / _through(foe), 140.0, 1.0)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"ovation": 1})
	_slay(9, Vector3(20.0, 0.0, 20.0))
	_check("ovation: nine kills are too few", _hit(_p, foe, 100.0, 0.0), 100.0, 0.5)
	_slay(1, Vector3(20.0, 0.0, 20.0))
	_check("... the tenth brings the house down", [roundi(_hit(_p, foe, 100.0, 0.0)), _own(_p, "fervor")], [240, 12])
	_give(_p, {"tea_break": 1})
	_ovation_ends()


## A small buff that is renewed all the time does not hold a great one up.
func _ovation_ends() -> void:
	Effects.apply(_world, _ref(_p), _ref(_p), "fervor", 3.0, 1.0, 12)
	for i in 40:
		_wait(0.2)
		_p._step_effects(0.2)
	_check("tea_break: keeps its own 30%, not the ovation's 60%", _own(_p, "fervor"), 6)


## What a body loses by `what`.
func _loss(body: Dictionary, what: Callable) -> float:
	var before := _hp(body)
	what.call()
	return before - _hp(body)


# --- Clockwork ---------------------------------------------------------------

func _check_winding() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"wound_up": 2})
	for i in 10:
		_hit(_p, foe, 1.0, 1.0)
		_wait(1.0)
	_check("wound_up: 50% after ten seconds of blows", _own(_p, "fervor"), 10)
	_wait(2.0)
	_p.effects.clear()
	_wait(1.0)
	_check("... run down after a pause", _own(_p, "fervor"), 0)

	_give(_p, {"cold_start": 1})
	_check("cold_start: the first blow doubled", _hit(_p, foe, 10.0, 1.0), 20.0, 0.1)
	_check("... the second not", _hit(_p, foe, 10.0, 1.0), 10.0, 0.1)
	_wait(3.1)
	_check("... after a pause again", _hit(_p, foe, 10.0, 1.0), 20.0, 0.1)

	_give(_p, {"calendar": 1})
	_p.hp = 20.0
	_wait(1.0)
	_check("calendar: 30 health", _p.hp, 50.0, 0.1)
	_wait(5.0)
	_check("... not again at once", _p.hp, 50.0, 0.1)

	_give(_p, {"borrowed_minute": 1})
	_use(DASH)
	_check("borrowed_minute: 20% after a dash", _own(_p, "fervor"), 4)
	_give(_p, {"winding_key": 1})
	_open_chest(_p)
	_check("winding_key: 25% to hands and feet", [_own(_p, "fervor"), _own(_p, "haste")], [5, 5])

	_give(_p, {"stopped_watch": 1})
	_hit(_p, foe, 1.0, 1.0)
	_check("stopped_watch: right for once", _hit(_p, foe, 100.0, 1.0), 200.0, 0.5)
	_wait(4.2)
	_check("... for four seconds", _hit(_p, foe, 100.0, 1.0), 100.0, 0.5)


func _check_hours() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"metronome": 1})
	var strong := 0
	for i in 120:
		_wait(0.1)
		strong += int(_hit(_p, foe, 100.0, 0.0) > 150.0)
	_check("metronome: a third of the time", strong / 120.0, 1.0 / 3.0, 0.05)

	_give(_p, {"pendulum": 1})
	strong = 0
	var soft := 0
	for i in 160:
		_wait(0.1)
		_p.hp = 100.0
		strong += int(_hit(_p, foe, 100.0, 0.0) > 150.0)
		soft += int(_struck(_p, foe, 10.0) < 7.0)
	_check("pendulum: half forth, half back, never both", [absf(strong - 80.0) < 5.0, strong + soft], [true, 160])

	_give(_p, {"annual_rings": 1})
	_world.run_time = 60.0 * 10.0 + 1.0
	_check("annual_rings: 30% after ten minutes", _hit(_p, foe, 100.0, 0.0), 130.0, 0.5)
	_world.run_time = 60.0 * 90.0
	_check("... 90% at most", _hit(_p, foe, 100.0, 0.0), 190.0, 0.5)

	_give(_p, {"still_moment": 1})
	_struck(_p, foe, 1.0)
	_check("still_moment: not for a scratch", _stacks(foe, "freeze"), 0)
	_struck(_p, foe, float(_p.stats.max_health) * 0.7)
	_check("... below 40% everybody near freezes", _stacks(foe, "freeze") > 0, true)
	_cure(foe)

	var state: Array = [1, 0.0, 1]
	_give(_p, {"overwound": 1})
	_p.ability_state["ghost_grasp"] = state
	_check("overwound: nothing while all are ready", _hit(_p, foe, 100.0, 0.0), 100.0, 0.5)
	state[0] = 0
	state[1] = 5.0
	_check("... 36% while one is on its way", _hit(_p, foe, 100.0, 0.0), 136.0, 0.5)
	_give(_p, {"time_loan": 1})
	_p.ability_state["ghost_grasp"] = state
	_hit(_p, foe, 1.0, 1.0)
	_check("time_loan: 0.3 s sooner", float(state[1]), 4.7, 0.001)
	_p.ability_state.erase("ghost_grasp")


func _check_late() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"late_echo": 1})
	var before := _hp(foe)
	_hit(_p, foe, 10.0, 10.0)
	_wait(1.8)
	_check("late_echo: not yet", before - _hp(foe), 10.0, 0.1)
	_wait(0.4)
	_check("... 110% after two seconds", before - _hp(foe), 21.0, 0.1)

	_give(_p, {"deferred_blow": 1})
	before = _hp(foe)
	for i in 5:
		_hit(_p, foe, 100.0, 1.0)
	_wait(3.5)
	_check("deferred_blow: 13% of the sum", before - _hp(foe) - 500.0, 65.0 * _resisted(foe), 1.0)

	_give(_p, {"tomorrow": 1})
	before = _hp(foe)
	_hit(_p, foe, 100.0, 1.0)
	_wait(3.5)
	_check("tomorrow: not today", before - _hp(foe), 100.0, 0.5)
	_wait(1.0)
	_check("... 210% after four seconds", before - _hp(foe), 310.0, 1.0)
	_wait(5.0)
	_check("... and not once more", before - _hp(foe), 310.0, 1.0)
	var weak := _enemy(Vector3(1.0, 0.0, 4.0), 1.0)
	_world.enemies.hp[weak.id] = 5.0
	before = _hp(foe)
	_hit(_p, weak, 100.0, 1.0)
	_wait(4.5)
	_check("... what the dead are owed goes to the nearest", before - _hp(foe) > 0.0, true)

	_give(_p, {"cuckoo": 1})
	before = _hp(foe)
	_wait(2.5)
	_check("cuckoo: 28, 42, 56 and 70", (before - _hp(foe)) / _resisted(foe), 196.0, 1.0)


func _check_grand() -> void:
	_give(_p, {"perpetual_motion": 1})
	_slay(3, Vector3(20.0, 0.0, 20.0))
	_check("perpetual_motion: 6% a kill", _own(_p, "momentum"), 9)
	_slay(20, Vector3(20.0, 0.0, 20.0))
	_check("... 40% at most", _own(_p, "momentum"), 20)

	var foe := _enemy(Vector3(0.0, 0.0, 6.0))
	_give(_p, {"midnight": 1})
	_wait(0.5)
	_check("midnight: they freeze", _stacks(foe, "freeze") > 0, true)
	_check("... and take five times as much", _hit(_p, foe, 100.0, 0.0), 500.0, 2.0)
	_wait(12.0)
	_check("... for twelve seconds", _hit(_p, foe, 100.0, 0.0), 100.0, 0.5)
	_cure(foe)

	_check("watchmakers_hand: 3.9% for each 1% quicker", _stat({"watchmakers_hand": 1}, "damage_pct"), 35.0 * 3.9, 0.01)
	_check("... down to the stat's own floor", _stat({"watchmakers_hand": 1, "heat_sink": 20}, "damage_pct"), 75.0 * 3.9, 0.01)

	var casts := [0]
	var def: AbilityDef = Content.abilities[_spell]
	var real := def.use
	def.use = func(_w: World, _c: Dictionary, _s: int) -> void: casts[0] += 1
	_give(_p, {"repeater": 1})
	for i in 4:
		_use(_spell)
		_wait(0.6)
	def.use = real
	_check("repeater: two of four go off again", casts[0], 2)


# --- Looks and the crowd -----------------------------------------------------

func _check_prop_looks() -> void:
	var stage := Node3D.new()
	add_child(stage)
	for id: String in PropLooks.LOOKS.keys() + ["papers"]:
		_check("%s is drawn" % id, Fx.show(id, stage, {"position": Vector3.ZERO, "seconds": 3.0, "radius": 3.0, "key": 7, "sheets": 5,
			"color": Color.WHITE}) != null, true)
	var peel := stage.get_node_or_null("Peel_7")
	Fx.show("banana_gone", stage, {"position": Vector3.ZERO, "key": 7, "color": Color.WHITE})
	_check("the peel goes with the one who slipped", peel != null and peel.is_queued_for_deletion(), true)
	var stands := stage.get_children().filter(func(n: Node) -> bool: return n is CardLooks.Standing)
	for i in 240:
		for child: Node in stands:
			if not child.is_queued_for_deletion():
				child._process(1.0 / 60.0)
	_check("... the rest when their time is over", stands.filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()), [])
	stage.queue_free()


## Beside the packs that were there before: a pack of the new ones must not cost more than those did.
func _check_new_crowd() -> void:
	var plain := _crowd(["base"])
	var full := _crowd(["base"] + NEW_PACKS)
	for row: Array in [["stat cards only", plain], ["the new packs too", full]]:
		print("  300 enemies, 4 players, %s: %.1f ms a tick on average, %.1f at worst, %d kills" % [
			row[0], row[1].average, row[1].worst, row[1].kills])
	_check("the server keeps its tick with the new cards",
		full.median < 1000.0 / Engine.physics_ticks_per_second or full.median < plain.median * 4.0, true)
