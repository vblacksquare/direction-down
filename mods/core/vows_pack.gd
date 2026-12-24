extends RefCounted
## The vows pack: each card gives one thing and takes another. The price is a stat below zero, or said in the text (the
## value "price"). Every number is per copy or said to be fixed, and grows linearly.

const PACK := "vows"
const COLOR := Color("#b08a6a")


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# --- White ---
	_card(api, "vow_weight", "white", {"armor": 10.0, "move_speed_pct": -10.0})
	_card(api, "vow_fever", "white", {"attack_speed_pct": 30.0, "max_health": -20.0})
	_card(api, "vow_road", "white", {"move_speed_pct": 25.0, "armor": -5.0})
	_card(api, "vow_silence", "white", {"max_mana": -20.0}, {"damage_bonus": _silent, "ability": _spoke},
		{"bonus": [25.0, 25.0, "%"], "calm": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_hunger", "white", {"max_health": -15.0}, {"kill": _feed}, {"heal": [6.0, 6.0]})
	_card(api, "vow_distance", "white", {"damage_pct": -10.0}, {"damage_bonus": _far},
		{"bonus": [40.0, 40.0, "%"], "from": [14.0, 0.0, "UNIT_METRES"]})
	_card(api, "vow_closeness", "white", {"damage_pct": -10.0}, {"damage_bonus": _near},
		{"bonus": [40.0, 40.0, "%"], "within": [6.0, 0.0, "UNIT_METRES"]})
	# --- Green ---
	_card(api, "vow_glass", "green", {"damage_pct": 35.0, "max_health": -25.0})
	_card(api, "vow_blood", "green", {"lifesteal": 8.0, "spell_lifesteal": 8.0, "max_health": -30.0})
	_card(api, "vow_stillness", "green", {"move_speed_pct": -15.0}, {"damage_bonus": _still},
		{"bonus": [60.0, 60.0, "%"], "still": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_open_wound", "green", {"crit_chance": 25.0}, {"hit": _bleed}, {"price": [1.0, 1.0]})
	_card(api, "vow_poverty", "green", {}, {"damage_bonus": _poor}, {"bonus": [40.0, 40.0, "%"], "price": [40.0, 0.0]})
	# --- Red ---
	_card(api, "vow_luck", "red", {"luck": 1.0, "damage_pct": -15.0})
	_card(api, "vow_last_day", "red", {"damage_pct": 90.0, "max_health": -45.0})
	_card(api, "vow_storm", "red", {"armor": -8.0}, {"ability": _storm},
		{"damage": [80.0, 80.0], "most": [5.0, 0.0], "reach": [14.0, 0.0, "UNIT_METRES"]})


## Not for enemies: what a card takes was weighed against a hero.
static func _card(api: ModApi, id: String, rarity: String, stats: Dictionary, triggers: Dictionary = {},
		values: Dictionary = {}) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "stats": stats, "triggers": triggers, "values": values,
		"enemy_allowed": false})


static func _is_spell(t: ItemTriggers.Trigger) -> bool:
	var def: AbilityDef = Content.abilities.get(t.ability)
	return def != null and not def.movement and not def.weapon


static func _spoke(t: ItemTriggers.Trigger) -> void:
	if _is_spell(t):
		t.notes()["spoke"] = t.world.run_time


static func _silent(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.run_time - float(t.notes().get("spoke", -INF)) >= t.value("calm") else 0.0


static func _feed(t: ItemTriggers.Trigger) -> void:
	t.heal(t.value("heal"))


static func _gap(t: ItemTriggers.Trigger) -> float:
	return t.world.ref_pos(t.owner).distance_to(t.world.ref_pos(t.target))


static func _far(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if _gap(t) >= t.value("from") else 0.0


static func _near(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if _gap(t) <= t.value("within") else 0.0


static func _still(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.still_for() >= t.value("still") else 0.0


## A crit costs its owner blood, never the last point; those of a quick weak attack as seldom as its proc says.
static func _bleed(t: ItemTriggers.Trigger) -> void:
	if t.crits > 0 and t.is_player() and (t.coef >= 1.0 or t.world.rng.randf() < t.coef):
		var p: Player = t.world.players[t.owner.id]
		p.hp = maxf(p.hp - t.value("price"), 1.0)


static func _poor(t: ItemTriggers.Trigger) -> float:
	if not t.is_player():
		return 0.0
	var most := MapObjects.price(t.value("price"), t.world.difficulty)
	return t.value("bonus") / 100.0 if (t.world.players[t.owner.id] as Player).gold < most else 0.0


static func _storm(t: ItemTriggers.Trigger) -> void:
	if not _is_spell(t):
		return
	var at := t.world.ref_pos(t.owner)
	var bodies := t.foes(at, t.value("reach"), int(t.value("most")))
	t.arcs(at, bodies)
	for body in bodies:
		t.deal(body, t.value("damage"))
