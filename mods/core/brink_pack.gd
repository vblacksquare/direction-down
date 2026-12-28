extends RefCounted
## The brink pack: power for living on the edge. Stronger while hurt, sliding or in the air; charges and cooldowns
## given back; a spell that goes off again; a price paid for strength. Every number is per copy or said to be fixed,
## and grows linearly. Made with the same calls a mod has (docs/modding.md, "Items that do things").

const CardKit := preload("card_kit.gd")

const PACK := "brink"
const COLOR := Color(0.72, 0.48, 1.0)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-1.md.
## Reprieve ("last_stand") has none there: a death prevented once a planet, 9 by the ruler.
const POWER := {
	"last_breath": 1.0, "fever_valve": 1.0, "hunter_step": 1.0, "belly_blade": 1.0, "skyline_sight": 1.0,
	"dash_ward": 1.0, "mana_siphon": 1.0, "emergency_flask": 1.0, "high_ground": 1.0, "return_spring": 3.2,
	"landing_shock": 3.0, "flywheel": 3.0, "blood_price": 6.1, "static_soles": 5.9, "undertow": 3.1,
	"echo_coil": 17.9, "berserk_core": 6.0, "last_stand": 9.0, "open_throttle": 16.3, "afterburner": 6.0,
	"falling_star": 18.2, "stopped_heart": 17.9, "overload_pact": 3.0, "spare_round": 3.0
}

## One stack of the two buffs, percent: what a card adds is so many stacks.
const STEP := 5.0

const BLOOD := Color(0.8, 0.06, 0.16)
const WARD := Color(0.35, 0.7, 1.0)
const VOLT := Color(0.6, 0.75, 1.0)
const FIRE := Color(1.0, 0.5, 0.15)


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	api.effect({"id": "fervor", "color": Color(1.0, 0.35, 0.4), "priority": 2, "duration": 1.0, "max_stacks": 200,
		"attack_speed_pct": STEP})
	api.effect({"id": "haste", "color": Color(0.55, 1.0, 0.85), "priority": 1, "duration": 3.0, "max_stacks": 200,
		"move_speed_pct": STEP})
	api.effect({"id": "open_throttle", "color": COLOR, "priority": 3, "duration": 5.0, "stats": {"attack_speed_pct": 150.0},
		"buff": true})
	# --- White ---
	_card(api, "last_breath", "white", {"damage_bonus": _last_breath},
		{"bonus": [40.0, 40.0, "%"], "health": [50.0, 0.0, "%"]})
	_card(api, "fever_valve", "white", {"tick": _fever}, {"speed": [40.0, 40.0, "%"], "health": [50.0, 0.0, "%"]})
	_card(api, "hunter_step", "white", {"kill": _hunter},
		{"speed": [20.0, 20.0, "%"], "time": [3.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "belly_blade", "white", {"damage_bonus": _sliding}, {"bonus": [120.0, 120.0, "%"]},
		{"enemy_allowed": false})
	_card(api, "skyline_sight", "white", {"damage_bonus": _airborne}, {"bonus": [50.0, 50.0, "%"]},
		{"enemy_allowed": false})
	_card(api, "dash_ward", "white", {"ability": _dash_ward},
		{"barrier": [10.0, 10.0], "time": [3.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "mana_siphon", "white", {"kill": _siphon}, {"mana": [1.2, 1.2]}, {"enemy_allowed": false})
	_card(api, "emergency_flask", "white", {"hurt": _flask},
		{"below": [50.0, 0.0, "%"], "heal": [75.0, 75.0], "wait": [45.0, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	_card(api, "high_ground", "white", {"damage_bonus": _high}, {"bonus": [40.0, 40.0, "%"], "above": [2.5, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false})
	# --- Green ---
	_card(api, "return_spring", "green", {"kill": _spring}, {"cut": [0.7, 0.7, "UNIT_SECONDS"]},
		{"enemy_allowed": false})
	_card(api, "landing_shock", "green", {"land": _landing},
		{"damage": [80.0, 80.0], "radius": [4.0, 0.0, "UNIT_METRES"]}, {"enemy_allowed": false})
	_card(api, "flywheel", "green", {"damage_bonus": _flywheel}, {"bonus": [50.0, 50.0, "%"]},
		{"enemy_allowed": false})
	# A price for power, all in its stats.
	api.item({"id": "overload_pact", "pack": PACK, "rarity": "green", "enemy_allowed": false,
		"power": POWER.overload_pact,
		"stats": {"damage_pct": 36.0, "max_health": -15.0}})
	_card(api, "blood_price", "epic", {"ability": _blood_price},
		{"damage": [50.0, 50.0], "radius": [7.0, 0.0, "UNIT_METRES"], "cost": [4.0, 0.0, "%"]}, {"enemy_allowed": false})
	# The same card for every primary attack: a spear more to throw, or a weaker shot that follows by itself.
	api.item({"id": "spare_round", "pack": PACK, "rarity": "green", "enemy_allowed": false,
		"power": POWER.spare_round,
		"stats": {"extra_rounds": 1.0, "mana_regen": 0.3}, "values": {"share": [Abilities.REPEAT_SHARE * 100.0, 0.0, "%"]}})
	_card(api, "static_soles", "epic", {"tick": _soles, "hit": _discharge},
		{"way": [20.0, 0.0, "UNIT_METRES"], "damage": [45.0, 45.0], "most": [5.0, 0.0], "reach": [9.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false})
	_card(api, "undertow", "green", {"tick": _undertow},
		{"damage": [60.0, 60.0], "reach": [2.8, 0.0, "UNIT_METRES"], "wait": [1.5, 0.0, "UNIT_SECONDS"]}, {"enemy_allowed": false})
	# --- Red ---
	_card(api, "echo_coil", "red", {"ability": _echo},
		{"chance": [80.0, 0.0, "%"], "wait": [0.3, 0.0, "UNIT_SECONDS"]},
		# The echo and the damage multiply each other; a later copy adds damage alone.
		{"enemy_allowed": false, "stats": {"damage_pct": 55.0}, "growth": {"damage_pct": 100.0}})
	# Not for enemies: one nearly dead would hit over three times as hard.
	_card(api, "berserk_core", "epic", {"damage_bonus": _berserk}, {"bonus": [25.0, 25.0, "%"], "step": [10.0, 0.0, "%"]},
		{"enemy_allowed": false})
	_card(api, "last_stand", "epic", {"dying": _last_stand},
		{"health": [18.0, 18.0], "safe": [1.5, 0.0, "UNIT_SECONDS"], "wait": [480.0, 0.0, "UNIT_SECONDS"]},
		{"enemy_allowed": false})
	_card(api, "open_throttle", "red", {"kill": _throttle, "tick": _throttled},
		{"kills": [6.0, 0.0], "within": [6.0, 0.0, "UNIT_SECONDS"], "time": [12.0, 0.0, "UNIT_SECONDS"], "speed": [150.0, 0.0, "%"],
			"every": [0.75, 0.0, "UNIT_SECONDS"], "wait": [25.0, 0.0, "UNIT_SECONDS"]},
		# A later copy never holds it open longer: it makes the owner quicker all the time.
		{"enemy_allowed": false, "growth": {"attack_speed_pct": 40.0}})
	_card(api, "afterburner", "epic", {"ability": _afterburner},
		{"dashes": [2.0, 0.0], "damage": [240.0, 240.0], "radius": [4.0, 0.0, "UNIT_METRES"], "wait": [6.0, 0.0, "UNIT_SECONDS"]},
		{"enemy_allowed": false})
	_card(api, "falling_star", "red", {"land": _star_fell},
		{"damage": [230.0, 230.0], "most": [3.0, 0.0, "UNIT_SECONDS"], "radius": [8.0, 0.0, "UNIT_METRES"]},
		{"enemy_allowed": false, "stats": {"jump_height": 2.0},
			# A longer flight also raises the damage: the jump of a later copy is small.
			"growth": {"jump_height": 0.2}})
	_card(api, "stopped_heart", "red", {"guard": _heart_waits, "hurt": _heart_owes, "tick": _heart_pays, "kill": _heart_forgives},
		{"share": [60.0, 0.0, "%"], "time": [7.0, 0.0, "UNIT_SECONDS"], "forgiven": [30.0, 30.0]},
		{"enemy_allowed": false, "stats": {"max_health": 75.0, "damage_pct": 65.0}})


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


static func _hurt(t: ItemTriggers.Trigger) -> bool:
	return t.health_share() < t.value("health") / 100.0


static func _last_breath(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if _hurt(t) else 0.0


static func _fever(t: ItemTriggers.Trigger) -> void:
	if _hurt(t):
		t.buff("fervor", roundi(t.value("speed") / STEP), ItemTriggers.TICK * 3.0)


static func _hunter(t: ItemTriggers.Trigger) -> void:
	t.buff("haste", roundi(t.value("speed") / STEP), t.value("time"))


static func _sliding(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.sliding() else 0.0


static func _airborne(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.airborne() else 0.0


static func _flywheel(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.moving_fast() else 0.0


static func _dash_ward(t: ItemTriggers.Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or not def.movement:
		return
	t.barrier(t.value("barrier"), t.value("time"), t.value("barrier"))
	t.show("burst", t.world.ref_pos(t.owner), {"color": WARD})


static func _siphon(t: ItemTriggers.Trigger) -> void:
	t.world.restore_mana(t.owner, t.value("mana"))


## Takes time off every ability that is coming back (weapons reload by themselves).
static func _spring(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id)
	if p == null:
		return
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		if def.weapon or int(s[0]) >= int(s[2]):
			continue
		s[1] = float(s[1]) - t.value("cut")
		if s[1] <= 0.0:
			s[0] = int(s[0]) + 1
			s[1] = Abilities.recharge_length(s, def) if s[0] < s[2] else 0.0


static func _landing(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players[t.owner.id]
	t.show("shockwave", p.position, {"radius": t.value("radius"), "color": COLOR})
	for body in t.area(p.position, t.value("radius"), t.value("damage"), "physical"):
		if body.kind == "enemy" and t.world.ref_alive(body):
			t.world.enemies.knock(body.id, (t.world.ref_pos(body) - p.position).normalized() * 8.0)


## A spell, not a swing: whatever costs mana. The dash does.
static func _blood_price(t: ItemTriggers.Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or def.mana_cost <= 0.0 or def.weapon:
		return
	var p: Player = t.world.players[t.owner.id]
	# Never the last point: it is a price, not a death.
	p.hp = maxf(p.hp - p.hp * t.value("cost") / 100.0, 1.0)
	var at := t.world.ref_pos(t.owner)
	t.show("shockwave", at, {"radius": t.value("radius"), "color": BLOOD})
	t.area(at, t.value("radius"), t.value("damage"), "magical", 24)


## The ability goes off again by itself, free. Not a dash (it is the client's own movement) and not a thrown weapon
## (there is one spear to throw).
static func _echo(t: ItemTriggers.Trigger) -> void:
	var def: AbilityDef = Content.abilities.get(t.ability)
	if def == null or def.movement or not def.use.is_valid() or (def.weapon and def.weapon.kind == "throwing"):
		return
	if t.times(t.value("chance") / 100.0) == 0:
		return
	var world := t.world
	var owner := t.owner
	var copies := int(Abilities.owned(world.players[owner.id].items).get(def.id, 1))
	world.after(t.value("wait"), func() -> void:
		if world.ref_alive(owner):
			def.use.call(world, owner, copies))
	# A beam pulses ten times a second: its echoes need no sign of their own.
	if def.weapon == null or def.weapon.kind != "beam":
		t.show("burst", world.ref_pos(owner), {"color": COLOR})


static func _berserk(t: ItemTriggers.Trigger) -> float:
	var missing := floorf((1.0 - t.health_share()) * 100.0 / t.value("step"))
	return t.value("bonus") / 100.0 * maxf(missing, 0.0)


static func _last_stand(t: ItemTriggers.Trigger) -> bool:
	if not t.triggers.ready(t, t.value("wait")):
		return false
	var p: Player = t.world.players[t.owner.id]
	t.hp = t.value("health")
	p.motor["invuln_time"] = maxf(float(p.motor["invuln_time"]), t.value("safe"))
	t.show("shockwave", p.position, {"radius": 4.0, "color": BLOOD, "duration": 2.0})
	return true


# --- The later cards ---------------------------------------------------------

static func _flask(t: ItemTriggers.Trigger) -> void:
	if t.health_share() < t.value("below") / 100.0 and t.triggers.ready(t, t.value("wait")):
		t.heal(t.value("heal"))
		t.show("burst", t.world.ref_pos(t.owner), {"color": BLOOD})


static func _high(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 if t.world.ref_pos(t.owner).y - t.world.ref_pos(t.target).y >= t.value("above") else 0.0


## The way run is kept in the soles, up to one full charge.
static func _soles(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	var notes := t.notes()
	var had := float(notes.get("way", 0.0))
	notes["way"] = minf(had + Vector2(p.velocity.x, p.velocity.z).length() * ItemTriggers.TICK, t.value("way"))
	if notes.way >= t.value("way") and had < t.value("way"):
		t.show("burst", p.position + Vector3.UP * 0.2, {"kind": "shock", "color": VOLT})


static func _discharge(t: ItemTriggers.Trigger) -> void:
	if float(t.notes().get("way", 0.0)) < t.value("way"):
		return
	t.notes()["way"] = 0.0
	var at := t.world.ref_pos(t.target)
	var bodies := CardKit.nearest(t, at, t.value("reach"), int(t.value("most")))
	t.arcs(t.world.ref_pos(t.owner), bodies)
	for body in bodies:
		t.deal(body, t.value("damage"))


## Whoever the owner rushes past is swept off his feet, each now and then.
static func _undertow(t: ItemTriggers.Trigger) -> void:
	if not t.sliding() and not t.moving_fast():
		return
	var p := CardKit.player(t)
	var swept: Dictionary = t.notes().get_or_add("swept", {})
	for body in t.foes(t.world.ref_pos(t.owner), t.value("reach"), 8):
		var code := t.world.encode_ref(body)
		if t.world.run_time < float(swept.get(code, 0.0)):
			continue
		swept[code] = t.world.run_time + t.value("wait")
		t.show("impact", t.world.ref_pos(body), {"color": COLOR, "dir": p.velocity.normalized()})
		t.deal(body, t.value("damage"), "physical")
		if body.kind == "enemy" and t.world.ref_alive(body):
			var way := Vector3(p.velocity.x, 0.0, p.velocity.z).normalized()
			t.world.enemies.toss(body.id, way * 4.0 + Vector3.UP * 6.0)


## A great one dead, or enough of the small: for a while nothing has to be waited for.
static func _throttle(t: ItemTriggers.Trigger) -> void:
	var most := int(t.value("kills"))
	if CardKit.tally(t, t.value("within"), most) < most and t.elite == "" or not CardKit.rested(t, "rest", t.value("wait")):
		return
	t.notes().erase("tally")
	t.notes()["until"] = t.world.run_time + t.value("time")
	t.buff("open_throttle", 1, t.value("time"))
	t.show("shockwave", t.world.ref_pos(t.owner), {"radius": 4.0, "color": COLOR, "duration": 1.6})


static func _throttled(t: ItemTriggers.Trigger) -> void:
	if t.world.run_time >= float(t.notes().get("until", 0.0)) or not CardKit.rested(t, "beat", t.value("every")):
		return
	var p := CardKit.player(t)
	CardKit.give_back(p)
	t.world.restore_mana(t.owner, float(p.stats["max_mana"]))


## The first dashes of a series cost no charge, and each goes off where it began.
static func _afterburner(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_dash(t):
		return
	var notes := t.notes()
	var now := t.world.run_time
	var used: Array = (notes.get("used", []) as Array).filter(func(at: float) -> bool: return now - at < t.value("wait"))
	notes["used"] = used
	if used.size() >= int(t.value("dashes")):
		return
	used.append(now)
	var p := CardKit.player(t)
	var s: Array = p.ability_state.get(t.ability, [])
	if not s.is_empty() and int(s[0]) < int(s[2]):
		s[0] = int(s[0]) + 1
		if int(s[0]) >= int(s[2]):
			s[1] = 0.0
	var at := t.world.ref_pos(t.owner)
	t.show("blast", at, {"radius": t.value("radius"), "color": FIRE})
	t.area(at, t.value("radius"), t.value("damage"), "physical")


## The longer the flight, the harder the fall.
static func _star_fell(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	var seconds := minf(t.air_time, t.value("most"))
	var radius := t.value("radius") * (0.6 + 0.4 * seconds / t.value("most"))
	t.show("star_fall", p.position, {"radius": radius, "power": seconds / t.value("most"), "color": COLOR})
	for body in t.area(p.position, radius, t.value("damage") * seconds, "physical", 24):
		if body.kind == "enemy" and t.world.ref_alive(body):
			t.world.enemies.knock(body.id, (t.world.ref_pos(body) - p.position).normalized() * 12.0)


## A share of the blow is put off; what was put off is owed only once the blow has landed (another card may ward it off).
static func _heart_waits(t: ItemTriggers.Trigger) -> float:
	t.notes()["put_off"] = t.amount * t.value("share") / 100.0
	return t.value("share") / 100.0


static func _heart_owes(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	notes["owed"] = float(notes.get("owed", 0.0)) + float(notes.get("put_off", 0.0))
	notes["put_off"] = 0.0
	notes["pace"] = notes.owed / (t.value("time") / ItemTriggers.TICK)


static func _heart_pays(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var owed := float(notes.get("owed", 0.0))
	if owed <= 0.0:
		return
	var now := minf(owed, float(notes.pace))
	notes["owed"] = owed - now if owed - now > 0.01 else 0.0
	# The dial of the enemies' damage is in it already.
	Combat.deal(t.world, CardKit.NOBODY, t.owner, now / maxf(Dials.of("enemy_damage"), 0.001), "pure", 0.0,
		{"source": t.item.id, "dot": true})


static func _heart_forgives(t: ItemTriggers.Trigger) -> void:
	t.notes()["owed"] = maxf(float(t.notes().get("owed", 0.0)) - t.value("forgiven"), 0.0)
