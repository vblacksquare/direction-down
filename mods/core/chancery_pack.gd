extends RefCounted
## The chancery pack: the Commission wages war on paper. Hits stamp whoever they reach, and a file thick enough is closed
## together with its owner; gold, insurance and other people's blame do the rest. Every number is per copy or said to be
## fixed, and grows linearly.

const CardKit := preload("card_kit.gd")
const BrinkPack := preload("brink_pack.gd")

const PACK := "chancery"
const COLOR := Color(0.72, 0.74, 0.55)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-3.md.
const POWER := {
	"rubber_stamp": 0.9, "late_fee": 1.0, "carbon_copy": 1.0, "sick_leave": 1.0, "tea_break": 1.0,
	"insurance_policy": 1.0, "queue_ticket": 1.0, "counterclaim": 1.1, "overtime": 1.1, "case_closed": 3.1,
	"gold_reserve": 3.0, "collective_liability": 3.1, "tax_refund": 3.1, "performance_review": 2.9,
	"triplicate": 6.0, "writ_of_execution": 5.8, "golden_parachute": 5.8, "surprise_inspection": 5.8,
	"confiscation": 6.0, "commissioners_seal": 16.8, "eviction_notice": 17.1, "scapegoat": 17.1, "trade_union": 17.0
}

const INK := Color(0.85, 0.2, 0.22)
const PAPER := Color(0.93, 0.9, 0.8)
const GOLD := Color(1.0, 0.78, 0.35)

## The stamp: each takes so many percent off both resistances of whoever carries it, for everybody who hits him.
const STAMP := "filed"
const STAMP_WEIGHT := 3.0
const MOST_STAMPS := 15
const UNION := "trade_union"
const SEIZED := "confiscation"
## What is confiscated, by the rarity's weight: as in a lost parcel.
const SEIZED_ODDS := {"white": 455.0 / 6.0, "green": 50.0 / 3.0, "epic": 20.0 / 3.0, "red": 5.0 / 6.0}
## The most bodies the late fee keeps count of before it forgets the dead.
const MOST_DEBTORS := 64


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": STAMP, "color": INK, "priority": 4, "tint": 0.35, "duration": 20.0, "max_stacks": MOST_STAMPS,
		"physical_resist": -STAMP_WEIGHT, "magic_resist": -STAMP_WEIGHT, "buff": false})
	# --- White ---
	_card(api, "rubber_stamp", "white", {"hit": _stamped}, {"stamps": [1.0, 1.0]}, {"hit_effects": {STAMP: 1}})
	_card(api, "late_fee", "white", {"hit": _fee_noted, "damage_bonus": _fee},
		{"bonus": [50.0, 50.0, "%"], "after": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "carbon_copy", "white", {"kill": _copied},
		{"stamps": [4.0, 4.0], "reach": [10.0, 0.0, "UNIT_METRES"]})
	_card(api, "sick_leave", "white", {"hit": _worked, "ability": _worked, "tick": _on_leave},
		{"heal": [5.0, 5.0, "UNIT_PER_SECOND"], "calm": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "tea_break", "white", {"tick": _tea},
		{"speed": [30.0, 30.0, "%"], "still": [1.0, 0.0, "UNIT_SECONDS"], "time": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "insurance_policy", "white", {"hurt": _insured},
		{"below": [35.0, 0.0, "%"], "gold": [5.0, 5.0], "barrier": [30.0, 30.0], "time": [8.0, 0.0, "UNIT_SECONDS"],
			"wait": [60.0, 0.0, "UNIT_SECONDS"]}, {"gold_values": ["gold"]})
	_card(api, "queue_ticket", "white", {"tick": _called, "damage_bonus": _next_in_line}, {"bonus": [22.0, 22.0, "%"]})
	_card(api, "counterclaim", "white", {"hurt": _counterclaim},
		{"time": [0.4, 0.4, "UNIT_SECONDS"], "stamps": [3.0, 0.0], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "overtime", "white", {"tick": _clocked_in, "damage_bonus": _overtime},
		{"bonus": [3.0, 3.0, "%"], "most": [10.0, 0.0]})
	# --- Green ---
	_card(api, "case_closed", "green", {"hit": _closed},
		{"need": [5.0, 0.0], "share": [700.0, 700.0, "%"], "stamps": [1.0, 0.0]}, {"hit_effects": {STAMP: 1}})
	_card(api, "gold_reserve", "green", {"damage_bonus": _reserve},
		{"bonus": [8.0, 8.0, "%"], "per": [10.0, 0.0], "cap": [60.0, 60.0, "%"]}, {"gold_values": ["per"]})
	_card(api, "collective_liability", "green", {"hit": _suspected, "kill": _liable},
		{"chance": [50.0, 0.0, "%"], "damage": [11.0, 11.0], "most": [4.0, 0.0], "reach": [10.0, 0.0, "UNIT_METRES"]},
		{"hit_effects": {STAMP: 1}})
	_card(api, "tax_refund", "green", {"loot": _refund}, {"chance": [7.0, 7.0, "%"]})
	_card(api, "performance_review", "green", {"kill": _plan_kill, "tick": _plan_due, "damage_bonus": _plan_met},
		{"kills": [8.0, 0.0], "time": [30.0, 0.0, "UNIT_SECONDS"], "bonus": [42.0, 42.0, "%"]})
	# --- Epic ---
	_card(api, "triplicate", "epic", {"hit": _triplicate},
		{"chance": [25.0, 0.0, "%"], "copies": [2.0, 0.0], "share": [140.0, 140.0, "%"], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "writ_of_execution", "epic", {"hit": _writ},
		{"below": [15.0, 15.0, "%"], "cap": [50.0, 0.0, "%"], "stamps": [1.0, 0.0]}, {"hit_effects": {STAMP: 1}})
	_card(api, "golden_parachute", "epic", {"dying": _parachute},
		{"gold": [60.0, 0.0], "health": [40.0, 40.0, "%", 100.0], "safe": [2.0, 0.0, "UNIT_SECONDS"],
			"wait": [240.0, 0.0, "UNIT_SECONDS"]}, {"gold_values": ["gold"]})
	_card(api, "surprise_inspection", "epic", {"tick": _inspection},
		{"time": [0.9, 0.9, "UNIT_SECONDS"], "stamps": [5.0, 0.0], "radius": [14.0, 0.0, "UNIT_METRES"],
			"wait": [30.0, 0.0, "UNIT_SECONDS"]})
	_card(api, SEIZED, "epic", {"kill": _seized}, {"kills": [60.0, 0.0], "cards": [1.0, 1.0]})
	# --- Red ---
	_card(api, "commissioners_seal", "red", {"hit": _stamped, "damage_bonus": _sealed},
		{"stamps": [3.0, 0.0], "bonus": [45.0, 45.0, "%"], "most": [8.0, 0.0]}, {"hit_effects": {STAMP: 3}})
	_card(api, "eviction_notice", "red", {"ability": _evicted},
		{"damage": [160.0, 160.0], "stamps": [3.0, 0.0], "radius": [9.0, 0.0, "UNIT_METRES"], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	# The share stays what it is: only what comes back and the health grow.
	_card(api, "scapegoat", "red", {"guard": _blamed, "hurt": _passed_on},
		{"share": [65.0, 0.0, "%"], "back": [2000.0, 2000.0, "%"], "reach": [20.0, 0.0, "UNIT_METRES"]},
		{"stats": {"max_health": 60.0}})
	_card(api, UNION, "red", {}, {"bonus": [10.0, 5.0, "%"], "health": [5.0, 5.0], "most": [30.0, 0.0]})
	# After other handlers, as the base pack's links.
	api.on("stats.compute", _union, 100)


## Not for enemies: none of it was weighed for them.
static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


## Stamps a body; it is no damage and asks for no chance.
static func _stamp(t: ItemTriggers.Trigger, body: Dictionary, stamps: int) -> void:
	if stamps > 0 and t.world.ref_alive(body):
		Effects.apply(t.world, t.owner, body, STAMP, -1.0, 1.0, stamps, t.item.id)


# --- White -------------------------------------------------------------------

static func _stamped(t: ItemTriggers.Trigger) -> void:
	if not t.killed:
		_stamp(t, t.target, t.times(t.coef) * int(t.value("stamps")))


static func _fee_noted(t: ItemTriggers.Trigger) -> void:
	var since: Dictionary = t.notes().get_or_add("since", {})
	var code := t.world.encode_ref(t.target)
	if since.has(code) or t.killed:
		return
	if since.size() >= MOST_DEBTORS:
		for other: int in since.keys():
			if not t.world.ref_alive(t.world.decode_ref(other)):
				since.erase(other)
	since[code] = t.world.run_time


static func _fee(t: ItemTriggers.Trigger) -> float:
	var since := float((t.notes().get("since", {}) as Dictionary).get(t.world.encode_ref(t.target), INF))
	return t.value("bonus") / 100.0 if t.world.run_time - since >= t.value("after") else 0.0


static func _copied(t: ItemTriggers.Trigger) -> void:
	for body in CardKit.nearest(t, t.position, t.value("reach"), 1):
		_stamp(t, body, int(t.value("stamps")))
		t.show("papers", t.world.ref_pos(body), {"color": PAPER, "sheets": 4})


static func _worked(t: ItemTriggers.Trigger) -> void:
	t.notes()["worked"] = t.world.run_time


static func _on_leave(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time - float(t.notes().get("worked", -INF)) >= t.value("calm") and t.health_share() < 1.0:
		t.heal(t.value("heal") * ItemTriggers.TICK)


static func _tea(t: ItemTriggers.Trigger) -> void:
	if t.still_for() >= t.value("still"):
		t.buff("fervor", roundi(t.value("speed") / BrinkPack.STEP), t.value("time"))


static func _insured(t: ItemTriggers.Trigger) -> void:
	if t.health_share() >= t.value("below") / 100.0 or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	t.pay(t.value("gold"), at)
	t.barrier(t.value("barrier"), t.value("time"), t.value("barrier"))
	t.show("papers", at, {"color": PAPER, "sheets": 6})


## Whose turn it is: looked up a few times a second, not at every blow.
static func _called(t: ItemTriggers.Trigger) -> void:
	var near := CardKit.nearest(t, t.world.ref_pos(t.owner), 40.0, 1)
	t.notes()["turn"] = t.world.encode_ref(near[0]) if not near.is_empty() else 0


static func _next_in_line(t: ItemTriggers.Trigger) -> float:
	var turn := int(t.notes().get("turn", 0))
	return t.value("bonus") / 100.0 if turn != 0 and turn == t.world.encode_ref(t.target) else 0.0


static func _counterclaim(t: ItemTriggers.Trigger) -> void:
	if not t.world.ref_alive(t.target) or not t.triggers.ready(t, t.value("wait")):
		return
	t.show("papers", t.world.ref_pos(t.target), {"color": PAPER, "sheets": 5})
	Effects.apply(t.world, t.owner, t.target, "stun", t.value("time"), 1.0, 1, t.item.id)
	_stamp(t, t.target, int(t.value("stamps")))


static func _clocked_in(t: ItemTriggers.Trigger) -> void:
	t.notes().get_or_add("since", t.world.run_time)


static func _overtime(t: ItemTriggers.Trigger) -> float:
	var minutes := (t.world.run_time - float(t.notes().get("since", t.world.run_time))) / 60.0
	return t.value("bonus") / 100.0 * minf(floorf(minutes), t.value("most"))


# --- Green -------------------------------------------------------------------

## The blow that finds the file thick enough closes it. A quick weak attack closes it as hard as a slow one.
static func _closed(t: ItemTriggers.Trigger) -> void:
	if t.killed:
		return
	if Effects.stacks(t.world, t.target, STAMP) < int(t.value("need")):
		_stamp(t, t.target, t.times(t.coef) * int(t.value("stamps")))
		return
	CardKit.shake_off(t, t.target, STAMP)
	var at := t.world.ref_pos(t.target)
	t.show("papers", at, {"color": PAPER, "sheets": 12})
	t.show("impact", at, {"color": INK, "dir": Vector3.DOWN})
	t.deal_share(t.target, t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0))


static func _reserve(t: ItemTriggers.Trigger) -> float:
	var p := CardKit.player(t)
	if p == null:
		return 0.0
	var per := maxf(MapObjects.card_gold(t.value("per"), t.world), 1.0)
	return minf(floorf(p.gold / per) * t.value("bonus"), t.value("cap")) / 100.0


static func _suspected(t: ItemTriggers.Trigger) -> void:
	if not t.killed:
		_stamp(t, t.target, t.times(t.value("chance") / 100.0 * t.coef))


## Those near the dead answer for him, by the thickness of his file.
static func _liable(t: ItemTriggers.Trigger) -> void:
	var stamps := int(t.victim_effects.get(STAMP, 0))
	if stamps <= 0 or t.chain >= ItemTriggers.MAX_CHAIN:
		return
	var bodies := CardKit.nearest(t, t.position, t.value("reach"), int(t.value("most")))
	if bodies.is_empty():
		return
	t.show("shards", t.position + Vector3.UP, {"color": INK,
		"targets": bodies.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b))})
	for body in bodies:
		t.deal(body, t.value("damage") * stamps)


## The price of the chest back, as it was paid; of a chest only, and in gold.
static func _refund(t: ItemTriggers.Trigger) -> void:
	var def: MapObjectDef = Content.map_objects.get(t.loot.get("def_id", ""))
	if def == null or def.mark != "chest" or def.currency != "":
		return
	var cost := float(t.loot.get("cost", 0.0))
	if cost <= 0.0 or t.times(t.value("chance") / 100.0) == 0:
		return
	# pay() counts in the gold of the first planet.
	t.pay(cost * 1000.0 / maxf(MapObjects.card_gold(1000.0, t.world), 0.1), t.position)
	t.show("papers", t.position, {"color": PAPER, "sheets": 8})


static func _plan_kill(t: ItemTriggers.Trigger) -> void:
	t.notes()["done"] = int(t.notes().get("done", 0)) + 1


## A new term begins; the last one is judged.
static func _plan_due(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	if now < float(notes.get_or_add("due", now + t.value("time"))):
		return
	notes["due"] = now + t.value("time")
	if int(notes.get("done", 0)) >= int(t.value("kills")):
		notes["until"] = notes.due
		t.show("burst", t.world.ref_pos(t.owner), {"color": GOLD})
	notes["done"] = 0


static func _plan_met(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.run_time < float(t.notes().get("until", 0.0)) else 0.0


# --- Epic --------------------------------------------------------------------

static func _triplicate(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	for k in int(t.value("copies")):
		CardKit.echo(t, t.value("share") / 100.0, 0.25 * (k + 1), t.value("reach"), PAPER)


## Every stamp raises the line below which the writ is carried out; a boss is above the law.
static func _writ(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.target.kind != "enemy":
		return
	_stamp(t, t.target, t.times(t.coef) * int(t.value("stamps")))
	var e := t.world.enemies
	if not e.defs[e.etype[t.target.id]].boss.is_empty():
		return
	var line := minf(t.value("below") * Effects.stacks(t.world, t.target, STAMP), t.value("cap")) / 100.0
	if t.health_share_of(t.target) <= line:
		t.show("papers", t.world.ref_pos(t.target), {"color": PAPER, "sheets": 8})
		t.deal(t.target, e.hp[t.target.id] * 2.0 + 1.0, "pure")


## Death is put off for a fee; who cannot pay it dies like everybody.
static func _parachute(t: ItemTriggers.Trigger) -> bool:
	var p := CardKit.player(t)
	var fee := MapObjects.card_gold(t.value("gold"), t.world)
	if p == null or p.gold < fee or not t.triggers.ready(t, t.value("wait")):
		return false
	p.gold -= fee
	t.hp = float(p.stats.max_health) * t.value("health") / 100.0
	p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), t.value("safe"))
	t.show("shockwave", p.position, {"radius": 5.0, "color": GOLD, "duration": 2.0})
	t.show("papers", p.middle(), {"color": GOLD, "sheets": 14})
	return true


static func _inspection(t: ItemTriggers.Trigger) -> void:
	var at := t.world.ref_pos(t.owner)
	var bodies := t.foes(at, t.value("radius"), 32)
	if bodies.is_empty() or not t.triggers.ready(t, t.value("wait")):
		return
	t.show("shockwave", at, {"radius": t.value("radius"), "color": INK, "duration": 1.6})
	for body in bodies:
		Effects.apply(t.world, t.owner, body, "stun", t.value("time"), 1.0, 1, t.item.id)
		_stamp(t, body, int(t.value("stamps")))
		t.show("papers", t.world.ref_pos(body), {"color": PAPER, "sheets": 4})


static func _seized(t: ItemTriggers.Trigger) -> void:
	if t.triggers.count(t) % int(t.value("kills")) != 0:
		return
	var p := CardKit.player(t)
	for k in int(t.value("cards")):
		var id := t.world.objects.roll_item("", SEIZED_ODDS, [SEIZED], p)
		if id != "":
			t.world.pickups.launch(id, t.position, p)
	t.show("papers", t.position, {"color": PAPER, "sheets": 10})


# --- Red ---------------------------------------------------------------------

static func _sealed(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * mini(Effects.stacks(t.world, t.target, STAMP), int(t.value("most")))


## Everybody out, up and away.
static func _evicted(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t):
		return
	var at := t.world.ref_pos(t.owner)
	var bodies := t.foes(at, t.value("radius"), 24)
	if bodies.is_empty() or not CardKit.rested(t, "rest", t.value("wait")):
		return
	t.show("shockwave", at, {"radius": t.value("radius"), "color": INK})
	t.show("papers", at, {"color": PAPER, "sheets": 16})
	for body in bodies:
		_stamp(t, body, int(t.value("stamps")))
		t.deal(body, t.value("damage"))
		if body.kind == "enemy" and t.world.ref_alive(body):
			var way := t.world.ref_pos(body) - at
			way.y = 0.0
			t.world.enemies.toss(body.id, way.normalized() * 9.0 + Vector3.UP * 7.0)


## Most of the blow is written off; what was written off is passed on only once the blow has landed.
static func _blamed(t: ItemTriggers.Trigger) -> float:
	t.notes()["written_off"] = t.amount * t.value("share") / 100.0
	return t.value("share") / 100.0


static func _passed_on(t: ItemTriggers.Trigger) -> void:
	var sum := float(t.notes().get("written_off", 0.0))
	t.notes()["written_off"] = 0.0
	var at := t.world.ref_pos(t.owner)
	var guilty := CardKit.nearest(t, at, t.value("reach"), 1)
	if sum <= 0.0 or guilty.is_empty():
		return
	t.show("shards", at + Vector3.UP, {"targets": [t.world.ref_pos(guilty[0])], "color": INK})
	t.deal(guilty[0], sum * t.value("back") / 100.0)


## Every common card in the bag, each copy of it, stands up for its owner.
static func _union(ctx: Dictionary) -> void:
	var items: Dictionary = ctx.items
	var copies := int(items.get(UNION, 0))
	if copies <= 0:
		return
	var members := 0
	for id: String in items:
		var def: ItemDef = Content.items.get(id)
		if def and def.rarity == "white" and def.pack != "" and def.chest_allowed:
			members += int(items[id])
	var union: ItemDef = Content.items[UNION]
	members = mini(members, int(union.value("most", copies)))
	StatBlock.add(ctx.stats, {"damage_pct": union.value("bonus", copies), "max_health": union.value("health", copies)}, members)
