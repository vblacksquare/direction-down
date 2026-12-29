extends RefCounted
## The clockwork pack: time as a weapon. Blows that land twice, a beat to strike on, abilities wound up faster than they
## were built for, and a minute of silence for everybody else. Every number is per copy or said to be fixed, and grows
## linearly.

const CardKit := preload("card_kit.gd")
const BrinkPack := preload("brink_pack.gd")

const PACK := "clockwork"
const COLOR := Color(0.36, 0.72, 0.74)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-3.md.
const POWER := {
	"spare_spring": 1.0, "second_hand": 1.0, "wound_up": 1.0, "late_echo": 1.0, "cold_start": 1.0, "calendar": 1.0,
	"borrowed_minute": 1.0, "winding_key": 1.1, "stopped_watch": 1.0, "metronome": 3.0, "time_loan": 2.9,
	"deferred_blow": 3.0, "twin_dial": 3.0, "overwound": 2.9, "still_moment": 5.8, "repeater": 5.5, "pendulum": 5.7,
	"annual_rings": 6.0, "cuckoo": 5.9, "perpetual_motion": 17.5, "midnight": 16.8, "tomorrow": 17.9,
	"watchmakers_hand": 18.0
}

const BRASS := Color(0.9, 0.72, 0.4)
const HOUR := Color(0.45, 0.85, 0.88)
const NIGHT := Color(0.5, 0.55, 1.0)
const COLD := Color(0.5, 0.95, 1.0)

const HAND := "watchmakers_hand"
const MOMENTUM := "momentum"
## Percent of quicker time in one stack of the momentum.
const MOMENTUM_STEP := 2.0
## Seconds without a hit after which what was wound up runs down, and those it takes to wind it all.
const SLACK := 2.0
const WINDING := 8.0
## A blow put off to tomorrow looks for somebody else this near if its body is gone.
const TOMORROW_REACH := 10.0


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": MOMENTUM, "color": HOUR, "priority": 2, "duration": 8.0, "max_stacks": 100,
		"stats": {"time_pct": MOMENTUM_STEP}, "buff": true})
	# --- White ---
	_card(api, "spare_spring", "white", {}, {}, {"stats": {"cooldown_pct": -4.0, "attack_speed_pct": 5.0}})
	_card(api, "second_hand", "white", {}, {}, {"stats": {"time_pct": 3.4}})
	_card(api, "wound_up", "white", {"hit": _struck, "tick": _winding}, {"speed": [25.0, 25.0, "%"]})
	_card(api, "late_echo", "white", {"hit": _late},
		{"chance": [10.0, 0.0, "%"], "share": [110.0, 110.0, "%"], "wait": [2.0, 0.0, "UNIT_SECONDS"], "reach": [6.0, 0.0, "UNIT_METRES"]})
	_card(api, "cold_start", "white", {"damage_bonus": _cold, "hit": _struck},
		{"bonus": [100.0, 100.0, "%"], "calm": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "calendar", "white", {"tick": _new_leaf}, {"heal": [30.0, 30.0], "wait": [30.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "borrowed_minute", "white", {"ability": _borrowed}, {"speed": [20.0, 20.0, "%"], "time": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "winding_key", "white", {"loot": _wound_by_key}, {"speed": [25.0, 25.0, "%"], "time": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "stopped_watch", "white", {"hit": _right_for_once, "damage_bonus": _open},
		{"bonus": [100.0, 100.0, "%"], "time": [4.0, 0.0, "UNIT_SECONDS"], "wait": [40.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "metronome", "green", {"tick": _beat, "damage_bonus": _open},
		{"bonus": [90.0, 90.0, "%"], "time": [2.0, 0.0, "UNIT_SECONDS"], "every": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "time_loan", "green", {"hit": _loan}, {"cut": [0.3, 0.3, "UNIT_SECONDS"]})
	_card(api, "deferred_blow", "green", {"hit": _deferred, "tick": _due},
		{"share": [13.0, 13.0, "%"], "time": [3.0, 0.0, "UNIT_SECONDS"], "radius": [3.0, 0.0, "UNIT_METRES"]})
	_card(api, "twin_dial", "green", {}, {}, {"stats": {"cooldown_pct": -12.0, "attack_speed_pct": 15.0}})
	_card(api, "overwound", "green", {"damage_bonus": _strained}, {"bonus": [36.0, 36.0, "%"]})
	# --- Epic ---
	_card(api, "still_moment", "epic", {"hurt": _still},
		{"below": [40.0, 0.0, "%"], "time": [2.3, 2.3, "UNIT_SECONDS"], "radius": [10.0, 0.0, "UNIT_METRES"],
			"wait": [40.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "repeater", "epic", {"ability": _repeat},
		{"every": [2.0, 0.0], "wait": [0.4, 0.0, "UNIT_SECONDS"]}, {"growth": {"cooldown_pct": -20.0}})
	_card(api, "pendulum", "epic", {"tick": _swing, "damage_bonus": _forth, "guard": _back},
		{"bonus": [90.0, 90.0, "%"], "less": [45.0, 0.0, "%"], "time": [8.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "annual_rings", "epic", {"damage_bonus": _rings}, {"bonus": [3.0, 3.0, "%"], "most": [30.0, 0.0]})
	_card(api, "cuckoo", "epic", {"tick": _cuckoo},
		{"calls": [4.0, 0.0], "damage": [28.0, 28.0], "swell": [50.0, 0.0, "%"], "reach": [14.0, 0.0, "UNIT_METRES"],
			"wait": [12.0, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, "perpetual_motion", "red", {"kill": _momentum},
		{"step": [6.0, 0.0, "%"], "cap": [40.0, 0.0, "%"], "time": [8.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"time_pct": 20.0, "cooldown_pct": -40.0}, "growth": {"cooldown_pct": -10.0}})
	_card(api, "midnight", "red", {"tick": _midnight, "damage_bonus": _open},
		{"freeze": [4.5, 4.5, "UNIT_SECONDS"], "radius": [18.0, 0.0, "UNIT_METRES"], "bonus": [400.0, 400.0, "%"],
			"time": [12.0, 0.0, "UNIT_SECONDS"], "wait": [60.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "tomorrow", "red", {"hit": _put_off, "tick": _tomorrow},
		{"share": [210.0, 210.0, "%"], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, HAND, "red", {}, {"per": [3.9, 0.0, "%"]}, {"stats": {"cooldown_pct": -35.0}, "growth": {"cooldown_pct": -20.0}})
	# After the base pack's links, one of which makes quicker abilities out of quicker hands.
	api.on("stats.compute", _hand, 110)


## Not for enemies: none of it was weighed for them.
static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


static func _clock(t: ItemTriggers.Trigger, radius: float, seconds: float, color: Color) -> void:
	t.show("clock_face", CardKit.player(t).position, {"important": true, "radius": radius, "seconds": seconds, "color": color})


## The bonus of a card whose moment lasts till notes()["until"].
static func _open(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.run_time < float(t.notes().get("until", 0.0)) else 0.0


# --- White -------------------------------------------------------------------

static func _struck(t: ItemTriggers.Trigger) -> void:
	t.notes()["struck"] = t.world.run_time


static func _winding(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if t.world.run_time - float(notes.get("struck", -INF)) > SLACK:
		notes["wound"] = 0.0
		return
	notes["wound"] = minf(float(notes.get("wound", 0.0)) + ItemTriggers.TICK / WINDING, 1.0)
	var stacks := floori(t.value("speed") / BrinkPack.STEP * float(notes.wound) + 0.001)
	if stacks > 0:
		t.buff("fervor", stacks, ItemTriggers.TICK * 3.0)


static func _late(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) > 0:
		CardKit.echo(t, t.value("share") / 100.0, t.value("wait"), t.value("reach"), HOUR)


## The first blow after a pause; that of a quick weak attack is made as strong as a slow one's.
static func _cold(t: ItemTriggers.Trigger) -> float:
	if t.dot or t.coef <= 0.0 or t.world.run_time - float(t.notes().get("struck", -INF)) < t.value("calm"):
		return 0.0
	return t.value("bonus") / 100.0 / clampf(t.coef, 0.05, 1.0)


static func _new_leaf(t: ItemTriggers.Trigger) -> void:
	if t.health_share() < 1.0 and t.triggers.ready(t, t.value("wait")):
		t.heal(t.value("heal"))
		t.show("papers", t.world.ref_pos(t.owner), {"color": BRASS, "sheets": 1})


static func _borrowed(t: ItemTriggers.Trigger) -> void:
	if CardKit.is_spell(t) or CardKit.is_dash(t):
		t.buff("fervor", roundi(t.value("speed") / BrinkPack.STEP), t.value("time"))


static func _wound_by_key(t: ItemTriggers.Trigger) -> void:
	for effect: String in ["fervor", "haste"]:
		t.buff(effect, roundi(t.value("speed") / BrinkPack.STEP), t.value("time"))


static func _right_for_once(t: ItemTriggers.Trigger) -> void:
	if t.triggers.ready(t, t.value("wait")):
		t.notes()["until"] = t.world.run_time + t.value("time")
		_clock(t, 1.6, t.value("time"), BRASS)


# --- Green -------------------------------------------------------------------

## The beat goes on by itself; it is shown when there is somebody to strike.
static func _beat(t: ItemTriggers.Trigger) -> void:
	if not CardKit.rested(t, "beat", t.value("every")):
		return
	t.notes()["until"] = t.world.run_time + t.value("time")
	if not t.foes(t.world.ref_pos(t.owner), 30.0, 1).is_empty():
		_clock(t, 1.8, t.value("time"), HOUR)


static func _loan(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	if p:
		CardKit.hasten(p, t.value("cut") * t.coef)


static func _deferred(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if float(notes.get("pool", 0.0)) <= 0.0:
		notes.merge({"pool": 0.0, "due": t.world.run_time + t.value("time")}, true)
	notes["pool"] += t.amount
	notes["at"] = t.world.ref_pos(t.target)


static func _due(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if float(notes.get("pool", 0.0)) <= 0.0 or t.world.run_time < float(notes.due):
		return
	t.amount = notes.pool
	t.type = "magical"
	notes["pool"] = 0.0
	t.show("blast", notes.at, {"radius": t.value("radius"), "color": HOUR})
	for body in t.foes(notes.at, t.value("radius"), 24):
		t.deal_share(body, t.value("share") / 100.0)


## While any of the owner's abilities is on its way back.
static func _strained(t: ItemTriggers.Trigger) -> float:
	var p := CardKit.player(t)
	if p == null:
		return 0.0
	for id: String in p.ability_state:
		var s: Array = p.ability_state[id]
		if int(s[0]) < int(s[2]) and (Content.abilities[id] as AbilityDef).weapon == null:
			return t.value("bonus") / 100.0
	return 0.0


# --- Epic --------------------------------------------------------------------

static func _still(t: ItemTriggers.Trigger) -> void:
	if t.health_share() >= t.value("below") / 100.0 or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	t.show("shockwave", at, {"radius": t.value("radius"), "color": COLD, "duration": 2.0})
	_clock(t, 3.0, t.value("time"), COLD)
	for body in t.foes(at, t.value("radius"), 32):
		Effects.apply(t.world, t.owner, body, "freeze", t.value("time"), 1.0, 1, t.item.id)


static func _repeat(t: ItemTriggers.Trigger) -> void:
	if CardKit.is_spell(t) and t.triggers.count(t) % int(t.value("every")) == 0 and CardKit.again(t, t.value("wait")):
		t.show("burst", t.world.ref_pos(t.owner), {"color": HOUR})


## Forth and back by the clock of the run, so that every copy and every player swings alike.
static func _is_forth(t: ItemTriggers.Trigger) -> bool:
	return int(t.world.run_time / t.value("time")) % 2 == 0


static func _swing(t: ItemTriggers.Trigger) -> void:
	var forth := _is_forth(t)
	if t.notes().get("forth") == forth:
		return
	t.notes()["forth"] = forth
	if not t.foes(t.world.ref_pos(t.owner), 30.0, 1).is_empty():
		_clock(t, 1.8, 1.2, BRASS if forth else NIGHT)


static func _forth(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if _is_forth(t) else 0.0


static func _back(t: ItemTriggers.Trigger) -> float:
	return 0.0 if _is_forth(t) else t.value("less") / 100.0


static func _rings(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * minf(floorf(t.world.run_time / 60.0), t.value("most"))


## So many calls one after another, each louder, at the nearest in turn.
static func _cuckoo(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	var calls := int(t.value("calls"))
	var foes := CardKit.nearest(t, t.world.ref_pos(t.owner), t.value("reach"), calls)
	if foes.is_empty():
		return
	t.notes()["rest"] = t.world.run_time + t.value("wait")
	var codes := foes.map(func(body: Dictionary) -> int: return t.world.encode_ref(body))
	CardKit.beat(t, 0.35, calls, func(k: int) -> void:
		var from := t.world.ref_pos(t.owner)
		var body := t.world.decode_ref(codes[k % codes.size()])
		if not t.world.ref_alive(body):
			var next := CardKit.nearest(t, from, t.value("reach"), 1)
			if next.is_empty():
				return
			body = next[0]
		t.show("lyre_note", from, {"to": t.world.ref_pos(body), "note": k, "color": BRASS})
		t.deal(body, t.value("damage") * (1.0 + t.value("swell") / 100.0 * k)))


# --- Red ---------------------------------------------------------------------

static func _momentum(t: ItemTriggers.Trigger) -> void:
	var have := Effects.stacks(t.world, t.owner, MOMENTUM)
	t.buff(MOMENTUM, mini(have + roundi(t.value("step") / MOMENTUM_STEP), roundi(t.value("cap") / MOMENTUM_STEP)), t.value("time"))


## It strikes when somebody is there to hear it: everybody stops but the owner.
static func _midnight(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if t.world.run_time < float(notes.get("rest", 0.0)):
		return
	var bodies := t.foes(t.world.ref_pos(t.owner), t.value("radius"), 48)
	if bodies.is_empty():
		return
	notes["rest"] = t.world.run_time + t.value("wait")
	notes["until"] = t.world.run_time + t.value("time")
	t.show("shockwave", t.world.ref_pos(t.owner), {"radius": t.value("radius"), "color": NIGHT, "duration": 2.5})
	_clock(t, 6.0, t.value("time"), NIGHT)
	for body in bodies:
		Effects.apply(t.world, t.owner, body, "freeze", t.value("freeze"), 1.0, 1, t.item.id)


## What the hits did is kept by the body, a quarter of a second to a page, and paid out when its day comes.
static func _put_off(t: ItemTriggers.Trigger) -> void:
	var page: Dictionary = t.notes().get_or_add("page", {})
	var code := t.world.encode_ref(t.target)
	var line: Array = page.get_or_add(code, [0.0, Vector3.ZERO, t.type])
	line[0] += t.amount
	line[1] = t.world.ref_pos(t.target)


static func _tomorrow(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	var days: Array = notes.get_or_add("days", [])
	if not (notes.get("page", {}) as Dictionary).is_empty():
		days.append([now + t.value("wait"), notes.page])
		notes["page"] = {}
	while not days.is_empty() and now + ItemTriggers.EARLY >= float(days[0][0]):
		var page: Dictionary = days.pop_front()[1]
		for code: int in page:
			t.amount = page[code][0]
			t.type = page[code][2]
			CardKit.strike_or_next(t, code, page[code][1], t.value("share") / 100.0, TOMORROW_REACH, HOUR)


## The quicker the abilities come back, the harder everything hits.
static func _hand(ctx: Dictionary) -> void:
	var copies := int((ctx.items as Dictionary).get(HAND, 0))
	if copies <= 0:
		return
	var quicker := clampf(-float(ctx.stats.cooldown_pct), 0.0, -(Content.stats.cooldown_pct as StatDef).min_value)
	StatBlock.add(ctx.stats, {"damage_pct": quicker * (Content.items[HAND] as ItemDef).value("per", copies)})
