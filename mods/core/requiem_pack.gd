extends RefCounted
## The requiem pack: the dead do not leave at once. Souls that look for the living, a lyre whose note goes from body to
## body, grief that makes stronger, and those who get up again on the other side. Every number is per copy or said to be
## fixed, and grows linearly.

const CardKit := preload("card_kit.gd")
const HarvestPack := preload("harvest_pack.gd")

const PACK := "requiem"
const COLOR := Color(0.5, 0.78, 1.0)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-2.md.
const POWER := {
	"wake_candle": 1.0, "grave_chill": 1.2, "black_ribbon": 1.0, "bone_whistle": 1.0, "ill_inheritance": 0.8,
	"long_vigil": 1.1, "restless_spirit": 1.1, "soul_jar": 1.1, "mourning_veil": 1.1, "mourners_lyre": 5.9,
	"sorrow_seal": 3.0, "second_toll": 3.0, "gravediggers_spade": 3.0, "dirge": 3.0, "shroud": 6.0,
	"tear_vial": 3.1, "open_grave": 6.1, "three_knives": 6.0, "death_mask": 17.8, "borrowed_face": 5.5,
	"hungry_skulls": 17.9, "reprieve": 18.0, "ferrymans_chain": 17.8
}

const SOUL := Color(0.55, 0.85, 1.0)
const COLD := Color(0.5, 0.85, 1.0)
const BONE := Color(0.85, 0.8, 0.68)
const NOBODY := {"kind": "none", "id": 0}
const SHADE := Color(0.25, 0.3, 0.45)
## The faces a dead elite lends (EliteDef id -> status effect), those of the base game; another's gives any of them.
const FACES := {"fiery": "face_ember", "shielded": "face_ward", "fast": "face_haste"}

## Metres a second of a soul as the clock counts it, and how long it hangs over the dead first.
const SOUL_SPEED := 14.0
const SOUL_RISE := 0.45
## Seconds between two notes of the lyre.
const NOTE := 0.11
## What counts as an ailment: the harmful effects of the base game.
const AILMENTS: Array[String] = ["burn", "poison", "bleed", "slow", "freeze", "stun", "armor_break", "ghostly", "corrosion"]


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": "grief", "color": SOUL, "priority": 1, "duration": 6.0, "max_stacks": 200, "stats": {"damage_pct": 1.0}})
	# Those who got up again: they strike hard and do not stay.
	api.effect({"id": "risen", "color": Color(0.45, 0.8, 1.0), "priority": 90, "duration": 20.0, "stats": {"damage_pct": 300.0},
		"buff": true})
	api.effect({"id": "face_ember", "color": Color(1.0, 0.55, 0.05), "priority": 2, "duration": 12.0, "stats": {"damage_pct": 30.0}, "buff": true})
	api.effect({"id": "face_ward", "color": Color(0.25, 0.55, 1.0), "priority": 2, "duration": 12.0, "stats": {BarrierPulse.STAT: 45.0}, "buff": true})
	api.effect({"id": "face_haste", "color": Color(0.75, 1.0, 0.2), "priority": 2, "duration": 12.0,
		"stats": {"move_speed_pct": 70.0, "attack_speed_pct": 55.0}, "buff": true})
	# The kills still owed for the life lent, one stack each.
	api.effect({"id": "reprieve", "color": SHADE, "priority": 80, "duration": 10.0, "max_stacks": 50, "buff": true})
	# --- White ---
	_card(api, "wake_candle", "white", {"kill": _candle},
		{"chance": [25.0, 0.0, "%"], "damage": [30.0, 30.0], "reach": [14.0, 0.0, "UNIT_METRES"]})
	_card(api, "grave_chill", "white", {"kill": _chill},
		{"time": [0.6, 0.6, "UNIT_SECONDS"], "radius": [3.0, 0.0, "UNIT_METRES"]})
	_card(api, "black_ribbon", "white", {"kill": _ribbon},
		{"bonus": [3.0, 3.0, "%"], "cap": [12.0, 12.0, "%"], "time": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "bone_whistle", "white", {"kill": _whistle, "damage_bonus": _whistled, "hit": _whistle_out},
		{"bonus": [25.0, 25.0, "%"]})
	_card(api, "ill_inheritance", "white", {"kill": _inherit},
		{"heirs": [1.0, 1.0], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "long_vigil", "white", {"kill": _vigil_broken, "damage_bonus": _vigil},
		{"bonus": [35.0, 35.0, "%"], "calm": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "restless_spirit", "white", {"tick": _spirit},
		{"damage": [35.0, 35.0], "reach": [12.0, 0.0, "UNIT_METRES"], "wait": [8.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "soul_jar", "white", {"kill": _jar_filled, "hurt": _jar_opened},
		{"souls": [2.0, 2.0], "damage": [20.0, 0.0]})
	# Later copies take off less: what a share kept off is worth grows faster than the share.
	_card(api, "mourning_veil", "white", {"kill": _veiled, "guard": _veil},
		{"share": [25.0, 10.0, "%", 55.0], "cap": [55.0, 0.0, "%"], "time": [4.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "mourners_lyre", "epic", {"hit": _lyre},
		{"chance": [30.0, 0.0, "%"], "share": [180.0, 180.0, "%"], "notes": [4.0, 0.0], "swell": [25.0, 0.0, "%"],
			"reach": [9.0, 0.0, "UNIT_METRES"], "time": [1.2, 0.0, "UNIT_SECONDS"]})
	_card(api, "sorrow_seal", "green", {"damage_bonus": _seal, "hit": _seal_mark},
		{"bonus": [60.0, 60.0, "%"], "kinds": [3.0, 0.0], "chance": [45.0, 0.0, "%"]},
		{"hit_effects": {"slow": 1, "bleed": 1, "poison": 1}})
	_card(api, "second_toll", "green", {"hit": _toll},
		{"chance": [20.0, 0.0, "%"], "share": [80.0, 80.0, "%"], "wait": [0.8, 0.0, "UNIT_SECONDS"]})
	_card(api, "gravediggers_spade", "green", {"hit": _spade}, {"below": [26.0, 26.0, "%"], "cap": [40.0, 0.0, "%"]})
	_card(api, "dirge", "green", {"damage_bonus": _dirge, "hit": _dirge_on},
		{"step": [15.0, 15.0, "%"], "cap": [120.0, 120.0, "%"]})
	_card(api, "shroud", "epic", {"hurt": _shroud},
		{"below": [35.0, 0.0, "%"], "time": [8.0, 0.0, "UNIT_SECONDS"], "speed": [70.0, 70.0, "%"], "wait": [30.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"max_health": 65.0}})
	_card(api, "tear_vial", "green", {"kill": _tears},
		{"every": [6.0, 0.0], "heal": [44.0, 44.0], "radius": [15.0, 0.0, "UNIT_METRES"]})
	# --- Red ---
	_card(api, "open_grave", "epic", {"kill": _grave},
		{"damage": [24.0, 24.0], "radius": [5.0, 0.0, "UNIT_METRES"], "time": [4.0, 0.0, "UNIT_SECONDS"],
			"wait": [18.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "three_knives", "epic", {"kill": _knives},
		{"knives": [3.0, 0.0], "damage": [15.0, 15.0], "reach": [16.0, 0.0, "UNIT_METRES"]})
	_card(api, "death_mask", "red", {"kill": _mask},
		{"chance": [18.0, 18.0, "%"], "time": [42.0, 0.0, "UNIT_SECONDS"], "bonus": [300.0, 0.0, "%"], "most": [6.0, 0.0]})
	_card(api, "borrowed_face", "epic", {"kill": _face, "hit": _face_burns},
		{"time": [20.0, 20.0, "UNIT_SECONDS"], "every": [25.0, 0.0], "dps": [12.0, 0.0]})
	_card(api, "hungry_skulls", "red", {"kill": _skulls_fed, "heal": _skulls},
		{"need": [10.0, 0.0], "damage": [270.0, 270.0], "heal": [4.0, 0.0], "reach": [22.0, 0.0, "UNIT_METRES"], "most": [4.0, 0.0]})
	_card(api, "reprieve", "red", {"dying": _reprieve, "kill": _reprieve_paid, "tick": _reprieve_over},
		{"time": [15.0, 15.0, "UNIT_SECONDS"], "kills": [4.0, 0.0], "wait": [80.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"max_health": 150.0, "damage_pct": 30.0}})
	_card(api, "ferrymans_chain", "red", {"hit": _chain},
		{"chance": [35.0, 0.0, "%"], "share": [420.0, 420.0, "%"], "bodies": [7.0, 0.0], "reach": [14.0, 0.0, "UNIT_METRES"],
			"wait": [8.0, 0.0, "UNIT_SECONDS"]})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


## Sends something from the dead after each of `bodies`.
static func _souls(t: ItemTriggers.Trigger, look: String, bodies: Array[Dictionary], damage: float) -> void:
	var from := t.position + Vector3.UP * 0.8
	for k in bodies.size():
		var seconds := SOUL_RISE + 0.08 * k + from.distance_to(t.world.ref_pos(bodies[k])) / SOUL_SPEED
		t.seek(look, from, bodies[k], seconds, func(_at: Vector3, body: Dictionary) -> void:
			if body.kind != "none":
				t.deal(body, damage), {"color": SOUL, "turn": k})


static func _candle(t: ItemTriggers.Trigger) -> void:
	if t.chain < ItemTriggers.MAX_CHAIN and t.times(t.value("chance") / 100.0) > 0:
		_souls(t, "seeker_soul", t.foes(t.position, t.value("reach"), 1), t.value("damage"))


static func _chill(t: ItemTriggers.Trigger) -> void:
	var bodies := t.foes(t.position, t.value("radius"), 10)
	if bodies.is_empty():
		return
	t.show("shockwave", t.position, {"radius": t.value("radius"), "color": COLD, "duration": 1.6})
	for body in bodies:
		Effects.apply(t.world, t.owner, body, "slow", t.value("time"), 1.0, 1, t.item.id)


static func _ribbon(t: ItemTriggers.Trigger) -> void:
	var have := Effects.stacks(t.world, t.owner, "grief")
	t.buff("grief", mini(have + roundi(t.value("bonus")), roundi(t.value("cap"))), t.value("time"))


## The note goes on from body to body, each time to one that has not heard it, and louder; the last one is struck dumb.
static func _lyre(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) > 0:
		_note(t, t.world.ref_pos(t.target), [t.target], 0)


static func _note(t: ItemTriggers.Trigger, from: Vector3, heard: Array, n: int) -> void:
	var next: Dictionary = NOBODY
	var best := INF
	for body in t.foes(from, t.value("reach"), 8, heard):
		var far := t.world.ref_pos(body).distance_squared_to(from)
		if far < best:
			best = far
			next = body
	if next.kind == "none":
		return
	var to := t.world.ref_pos(next)
	t.show("lyre_note", from, {"to": to, "note": n, "color": SOUL})
	t.deal_share(next, t.value("share") / 100.0 * (1.0 + t.value("swell") / 100.0 * n))
	if n + 1 >= int(t.value("notes")):
		if t.world.ref_alive(next):
			Effects.apply(t.world, t.owner, next, "stun", t.value("time"), 1.0, 1, t.item.id)
		return
	t.world.after(NOTE, func() -> void:
		if t.world.ref_alive(t.owner):
			_note(t, to, heard + [next], n + 1))


static func _kinds(t: ItemTriggers.Trigger) -> int:
	var n := 0
	for id in AILMENTS:
		n += 1 if Effects.stacks(t.world, t.target, id) > 0 else 0
	return n


static func _seal(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if _kinds(t) >= int(t.value("kinds")) else 0.0


## It brings what it asks for itself, one kind after another.
static func _seal_mark(t: ItemTriggers.Trigger) -> void:
	if not t.killed and t.times(t.value("chance") / 100.0 * t.coef) > 0:
		t.apply(t.target, ["slow", "bleed", "poison"][t.triggers.count(t) % 3])


## A crit always echoes, another hit by chance; a quick weak attack as seldom as its proc says.
static func _toll(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.times((1.0 if t.crits > 0 else t.value("chance") / 100.0) * t.coef) == 0:
		return
	t.seek("", Vector3.ZERO, t.target, t.value("wait"), func(at: Vector3, body: Dictionary) -> void:
		if body.kind != "none":
			t.show("shockwave", at, {"radius": 1.6, "color": BONE})
			t.deal_share(body, t.value("share") / 100.0))


static func _knives(t: ItemTriggers.Trigger) -> void:
	if t.chain >= ItemTriggers.MAX_CHAIN:
		return
	var foes := t.foes(t.position, t.value("reach"), int(t.value("knives")))
	if foes.is_empty():
		return
	# With fewer about than knives, several go for one.
	var bodies: Array[Dictionary] = []
	for k in int(t.value("knives")):
		bodies.append(foes[k % foes.size()])
	_souls(t, "seeker_knife", bodies, t.value("damage"))


## The dead gets up as it was, on the owner's side, and falls for good when its time is over.
static func _mask(t: ItemTriggers.Trigger) -> void:
	if t.victim == "" or t.times(t.value("chance") / 100.0) == 0:
		return
	var world := t.world
	var mine: Array = (t.notes().get("risen", []) as Array).filter(func(code: int) -> bool:
		return world.ref_alive(world.decode_ref(code)))
	if mine.size() >= int(t.value("most")):
		return
	var slot := world.spawn_ally(t.victim, t.position, t.owner)
	if slot < 0:
		return
	var ghost := {"kind": "enemy", "id": slot}
	var code := world.encode_ref(ghost)
	mine.append(code)
	t.notes()["risen"] = mine
	Effects.apply(world, t.owner, ghost, "risen", t.value("time") + 1.0, 1.0, 1, t.item.id)
	t.show("shockwave", t.position, {"radius": 2.5, "color": SOUL, "duration": 2.0})
	world.after(t.value("time"), func() -> void:
		var now := world.decode_ref(code)
		if world.ref_alive(now) and world.enemies.sides.is_ally(now.id):
			world.enemies.sides.ally_died(NOBODY, now.id))


static func _whistle(t: ItemTriggers.Trigger) -> void:
	t.notes()["called"] = true


## Only for an attack: what items deal would use it up unseen.
static func _whistled(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.coef > 0.0 and t.notes().get("called", false) else 0.0


static func _whistle_out(t: ItemTriggers.Trigger) -> void:
	t.notes().erase("called")


## What ailed the dead goes to the nearest of the living.
static func _inherit(t: ItemTriggers.Trigger) -> void:
	var ills: Array = ["burn", "poison", "bleed", "slow"].filter(func(id: String) -> bool: return t.victim_effects.has(id))
	if ills.is_empty() or t.chain >= ItemTriggers.MAX_CHAIN:
		return
	for body in t.foes(t.position, t.value("reach"), int(t.value("heirs"))):
		for id: String in ills:
			t.apply(body, id, 1.0, int(t.victim_effects[id]))


static func _vigil_broken(t: ItemTriggers.Trigger) -> void:
	t.notes()["killed"] = t.world.run_time


static func _vigil(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.run_time - float(t.notes().get("killed", -INF)) >= t.value("calm") else 0.0


static func _spirit(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	t.position = t.world.ref_pos(t.owner)
	var bodies := t.foes(t.position, t.value("reach"), 1)
	if not bodies.is_empty():
		t.notes()["rest"] = t.world.run_time + t.value("wait")
		_souls(t, "seeker_soul", bodies, t.value("damage"))


## Nobody is left to linger, bosses aside.
static func _spade(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.target.kind != "enemy":
		return
	var e := t.world.enemies
	if not e.defs[e.etype[t.target.id]].boss.is_empty():
		return
	if t.health_share_of(t.target) <= minf(t.value("below"), t.value("cap")) / 100.0:
		t.show("burst", t.world.ref_pos(t.target), {"color": BONE})
		t.deal(t.target, e.hp[t.target.id] * 2.0 + 1.0, "pure")


static func _dirge(t: ItemTriggers.Trigger) -> float:
	var notes := t.notes()
	return minf(float(notes.get("heat", 0.0)) * t.value("step"), t.value("cap")) / 100.0 if notes.get("whom") == t.target else 0.0


## Louder with every hit on the same one, by the attack's proc, so that quick and slow weapons sing alike.
static func _dirge_on(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if notes.get("whom") != t.target:
		notes["whom"] = t.target
		notes["heat"] = 0.0
	notes["heat"] += t.coef


static func _grave(t: ItemTriggers.Trigger) -> void:
	if t.chain > 0 or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.position
	for k in roundi(t.value("time") * 2.0):
		t.world.after(0.5 * k, func() -> void:
			if not t.world.ref_alive(t.owner):
				return
			if k % 2 == 0:
				t.show("shockwave", at, {"radius": t.value("radius"), "color": SOUL, "duration": 1.2})
			for body in t.area(at, t.value("radius"), t.value("damage"), "magical", 24):
				if t.world.ref_alive(body):
					Effects.apply(t.world, t.owner, body, "slow", 0.8, 1.0, 1, t.item.id))


# --- The later cards ---------------------------------------------------------

static func _jar_filled(t: ItemTriggers.Trigger) -> void:
	t.notes()["souls"] = mini(int(t.notes().get("souls", 0)) + 1, int(t.value("souls")))


## Whoever hurts the owner has them all at once.
static func _jar_opened(t: ItemTriggers.Trigger) -> void:
	var n := int(t.notes().get("souls", 0))
	if n == 0:
		return
	t.notes()["souls"] = 0
	t.position = t.world.ref_pos(t.owner)
	var bodies: Array[Dictionary] = []
	for k in n:
		bodies.append(t.target)
	_souls(t, "seeker_soul", bodies, t.value("damage"))


static func _veiled(t: ItemTriggers.Trigger) -> void:
	t.notes()["until"] = t.world.run_time + t.value("time")


static func _veil(t: ItemTriggers.Trigger) -> float:
	if t.world.run_time > float(t.notes().get("until", -INF)):
		return 0.0
	t.notes().erase("until")
	return minf(t.value("share"), t.value("cap")) / 100.0


## Nobody sees the owner for a while: those who came for him lose him.
static func _shroud(t: ItemTriggers.Trigger) -> void:
	if t.health_share() >= t.value("below") / 100.0 or not t.triggers.ready(t, t.value("wait")):
		return
	var world := t.world
	var owner := t.owner
	world.set_targeting(owner, {"hidden": true}, t.item.id)
	t.buff("haste", roundi(t.value("speed") / 5.0), t.value("time"))
	t.show("shroud", world.ref_pos(owner), {"important": true, "seconds": t.value("time"), "peer": owner.id, "color": SHADE})
	var card := t.item.id
	world.after(t.value("time"), func() -> void: world.set_targeting(owner, {}, card))


static func _tears(t: ItemTriggers.Trigger) -> void:
	if t.triggers.count(t) % int(t.value("every")) != 0:
		return
	var at := t.world.ref_pos(t.owner)
	t.show("shockwave", at, {"radius": 5.0, "color": SOUL, "duration": 2.0})
	for friend in t.friends(at, t.value("radius")):
		t.world.ref_heal(friend, t.value("heal"), t.owner)


## A dead elite's power goes over to who killed it; now and then a common one has a face to lend, too.
static func _face(t: ItemTriggers.Trigger) -> void:
	if t.elite == "" and t.triggers.count(t) % int(t.value("every")) != 0:
		return
	var face: String = FACES.get(t.elite, FACES.values()[t.world.rng.randi() % FACES.size()])
	t.buff(face, 1, t.value("time"))
	t.show("shockwave", t.world.ref_pos(t.owner), {"radius": 3.0, "color": (Content.effects[face] as EffectDef).color, "duration": 1.6})


static func _face_burns(t: ItemTriggers.Trigger) -> void:
	if not t.killed and Effects.stacks(t.world, t.owner, "face_ember") > 0 and t.times(t.coef) > 0:
		t.apply(t.target, "burn", t.value("dps") / HarvestPack.BURN)


static func _skulls_fed(t: ItemTriggers.Trigger) -> void:
	t.heal(t.value("heal"))


## Healing feeds them, needed or not; full, they fly, no more than a few a second. A skull's own bite feeds nothing
## (Trigger.feeds_nothing): no life stolen and no card set off by its kill, or one skull would call the next for ever.
static func _skulls(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var need := t.value("need")
	notes["fed"] = minf(float(notes.get("fed", 0.0)) + t.amount, need * t.value("most"))
	if notes.fed < need or not CardKit.rested(t, "rest", 1.0):
		return
	t.position = t.world.ref_pos(t.owner)
	var foes := CardKit.nearest(t, t.position, t.value("reach"), int(notes.fed / need))
	if foes.is_empty():
		notes["rest"] = 0.0
		return
	var bodies: Array[Dictionary] = []
	for k in int(notes.fed / need):
		bodies.append(foes[k % foes.size()])
	notes["fed"] -= need * bodies.size()
	t.feeds_nothing = true
	_souls(t, "seeker_skull", bodies, t.value("damage"))


## Death lends a few seconds, whole and well, and wants lives for them.
static func _reprieve(t: ItemTriggers.Trigger) -> bool:
	if not t.triggers.ready(t, t.value("wait")):
		return false
	var p := CardKit.player(t)
	t.hp = float(p.stats["max_health"])
	t.notes()["owed"] = int(t.value("kills"))
	t.notes()["until"] = t.world.run_time + t.value("time")
	# He is dead until this is over: the sign of it comes right after, and before the safety, which would keep it off.
	t.world.after(0.0, func() -> void:
		var owed := int(t.notes().get("owed", 0))
		if owed > 0:
			Effects.apply(t.world, t.owner, t.owner, "reprieve", t.value("time") + 0.5, 1.0, owed, t.item.id)
			p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), 1.0))
	t.show("shockwave", p.position, {"radius": 6.0, "color": SHADE, "duration": 2.5})
	return true


static func _reprieve_paid(t: ItemTriggers.Trigger) -> void:
	var owed := int(t.notes().get("owed", 0))
	if owed == 0:
		return
	t.notes()["owed"] = owed - 1
	var p := CardKit.player(t)
	if owed == 1:
		CardKit.strip(p, "reprieve")
		t.show("shockwave", p.position, {"radius": 6.0, "color": SOUL, "duration": 2.5})
	elif p.effects.has(Effects.index_of("reprieve")):
		p.effects[Effects.index_of("reprieve")][1] = owed - 1


static func _reprieve_over(t: ItemTriggers.Trigger) -> void:
	if int(t.notes().get("owed", 0)) == 0 or t.world.run_time < float(t.notes().until):
		return
	var p := CardKit.player(t)
	p.clear_barriers()
	# Nobody's blow: it is what was owed, and no card but another that forbids to die answers it. One who cannot be hurt
	# just now pays a moment later.
	if not Combat.deal(t.world, NOBODY, t.owner, p.hp * 100.0, "pure", 0.0, {"source": t.item.id, "dot": true}).is_empty():
		t.notes()["owed"] = 0


## Everybody about is dragged to the one who was struck.
static func _chain(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) == 0 or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var at := t.world.ref_pos(t.target)
	var bodies := CardKit.nearest(t, at, t.value("reach"), int(t.value("bodies")), [t.target])
	t.show("agony_chain", at, {"targets": bodies.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b)), "color": SOUL})
	CardKit.gather(t, bodies, at)
	for body in bodies:
		t.deal_share(body, t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0))
