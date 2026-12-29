extends RefCounted
## The sideshow pack: a circus that lost its way between two planets and still gives its shows. Enemies slip, fly and
## fall, luck decides more than it should, and the hero is never quite of his own size. Every number is per copy or said
## to be fixed, and grows linearly.

const CardKit := preload("card_kit.gd")
const BrinkPack := preload("brink_pack.gd")

const PACK := "sideshow"
const COLOR := Color(0.93, 0.47, 0.62)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-3.md.
const POWER := {
	"banana_peel": 1.0, "rubber_duck": 1.0, "big_shoe": 1.0, "heckler": 0.9, "helium_balloon": 1.0, "stilts": 0.9,
	"lucky_sock": 1.0, "magic_hat": 1.0, "trampoline": 1.0, "domino": 2.9, "slot_machine": 3.1, "mime": 3.3,
	"juggler": 3.0, "confetti": 3.0, "falling_piano": 6.0, "rubber_chicken": 6.0, "cotton_candy": 5.9,
	"wheel_of_fortune": 5.6, "hall_of_mirrors": 6.0, "strongman": 18.0, "twenty_sided": 17.9, "flying_circus": 17.8,
	"ovation": 17.2
}

const BANANA := Color(0.95, 0.82, 0.25)
const ROSE := Color(1.0, 0.45, 0.65)
const DOVE := Color(0.92, 0.94, 1.0)
const GOLD := Color(1.0, 0.78, 0.35)
const WARD := Color(0.35, 0.7, 1.0)

## Seconds a peel lies, between two looks at who steps on it, and how near one has to step.
const PEEL_TIME := 12.0
const PEEL_BEAT := 0.25
const PEEL_REACH := 1.3
## Metres a second of a dove, as the clock counts it.
const DOVE_SPEED := 14.0
## Seconds the piano falls, and those a thrown body flies before it comes down on the others.
const PIANO_FALL := 0.8
const CHICKEN_FLIGHT := 0.7
const DIE := 20
const STRONGMAN := "strongman"
const CANDY_ITEM := "cotton_candy"
## The stat in which the candy is kept: how many of the planet's dead have been spun into it.
const CANDY := "candy_layers"


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# --- White ---
	_card(api, "banana_peel", "white", {"ability": _peel},
		{"peels": [1.0, 1.0], "damage": [55.0, 0.0], "wait": [15.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rubber_duck", "white", {"damage_bonus": _duck}, {"chance": [1.0, 1.0, "%"], "bonus": [1000.0, 0.0, "%"]})
	_card(api, "big_shoe", "white", {"hit": _shoe}, {"share": [260.0, 260.0, "%"], "wait": [25.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "heckler", "white", {"damage_bonus": _heckled}, {"bonus": [80.0, 80.0, "%"]})
	_card(api, "helium_balloon", "white", {}, {}, {"stats": {"jump_height": 0.6, "size_pct": -6.0, "move_speed_pct": 4.0}})
	_card(api, "stilts", "white", {}, {}, {"stats": {"move_speed_pct": 9.0, "max_health": 12.0, "size_pct": 10.0}})
	_card(api, "lucky_sock", "white", {}, {}, {"stats": {"luck": 0.15}})
	_card(api, "magic_hat", "white", {"ability": _hat},
		{"doves": [1.0, 1.0], "damage": [18.0, 0.0], "reach": [24.0, 0.0, "UNIT_METRES"], "wait": [4.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "trampoline", "white", {"land": _bounced, "damage_bonus": _bouncing},
		{"bonus": [22.0, 22.0, "%"], "time": [4.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "domino", "green", {"kill": _domino},
		{"chance": [22.0, 22.0, "%"], "bodies": [2.0, 0.0], "damage": [60.0, 0.0], "reach": [6.0, 0.0, "UNIT_METRES"]})
	_card(api, "slot_machine", "green", {"kill": _spin},
		{"chance": [4.0, 4.0, "%"], "bonus": [70.0, 0.0, "%"], "time": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "mime", "green", {}, {}, {"stats": {"evasion": 25.0, "damage_pct": 20.0}})
	_card(api, "juggler", "green", {"hit": _caught, "damage_bonus": _juggling},
		{"step": [12.0, 12.0, "%"], "cap": [60.0, 60.0, "%"], "time": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "confetti", "green", {"hit": _confetti},
		{"share": [25.0, 25.0, "%"], "radius": [3.0, 0.0, "UNIT_METRES"]}, {"stats": {"crit_chance": 8.0}})
	# --- Epic ---
	_card(api, "falling_piano", "epic", {"tick": _piano},
		{"damage": [140.0, 140.0], "radius": [4.0, 0.0, "UNIT_METRES"], "reach": [25.0, 0.0, "UNIT_METRES"],
			"wait": [24.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rubber_chicken", "epic", {"hit": _chicken},
		{"every": [8.0, 0.0], "share": [200.0, 200.0, "%"], "radius": [2.5, 0.0, "UNIT_METRES"], "wait": [3.0, 0.0, "UNIT_SECONDS"]})
	_card(api, CANDY_ITEM, "epic", {"kill": _spun},
		{"damage": [1.0, 1.0, "%"], "health": [0.5, 0.5], "size": [0.5, 0.0, "%"], "most": [60.0, 0.0]})
	_card(api, "wheel_of_fortune", "epic", {"tick": _wheel},
		{"bonus": [70.0, 70.0, "%"], "barrier": [100.0, 100.0], "damage": [70.0, 70.0], "radius": [9.0, 0.0, "UNIT_METRES"],
			"time": [20.0, 0.0, "UNIT_SECONDS"]})
	# Two of the brink pack's Spare Rounds in one.
	_card(api, "hall_of_mirrors", "epic", {}, {"share": [Abilities.REPEAT_SHARE * 100.0, 0.0, "%"]},
		{"stats": {"extra_rounds": 2.0, "mana_regen": 0.6}})
	# --- Red ---
	_card(api, STRONGMAN, "red", {}, {"per": [3.5, 0.0, "%"], "most": [300.0, 0.0, "%"]},
		{"stats": {"size_pct": 40.0, "max_health": 100.0}})
	_card(api, "twenty_sided", "red", {"damage_bonus": _roll, "hit": _rolled},
		{"per": [17.0, 17.0, "%"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "flying_circus", "red", {"tick": _show},
		{"damage": [140.0, 140.0], "time": [2.0, 0.0, "UNIT_SECONDS"], "radius": [9.0, 0.0, "UNIT_METRES"],
			"wait": [20.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "ovation", "red", {"kill": _ovation, "damage_bonus": _applauded},
		{"every": [10.0, 0.0], "bonus": [140.0, 140.0, "%"], "speed": [60.0, 60.0, "%"], "heal": [30.0, 30.0],
			"time": [12.0, 0.0, "UNIT_SECONDS"]})
	api.stat({"id": CANDY, "group": "body", "default": 0.0, "min": 0.0})
	# After other handlers, as the base pack's links.
	api.on("stats.compute", _sizes, 100)
	api.on("level.changed", _candy_melts)


## Not for enemies: none of it was weighed for them.
static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


## Off its feet with a body, away from a point.
static func _trip(t: ItemTriggers.Trigger, body: Dictionary, from: Vector3, out: float, up: float) -> bool:
	if body.kind != "enemy" or not t.world.ref_alive(body):
		return false
	var way := t.world.ref_pos(body) - from
	way.y = 0.0
	return t.world.enemies.toss(body.id, way.normalized() * out + Vector3.UP * up)


# --- White -------------------------------------------------------------------

## A dash leaves peels where it began. The first to step on one goes flying; it is the peel's doing alone.
static func _peel(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_dash(t) or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var world := t.world
	var start := CardKit.player(t).position
	var turn := world.rng.randf() * TAU
	for n in mini(int(t.value("peels")), 8):
		var spot := start if n == 0 else start + Vector3(cos(turn + n * 2.4), 0.0, sin(turn + n * 2.4)) * (1.0 + 0.5 * n)
		spot.y = world.level.height_at(spot.x, spot.z)
		var key := world.rng.randi() % 1000000
		t.show("banana_peel", spot, {"important": true, "seconds": PEEL_TIME, "key": key, "color": BANANA})
		# In a dictionary: a lambda keeps its own copy of a flag.
		var peel := {"there": true}
		CardKit.beat(t, PEEL_BEAT, int(PEEL_TIME / PEEL_BEAT), func(_k: int) -> void:
			if not peel.there:
				return
			for body in t.foes(spot, PEEL_REACH, 4):
				if body.kind == "enemy" and not world.enemies.movable(body.id):
					continue
				peel["there"] = false
				t.show("banana_gone", spot, {"important": true, "key": key, "color": BANANA})
				_trip(t, body, CardKit.player(t).position, 2.0, 8.0)
				t.deal(body, t.value("damage"), "physical")
				return)


## It squeaks. Mostly that is all.
static func _duck(t: ItemTriggers.Trigger) -> float:
	if t.dot or t.coef <= 0.0 or t.times(t.value("chance") / 100.0 * minf(t.coef, 1.0)) == 0:
		return 0.0
	t.show("burst", t.world.ref_pos(t.target), {"color": BANANA})
	return t.value("bonus") / 100.0 / clampf(t.coef, 0.05, 1.0)


static func _shoe(t: ItemTriggers.Trigger) -> void:
	if t.killed or not t.triggers.ready(t, t.value("wait")):
		return
	var at := t.world.ref_pos(t.target)
	_trip(t, t.target, t.world.ref_pos(t.owner), 4.0, 8.0)
	t.show("impact", at, {"color": ROSE, "dir": Vector3.UP})
	t.deal_share(t.target, t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0))


static func _heckled(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if CardKit.helpless(t, t.target) else 0.0


static func _hat(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t):
		return
	var at := t.world.ref_pos(t.owner)
	var foes := CardKit.nearest(t, at, t.value("reach"), int(t.value("doves")))
	if foes.is_empty() or not CardKit.rested(t, "rest", t.value("wait")):
		return
	for k in mini(int(t.value("doves")), 12):
		var body: Dictionary = foes[k % foes.size()]
		t.seek("seeker_soul", at + Vector3.UP, body, 0.4 + 0.08 * k + at.distance_to(t.world.ref_pos(body)) / DOVE_SPEED,
			func(_at: Vector3, hit: Dictionary) -> void:
				if hit.kind != "none":
					t.deal(hit, t.value("damage")), {"color": DOVE, "turn": k})


static func _bounced(t: ItemTriggers.Trigger) -> void:
	t.notes()["until"] = t.world.run_time + t.value("time")
	t.show("burst", t.world.ref_pos(t.owner), {"color": ROSE})


static func _bouncing(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.run_time < float(t.notes().get("until", 0.0)) else 0.0


# --- Green -------------------------------------------------------------------

static func _domino(t: ItemTriggers.Trigger) -> void:
	if t.chain >= ItemTriggers.MAX_CHAIN or t.times(t.value("chance") / 100.0) == 0:
		return
	for body in CardKit.nearest(t, t.position, t.value("reach"), int(t.value("bodies"))):
		t.show("impact", t.world.ref_pos(body), {"color": ROSE, "dir": Vector3.UP})
		_trip(t, body, t.position, 4.0, 6.0)
		t.deal(body, t.value("damage"), "physical")


static func _spin(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0) == 0:
		return
	t.buff("grief", roundi(t.value("bonus")), t.value("time"))
	t.buff("fervor", roundi(t.value("bonus") / BrinkPack.STEP), t.value("time"))
	t.show("shockwave", t.world.ref_pos(t.owner), {"radius": 4.0, "color": GOLD, "duration": 1.6})


## One more in the air with every blow at somebody other than the last one; a pause drops them all.
static func _caught(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	if now - float(notes.get("last", -INF)) > t.value("time"):
		notes["balls"] = 0.0
	if notes.get("whom") != t.target:
		notes["balls"] = minf(float(notes.get("balls", 0.0)) + minf(t.coef, 1.0), t.value("cap") / t.value("step"))
	notes.merge({"whom": t.target, "last": now}, true)


static func _juggling(t: ItemTriggers.Trigger) -> float:
	var notes := t.notes()
	if t.world.run_time - float(notes.get("last", -INF)) > t.value("time"):
		return 0.0
	return minf(float(notes.get("balls", 0.0)) * t.value("step"), t.value("cap")) / 100.0


static func _confetti(t: ItemTriggers.Trigger) -> void:
	if t.crits <= 0:
		return
	var at := t.world.ref_pos(t.target)
	t.show("papers", at, {"color": ROSE, "sheets": 10, "gay": true})
	for body in t.foes(at, t.value("radius"), 24):
		t.deal_share(body, t.value("share") / 100.0)


# --- Epic --------------------------------------------------------------------

## It falls on whoever has the most health left, and on those beside him.
static func _piano(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	var best: Dictionary = CardKit.NOBODY
	for body in t.foes(t.world.ref_pos(t.owner), t.value("reach"), CardKit.MOST_LOOKED_AT):
		if best.kind == "none" or t.health_left(body) > t.health_left(best):
			best = body
	if best.kind == "none":
		return
	t.notes()["rest"] = t.world.run_time + t.value("wait")
	var at := t.world.ref_pos(best)
	at.y = t.world.level.height_at(at.x, at.z)
	t.show("falling_piano", at, {"important": true, "radius": t.value("radius"), "fall": PIANO_FALL, "seconds": PIANO_FALL + 2.5, "color": ROSE})
	t.world.after(PIANO_FALL, func() -> void:
		if t.world.ref_alive(t.owner):
			t.area(at, t.value("radius"), t.value("damage"), "physical", 24))


## Every so many blows, told by their proc, one sends its target flying into the rest.
static func _chicken(t: ItemTriggers.Trigger) -> void:
	var told := float(t.notes().get("told", 0.0)) + t.coef
	t.notes()["told"] = told
	if t.killed or told < t.value("every") or not CardKit.rested(t, "rest", t.value("wait")):
		return
	t.notes()["told"] = 0.0
	var share := t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0)
	var code := t.world.encode_ref(t.target)
	var at := t.world.ref_pos(t.target)
	t.show("impact", at, {"color": BANANA, "dir": Vector3.UP})
	_trip(t, t.target, t.world.ref_pos(t.owner), 9.0, 7.0)
	t.world.after(CHICKEN_FLIGHT, func() -> void:
		if not t.world.ref_alive(t.owner):
			return
		var body := t.world.decode_ref(code)
		var there := t.world.ref_pos(body) if t.world.ref_alive(body) else at
		t.show("shockwave", there, {"radius": t.value("radius"), "color": BANANA})
		for other in t.foes(there, t.value("radius"), 24):
			t.deal_share(other, share))


## The dead of this planet are counted in a stat of their own, as the crimson tally's: it is saved, sent and gone with
## the card like any modifier.
static func _spun(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	var have := float((p.modifiers.get(CANDY_ITEM, {}) as Dictionary).get(CANDY, 0.0)) if p else INF
	if have < t.value("most"):
		t.world.set_modifier(t.owner, CANDY_ITEM, {CANDY: have + 1.0})


static func _candy_melts(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	for p: Player in world.players.values():
		if p.modifiers.has(CANDY_ITEM):
			world.set_modifier({"kind": "player", "id": p.peer_id}, CANDY_ITEM, {})


## What size makes of a hero: the candy first, then the strongman, who counts it in.
static func _sizes(ctx: Dictionary) -> void:
	var stats: Dictionary = ctx.stats
	var layers := float(stats.get(CANDY, 0.0))
	var candies := int((ctx.items as Dictionary).get(CANDY_ITEM, 0))
	if candies > 0 and layers > 0.0:
		var candy: ItemDef = Content.items[CANDY_ITEM]
		layers = minf(layers, candy.value("most", candies))
		StatBlock.add(stats, {"damage_pct": candy.value("damage", candies) * layers, "max_health": candy.value("health", candies) * layers,
			"size_pct": candy.value("size", candies) * layers})
	var strong := int((ctx.items as Dictionary).get(STRONGMAN, 0))
	if strong > 0:
		var man: ItemDef = Content.items[STRONGMAN]
		stats["damage_pct"] = float(stats.damage_pct) + clampf(float(stats.size_pct), 0.0, man.value("most", strong)) * man.value("per", strong)


## Five sectors: strength, quick hands, quick feet, a shell, and everybody near thrown into the air.
static func _wheel(t: ItemTriggers.Trigger) -> void:
	var at := t.world.ref_pos(t.owner)
	if t.world.run_time < float(t.notes().get("rest", 0.0)) or t.foes(at, 25.0, 1).is_empty():
		return
	t.notes()["rest"] = t.world.run_time + t.value("time")
	var sector := t.world.rng.randi() % 5
	t.show("burst", at, {"color": [ROSE, GOLD, DOVE, WARD, BANANA][sector]})
	match sector:
		0:
			t.buff("grief", roundi(t.value("bonus")), t.value("time"))
		1:
			t.buff("fervor", roundi(t.value("bonus") / BrinkPack.STEP), t.value("time"))
		2:
			t.buff("haste", roundi(t.value("bonus") / BrinkPack.STEP), t.value("time"))
		3:
			t.barrier(t.value("barrier"), t.value("time"), t.value("barrier"))
		4:
			t.show("shockwave", at, {"radius": t.value("radius"), "color": BANANA})
			for body in t.foes(at, t.value("radius"), 24):
				_trip(t, body, at, 3.0, 9.0)
				t.deal(body, t.value("damage"), "physical")


# --- Red ---------------------------------------------------------------------

## Every blow is a roll of the die, the best of several for the lucky.
static func _roll(t: ItemTriggers.Trigger) -> float:
	var rng := t.world.rng
	var luck := maxf(float(t.world.ref_stats(t.owner).get("luck", 0.0)), 0.0)
	var best := 0
	for k in 1 + int(luck) + int(rng.randf() < fmod(luck, 1.0)):
		best = maxi(best, 1 + rng.randi() % DIE)
	if t.coef > 0.0:
		t.notes()["rolled"] = best
	return t.value("per") / 100.0 * best


## A natural twenty takes its target off the ground.
static func _rolled(t: ItemTriggers.Trigger) -> void:
	if int(t.notes().get("rolled", 0)) < DIE or t.killed or not CardKit.rested(t, "rest", t.value("wait")):
		return
	t.show("burst", t.world.ref_pos(t.target), {"color": GOLD})
	_trip(t, t.target, t.world.ref_pos(t.owner), 4.0, 8.0)


## Everybody near goes up without wanting to, hangs there, and comes down.
static func _show(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time < float(t.notes().get("rest", 0.0)):
		return
	var world := t.world
	var at := world.ref_pos(t.owner)
	var up: Array = t.foes(at, t.value("radius"), 24).filter(func(body: Dictionary) -> bool:
		return body.kind == "enemy" and world.enemies.hold(body.id, world.enemies.pos[body.id] + Vector3.UP * 3.0, t.value("time"), 0.5))
	if up.is_empty():
		return
	t.notes()["rest"] = world.run_time + t.value("wait")
	t.show("shockwave", at, {"radius": t.value("radius"), "color": ROSE, "duration": t.value("time")})
	var codes := up.map(func(body: Dictionary) -> int: return world.encode_ref(body))
	world.after(t.value("time") + 0.3, func() -> void:
		if not world.ref_alive(t.owner):
			return
		for code: int in codes:
			var body := world.decode_ref(code)
			if world.ref_alive(body):
				t.show("impact", world.ref_pos(body), {"color": ROSE, "dir": Vector3.DOWN})
				t.deal(body, t.value("damage"), "physical"))


static func _ovation(t: ItemTriggers.Trigger) -> void:
	if t.triggers.count(t) % int(t.value("every")) != 0:
		return
	t.notes()["until"] = t.world.run_time + t.value("time")
	t.buff("fervor", roundi(t.value("speed") / BrinkPack.STEP), t.value("time"))
	CardKit.give_back(CardKit.player(t))
	t.heal(t.value("heal"))
	var at := t.world.ref_pos(t.owner)
	t.show("shockwave", at, {"radius": 5.0, "color": ROSE, "duration": 2.0})
	t.show("papers", at, {"color": ROSE, "sheets": 16, "gay": true})


static func _applauded(t: ItemTriggers.Trigger) -> float:
	return _bouncing(t)
