extends RefCounted
## The arsenal pack: what flies by itself and goes off. Rockets off the shoulder, charges that stick, shards, mines.
## Every number is per copy or said to be fixed, and grows linearly. A rocket is one event: each client flies it after
## its target by itself (ItemTriggers.Trigger.seek, seekers.gd), the server only knows when it arrives.

const CardKit := preload("card_kit.gd")

const PACK := "arsenal"
const COLOR := Color(1.0, 0.42, 0.3)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-1.md.
const POWER := {
	"sticky_charge": 1.2, "chest_salute": 1.0, "opening_shot": 0.9, "tripwire": 0.9, "hot_shell": 1.1,
	"dead_drop": 0.9, "bounty_fuse": 1.1, "siege_rounds": 1.0, "steel_star": 1.0, "shoulder_launcher": 6.0,
	"salvo_rack": 3.0, "shrapnel_jacket": 3.1, "cluster_charge": 3.1, "sky_battery": 3.0, "field_sentry": 6.2,
	"magma_lobber": 3.1, "behemoth_barrel": 17.6, "doomsday_clock": 6.1, "swarm_command": 6.0,
	"rocket_mother": 18.2, "orbital_lens": 18.1, "loyal_drone": 18.2, "slow_star": 6.0
}

const FIRE := Color(1.0, 0.5, 0.15)
const STEEL := Color(0.75, 0.8, 0.86)
const VOLT := Color(0.6, 0.75, 1.0)
const NOBODY := {"kind": "none", "id": 0}
## Metres a second of a rocket as the clock counts it, and what its climb takes.
const ROCKET_SPEED := 24.0
const ROCKET_CLIMB := 0.35
## The most rockets one opened chest or one spell sends up.
const MOST_ROCKETS := 24
## The card that gives every rocket company.
const MOTHER := "rocket_mother"
## Metres a second of the slow star, and the seconds between its strokes.
const STAR_SPEED := 6.0
const STAR_BEAT := 0.25
## Damage a second of one stack of the burn, as in the harvest pack.
const BURN := 4.0


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# --- White ---
	_card(api, "sticky_charge", "white", {"hit": _sticky},
		{"chance": [10.0, 0.0, "%"], "share": [50.0, 50.0, "%"], "radius": [3.0, 0.0, "UNIT_METRES"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "chest_salute", "white", {"loot": _salute},
		{"rockets": [6.0, 6.0], "damage": [10.0, 0.0], "reach": [30.0, 0.0, "UNIT_METRES"]})
	_card(api, "opening_shot", "white", {"damage_bonus": _opening},
		{"bonus": [30.0, 30.0, "%"], "above": [90.0, 0.0, "%"]})
	_card(api, "tripwire", "white", {"ability": _tripwire},
		{"damage": [50.0, 50.0], "radius": [3.5, 0.0, "UNIT_METRES"], "wait": [0.8, 0.0, "UNIT_SECONDS"]})
	_card(api, "hot_shell", "white", {"hit": _hot_shell},
		{"damage": [20.0, 20.0], "radius": [3.5, 0.0, "UNIT_METRES"], "wait": [20.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "dead_drop", "white", {"hurt": _dead_drop},
		{"damage": [25.0, 25.0], "radius": [4.0, 0.0, "UNIT_METRES"], "fuse": [0.6, 0.0, "UNIT_SECONDS"],
			"wait": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "bounty_fuse", "white", {"kill": _bounty},
		{"rockets": [8.0, 8.0], "damage": [20.0, 0.0], "reach": [30.0, 0.0, "UNIT_METRES"]})
	_card(api, "siege_rounds", "white", {"damage_bonus": _siege}, {"bonus": [50.0, 50.0, "%"]})
	_card(api, "steel_star", "white", {"ability": _star},
		{"damage": [15.0, 15.0], "stars": [3.0, 0.0], "wait": [6.0, 0.0, "UNIT_SECONDS"], "reach": [28.0, 0.0, "UNIT_METRES"]})
	# --- Green ---
	_card(api, "shoulder_launcher", "epic", {"hit": _launcher},
		{"chance": [10.0, 0.0, "%"], "share": [240.0, 240.0, "%"], "radius": [3.0, 0.0, "UNIT_METRES"]})
	_card(api, "salvo_rack", "green", {"ability": _salvo},
		{"rockets": [2.0, 2.0], "damage": [19.0, 0.0], "reach": [25.0, 0.0, "UNIT_METRES"]})
	_card(api, "shrapnel_jacket", "green", {"hit": _shrapnel},
		{"chance": [20.0, 0.0, "%"], "share": [150.0, 150.0, "%"], "shards": [3.0, 0.0], "reach": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "cluster_charge", "green", {"hit": _cluster},
		{"charges": [3.0, 0.0], "share": [22.0, 22.0, "%"], "radius": [2.5, 0.0, "UNIT_METRES"], "wait": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "sky_battery", "green", {"hit": _sky_battery},
		{"damage": [16.0, 16.0], "radius": [2.5, 0.0, "UNIT_METRES"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "field_sentry", "epic", {"ability": _sentry},
		{"damage": [14.0, 14.0], "reach": [18.0, 0.0, "UNIT_METRES"], "time": [12.0, 0.0, "UNIT_SECONDS"],
			"every": [0.5, 0.0, "UNIT_SECONDS"], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "magma_lobber", "green", {"hit": _magma},
		{"chance": [10.0, 0.0, "%"], "lumps": [3.0, 0.0], "share": [30.0, 30.0, "%"], "dps": [3.0, 3.0],
			"radius": [2.5, 0.0, "UNIT_METRES"], "wait": [0.8, 0.0, "UNIT_SECONDS"]}, {"hit_effects": {"burn": 1}})
	# --- Red ---
	_card(api, "behemoth_barrel", "red", {"hit": _behemoth},
		{"share": [60.0, 60.0, "%"], "radius": [4.5, 0.0, "UNIT_METRES"]})
	_card(api, "doomsday_clock", "epic", {"tick": _doomsday},
		{"damage": [280.0, 280.0], "radius": [6.0, 0.0, "UNIT_METRES"], "reach": [30.0, 0.0, "UNIT_METRES"],
			"fuse": [2.0, 0.0, "UNIT_SECONDS"], "wait": [60.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "swarm_command", "epic", {"hit": _swarm},
		{"rockets": [5.0, 0.0], "damage": [47.0, 47.0], "reach": [25.0, 0.0, "UNIT_METRES"], "wait": [15.0, 0.0, "UNIT_SECONDS"]})
	_card(api, MOTHER, "red", {"tick": _mother},
		{"extra": [2.0, 2.0], "most": [6.0, 0.0], "damage": [26.0, 0.0], "radius": [3.0, 0.0, "UNIT_METRES"], "reach": [28.0, 0.0, "UNIT_METRES"],
			"wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "orbital_lens", "red", {"hit": _orbital},
		{"chance": [10.0, 0.0, "%"], "per": [10.0, 0.0], "cap": [60.0, 0.0, "%"], "share": [470.0, 470.0, "%"],
			"radius": [5.0, 0.0, "UNIT_METRES"], "fuse": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "loyal_drone", "red", {"hit": _drone_told, "tick": _drone},
		{"damage": [10.0, 10.0], "every": [0.5, 0.0, "UNIT_SECONDS"], "reach": [28.0, 0.0, "UNIT_METRES"], "shots": [6.0, 0.0],
			"rocket": [35.0, 35.0], "radius": [3.0, 0.0, "UNIT_METRES"]})
	_card(api, "slow_star", "epic", {"ability": _slow_star},
		{"damage": [18.0, 18.0], "blast": [230.0, 230.0], "most": [6.0, 0.0], "radius": [7.0, 0.0, "UNIT_METRES"],
			"time": [4.0, 0.0, "UNIT_SECONDS"], "wait": [60.0, 0.0, "UNIT_SECONDS"]})


## Not for enemies: a rocket that finds a player by itself is no fun to die by.
static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


## A share of the hit to everybody round the point.
static func _blast_share(t: ItemTriggers.Trigger, at: Vector3, share: float) -> void:
	for body in t.foes(at, t.value("radius")):
		t.deal_share(body, share)


## A rocket after a body, and those the rocket mother sends along with it: each after somebody else, if there is.
static func _rocket(t: ItemTriggers.Trigger, body: Dictionary, radius: float, landed: Callable) -> void:
	_launch(t, body, radius, landed)
	var copies := t.world.ref_stacks(t.owner, MOTHER)
	if copies <= 0:
		return
	var mother: ItemDef = Content.items[MOTHER]
	var others := t.foes(t.world.ref_pos(t.owner), mother.value("reach", copies), 12, [body])
	for k in mini(int(mother.value("extra", copies)), int(mother.value("most", copies))):
		_launch(t, others[t.world.rng.randi() % others.size()] if not others.is_empty() else body, radius, landed)


static func _launch(t: ItemTriggers.Trigger, body: Dictionary, radius: float, landed: Callable) -> void:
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
	if CardKit.is_spell(t):
		_volley(t, int(t.value("rockets")))


## A crit always throws them, another hit by chance; a quick weak attack as seldom as its proc says.
static func _shrapnel(t: ItemTriggers.Trigger) -> void:
	if t.times((1.0 if t.crits > 0 else t.value("chance") / 100.0) * t.coef) == 0:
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


## By the hit's proc: one who is always in the air and hits ten times a second would fire it several times as often.
static func _sky_battery(t: ItemTriggers.Trigger) -> void:
	if t.killed or not t.airborne() or t.times(t.coef) == 0 or not t.triggers.ready(t, t.value("wait")):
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


# --- The later cards ---------------------------------------------------------

static func _siege(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if CardKit.is_great(t, t.target) else 0.0


## The one nearest to where the owner looks, within `reach` metres and sight; {"kind": "none"} for nobody.
static func _aimed_at(t: ItemTriggers.Trigger, reach: float) -> Dictionary:
	var aim := t.world.ref_aim(t.owner)
	var best := NOBODY
	var least := 0.6  # of the angle's cosine: nothing behind the back
	for body in t.foes(aim.origin, reach, 48):
		var close := ((t.world.ref_pos(body) - aim.origin) as Vector3).normalized().dot(aim.dir)
		if close > least:
			least = close
			best = body
	return best


## Stars wait in the sleeve and come back one by one: the first strokes of a fight throw them all.
static func _star(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_primary(t):
		return
	var notes := t.notes()
	var now := t.world.run_time
	# The time at which the sleeve would be full: each star thrown puts it off by `wait`.
	var full := maxf(float(notes.get("full", now)), now)
	if full - now > t.value("wait") * (t.value("stars") - 1.0) or not CardKit.rested(t, "hand", 0.2):
		return
	var body := _aimed_at(t, t.value("reach"))
	if body.kind == "none":
		return
	notes["full"] = full + t.value("wait")
	var from := t.world.ref_pos(t.owner) + Vector3.UP * 0.3
	t.seek("seeker_star", from, body, 0.08 + from.distance_to(t.world.ref_pos(body)) / 45.0,
		func(_at: Vector3, hit: Dictionary) -> void:
			if hit.kind != "none":
				t.deal(hit, t.value("damage"), "physical"), {"color": STEEL})


static func _sentry(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t) or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var at: Vector3 = CardKit.player(t).position
	var muzzle := at + Vector3.UP * 1.1
	t.show("sentry", at, {"important": true, "seconds": t.value("time"), "color": FIRE})
	CardKit.beat(t, t.value("every"), int(t.value("time") / t.value("every")), func(k: int) -> void:
		for body in CardKit.nearest(t, at, t.value("reach"), 1 if k > 0 else 0):
			t.show("sentry_shot", muzzle, {"to": t.world.ref_pos(body), "color": FIRE})
			t.deal(body, t.value("damage"), "physical"))


## Three molten lumps fly out of the wound and burn where they come down.
static func _magma(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	var from := t.world.ref_pos(t.target)
	var turn := t.world.rng.randf() * TAU
	for k in int(t.value("lumps")):
		var a := turn + TAU * k / t.value("lumps")
		var spot := from + Vector3(cos(a), 0.0, sin(a)) * t.world.rng.randf_range(1.5, 3.0)
		t.seek("seeker_magma", from, NOBODY, t.value("wait") + 0.08 * k, func(_at: Vector3, _body: Dictionary) -> void:
			for body in t.foes(spot, t.value("radius")):
				t.deal_share(body, t.value("share") / 100.0)
				if t.world.ref_alive(body):
					t.apply(body, "burn", t.value("dps") / BURN), {"to": spot, "radius": t.value("radius"), "color": FIRE})


## The mother keeps a rocket of her own in the air.
static func _mother(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	var bodies := CardKit.nearest(t, t.world.ref_pos(t.owner), t.value("reach"), 1)
	if bodies.is_empty():
		return
	t.notes()["rest"] = t.world.run_time + t.value("wait")
	_rocket(t, bodies[0], t.value("radius"), func(at: Vector3, _body: Dictionary) -> void:
		t.area(at, t.value("radius"), t.value("damage"), "physical"))


## The harder the blow, the likelier the sky answers it.
static func _orbital(t: ItemTriggers.Trigger) -> void:
	var odds := minf(t.value("chance") + t.amount / maxf(t.coef, 0.05) / t.value("per"), t.value("cap")) / 100.0
	if t.times(odds * minf(t.coef, 1.0)) == 0:
		return
	var at := t.world.ref_pos(t.target)
	# A weak quick hit calls it as seldom as its proc says and as hard as a full one.
	var share := t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0)
	t.show("orbital", at, {"important": true, "radius": t.value("radius"), "seconds": t.value("fuse"), "color": VOLT})
	t.world.after(t.value("fuse"), func() -> void:
		if t.world.ref_alive(t.owner):
			_blast_share(t, at, share))


static func _drone_told(t: ItemTriggers.Trigger) -> void:
	if not t.killed:
		t.notes()["whom"] = t.world.encode_ref(t.target)


## It shoots at whom its owner last struck, else at the nearest; every eighth shot is a rocket.
static func _drone(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	if not t.triggers.ready(t, t.value("every")):
		return
	var from := t.world.ref_pos(t.owner) + Vector3.UP * 0.9
	var whom := t.world.decode_ref(int(notes.get("whom", 0)))
	if not t.world.ref_alive(whom) or t.world.ref_pos(whom).distance_to(from) > t.value("reach"):
		var bodies := CardKit.nearest(t, from, t.value("reach"), 1)
		if bodies.is_empty():
			return
		whom = bodies[0]
	notes["shots"] = int(notes.get("shots", 0)) + 1
	if int(notes.shots) % int(t.value("shots")) == 0:
		_rocket(t, whom, t.value("radius"), func(at: Vector3, _body: Dictionary) -> void:
			t.area(at, t.value("radius"), t.value("rocket"), "physical"))
		return
	t.show("sentry_shot", from, {"to": t.world.ref_pos(whom), "color": VOLT, "drone": true, "peer": t.owner.id})
	t.deal(whom, t.value("damage"), "physical")


## A slow ball of lightning goes where the owner looked, strikes all about it on its way and bursts at the end of it.
static func _slow_star(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t) or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var aim := t.world.ref_aim(t.owner)
	var way := Vector3(aim.dir.x, clampf(aim.dir.y, -0.1, 0.3), aim.dir.z).normalized()
	var far := STAR_SPEED * t.value("time")
	var from: Vector3 = aim.origin
	var to := CardKit.flight_end(t.world, from, way, far)
	t.show("slow_star", from, {"important": true, "to": to, "seconds": t.value("time"), "radius": t.value("radius"), "color": VOLT})
	var beats := int(t.value("time") / STAR_BEAT)
	CardKit.beat(t, STAR_BEAT, beats + 1, func(k: int) -> void:
		var at := from.lerp(to, float(k) / beats)
		if k == beats:
			t.area(at, t.value("radius"), t.value("blast"), "magical", 32)
			return
		var bodies := t.foes(at, t.value("radius"), int(t.value("most")))
		# Two of the strokes are drawn, others each time: a whole bush of lightning four times a second is a lot to make.
		if not bodies.is_empty():
			var first := k * 2 % bodies.size()
			t.arcs(at, (bodies + bodies).slice(first, first + mini(bodies.size(), 2)))
		for body in bodies:
			t.deal(body, t.value("damage")))
