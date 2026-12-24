extends RefCounted
## The bastion pack: for those who do not step back. Blows turned aside, blows paid back, ground that heals who stands on
## it. Every number is per copy or said to be fixed, and grows linearly.

const PACK := "bastion"
const COLOR := Color(0.45, 0.72, 0.62)

const WARD := Color(0.35, 0.7, 1.0)
const IRON := Color(0.75, 0.72, 0.66)
const COLD := Color(0.5, 0.85, 1.0)
const LIFE := Color(0.4, 0.95, 0.6)


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": "stoneskin", "color": IRON, "priority": 1, "duration": 4.0, "max_stacks": 200, "armor": 1.0, "buff": true})
	# --- White ---
	_card(api, "thorn_plate", "white", {"hurt": _thorns},
		{"damage": [20.0, 20.0], "most": [4.0, 0.0], "radius": [6.0, 0.0, "UNIT_METRES"], "wait": [0.5, 0.0, "UNIT_SECONDS"]})
	_card(api, "second_breath", "white", {"hurt": _breath},
		{"heal": [10.0, 10.0], "delay": [2.0, 0.0, "UNIT_SECONDS"], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "deep_roots", "white", {"tick": _roots},
		{"heal": [2.0, 2.0], "radius": [5.0, 0.0, "UNIT_METRES"], "still": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "quiet_wall", "white", {"hurt": _wall_hurt, "tick": _wall},
		{"barrier": [15.0, 15.0], "calm": [5.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "stubborn_stone", "white", {"hurt": _stone}, {"armor": [8.0, 8.0], "time": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rally_drum", "white", {"tick": _drum, "damage_bonus": _drummed},
		{"bonus": [4.0, 4.0, "%"], "most": [5.0, 0.0], "radius": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "iron_rations", "white", {"loot": _rations},
		{"heal": [40.0, 40.0], "barrier": [20.0, 20.0], "time": [10.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "safe_shell", "green", {"guard": _shell}, {"blows": [1.0, 1.0], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "grudge_ledger", "green", {"hurt": _grudge, "hit": _repay},
		{"back": [300.0, 0.0, "%"], "cap": [150.0, 150.0]})
	_card(api, "cold_welcome", "green", {"hurt": _welcome},
		{"damage": [30.0, 30.0], "time": [2.0, 0.0, "UNIT_SECONDS"], "radius": [6.0, 0.0, "UNIT_METRES"],
			"wait": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "proud_shield", "green", {"damage_bonus": _proud}, {"bonus": [25.0, 25.0, "%"]})
	_card(api, "heavy_stance", "green", {"guard": _stance},
		{"share": [20.0, 20.0, "%"], "cap": [60.0, 0.0, "%"], "still": [0.7, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, "citadel", "red", {"tick": _citadel},
		{"barrier": [60.0, 60.0], "below": [50.0, 0.0, "%"], "radius": [8.0, 0.0, "UNIT_METRES"],
			"stun": [1.5, 0.0, "UNIT_SECONDS"], "time": [8.0, 0.0, "UNIT_SECONDS"], "wait": [30.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "storm_ring", "red", {"tick": _ring},
		{"damage": [12.0, 12.0], "most": [3.0, 0.0], "radius": [9.0, 0.0, "UNIT_METRES"], "wait": [0.5, 0.0, "UNIT_SECONDS"]})
	_card(api, "last_bastion", "red", {"guard": _bastion}, {"share": [25.0, 0.0, "%"]}, {"stats": {"max_health": 60.0}})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false}
	d.merge(extra)
	api.item(d)


static func _thorns(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	var bodies := t.foes(at, t.value("radius"), int(t.value("most")))
	t.show("shards", at, {"targets": bodies.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b)), "color": IRON})
	for body in bodies:
		t.deal(body, t.value("damage"), "physical")


static func _breath(t: ItemTriggers.Trigger) -> void:
	if t.triggers.ready(t, t.value("wait")):
		t.world.after(t.value("delay"), func() -> void: t.heal(t.value("heal")))


## For everybody of one's own on the spot, not only for who took root.
static func _roots(t: ItemTriggers.Trigger) -> void:
	if t.still_for() < t.value("still"):
		return
	var at: Vector3 = t.world.players[t.owner.id].position
	for friend in t.friends(at, t.value("radius")):
		t.world.ref_heal(friend, t.value("heal") * ItemTriggers.TICK, t.owner)
	if t.triggers.ready(t, 1.5):
		t.show("shockwave", at, {"radius": t.value("radius"), "color": LIFE, "duration": 3.0})


static func _wall_hurt(t: ItemTriggers.Trigger) -> void:
	t.notes()["hurt"] = t.world.run_time


## Built up anew before it runs out, so it stands for as long as nobody touches it.
static func _wall(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time - float(t.notes().get("hurt", -INF)) >= t.value("calm") and t.triggers.ready(t, 1.0):
		t.barrier(t.value("barrier"), 8.0, t.value("barrier"))


## Each copy wards off one blow and then rests by itself.
static func _shell(t: ItemTriggers.Trigger) -> float:
	var rests: Array = t.notes().get_or_add("rests", [])
	rests.resize(int(t.value("blows")))
	for k in rests.size():
		if rests[k] == null or t.world.run_time >= float(rests[k]):
			rests[k] = t.world.run_time + t.value("wait")
			t.show("burst", t.world.ref_pos(t.owner), {"kind": "shield", "color": WARD})
			return 1.0
	return 0.0


static func _grudge(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	notes["owed"] = minf(float(notes.get("owed", 0.0)) + t.amount * t.value("back") / 100.0, t.value("cap"))


static func _repay(t: ItemTriggers.Trigger) -> void:
	var owed := float(t.notes().get("owed", 0.0))
	if t.killed or owed < 1.0:
		return
	t.notes()["owed"] = 0.0
	t.show("shockwave", t.world.ref_pos(t.target), {"radius": 2.0, "color": IRON})
	t.deal(t.target, owed, "physical")


static func _welcome(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	t.show("shockwave", at, {"radius": t.value("radius"), "color": COLD, "duration": 1.8})
	for body in t.area(at, t.value("radius"), t.value("damage"), "magical", 24):
		if t.world.ref_alive(body):
			Effects.apply(t.world, t.owner, body, "slow", t.value("time"), 1.0, 1, t.item.id)


static func _ring(t: ItemTriggers.Trigger) -> void:
	var at := t.world.ref_pos(t.owner)
	if not t.triggers.ready(t, t.value("wait")):
		return
	var bodies := t.foes(at, t.value("radius"), int(t.value("most")))
	t.arcs(at, bodies)
	for body in bodies:
		t.deal(body, t.value("damage"))


## No blow takes more than its share of a full life.
static func _bastion(t: ItemTriggers.Trigger) -> float:
	var p: Player = t.world.players[t.owner.id]
	var most: float = p.stats.max_health * t.value("share") / 100.0
	return 1.0 - most / t.amount if t.amount > most else 0.0


static func _stone(t: ItemTriggers.Trigger) -> void:
	t.buff("stoneskin", roundi(t.value("armor")), t.value("time"))


## Counted now and then, not with every hit.
static func _drum(t: ItemTriggers.Trigger) -> void:
	t.notes()["near"] = t.foes(t.world.ref_pos(t.owner), t.value("radius"), int(t.value("most"))).size()


static func _drummed(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * int(t.notes().get("near", 0))


static func _rations(t: ItemTriggers.Trigger) -> void:
	t.heal(t.value("heal"))
	t.barrier(t.value("barrier"), t.value("time"), t.value("barrier"))


static func _proud(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if Barriers.amount(t.world, t.owner) > 0.0 else 0.0


static func _stance(t: ItemTriggers.Trigger) -> float:
	return minf(t.value("share"), t.value("cap")) / 100.0 if t.still_for() >= t.value("still") else 0.0


## Walls for everybody of one's own about, and those outside are struck dumb.
static func _citadel(t: ItemTriggers.Trigger) -> void:
	if not t.is_player() or t.health_share() >= t.value("below") / 100.0 or not t.triggers.ready(t, t.value("wait")):
		return
	var at: Vector3 = t.world.players[t.owner.id].position
	t.show("shockwave", at, {"radius": t.value("radius"), "color": WARD, "duration": 2.5})
	for friend in t.friends(at, t.value("radius")):
		Barriers.add(t.world, friend, t.value("barrier"), "any", t.value("time"))
	for body in t.foes(at, t.value("radius"), 24):
		Effects.apply(t.world, t.owner, body, "stun", t.value("stun"), 1.0, 1, t.item.id)
