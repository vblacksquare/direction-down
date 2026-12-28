extends RefCounted
## The bastion pack: for those who do not step back. Blows turned aside, blows paid back, ground that heals who stands on
## it. Every number is per copy or said to be fixed, and grows linearly.

const CardKit := preload("card_kit.gd")

const PACK := "bastion"
const COLOR := Color(0.45, 0.72, 0.62)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-2.md.
const POWER := {
	"thorn_plate": 0.9, "second_breath": 1.1, "deep_roots": 1.0, "quiet_wall": 1.0, "stubborn_stone": 1.0,
	"rally_drum": 1.1, "iron_rations": 1.1, "rivet_hide": 0.9, "brickwork": 1.0, "safe_shell": 3.0,
	"grudge_ledger": 3.0, "cold_welcome": 3.0, "proud_shield": 3.0, "heavy_stance": 3.0, "oath_banner": 6.0,
	"shattering_wall": 6.0, "citadel": 18.1, "storm_ring": 6.0, "last_bastion": 18.1, "overflowing_chalice": 6.2,
	"point_defense": 18.4, "stone_guard": 18.3, "waxed_cloak": 5.9
}

const WARD := Color(0.35, 0.7, 1.0)
const IRON := Color(0.75, 0.72, 0.66)
const COLD := Color(0.5, 0.85, 1.0)
const LIFE := Color(0.4, 0.95, 0.6)
const GOLD := Color(1.0, 0.78, 0.35)


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": "stoneskin", "color": IRON, "priority": 1, "duration": 4.0, "max_stacks": 200, "armor": 1.0, "buff": true})
	# One stack a percent.
	api.effect({"id": "oath", "color": GOLD, "priority": 1, "duration": 1.0, "max_stacks": 240,
		"stats": {"damage_pct": 1.0, "attack_speed_pct": 1.0}, "buff": true})
	# --- White ---
	_card(api, "thorn_plate", "white", {"hurt": _thorns},
		{"damage": [20.0, 20.0], "most": [4.0, 0.0], "radius": [6.0, 0.0, "UNIT_METRES"], "wait": [0.5, 0.0, "UNIT_SECONDS"]})
	_card(api, "second_breath", "white", {"hurt": _breath},
		{"heal": [20.0, 20.0], "delay": [2.0, 0.0, "UNIT_SECONDS"], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "deep_roots", "white", {"tick": _roots},
		{"heal": [5.0, 5.0], "radius": [5.0, 0.0, "UNIT_METRES"], "still": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "quiet_wall", "white", {"hurt": _wall_hurt, "tick": _wall},
		{"barrier": [15.0, 15.0], "calm": [5.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "stubborn_stone", "white", {"hurt": _stone}, {"armor": [8.0, 8.0], "time": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rally_drum", "white", {"tick": _drum, "damage_bonus": _drummed},
		{"bonus": [8.0, 8.0, "%"], "most": [5.0, 0.0], "radius": [8.0, 0.0, "UNIT_METRES"]})
	_card(api, "iron_rations", "white", {"loot": _rations},
		{"heal": [15.0, 15.0], "barrier": [10.0, 10.0], "time": [10.0, 0.0, "UNIT_SECONDS"]})
	# A later copy turns aside less: what is taken off every blow is worth more the less of it is left.
	_card(api, "rivet_hide", "white", {"guard": _rivets}, {"less": [1.5, 1.0], "cap": [50.0, 0.0, "%"]})
	_card(api, "brickwork", "white", {"hit": _bricks},
		{"barrier": [1.0, 1.0], "cap": [15.0, 15.0], "time": [6.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	# One blow however many the copies, which only shorten the rest: a second blow smothered is worth far more than a first.
	_card(api, "safe_shell", "green", {"guard": _shell},
		{"blows": [1.0, 0.0], "wait": [20.0, -4.0, "UNIT_SECONDS", 10.0], "least": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "grudge_ledger", "green", {"hurt": _grudge, "hit": _repay},
		{"back": [1400.0, 0.0, "%"], "cap": [150.0, 150.0]})
	_card(api, "cold_welcome", "green", {"hurt": _welcome},
		{"damage": [55.0, 55.0], "time": [2.0, 0.0, "UNIT_SECONDS"], "radius": [6.0, 0.0, "UNIT_METRES"],
			"wait": [6.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "proud_shield", "green", {"damage_bonus": _proud}, {"bonus": [45.0, 45.0, "%"]})
	_card(api, "heavy_stance", "green", {"guard": _stance},
		{"share": [79.0, 79.0, "%"], "cap": [85.0, 0.0, "%"], "still": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, "oath_banner", "epic", {"tick": _banner},
		{"bonus": [60.0, 60.0, "%", 240.0], "radius": [8.0, 0.0, "UNIT_METRES"], "still": [1.0, 0.0, "UNIT_SECONDS"],
			"time": [15.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "shattering_wall", "epic", {"guard": _wall_seen, "hurt": _wall_broken, "tick": _wall_raised},
		{"barrier": [22.0, 22.0], "damage": [170.0, 170.0], "radius": [6.0, 0.0, "UNIT_METRES"], "time": [1.0, 0.0, "UNIT_SECONDS"],
			"wait": [8.0, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, "citadel", "red", {"tick": _citadel},
		{"barrier": [120.0, 120.0], "below": [60.0, 0.0, "%"], "radius": [8.0, 0.0, "UNIT_METRES"],
			"stun": [4.0, 0.0, "UNIT_SECONDS"], "time": [8.0, 0.0, "UNIT_SECONDS"], "wait": [22.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"max_health": 150.0, "armor": 12.0}})
	_card(api, "storm_ring", "epic", {"tick": _ring},
		{"damage": [17.0, 17.0], "most": [3.0, 0.0], "radius": [9.0, 0.0, "UNIT_METRES"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "last_bastion", "red", {"guard": _bastion}, {"share": [15.0, 0.0, "%"]}, {"stats": {"max_health": 450.0}})
	_card(api, "overflowing_chalice", "epic", {"heal": _chalice},
		{"cap": [55.0, 55.0], "time": [8.0, 0.0, "UNIT_SECONDS"]}, {"stats": {"lifesteal": 12.0, "spell_lifesteal": 12.0, "max_health": 50.0}})
	_card(api, "point_defense", "red", {"tick": _point_defense},
		{"shots": [2.0, 2.0], "damage": [60.0, 0.0], "reach": [14.0, 0.0, "UNIT_METRES"], "wait": [1.5, 0.0, "UNIT_SECONDS"]})
	_card(api, "stone_guard", "red", {"hurt": _guard_called},
		{"time": [50.0, 0.0, "UNIT_SECONDS"], "guards": [1.0, 1.0], "health": [500.0, 0.0, "%"], "pull": [4.0, 0.0],
			"wait": [15.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"max_health": 225.0}})
	_card(api, "waxed_cloak", "epic", {"afflict": _cloak},
		{"charges": [1.0, 1.0], "barrier": [40.0, 40.0], "radius": [8.0, 0.0, "UNIT_METRES"], "wait": [6.0, 0.0, "UNIT_SECONDS"]},
		{"stats": {"max_health": 90.0, "control_resist": 15.0}})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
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


# --- The later cards ---------------------------------------------------------

static func _rivets(t: ItemTriggers.Trigger) -> float:
	return minf(t.value("less") / maxf(t.amount, 0.01), t.value("cap") / 100.0)


## A brick for every hit, by its proc: a quick weak weapon builds no faster than a slow one.
static func _bricks(t: ItemTriggers.Trigger) -> void:
	t.barrier(t.value("barrier") * t.coef, t.value("time"), t.value("cap"))


## Whoever stands his ground plants a banner there; it stays when he goes on, and nobody has two.
static func _banner(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	if now >= float(notes.get("until", 0.0)):
		if not t.is_player() or t.still_for() < t.value("still"):
			return
		notes["until"] = now + t.value("time")
		notes["at"] = CardKit.player(t).position
		t.show("banner", notes.at, {"important": true, "radius": t.value("radius"), "seconds": t.value("time"), "color": GOLD})
	for friend in t.friends(notes.at, t.value("radius")):
		CardKit.keep(t, friend, "oath", roundi(t.value("bonus")), 0.75)


## A wall of its own, for those who have no other.
static func _wall_raised(t: ItemTriggers.Trigger) -> void:
	if Barriers.amount(t.world, t.owner, "any") <= 0.0 and CardKit.rested(t, "raise", t.value("wait")):
		t.barrier(t.value("barrier"), 30.0, t.value("barrier"))


## What stood before the blow; it takes nothing off it.
static func _wall_seen(t: ItemTriggers.Trigger) -> float:
	t.notes()["had"] = Barriers.amount(t.world, t.owner)
	return 0.0


## The barrier has gone with this blow: its pieces fly at everybody about. Not more than once in three seconds, or a small
## barrier laid again by every hit would hold those about in a stun for good.
static func _wall_broken(t: ItemTriggers.Trigger) -> void:
	if float(t.notes().get("had", 0.0)) <= 0.0 or Barriers.amount(t.world, t.owner) > 0.0 or not CardKit.rested(t, "rest", 3.0):
		return
	var at := t.world.ref_pos(t.owner)
	t.show("shards", at, {"targets": [], "color": WARD})
	t.show("shockwave", at, {"radius": t.value("radius"), "color": WARD, "duration": 1.6})
	for body in t.area(at, t.value("radius"), t.value("damage"), "physical", 24):
		if t.world.ref_alive(body):
			Effects.apply(t.world, t.owner, body, "stun", t.value("time"), 1.0, 1, t.item.id)


## Healing that finds no room stays about its owner as a barrier.
static func _chalice(t: ItemTriggers.Trigger) -> void:
	if t.over > 0.0:
		t.barrier(t.over, t.value("time"), t.value("cap"))


## Shots of the other side are shot down; with none about, the nearest of those who might fire is.
static func _point_defense(t: ItemTriggers.Trigger) -> void:
	if not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.owner)
	var from := at + Vector3.UP * 0.8
	var left := int(t.value("shots"))
	for shot in t.world.projectiles.hostile_near(t.owner, at, t.value("reach"), left):
		t.show("sentry_shot", from, {"to": t.world.projectiles.shoot_down(shot), "color": WARD, "peer": t.owner.id})
		left -= 1
	for body in CardKit.nearest(t, at, t.value("reach"), left):
		t.show("sentry_shot", from, {"to": t.world.ref_pos(body), "color": WARD, "peer": t.owner.id})
		t.deal(body, t.value("damage"))


## A golem of stone stands up between the owner and those who come for him, and they go for it.
static func _guard_called(t: ItemTriggers.Trigger) -> void:
	if not t.is_player() or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var world := t.world
	var at := CardKit.player(t).position
	var way := world.ref_pos(t.target) - at
	way.y = 0.0
	for k in mini(int(t.value("guards")), 4):
		var side := way.normalized().rotated(Vector3.UP, (k - (int(t.value("guards")) - 1) / 2.0) * 0.8) if way.length() > 0.1 else Vector3.FORWARD
		var spot := at + side * 2.5
		spot.y = world.level.height_at(spot.x, spot.z)
		var mult := Dials.enemy_health_growth(world.difficulty) * t.value("health") / 100.0
		var slot := world.spawn_ally("golem", spot, t.owner, {"health_mult": mult})
		if slot < 0:
			return
		var guard := {"kind": "enemy", "id": slot}
		var code := world.encode_ref(guard)
		world.set_targeting(guard, {"weight": t.value("pull")}, t.item.id)
		t.show("shockwave", spot, {"radius": 3.0, "color": IRON, "duration": 1.8})
		world.after(t.value("time"), func() -> void:
			var now := world.decode_ref(code)
			if world.ref_alive(now) and world.enemies.sides.is_ally(now.id):
				world.enemies.sides.ally_died(CardKit.NOBODY, now.id))


## An ailment rolls off the wax and falls on everybody about instead.
static func _cloak(t: ItemTriggers.Trigger) -> bool:
	var rests: Array = t.notes().get_or_add("rests", [])
	rests.resize(int(t.value("charges")))
	for k in rests.size():
		if rests[k] == null or t.world.run_time >= float(rests[k]):
			rests[k] = t.world.run_time + t.value("wait")
			var at := t.world.ref_pos(t.owner)
			t.barrier(t.value("barrier"), 6.0, t.value("barrier") * 2.0)
			t.show("shockwave", at, {"radius": t.value("radius"), "color": GOLD, "duration": 1.6})
			for body in t.foes(at, t.value("radius"), 16):
				t.apply(body, t.effect)
			return true
	return false
