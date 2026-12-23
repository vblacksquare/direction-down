extends RefCounted
## The harvest pack: what attacks and kills do besides damage. Fire, venom, wounds, cold, lightning, bursting corpses,
## barriers torn from the dead. Every number is per copy or said to be fixed, and grows linearly. Chances on hit are
## multiplied by the attack's proc (ItemTriggers.Trigger.coef), so a slow spear and a quick beam set them off as often
## in a second. Made with the same calls a mod has (docs/modding.md, "Items that do things").

const PACK := "harvest"
const COLOR := Color(1.0, 0.55, 0.25)
## Its chance against the other packs when a chest gives an item (the base pack: 100).
const WEIGHT := 45.0

## Damage a second of one stack of the base game's effects, to turn a card's number into Effects.apply's `power`.
const BURN := 4.0
const POISON := 2.0
const BLEED := 3.0

const FIRE := Color(1.0, 0.42, 0.05)
const COLD := Color(0.5, 0.85, 1.0)
const BONE := Color(0.85, 0.8, 0.68)

## What counts for the catalyst: the harmful effects of the base game.
const AILMENTS: Array[String] = ["burn", "poison", "bleed", "slow", "freeze", "armor_break", "ghostly"]


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "weight": WEIGHT, "color": COLOR})
	# --- White ---
	_card(api, "ember_round", "white", {"hit": _ember}, {"chance": [30.0, 0.0, "%"], "dps": [6.0, 6.0]},
		{"hit_effects": {"burn": 1}})
	_card(api, "venom_gland", "white", {"hit": _venom}, {"chance": [30.0, 0.0, "%"], "dps": [3.0, 3.0]},
		{"hit_effects": {"poison": 1}})
	_card(api, "serrated_edge", "white", {"hit": _serrated}, {"chance": [20.0, 0.0, "%"], "dps": [5.0, 5.0]},
		{"hit_effects": {"bleed": 1}})
	_card(api, "frost_needle", "white", {"hit": _frost},
		{"chance": [20.0, 0.0, "%"], "time": [1.0, 1.0, "UNIT_SECONDS"]}, {"hit_effects": {"slow": 1}})
	_card(api, "bone_ward", "white", {"kill": _ward},
		{"barrier": [4.0, 4.0], "cap": [20.0, 20.0], "time": [5.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "marrow_tap", "white", {"kill": _marrow}, {"heal": [3.0, 3.0]}, {"enemy_allowed": false})
	_card(api, "carrion_sense", "white", {"damage_bonus": _carrion},
		{"bonus": [12.0, 12.0, "%"], "below": [40.0, 0.0, "%"]})
	# --- Green ---
	_card(api, "arc_coil", "green", {"hit": _arc},
		{"chance": [20.0, 0.0, "%"], "share": [50.0, 50.0, "%"], "jumps": [3.0, 0.0], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "grave_bloom", "green", {"kill": _bloom},
		{"damage": [20.0, 20.0], "radius": [3.5, 0.0, "UNIT_METRES"]}, {"enemy_allowed": false})
	_card(api, "wildfire", "green", {"hit": _kindle, "kill": _wildfire},
		{"chance": [10.0, 0.0, "%"], "dps": [6.0, 6.0], "stacks": [2.0, 0.0], "radius": [6.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false, "hit_effects": {"burn": 2}})
	_card(api, "split_vein", "green", {"hit": _vein}, {"chance": [20.0, 0.0, "%"], "dps": [10.0, 10.0]},
		{"hit_effects": {"bleed": 1}})
	_card(api, "concussion_charge", "green", {"hit": _concussion},
		{"chance": [10.0, 0.0, "%"], "time": [0.5, 0.5, "UNIT_SECONDS"]}, {"enemy_allowed": false, "hit_effects": {"stun": 1}})
	# --- Red ---
	_card(api, "catalyst", "red", {"hit": _catalyst},
		{"chance": [35.0, 0.0, "%"], "damage": [60.0, 60.0], "radius": [4.0, 0.0, "UNIT_METRES"], "wait": [0.6, 0.0, "UNIT_SECONDS"]}, {"hit_effects": {"burn": 1, "poison": 1, "bleed": 1}})
	_card(api, "storm_heart", "red", {"kill": _storm},
		{"chance": [25.0, 25.0, "%"], "damage": [30.0, 0.0], "jumps": [4.0, 0.0], "reach": [10.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false})
	_card(api, "funeral_bell", "red", {"kill": _bell},
		{"every": [10.0, 0.0], "damage": [100.0, 100.0], "radius": [9.0, 0.0, "UNIT_METRES"],
			"time": [1.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values}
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


static func _vein(t: ItemTriggers.Trigger) -> void:
	if not t.killed and (t.crits > 0 or _procs(t) > 0):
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
