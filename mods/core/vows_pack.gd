extends RefCounted
## The vows pack: each card gives one thing and takes another. The price is a stat below zero, or said in the text (the
## value "price"). Every number is per copy or said to be fixed, and grows linearly.

const CardKit := preload("card_kit.gd")

const PACK := "vows"
const COLOR := Color("#b08a6a")
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-2.md.
const POWER := {
	"vow_weight": 1.0, "vow_fever": 1.0, "vow_road": 1.0, "vow_silence": 1.0, "vow_hunger": 1.1,
	"vow_distance": 1.1, "vow_closeness": 1.0, "vow_fasting": 1.0, "vow_precision": 0.8, "vow_glass": 3.0,
	"vow_blood": 3.1, "vow_stillness": 5.9, "vow_open_wound": 3.0, "vow_poverty": 3.0, "vow_prayer": 2.7,
	"vow_mountain": 5.9, "vow_luck": 6.0, "vow_last_day": 6.0, "vow_storm": 6.0, "vow_hollow": 18.0,
	"vow_challenge": 18.2, "vow_ecstasy": 17.9, "vow_arena": 18.0
}
const RAPTURE := Color(1.0, 0.45, 0.75)
const WARD := Color(0.35, 0.7, 1.0)
const DUST := Color(0.9, 0.6, 0.35)
## Damage percent in one stack of Ecstasy and of the Arena: an effect holds 255 stacks at most.
const STEP := 5.0


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# One stack is STEP percent of damage; the pay comes after.
	api.effect({"id": "ecstasy", "color": RAPTURE, "priority": 4, "duration": 6.0, "max_stacks": 255,
		"stats": {"damage_pct": STEP, "move_speed_pct": STEP / 4.0}, "buff": true})
	api.effect({"id": "hangover", "color": Color(0.45, 0.42, 0.5), "priority": 4, "duration": 4.0,
		"stats": {"damage_pct": -30.0, "move_speed_pct": -20.0}, "buff": false})
	api.effect({"id": "arena", "color": DUST, "priority": 1, "duration": 1.0, "max_stacks": 255, "stats": {"damage_pct": STEP}, "buff": true})
	# --- White ---
	_card(api, "vow_weight", "white", {"armor": 7.0, "move_speed_pct": -10.0})
	_card(api, "vow_fever", "white", {"attack_speed_pct": 18.0, "max_health": -20.0})
	_card(api, "vow_road", "white", {"move_speed_pct": 32.0, "armor": -5.0})
	_card(api, "vow_silence", "white", {"max_mana": -20.0}, {"damage_bonus": _silent, "ability": _spoke},
		{"bonus": [60.0, 60.0, "%"], "calm": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_hunger", "white", {"max_health": -15.0}, {"kill": _feed}, {"heal": [4.0, 4.0]})
	_card(api, "vow_distance", "white", {"damage_pct": -10.0}, {"damage_bonus": _far},
		{"bonus": [50.0, 50.0, "%"], "from": [14.0, 0.0, "UNIT_METRES"]})
	_card(api, "vow_closeness", "white", {"damage_pct": -10.0}, {"damage_bonus": _near},
		{"bonus": [65.0, 65.0, "%"], "within": [6.0, 0.0, "UNIT_METRES"]})
	_card(api, "vow_fasting", "white", {"damage_pct": 13.0}, {"heal_bonus": _fasting}, {"price": [30.0, 30.0, "%"]})
	# Crit chance and crit damage multiply, so a later copy brings less crit damage and takes a little less.
	_card(api, "vow_precision", "white", {"crit_chance": 14.0, "crit_mult": 0.25, "damage_pct": -8.0}, {}, {},
		{"crit_mult": 0.05, "damage_pct": -7.0})
	# --- Green ---
	_card(api, "vow_glass", "green", {"damage_pct": 40.0, "max_health": -25.0})
	# Less health also lowers the end of lifesteal a second, so the price is small and only a third of it comes again.
	_card(api, "vow_blood", "green", {"damage_pct": 20.0, "lifesteal": 8.0, "spell_lifesteal": 8.0, "max_health": -15.0},
		{}, {}, {"max_health": -5.0})
	_card(api, "vow_stillness", "epic", {"move_speed_pct": -15.0, "max_health": 50.0}, {"damage_bonus": _still},
		{"bonus": [250.0, 250.0, "%"], "still": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_open_wound", "green", {"crit_chance": 33.0}, {"hit": _bleed}, {"price": [1.0, 1.0]})
	_card(api, "vow_poverty", "green", {}, {"damage_bonus": _poor}, {"bonus": [60.0, 60.0, "%"], "price": [40.0, 0.0]},
		{}, {"gold_values": ["price"]})
	_card(api, "vow_prayer", "green", {"cooldown_pct": -37.5, "attack_speed_pct": -20.0})
	_card(api, "vow_mountain", "epic", {"max_health": 170.0, "size_pct": 15.0, "move_speed_pct": -12.0})
	# --- Red ---
	_card(api, "vow_luck", "epic", {"luck": 1.75, "damage_pct": -15.0})
	_card(api, "vow_last_day", "epic", {"damage_pct": 78.0, "max_health": -45.0})
	_card(api, "vow_storm", "epic", {"armor": -8.0}, {"ability": _storm},
		{"damage": [56.0, 56.0], "most": [5.0, 0.0], "reach": [14.0, 0.0, "UNIT_METRES"]})
	_card(api, "vow_hollow", "red", {"max_health": -50.0, "armor": 24.0, "damage_pct": 100.0}, {"tick": _hollow, "hurt": _hollow_hurt},
		{"barrier": [120.0, 60.0], "calm": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_challenge", "red", {}, {"loot": _challenge, "tick": _challenge_won},
		{"foes": [3.0, 0.0], "cards": [4.0, 4.0, "", 8.0], "wait": [220.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_ecstasy", "red", {}, {"ability": _rapture, "tick": _sobered},
		{"bonus": [260.0, 260.0, "%"], "speed": [65.0, 65.0, "%"], "time": [12.0, 0.0, "UNIT_SECONDS"], "price": [30.0, 0.0, "%"],
			"after": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "vow_arena", "red", {}, {"tick": _arena},
		{"bonus": [290.0, 290.0, "%"], "price": [35.0, 0.0, "%"], "radius": [11.0, 0.0, "UNIT_METRES"], "time": [16.0, 0.0, "UNIT_SECONDS"],
			"wait": [20.0, 0.0, "UNIT_SECONDS"]})


## Not for enemies: what a card takes was weighed against a hero.
static func _card(api: ModApi, id: String, rarity: String, stats: Dictionary, triggers: Dictionary = {},
		values: Dictionary = {}, growth: Dictionary = {}, extra: Dictionary = {}) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "stats": stats, "triggers": triggers, "values": values,
		"growth": growth, "enemy_allowed": false, "power": POWER.get(id, -1.0)}.merged(extra))


static func _spoke(t: ItemTriggers.Trigger) -> void:
	if CardKit.is_spell(t):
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
	var most := MapObjects.card_gold(t.value("price"), t.world)
	return t.value("bonus") / 100.0 if (t.world.players[t.owner.id] as Player).gold < most else 0.0


static func _storm(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t):
		return
	var at := t.world.ref_pos(t.owner)
	var bodies := t.foes(at, t.value("reach"), int(t.value("most")))
	t.arcs(at, bodies)
	for body in bodies:
		t.deal(body, t.value("damage"))


# --- The later cards ---------------------------------------------------------

static func _fasting(t: ItemTriggers.Trigger) -> float:
	return -t.value("price") / 100.0


static func _hollow_hurt(t: ItemTriggers.Trigger) -> void:
	t.notes()["hurt"] = t.world.run_time


## The shell in the place of the flesh: whole again after a short calm, and kept so.
static func _hollow(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if t.world.run_time - float(notes.get("hurt", -INF)) < t.value("calm") or not CardKit.rested(t, "beat", 1.0):
		return
	if Barriers.amount(t.world, t.owner, "any") < t.value("barrier") * 0.5:
		t.show("burst", t.world.ref_pos(t.owner), {"kind": "shield", "color": WARD})
	t.barrier(t.value("barrier"), 20.0, t.value("barrier"))


## The chest calls its guards, one of them an elite; when all have fallen it gives once more.
static func _challenge(t: ItemTriggers.Trigger) -> void:
	var def: MapObjectDef = Content.map_objects.get(t.loot.get("def_id", ""))
	var rarities: Dictionary = t.loot.get("rarities", {})
	if def == null or rarities.is_empty() or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var codes: Array = []
	var turn := t.world.rng.randf() * TAU
	for k in int(t.value("foes")):
		var a := turn + TAU * k / t.value("foes")
		var spot := t.position + Vector3(cos(a), 0.0, sin(a)) * 6.0
		spot.y = t.world.level.height_at(spot.x, spot.z)
		var slot := t.world.director.call_one(spot, k == 0)
		if slot >= 0:
			codes.append(t.world.encode_ref({"kind": "enemy", "id": slot}))
	if codes.is_empty():
		return
	t.show("shockwave", t.position, {"radius": 7.0, "color": DUST, "duration": 2.5})
	t.world.push_event(["msg", t.owner.id, "HUD_VOW_CHALLENGE"])
	(t.notes().get_or_add("called", []) as Array).append({"codes": codes, "at": t.position, "tier": def.roll_tier, "rarities": rarities})


static func _challenge_won(t: ItemTriggers.Trigger) -> void:
	var called: Array = t.notes().get("called", [])
	for one: Dictionary in called.duplicate():
		if one.codes.any(func(code: int) -> bool: return t.world.ref_alive(t.world.decode_ref(code))):
			continue
		called.erase(one)
		var p := CardKit.player(t)
		for k in int(t.value("cards")):
			var id := t.world.objects.roll_item(one.tier, one.rarities, [], p)
			if id != "":
				t.world.pickups.launch(id, one.at, p)


static func _rapture(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t) or not CardKit.rested(t, "rest", t.value("time") + t.value("after")):
		return
	t.notes()["until"] = t.world.run_time + t.value("time")
	t.buff("ecstasy", roundi(t.value("bonus") / STEP), t.value("time"))
	t.show("shockwave", t.world.ref_pos(t.owner), {"radius": 3.5, "color": RAPTURE, "duration": 1.6})


static func _sobered(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if notes.has("until") and t.world.run_time >= float(notes.until):
		notes.erase("until")
		Effects.apply(t.world, t.owner, t.owner, "hangover", t.value("after"), 1.0, 1, t.item.id)


## A ring for a fair fight: everybody inside strikes harder, whoever he is.
static func _arena(t: ItemTriggers.Trigger) -> void:
	if not t.is_player():
		return
	var notes := t.notes()
	var now := t.world.run_time
	if now >= float(notes.get("until", 0.0)):
		var here := t.world.ref_pos(t.owner)
		if t.foes(here, t.value("radius") * 1.5, 1).is_empty() or not CardKit.rested(t, "rest", t.value("wait")):
			return
		notes["until"] = now + t.value("time")
		notes["at"] = CardKit.player(t).position
		t.show("arena", notes.at, {"important": true, "radius": t.value("radius"), "seconds": t.value("time"), "color": DUST})
	for friend in t.friends(notes.at, t.value("radius")):
		CardKit.keep(t, friend, "arena", roundi(t.value("bonus") / STEP), 0.6)
	for body in t.foes(notes.at, t.value("radius"), 32):
		CardKit.keep(t, body, "arena", roundi(t.value("price") / STEP), 0.6)
