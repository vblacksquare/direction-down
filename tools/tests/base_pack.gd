extends Node
## The base pack: every card only raises stats, has its texts and icon, and comes from chests; luck; how often
## the director gives enemies cards of each rarity. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/base_pack.gd

const ROLLS := 20000

## Stats a card betters by lowering them.
const LESS_IS_MORE := ["cooldown_pct", "mana_cost_pct"]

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
	_check_luck()
	_check_enemy_rolls()
	print("[test] base_pack: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_cards() -> void:
	var cards := Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack == "base" and not d.archived)
	var raised := {}
	var per_rarity := {}
	for def: ItemDef in cards:
		per_rarity[def.rarity] = int(per_rarity.get(def.rarity, 0)) + 1
		var wrong: Array = []
		for key: String in [def.name_key, def.short_key, def.lore_key]:
			if Describe.t(key) == key:
				wrong.append(key)
		if HudStyle.icon(def.mod_id, def.id) == null:
			wrong.append("icon")
		# Those with numbers of their own make one stat out of another (BasePack._link): bigger_packs has them.
		if def.stats.is_empty() and def.values.is_empty() or def.ability != "" or not def.triggers.is_empty():
			wrong.append("not a plain stat card")
		if not def.chest_allowed:
			wrong.append("not in chests")
		for stat: String in def.stats:
			raised[stat] = true
			if not Content.stats.has(stat) or float(def.stats[stat]) * (-1.0 if stat in LESS_IS_MORE else 1.0) <= 0.0:
				wrong.append(stat)
		var text := Describe.item(def, 3)
		for stat_id: String in def.stats:
			var stat: StatDef = Content.stats[stat_id]
			for amount: float in [def.gain(stat_id, 3), def.gain(stat_id, 3) - def.gain(stat_id, 2)]:
				if not stat.flag and Describe.amount(amount, stat.unit, true) not in text:
					wrong.append("the text lacks %s %s" % [stat_id, amount])
		for stacks: int in [1, 3]:
			var short := Describe.short(def, stacks)
			if def.values.is_empty() and not short.begins_with(Describe.t(def.short_key)) or "{" in short:
				wrong.append("no short phrase")
			for stat_id: String in def.stats:
				var stat: StatDef = Content.stats[stat_id]
				var gain := "%s %s" % [Describe.label(stat.name_key, stat_id),
					Describe.amount(def.gain(stat_id, stacks) - def.gain(stat_id, stacks - 1), stat.unit, true)]
				if gain not in short:
					wrong.append("the short text lacks %s" % gain)
		_check(def.id, wrong, [])
	_check("the short text of a first copy", Describe.short(Content.items.combat_stimulant, 1),
		"Вы быстрее двигаетесь и атакуете.\nБонус скорости атаки +22% · Бонус скорости +11%")
	_check("... of a third one, with the sum", Describe.short(Content.items.power_cell, 3),
		"Весь ваш урон выше.\nБонус урона +10% (всего +30%)")
	_check("cards per rarity", per_rarity, {"white": 8, "green": 6, "epic": 5, "red": 4})
	var archived := Content.items.values().filter(func(d: ItemDef) -> bool: return d.pack == "base" and d.archived)
	_check("the archived cards are still there", archived.size(), 9)
	_check("... nothing gives them", archived.filter(func(d: ItemDef) -> bool: return d.chest_allowed or d.enemy_allowed), [])
	_check("... no list shows them", ItemBrowser.items_of("base").filter(func(d: ItemDef) -> bool: return d.archived), [])
	_check("... and they work for whoever has one", StatBlock.compute({}, {"star_reactor": 1}).damage_pct, 40.0)
	var loose := Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.pack == "" and (d.chest_allowed or d.enemy_allowed)).map(func(d: ItemDef) -> String: return d.id)
	_check("no item to be found is outside a pack", loose, [])
	var sharp := Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.enemy_allowed and d.stats.has("crit_mult")).map(func(d: ItemDef) -> String: return d.id)
	_check("enemies are given no crit multiplier", sharp, [])
	for stat: String in ["max_health", "armor", "damage_pct", "attack_speed_pct", "crit_chance", "crit_mult", "luck", "lifesteal", "move_speed_pct"]:
		_check("a card raises %s" % stat, raised.has(stat), true)
	_check("the pack has a name", Content.pack_name(cards[0]), "Базовый пак")


func _check_luck() -> void:
	_check("no luck changes nothing", Combat.lucky_chance(0.1, 0.0), 0.1, 0.0001)
	_check("1 luck is a second try", Combat.lucky_chance(0.1, 1.0), 0.19, 0.0001)
	_check("a fraction counts in part", Combat.lucky_chance(0.1, 0.3), 0.128, 0.001)
	_check("never above certain", Combat.lucky_chance(1.5, 3.0), 1.0)
	_check("luck never makes the impossible happen", Combat.lucky_chance(0.0, 5.0), 0.0)
	var p := _world._create_player(1, "T1", false, Vector3.ZERO)
	p.items = {"fate_core": 1, "targeting_module": 5}
	p.recompute_stats()
	var target := {"kind": "enemy", "id": _world.enemies.spawn("golem", Vector3(0.0, 0.0, 20.0), {}, 100000.0)}
	var crits := 0
	for i in 2000:
		crits += Combat.deal(_world, {"kind": "player", "id": 1}, target, 1.0, "physical").crits
	_check("50% crit with 1.4 luck crits 81 times of 100", crits / 2000.0, Combat.lucky_chance(0.5, 1.4), 0.05)


func _check_enemy_rolls() -> void:
	var pool := Content.items.values().filter(func(d: ItemDef) -> bool: return d.enemy_allowed)
	# No legendary card is for enemies: its weight goes to the rarities they do have.
	_check("enemies are given no legendary card", pool.filter(func(d: ItemDef) -> bool: return d.rarity == "red"), [])
	var got := {"white": 0, "green": 0, "epic": 0}
	var total := 0.0
	for id: String in got:
		total += (Content.rarities[id] as RarityDef).weight
	for i in ROLLS:
		var rarity: String = _world.director._roll_item(pool).rarity
		got[rarity] = int(got.get(rarity, 0)) + 1
	for id: String in got:
		_check("enemies get %s cards by its weight" % id, float(got[id]) / ROLLS,
			(Content.rarities[id] as RarityDef).weight / total, 0.015)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
