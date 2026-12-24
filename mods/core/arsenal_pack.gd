extends RefCounted
## The arsenal pack: what flies by itself and goes off. Rockets off the shoulder, charges that stick, shards, mines.
## Every number is per copy or said to be fixed, and grows linearly. A rocket is one event: each client flies it after
## its target by itself (ItemTriggers.Trigger.seek, seekers.gd), the server only knows when it arrives.

const PACK := "arsenal"
const COLOR := Color(1.0, 0.42, 0.3)

const FIRE := Color(1.0, 0.5, 0.15)
## Metres a second of a rocket as the clock counts it, and what its climb takes.
const ROCKET_SPEED := 24.0
const ROCKET_CLIMB := 0.35
## The most rockets one opened chest or one spell sends up.
const MOST_ROCKETS := 24


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# --- White ---
	_card(api, "sticky_charge", "white", {"hit": _sticky},
		{"chance": [10.0, 0.0, "%"], "share": [50.0, 50.0, "%"], "radius": [3.0, 0.0, "UNIT_METRES"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "chest_salute", "white", {"loot": _salute},
		{"rockets": [6.0, 6.0], "damage": [40.0, 0.0], "reach": [30.0, 0.0, "UNIT_METRES"]})
	_card(api, "opening_shot", "white", {"damage_bonus": _opening},
		{"bonus": [30.0, 30.0, "%"], "above": [90.0, 0.0, "%"]})
	_card(api, "tripwire", "white", {"ability": _tripwire},
		{"damage": [35.0, 35.0], "radius": [3.5, 0.0, "UNIT_METRES"], "wait": [0.8, 0.0, "UNIT_SECONDS"]})
	_card(api, "hot_shell", "white", {"hit": _hot_shell},
		{"damage": [35.0, 35.0], "radius": [3.5, 0.0, "UNIT_METRES"], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "dead_drop", "white", {"hurt": _dead_drop},
		{"damage": [45.0, 45.0], "radius": [4.0, 0.0, "UNIT_METRES"], "fuse": [0.6, 0.0, "UNIT_SECONDS"],
			"wait": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "bounty_fuse", "white", {"kill": _bounty},
		{"rockets": [8.0, 8.0], "damage": [40.0, 0.0], "reach": [30.0, 0.0, "UNIT_METRES"]})
	# --- Green ---
	_card(api, "shoulder_launcher", "green", {"hit": _launcher},
		{"chance": [10.0, 0.0, "%"], "share": [200.0, 200.0, "%"], "radius": [3.0, 0.0, "UNIT_METRES"]})
	_card(api, "salvo_rack", "green", {"ability": _salvo},
		{"rockets": [2.0, 2.0], "damage": [25.0, 0.0], "reach": [25.0, 0.0, "UNIT_METRES"]})
	_card(api, "shrapnel_jacket", "green", {"hit": _shrapnel},
		{"chance": [20.0, 0.0, "%"], "share": [40.0, 40.0, "%"], "shards": [3.0, 0.0], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "cluster_charge", "green", {"hit": _cluster},
		{"charges": [3.0, 0.0], "share": [25.0, 25.0, "%"], "radius": [2.5, 0.0, "UNIT_METRES"], "wait": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "sky_battery", "green", {"hit": _sky_battery},
		{"damage": [50.0, 50.0], "radius": [2.5, 0.0, "UNIT_METRES"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, "behemoth_barrel", "red", {"hit": _behemoth},
		{"share": [40.0, 40.0, "%"], "radius": [3.5, 0.0, "UNIT_METRES"]})
	_card(api, "doomsday_clock", "red", {"tick": _doomsday},
		{"damage": [200.0, 200.0], "radius": [6.0, 0.0, "UNIT_METRES"], "reach": [30.0, 0.0, "UNIT_METRES"],
			"fuse": [2.0, 0.0, "UNIT_SECONDS"], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "swarm_command", "red", {"hit": _swarm},
		{"rockets": [5.0, 0.0], "damage": [30.0, 30.0], "reach": [25.0, 0.0, "UNIT_METRES"], "wait": [3.0, 0.0, "UNIT_SECONDS"]})


## Not for enemies: a rocket that finds a player by itself is no fun to die by.
static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false})


## A share of the hit to everybody round the point.
static func _blast_share(t: ItemTriggers.Trigger, at: Vector3, share: float) -> void:
	for body in t.foes(at, t.value("radius")):
		t.deal_share(body, share)


static func _rocket(t: ItemTriggers.Trigger, body: Dictionary, radius: float, landed: Callable) -> void:
	var from := t.world.ref_pos(t.owner) + Vector3.UP * 0.7
	var seconds := ROCKET_CLIMB + from.distance_to(t.world.ref_pos(body)) / ROCKET_SPEED
	t.seek("seeker_rocket", from, body, seconds, landed, {"radius": radius, "color": FIRE})


## `n` rockets of a flat strength, one after another, shared out among those within reach.
static func _volley(t: ItemTriggers.Trigger, n: int) -> void:
	var foes := t.foes(t.world.ref_pos(t.owner), t.value("reach"), 12)
	if foes.is_empty():
		return
	var damage := t.value("damage")
	for k in mini(n, MOST_ROCKETS):
		var code := t.world.encode_ref(foes[k % foes.size()])
		t.world.after(0.07 * k, func() -> void:
			var body := t.world.decode_ref(code)
			if t.world.ref_alive(body) and t.world.ref_alive(t.owner):
				_rocket(t, body, 1.5, func(_at: Vector3, hit: Dictionary) -> void:
					if hit.kind != "none":
						t.deal(hit, damage, "physical")))


static func _sticky(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	t.seek("seeker_charge", t.world.ref_pos(t.target), t.target, t.value("wait"), func(at: Vector3, _body: Dictionary) -> void:
		_blast_share(t, at, t.value("share") / 100.0), {"radius": t.value("radius"), "color": FIRE})


static func _salute(t: ItemTriggers.Trigger) -> void:
	_volley(t, int(t.value("rockets")))


static func _opening(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.health_share_of(t.target) > t.value("above") / 100.0 else 0.0


static func _tripwire(t: ItemTriggers.Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or not def.movement:
		return
	var at := t.world.ref_pos(t.owner)
	t.seek("seeker_charge", at, {"kind": "none", "id": 0}, t.value("wait"), func(_at: Vector3, _body: Dictionary) -> void:
		t.area(at, t.value("radius"), t.value("damage"), "physical"), {"radius": t.value("radius"), "color": FIRE})


static func _launcher(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	_rocket(t, t.target, t.value("radius"), func(at: Vector3, _body: Dictionary) -> void:
		_blast_share(t, at, t.value("share") / 100.0))


## A spell, not a swing and not a dash: the rack fires along with it.
static func _salvo(t: ItemTriggers.Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def and not def.movement and not def.weapon:
		_volley(t, int(t.value("rockets")))


static func _shrapnel(t: ItemTriggers.Trigger) -> void:
	if t.crits == 0 and t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	var from := t.world.ref_pos(t.target)
	var bodies := t.foes(from, t.value("reach"), int(t.value("shards")), [t.target])
	if bodies.is_empty():
		return
	t.show("shards", from, {"targets": bodies.map(func(b: Dictionary) -> Vector3: return t.world.ref_pos(b)), "color": FIRE})
	for body in bodies:
		t.deal_share(body, t.value("share") / 100.0)


## Every hit bursts. A quick weak attack bursts as seldom as its proc says and as much harder, so that the card is worth
## the same to every weapon and a beam does not cover the field in fire.
static func _behemoth(t: ItemTriggers.Trigger) -> void:
	var odds := clampf(t.coef, 0.05, 1.0)
	if odds < 1.0 and t.world.rng.randf() >= odds:
		return
	var at := t.world.ref_pos(t.target)
	t.show("blast", at, {"radius": t.value("radius"), "color": FIRE})
	_blast_share(t, at, t.value("share") / 100.0 / odds)


static func _swarm(t: ItemTriggers.Trigger) -> void:
	if t.triggers.ready(t, t.value("wait")):
		_volley(t, int(t.value("rockets")))


static func _hot_shell(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.target)
	t.show("blast", at, {"radius": t.value("radius"), "color": FIRE})
	t.area(at, t.value("radius"), t.value("damage"), "physical")


## A charge that lies where it was put and goes off by itself.
static func _lay(t: ItemTriggers.Trigger, at: Vector3, fuse: float, blow: Callable) -> void:
	t.seek("seeker_charge", at, {"kind": "none", "id": 0}, fuse, func(_at: Vector3, _body: Dictionary) -> void:
		blow.call(), {"radius": t.value("radius"), "color": FIRE})


static func _dead_drop(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	_lay(t, at, t.value("fuse"), func() -> void: t.area(at, t.value("radius"), t.value("damage"), "physical"))


static func _bounty(t: ItemTriggers.Trigger) -> void:
	if t.elite != "" and t.chain == 0:
		_volley(t, int(t.value("rockets")))


## A crit scatters charges about its target; the crits of a quick weak attack as seldom as its proc says.
static func _cluster(t: ItemTriggers.Trigger) -> void:
	if t.crits == 0 or (t.coef < 1.0 and t.world.rng.randf() >= t.coef):
		return
	var at := t.world.ref_pos(t.target)
	var turn := t.world.rng.randf() * TAU
	for k in int(t.value("charges")):
		var a := turn + TAU * k / t.value("charges")
		var spot := at + Vector3(cos(a), 0.0, sin(a)) * 1.6
		_lay(t, spot, t.value("wait"), func() -> void: _blast_share(t, spot, t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0)))


static func _sky_battery(t: ItemTriggers.Trigger) -> void:
	if t.killed or not t.airborne() or not t.triggers.ready(t, t.value("wait")):
		return
	_rocket(t, t.target, t.value("radius"), func(at: Vector3, _body: Dictionary) -> void:
		t.area(at, t.value("radius"), t.value("damage"), "physical"))


## It strikes for whoever about has the most health left, after a warning that everybody sees.
static func _doomsday(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	var best := {}
	var most := 0.0
	for body in t.foes(t.world.ref_pos(t.owner), t.value("reach"), 64):
		var left := t.health_left(body)
		if left > most:
			most = left
			best = body
	if best.is_empty():
		return
	t.notes()["rest"] = t.world.run_time + t.value("wait")
	t.seek("seeker_charge", t.world.ref_pos(best), best, t.value("fuse"), func(at: Vector3, _body: Dictionary) -> void:
		t.area(at, t.value("radius"), t.value("damage"), "physical", 24), {"radius": t.value("radius"), "color": FIRE})
