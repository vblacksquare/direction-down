extends RefCounted
## The harvest pack: what attacks and kills do besides damage. Fire, venom, wounds, cold, lightning, bursting corpses,
## barriers torn from the dead. Every number is per copy or said to be fixed, and grows linearly. Chances on hit are
## multiplied by the attack's proc (ItemTriggers.Trigger.coef), so a slow spear and a quick beam set them off as often
## in a second. Made with the same calls a mod has (docs/modding.md, "Items that do things").

const CardKit := preload("card_kit.gd")

const PACK := "harvest"
const COLOR := Color(1.0, 0.55, 0.25)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-1.md.
const POWER := {
	"ember_round": 1.1, "venom_gland": 0.9, "serrated_edge": 1.0, "frost_needle": 1.0, "bone_ward": 1.0,
	"marrow_tap": 1.2, "carrion_sense": 1.0, "crimson_tally": 1.0, "oil_flask": 0.9, "arc_coil": 3.0,
	"grave_bloom": 3.1, "wildfire": 2.9, "split_vein": 3.1, "concussion_charge": 3.0, "red_harvest": 6.0,
	"leech_vines": 5.7, "catalyst": 6.0, "storm_heart": 5.9, "funeral_bell": 5.9, "winter_heart": 18.5,
	"moon_sickle": 17.9, "corpse_flower": 18.2, "shared_agony": 18.1
}

## Damage a second of one stack of the base game's effects, to turn a card's number into Effects.apply's `power`.
const BURN := 4.0
const POISON := 2.0
const BLEED := 3.0

const FIRE := Color(1.0, 0.42, 0.05)
const COLD := Color(0.5, 0.85, 1.0)
const BONE := Color(0.85, 0.8, 0.68)
const BLOOD := Color(0.8, 0.06, 0.16)
const LEAF := Color(0.45, 0.85, 0.4)

## The stat in which the crimson tally is kept: how many of the dead it has counted for its owner.
const TALLY_ITEM := "crimson_tally"
const TALLY := "blood_tally"
## Seconds the sickle flies one way, and between two looks at whom it meets.
const SICKLE_LEG := 0.7
const SICKLE_STEP := 0.05

## What counts for the catalyst: the harmful effects of the base game.
const AILMENTS: Array[String] = ["burn", "poison", "bleed", "slow", "freeze", "armor_break", "ghostly"]


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# --- White ---
	_card(api, "ember_round", "white", {"hit": _ember}, {"chance": [15.0, 0.0, "%"], "dps": [6.0, 6.0]},
		{"hit_effects": {"burn": 1}})
	_card(api, "venom_gland", "white", {"hit": _venom}, {"chance": [15.0, 0.0, "%"], "dps": [3.0, 3.0]},
		{"hit_effects": {"poison": 1}})
	_card(api, "serrated_edge", "white", {"hit": _serrated}, {"chance": [12.0, 0.0, "%"], "dps": [5.0, 5.0]},
		{"hit_effects": {"bleed": 1}})
	_card(api, "frost_needle", "white", {"hit": _frost},
		{"chance": [35.0, 0.0, "%"], "time": [1.0, 1.0, "UNIT_SECONDS"]}, {"hit_effects": {"slow": 1}})
	_card(api, "bone_ward", "white", {"kill": _ward},
		{"barrier": [2.5, 2.5], "cap": [20.0, 20.0], "time": [5.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "marrow_tap", "white", {"kill": _marrow}, {"heal": [3.0, 3.0]}, {"enemy_allowed": false})
	_card(api, "carrion_sense", "white", {"damage_bonus": _carrion},
		{"bonus": [25.0, 25.0, "%"], "below": [40.0, 0.0, "%"]})
	_card(api, TALLY_ITEM, "white", {"kill": _tally}, {"health": [1.0, 0.0], "cap": [25.0, 25.0]}, {"enemy_allowed": false})
	_card(api, "oil_flask", "white", {"hit": _oil, "damage_bonus": _oiled},
		{"chance": [10.0, 0.0, "%"], "dps": [6.0, 6.0], "bonus": [25.0, 0.0, "%"]},
		{"enemy_allowed": false, "hit_effects": {"burn": 1}})
	# --- Green ---
	_card(api, "arc_coil", "green", {"hit": _arc},
		{"chance": [35.0, 0.0, "%"], "share": [160.0, 160.0, "%"], "jumps": [3.0, 0.0], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "grave_bloom", "green", {"kill": _bloom},
		{"damage": [11.0, 11.0], "radius": [3.5, 0.0, "UNIT_METRES"]}, {"enemy_allowed": false})
	_card(api, "wildfire", "green", {"hit": _kindle, "kill": _wildfire},
		{"chance": [10.0, 0.0, "%"], "dps": [5.0, 5.0], "stacks": [1.0, 0.0], "radius": [6.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false, "hit_effects": {"burn": 1}})
	_card(api, "split_vein", "green", {"hit": _vein}, {"chance": [20.0, 0.0, "%"], "dps": [7.0, 7.0]},
		{"hit_effects": {"bleed": 1}})
	_card(api, "concussion_charge", "green", {"hit": _concussion},
		{"chance": [10.0, 0.0, "%"], "time": [0.5, 0.5, "UNIT_SECONDS"]}, {"enemy_allowed": false, "hit_effects": {"stun": 1}, "stats": {"damage_pct": 10.0}})
	_card(api, "red_harvest", "epic", {"hit": _serrated, "kill": _red_harvest},
		{"chance": [15.0, 0.0, "%"], "dps": [10.0, 10.0], "share": [60.0, 60.0, "%"], "radius": [4.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false, "hit_effects": {"bleed": 1}})
	_card(api, "leech_vines", "epic", {"tick": _vines},
		{"vines": [1.0, 1.0], "damage": [17.0, 0.0], "drain": [25.0, 0.0, "%"], "reach": [8.0, 0.0, "UNIT_METRES"],
			"wait": [0.5, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	# --- Red ---
	_card(api, "catalyst", "epic", {"hit": _catalyst},
		{"chance": [35.0, 0.0, "%"], "damage": [23.0, 23.0], "radius": [4.0, 0.0, "UNIT_METRES"], "wait": [2.0, 0.0, "UNIT_SECONDS"]}, {"hit_effects": {"burn": 1, "poison": 1, "bleed": 1}})
	_card(api, "storm_heart", "epic", {"kill": _storm},
		{"chance": [50.0, 50.0, "%"], "damage": [110.0, 0.0], "jumps": [4.0, 0.0], "reach": [10.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false})
	_card(api, "funeral_bell", "epic", {"kill": _bell},
		{"every": [10.0, 0.0], "damage": [240.0, 240.0], "radius": [6.0, 0.0, "UNIT_METRES"],
			"time": [1.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "winter_heart", "red", {"kill": _winter_fed, "tick": _winter},
		{"damage": [11.0, 11.0], "step": [2.0, 0.0, "UNIT_METRES"], "most": [10.0, 0.0, "UNIT_METRES"],
			"hold": [6.0, 0.0, "UNIT_SECONDS"], "wait": [0.5, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "moon_sickle", "red", {"kill": _sickle},
		{"kills": [3.0, 0.0], "within": [7.0, 0.0, "UNIT_SECONDS"], "damage": [67.0, 67.0], "reach": [22.0, 0.0, "UNIT_METRES"],
			"wait": [4.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "corpse_flower", "red", {"kill": _flower},
		{"heal": [5.0, 5.0, "%"], "dps": [11.0, 11.0], "radius": [7.0, 0.0, "UNIT_METRES"], "time": [8.0, 0.0, "UNIT_SECONDS"],
			"wait": [5.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "shared_agony", "red", {"hit": _agony, "tick": _agony_paid},
		{"share": [105.0, 105.0, "%"], "bound": [6.0, 0.0], "reach": [12.0, 0.0, "UNIT_METRES"], "time": [8.0, 0.0, "UNIT_SECONDS"],
			"wait": [1.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	api.stat({"id": TALLY, "group": "body", "default": 0.0, "min": 0.0})
	api.on("stats.compute", _count_tally)


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


## The chance of an on-hit card for this attack, as how many times it comes true.
static func _procs(t: ItemTriggers.Trigger) -> int:
	return 0 if t.killed else t.times(t.value("chance") / 100.0 * t.coef)


static func _ember(t: ItemTriggers.Trigger) -> void:
	var n := _procs(t)
	if n > 0:
		t.apply(t.target, "burn", t.value("dps") / BURN, n)


static func _venom(t: ItemTriggers.Trigger) -> void:
	var n := _procs(t)
	if n > 0:
		t.apply(t.target, "poison", t.value("dps") / POISON, n)


static func _serrated(t: ItemTriggers.Trigger) -> void:
	var n := _procs(t)
	if n > 0:
		t.apply(t.target, "bleed", t.value("dps") / BLEED, n)


static func _frost(t: ItemTriggers.Trigger) -> void:
	var n := _procs(t)
	if n > 0:
		# The card's time, not scaled on enemies' side by the damage share: the control resistance does that.
		Effects.apply(t.world, t.owner, t.target, "slow", t.value("time") * t.strength(), 1.0, n, t.item.id)


static func _ward(t: ItemTriggers.Trigger) -> void:
	t.barrier(t.value("barrier"), t.value("time"), t.value("cap"))


static func _marrow(t: ItemTriggers.Trigger) -> void:
	t.heal(t.value("heal"))


static func _carrion(t: ItemTriggers.Trigger) -> float:
	if t.health_share_of(t.target) < t.value("below") / 100.0:
		return t.value("bonus") / 100.0
	for id in AILMENTS:
		if Effects.stacks(t.world, t.target, id) > 0:
			return t.value("bonus") / 100.0
	return 0.0


static func _arc(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	var from := t.world.ref_pos(t.target)
	var bodies := t.foes(t.world.ref_pos(t.target), t.value("reach"), int(t.value("jumps")), [t.target])
	t.arcs(from, bodies)
	for body in bodies:
		t.deal_share(body, t.value("share") / 100.0)


static func _bloom(t: ItemTriggers.Trigger) -> void:
	if t.chain >= ItemTriggers.MAX_CHAIN:
		return
	var at := t.position
	t.show("shockwave", at, {"radius": t.value("radius"), "color": FIRE})
	t.area(at, t.value("radius"), t.value("damage"))


## The pyre's own spark, so that the card burns without another to light it.
static func _kindle(t: ItemTriggers.Trigger) -> void:
	var n := _procs(t)
	if n > 0:
		t.apply(t.target, "burn", t.value("dps") / BURN, n)


static func _wildfire(t: ItemTriggers.Trigger) -> void:
	if not t.victim_effects.has("burn"):
		return
	var bodies := t.foes(t.position, t.value("radius"), 8)
	if not bodies.is_empty():
		t.show("shockwave", t.position, {"radius": t.value("radius"), "color": FIRE})
	for body in bodies:
		t.apply(body, "burn", t.value("dps") / BURN, int(t.value("stacks")))


## A crit always cuts, another hit by chance; a quick weak attack as seldom as its proc says.
static func _vein(t: ItemTriggers.Trigger) -> void:
	if not t.killed and t.times((1.0 if t.crits > 0 else t.value("chance") / 100.0) * t.coef) > 0:
		t.apply(t.target, "bleed", t.value("dps") / BLEED)


static func _concussion(t: ItemTriggers.Trigger) -> void:
	if _procs(t) > 0:
		Effects.apply(t.world, t.owner, t.target, "stun", t.value("time"), 1.0, 1, t.item.id)


## It brings the ailments itself, one kind after another, and sets off the two together.
static func _catalyst(t: ItemTriggers.Trigger) -> void:
	if t.killed:
		return
	for i in _procs(t):
		t.apply(t.target, ["burn", "poison", "bleed"][t.triggers.count(t) % 3])
	var different := 0
	for id in AILMENTS:
		different += 1 if Effects.stacks(t.world, t.target, id) > 0 else 0
	if different < 2 or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.target)
	t.show("shockwave", at, {"radius": t.value("radius"), "color": COLOR})
	t.area(at, t.value("radius"), t.value("damage"))


static func _storm(t: ItemTriggers.Trigger) -> void:
	if t.chain >= ItemTriggers.MAX_CHAIN or t.times(t.value("chance") / 100.0) == 0:
		return
	var from := t.position + Vector3.UP
	var bodies := t.foes(t.position, t.value("reach"), int(t.value("jumps")))
	t.arcs(from, bodies)
	for body in bodies:
		t.deal(body, t.value("damage"))


static func _bell(t: ItemTriggers.Trigger) -> void:
	if t.triggers.count(t) % int(t.value("every")) != 0:
		return
	var at := t.world.players[t.owner.id].position as Vector3
	t.show("shockwave", at, {"radius": t.value("radius"), "color": BONE, "duration": 2.0})
	for body in t.area(at, t.value("radius"), t.value("damage"), "magical", 32):
		Effects.apply(t.world, t.owner, body, "stun", t.value("time"), 1.0, 1, t.item.id)


# --- The later cards ---------------------------------------------------------

## The dead are counted for the run in a stat of their own, so the count is saved, sent and gone with the run like any
## modifier, and the card gives no more than its copies allow, or nothing once it is given away.
static func _tally(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	var have := float((p.modifiers.get(TALLY_ITEM, {}) as Dictionary).get(TALLY, 0.0)) if p else INF
	if have < t.value("cap"):
		t.world.set_modifier(t.owner, TALLY_ITEM, {TALLY: have + 1.0})


static func _count_tally(ctx: Dictionary) -> void:
	var copies := int((ctx.items as Dictionary).get(TALLY_ITEM, 0))
	if copies > 0 and float(ctx.stats.get(TALLY, 0.0)) > 0.0:
		var def: ItemDef = Content.items[TALLY_ITEM]
		ctx.stats.max_health += minf(float(ctx.stats[TALLY]), def.value("cap", copies)) * def.value("health", copies)


static func _oil(t: ItemTriggers.Trigger) -> void:
	_ember(t)


static func _oiled(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.dot else 0.0


## Who dies bleeding bursts, the more there was of him the worse.
static func _red_harvest(t: ItemTriggers.Trigger) -> void:
	if not t.victim_effects.has("bleed") or t.chain >= ItemTriggers.MAX_CHAIN:
		return
	t.show("blast", t.position, {"radius": t.value("radius"), "color": BLOOD})
	t.area(t.position, t.value("radius"), t.victim_health * t.value("share") / 100.0, "physical")


static func _vines(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	for body in CardKit.nearest(t, at, t.value("reach"), int(t.value("vines"))):
		t.show("vine", at, {"to": t.world.ref_pos(body), "color": BLOOD})
		var done := t.deal(body, t.value("damage"))
		var drunk := float(done.get("amount", 0.0)) * t.value("drain") / 100.0
		# What is drunk has the same end a second as lifesteal, and shares it with it.
		if drunk > 0.0:
			drunk = Combat.lifesteal_room(t.world, t.owner, drunk)
		if drunk > 0.0:
			t.heal(drunk)


## Every kill widens the ring and keeps it; left alone it melts by a metre every tick.
static func _winter_fed(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	notes["reach"] = minf(maxf(float(notes.get("reach", 0.0)), 1.5) + t.value("step"), t.value("most"))
	notes["until"] = t.world.run_time + t.value("hold")


static func _winter(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var reach := float(notes.get("reach", 0.0))
	if reach <= 0.0:
		return
	if t.world.run_time > float(notes.until):
		reach = maxf(reach - 1.0, 0.0)
		notes["reach"] = reach
	if reach < 1.5 or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	t.show("frost_ring", at, {"important": true, "radius": reach, "peer": t.owner.id, "seconds": t.value("wait") + 0.15, "color": COLD})
	for body in t.area(at, reach, t.value("damage"), "magical", 24):
		if t.world.ref_alive(body):
			# Shorter than the beat: one stack of cold holds, never three.
			Effects.apply(t.world, t.owner, body, "slow", 0.4, 1.0, 1, t.item.id)


## Enough kills in a row throw the sickle where the owner looks: out through everybody and back to the hand.
static func _sickle(t: ItemTriggers.Trigger) -> void:
	if CardKit.tally(t, t.value("within"), int(t.value("kills"))) < int(t.value("kills")) or not CardKit.rested(t, "rest", t.value("wait")):
		return
	t.notes().erase("tally")
	var aim := t.world.ref_aim(t.owner)
	var from := t.world.ref_pos(t.owner)
	var way: Vector3 = aim.dir
	way = Vector3(way.x, clampf(way.y, -0.35, 0.35), way.z).normalized()
	# The sickle is thrown by the kills, not one of their chain.
	var free := CardKit.unchained(t)
	var end := CardKit.flight_end(t.world, from, way, t.value("reach"))
	free.show("sickle", from, {"important": true, "to": end, "seconds": 2.0 * SICKLE_LEG, "peer": t.owner.id, "color": COLD})
	var met := {"out": [], "back": []}
	CardKit.beat(free, SICKLE_STEP, int(2.0 * SICKLE_LEG / SICKLE_STEP) + 1, func(k: int) -> void:
		var u := k * SICKLE_STEP / SICKLE_LEG
		var leg: Array = met.out if u <= 1.0 else met.back
		var home := t.world.ref_pos(t.owner)
		var at := from.lerp(end, sin(u * PI / 2.0)) if u <= 1.0 else home.lerp(end, sin((2.0 - u) * PI / 2.0))
		leg.append_array(free.area(at, 2.2, t.value("damage"), "physical", 16, leg)))


## A flower on the grave: health for one's own who stand by it, venom for the rest.
static func _flower(t: ItemTriggers.Trigger) -> void:
	if not CardKit.rested(t, "rest", t.value("wait")):
		return
	var free := CardKit.unchained(t)
	var at := t.position
	var radius := t.value("radius")
	free.show("corpse_flower", at, {"important": true, "radius": radius, "seconds": t.value("time"), "color": LEAF})
	CardKit.beat(free, 0.5, int(t.value("time") * 2.0), func(k: int) -> void:
		for friend in free.friends(at, radius):
			t.world.ref_heal(friend, t.world.ref_max_health(friend) * t.value("heal") / 200.0, t.owner)
		if k % 2 == 0:
			for body in free.foes(at, radius, 16):
				free.apply(body, "poison", t.value("dps") / POISON))


## Those bound together take a share of whatever the owner's attacks do to any of them.
static func _agony(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	var code := t.world.encode_ref(t.target)
	if now >= float(notes.get("until", 0.0)) or not _any_bound(t, notes):
		if t.killed:
			return
		var at := t.world.ref_pos(t.target)
		var others := CardKit.nearest(t, at, t.value("reach"), int(t.value("bound")) - 1, [t.target])
		notes.merge({"until": now + t.value("time"), "pool": 0.0, "bound": [code]}, true)
		for body in others:
			notes.bound.append(t.world.encode_ref(body))
		t.show("agony_chain", at, {"targets": others.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b)), "color": BLOOD})
	if code in notes.bound:
		notes["pool"] += t.amount


static func _any_bound(t: ItemTriggers.Trigger, notes: Dictionary) -> bool:
	return (notes.get("bound", []) as Array).any(func(code: int) -> bool: return t.world.ref_alive(t.world.decode_ref(code)))


static func _agony_paid(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if float(notes.get("pool", 0.0)) <= 0.0 or not CardKit.rested(t, "beat", t.value("wait")):
		return
	t.amount = notes.pool
	t.type = "magical"
	notes["pool"] = 0.0
	for code: int in notes.bound:
		var body := t.world.decode_ref(code)
		if t.world.ref_alive(body):
			t.show("burst", t.world.ref_pos(body), {"color": BLOOD})
			t.deal_share(body, t.value("share") / 100.0)
