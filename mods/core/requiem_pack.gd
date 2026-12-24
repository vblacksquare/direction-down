extends RefCounted
## The requiem pack: the dead do not leave at once. Souls that look for the living, a lyre whose note goes from body to
## body, grief that makes stronger, and those who get up again on the other side. Every number is per copy or said to be
## fixed, and grows linearly.

const PACK := "requiem"
const COLOR := Color(0.5, 0.78, 1.0)

const SOUL := Color(0.55, 0.85, 1.0)
const COLD := Color(0.5, 0.85, 1.0)
const BONE := Color(0.85, 0.8, 0.68)
const NOBODY := {"kind": "none", "id": 0}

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
	# --- White ---
	_card(api, "wake_candle", "white", {"kill": _candle},
		{"chance": [40.0, 0.0, "%"], "damage": [30.0, 30.0], "reach": [14.0, 0.0, "UNIT_METRES"]})
	_card(api, "grave_chill", "white", {"kill": _chill},
		{"time": [1.0, 1.0, "UNIT_SECONDS"], "radius": [4.5, 0.0, "UNIT_METRES"]})
	_card(api, "black_ribbon", "white", {"kill": _ribbon},
		{"bonus": [4.0, 4.0, "%"], "cap": [20.0, 20.0, "%"], "time": [6.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "mourners_lyre", "green", {"hit": _lyre},
		{"chance": [25.0, 0.0, "%"], "share": [25.0, 25.0, "%"], "notes": [4.0, 0.0], "swell": [25.0, 0.0, "%"],
			"reach": [9.0, 0.0, "UNIT_METRES"], "time": [0.6, 0.0, "UNIT_SECONDS"]})
	_card(api, "sorrow_seal", "green", {"damage_bonus": _seal, "hit": _seal_mark},
		{"bonus": [35.0, 35.0, "%"], "kinds": [3.0, 0.0], "chance": [15.0, 0.0, "%"]},
		{"hit_effects": {"slow": 1, "bleed": 1, "poison": 1}})
	_card(api, "second_toll", "green", {"hit": _toll},
		{"chance": [20.0, 0.0, "%"], "share": [60.0, 60.0, "%"], "wait": [0.8, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, "three_knives", "red", {"kill": _knives},
		{"knives": [3.0, 0.0], "damage": [45.0, 45.0], "reach": [16.0, 0.0, "UNIT_METRES"]})
	_card(api, "death_mask", "red", {"kill": _mask},
		{"chance": [7.0, 7.0, "%"], "time": [20.0, 0.0, "UNIT_SECONDS"], "bonus": [300.0, 0.0, "%"], "most": [4.0, 0.0]})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false}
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


static func _toll(t: ItemTriggers.Trigger) -> void:
	if t.killed or (t.crits == 0 and t.times(t.value("chance") / 100.0 * t.coef) == 0):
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
