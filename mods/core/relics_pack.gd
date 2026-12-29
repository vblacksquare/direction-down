extends RefCounted
## The relics pack: old things with a will of their own. A key that finds its chest on every planet, rings that wait for a
## great blow, glass that breaks, a rust that never stops, and hungry moons that eat the rest of the bag. Every number is
## per copy or said to be fixed, and grows linearly.

const BrinkPack := preload("brink_pack.gd")
const CardKit := preload("card_kit.gd")
const HarvestPack := preload("harvest_pack.gd")

const PACK := "relics"
const COLOR := Color(0.85, 0.68, 0.35)
## What one copy of each card is worth (ItemDef.power), as counted in docs/rebalance/cards-2.md.
const POWER := {
	"rusted_key": 1.1, "ash_pouch": 1.1, "glass_charm": 1.0, "grave_coin": 1.1, "crooked_die": 1.1,
	"treasure_compass": 1.1, "sand_clock": 1.0, "milestone": 0.9, "seventh_bead": 1.0, "ember_ring": 3.1,
	"rime_ring": 3.0, "false_bottom": 6.1, "twin_idol": 3.0, "beggars_crown": 3.0, "lost_parcel": 3.6,
	"hollow_ring": 6.1, "torn_page": 18.0, "rust_mite": 6.0, "hungry_moons": 18.9, "traitors_ring": 18.1,
	"mad_censer": 18.4, "deep_bloom": 5.9, "coin_storm": 5.9
}

const EMBER := Color(1.0, 0.42, 0.05)
const RIME := Color(0.5, 0.85, 1.0)
const MOON := Color(0.72, 0.45, 1.0)
const ASH := Color(0.8, 0.78, 0.7)
const NOBODY := {"kind": "none", "id": 0}

const KEY := "rusted_key"
const CACHE := "key_cache"
const PAGE := "torn_page"
const PARCEL := "lost_parcel"
const BLOOM := "deep_bloom"
## The most chests one level hides for all the keys together.
const MOST_CACHES := 12
## The rings count what one enemy has taken from the owner within so many seconds.
const RING_WINDOW := 1.0
## What the parcel holds, by the rarity's weight, and what a card opens into in the bloom.
const PARCEL_ODDS := {"white": 455.0 / 6.0, "green": 50.0 / 3.0, "epic": 20.0 / 3.0, "red": 5.0 / 6.0}
const BLOOMS := {"white": "green", "green": "epic", "epic": "red"}
## What a card of each rarity counts for against the Torn Page's share of a planet; a rarity not here counts as red.
const WORTH := {"white": 1, "green": 3, "epic": 6, "red": 18}
## The cards that give cards, which the Torn Page never copies: copies of them would grow the bag without end.
const GIVERS := [PAGE, PARCEL, BLOOM, KEY, "false_bottom", "vow_challenge", "confiscation"]
## Seconds the hollow ring stays open.
const HOLE := 0.7


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# One stack a point of armor, until the body falls.
	api.effect({"id": "corrosion", "color": Color(0.62, 0.36, 0.2), "priority": 5, "duration": 600.0, "max_stacks": 60, "armor": -1.0})
	# --- White ---
	_card(api, KEY, "white", {}, {"chests": [1.0, 1.0]})
	_card(api, "ash_pouch", "white", {"kill": _pouch}, {"chance": [3.0, 3.0, "%"]})
	_card(api, "glass_charm", "white", {"damage_bonus": _glass, "hurt": _crack},
		{"bonus": [20.0, 20.0, "%"], "below": [25.0, 0.0, "%"]})
	_card(api, "grave_coin", "white", {"kill": _coin}, {"chance": [5.0, 0.0, "%"], "gold": [2.0, 2.0]},
		{"gold_values": ["gold"]})
	_card(api, "crooked_die", "white", {"tick": _die},
		{"power": [15.0, 15.0, "%"], "time": [10.0, 0.0, "UNIT_SECONDS"], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "treasure_compass", "white", {"loot": _found, "damage_bonus": _compass},
		{"bonus": [1.5, 1.5, "%"], "most": [10.0, 0.0]})
	_card(api, "sand_clock", "white", {"hit": _sand},
		{"time": [0.5, 0.5, "UNIT_SECONDS"], "wait": [20.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "milestone", "white", {"damage_bonus": _milestone}, {"bonus": [3.0, 3.0, "%"], "most": [6.0, 0.0]})
	_card(api, "seventh_bead", "white", {"damage_bonus": _bead, "hit": _bead_told}, {"bonus": [70.0, 70.0, "%"], "every": [7.0, 0.0]})
	# --- Green ---
	_card(api, "ember_ring", "green", {"hit": _ember},
		{"need": [50.0, 0.0], "damage": [13.0, 13.0], "waves": [3.0, 0.0], "radius": [5.0, 0.0, "UNIT_METRES"],
			"wait": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rime_ring", "green", {"hit": _rime},
		{"need": [50.0, 0.0], "damage": [42.0, 42.0], "time": [0.5, 0.0, "UNIT_SECONDS"], "radius": [4.0, 0.0, "UNIT_METRES"],
			"wait": [30.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "false_bottom", "epic", {"loot": _bottom}, {"chance": [14.0, 14.0, "%"]})
	_card(api, "twin_idol", "green", {"tick": _twins, "damage_bonus": _twinned},
		{"bonus": [7.5, 7.5, "%"], "most": [12.0, 0.0]})
	_card(api, "beggars_crown", "green", {"hit": _alms, "hurt": _spill},
		{"chance": [8.0, 0.0, "%"], "gold": [2.0, 2.0], "loss": [2.0, 0.0, "%"], "wait": [1.0, 0.0, "UNIT_SECONDS"]},
		{"gold_values": ["gold"]})
	_card(api, PARCEL, "green", {}, {"cards": [2.0, 2.0]})
	_card(api, "hollow_ring", "epic", {"hit": _hollow},
		{"need": [50.0, 0.0], "damage": [150.0, 150.0], "radius": [8.0, 0.0, "UNIT_METRES"], "wait": [40.0, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, PAGE, "red", {}, {"worth": [18.0, 18.0]})
	_card(api, "rust_mite", "epic", {"hit": _rust}, {"armor": [20.0, 20.0], "cap": [60.0, 0.0]}, {"stats": {"damage_pct": 25.0}})
	_card(api, "hungry_moons", "red", {"tick": _moons},
		{"moons": [2.0, 2.0, "", 12.0], "most": [12.0, 0.0], "damage": [48.0, -5.0, "", 25.0],
			"radius": [3.0, 0.0, "UNIT_METRES"], "reach": [25.0, 0.0, "UNIT_METRES"],
			"wait": [6.0, 0.0, "UNIT_SECONDS"], "meal": [240.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "traitors_ring", "red", {"hit": _betray},
		{"chance": [8.0, 8.0, "%"], "time": [38.0, 0.0, "UNIT_SECONDS"], "bonus": [200.0, 0.0, "%"], "most": [5.0, 0.0]})
	_card(api, "mad_censer", "red", {"ability": _censer}, {"damage": [100.0, 100.0], "gifts": [5.0, 0.0], "wait": [0.7, 0.0, "UNIT_SECONDS"]})
	_card(api, BLOOM, "epic", {}, {"cards": [2.0, 2.0]})
	_card(api, "coin_storm", "epic", {"hit": _coins, "kill": _coin_back},
		{"share": [160.0, 160.0, "%"], "cost": [1.0, 1.0], "keep": [25.0, 0.0], "gold": [1.0, 1.0]},
		{"gold_values": ["cost", "keep", "gold"]})
	api.map_object({"id": CACHE, "count": 0, "placement": "ground", "model": "models/chest.glb", "mark": "chest",
		"sound": "chest_open", "body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.3, 0.2, 0.12),
		"trim": Color(0.75, 0.58, 0.25), "roll_tier": "key", "rarity": "green",
		"rarities": {"white": 263.0 / 3.0, "green": 28.0 / 3.0, "epic": 11.0 / 6.0, "red": 7.0 / 6.0}, "can_use": _can_open})
	api.on("level.changed", _hide_caches)
	api.on("run.started", _hide_caches)
	api.on("level.changed", _copy_cards)
	api.on("level.changed", _deliver)
	api.on("level.changed", _open_blooms)


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary,
		extra: Dictionary = {}) -> void:
	var d := {"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false,
		"power": POWER.get(id, -1.0)}
	d.merge(extra)
	api.item(d)


# --- The key -----------------------------------------------------------------

## A chest for every key anybody carries, as a level begins. Found on the way, a key opens nothing before the next one.
static func _hide_caches(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	if world.level == null or world.objects.list.values().any(func(o: Dictionary) -> bool: return o.kind == CACHE):
		return
	var n := 0
	for p: Player in world.players.values():
		n += int((Content.items[KEY] as ItemDef).value("chests", int(p.items[KEY]))) if int(p.items.get(KEY, 0)) > 0 else 0
	for k in mini(n, MOST_CACHES):
		world.objects.add(CACHE, world.level.ground_point(world.rng))


static func _can_open(_world: World, p: Player, _object: Dictionary) -> String:
	return "" if int(p.items.get(KEY, 0)) > 0 else "HUD_NEEDS_RUSTED_KEY"


# --- White -------------------------------------------------------------------

static func _pouch(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players.get(t.owner.id)
	if p == null or t.times(t.value("chance") / 100.0) == 0:
		return
	var back := false
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities[id]
		var s: Array = p.ability_state[id]
		if def.weapon == null and int(s[0]) < int(s[2]):
			s[0] = int(s[2])
			s[1] = 0.0
			back = true
	if back:
		t.show("burst", p.middle(), {"color": ASH})


static func _glass(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0


static func _crack(t: ItemTriggers.Trigger) -> void:
	if not t.is_player() or t.health_share() >= t.value("below") / 100.0:
		return
	var p: Player = t.world.players[t.owner.id]
	t.show("shards", p.middle(), {"targets": [], "color": RIME})
	t.world.take_item(p, t.item.id, t.stacks)
	t.world.push_event(["msg", p.peer_id, "HUD_GLASS_CHARM_BROKE"])


# --- The rings ---------------------------------------------------------------

## Whether one enemy has now taken `need` within a second and the ring is rested. The need is low enough for every hero at
## the start of a run: one spear, one rail shot, nine pulses of the beam within a second.
static func _great_blow(t: ItemTriggers.Trigger) -> bool:
	var notes := t.notes()
	var now := t.world.run_time
	if now < float(notes.get("rest", 0.0)):
		return false
	if notes.get("whom") != t.target or now - float(notes.since) > RING_WINDOW:
		notes.merge({"whom": t.target, "since": now, "sum": 0.0}, true)
	notes["sum"] += t.amount
	if notes.sum < t.value("need"):
		return false
	notes.merge({"rest": now + t.value("wait"), "sum": 0.0}, true)
	return true


static func _ember(t: ItemTriggers.Trigger) -> void:
	if not _great_blow(t):
		return
	var at := t.world.ref_pos(t.target)
	for k in int(t.value("waves")):
		t.world.after(0.1 + 0.5 * k, func() -> void:
			if t.world.ref_alive(t.owner):
				t.show("fire_whirl", at, {"radius": t.value("radius"), "color": EMBER})
				t.area(at, t.value("radius"), t.value("damage"), "magical", 24))


static func _rime(t: ItemTriggers.Trigger) -> void:
	if not _great_blow(t):
		return
	var at := t.world.ref_pos(t.target)
	t.show("shockwave", at, {"radius": t.value("radius"), "color": RIME, "duration": 2.0})
	t.show("shards", at, {"targets": [], "color": RIME})
	for body in t.area(at, t.value("radius"), t.value("damage"), "magical", 24):
		if t.world.ref_alive(body):
			Effects.apply(t.world, t.owner, body, "freeze", t.value("time"), 1.0, 1, t.item.id)


# --- The rest ----------------------------------------------------------------

## The chest gives once more, drawn as its first item was.
static func _bottom(t: ItemTriggers.Trigger) -> void:
	var def: MapObjectDef = Content.map_objects.get(t.loot.get("def_id", ""))
	var rarities: Dictionary = t.loot.get("rarities", {})
	if def == null or rarities.is_empty():
		return
	var p: Player = t.world.players[t.owner.id]
	for k in mini(t.times(t.value("chance") / 100.0), 3):
		var id := t.world.objects.roll_item(def.roll_tier, rarities, [], p)
		if id != "":
			t.world.pickups.launch(id, t.position, p)


static func _rust(t: ItemTriggers.Trigger) -> void:
	var n := 0 if t.killed else t.times(t.coef)
	if n > 0:
		t.apply(t.target, "corrosion", 1.0, n * roundi(t.value("armor")))


static func _moons(t: ItemTriggers.Trigger) -> void:
	var notes := t.notes()
	var now := t.world.run_time
	if now >= float(notes.get_or_add("meal", now + t.value("meal"))):
		notes["meal"] = now + t.value("meal")
		# With the sky full a card more would bring nothing: none is eaten for that.
		if int(t.value("moons")) < int(t.value("most")):
			_eat(t)
	if now < float(notes.get("rest", 0.0)):
		return
	var at := t.world.ref_pos(t.owner)
	var foes := t.foes(at, t.value("reach"), 8)
	if foes.is_empty():
		return
	notes["rest"] = now + t.value("wait")
	for k in mini(int(t.value("moons")), int(t.value("most"))):
		var body: Dictionary = foes[k % foes.size()]
		var seconds := 0.9 + 0.1 * k + at.distance_to(t.world.ref_pos(body)) / 20.0
		t.seek("seeker_moon", at, body, seconds, func(there: Vector3, _body: Dictionary) -> void:
			t.area(there, t.value("radius"), t.value("damage")),
			{"color": MOON, "radius": t.value("radius"), "hold": 0.9 + 0.1 * k, "turn": k, "peer": t.owner.id})


## The cards a player has found, those of the start aside.
static func _found_cards(p: Player, but: String) -> Array:
	return p.items.keys().filter(func(id: String) -> bool:
		var def: ItemDef = Content.items.get(id)
		return id != but and def != null and not def.hidden and def.chest_allowed and Pickups.can_drop(p.character, id))


## Another card of the owner's, any that was found, becomes one more moon.
static func _eat(t: ItemTriggers.Trigger) -> void:
	var p: Player = t.world.players[t.owner.id]
	var bag := _found_cards(p, t.item.id)
	if bag.is_empty():
		return
	var id: String = bag[t.world.rng.randi() % bag.size()]
	if t.world.take_item(p, id):
		t.world.give_item(p, t.item.id)
		t.world.push_event(["msg", p.peer_id, "HUD_HUNGRY_MOONS_ATE"])


static func _coin(t: ItemTriggers.Trigger) -> void:
	if t.times(t.value("chance") / 100.0) > 0:
		t.pay(t.value("gold"), t.position)


## One of three gifts for a while: strength, quick hands or quick feet. The latter two come in steps (BrinkPack.STEP).
static func _die(t: ItemTriggers.Trigger) -> void:
	if not t.is_player() or not t.triggers.ready(t, t.value("wait")):
		return
	var gift: Array = [["grief", 1.0], ["fervor", BrinkPack.STEP], ["haste", BrinkPack.STEP]][t.world.rng.randi() % 3]
	t.buff(gift[0], roundi(t.value("power") / gift[1]), t.value("time"))


static func _found(t: ItemTriggers.Trigger) -> void:
	t.notes()["found"] = int(t.notes().get("found", 0)) + 1


static func _compass(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * mini(int(t.notes().get("found", 0)), int(t.value("most")))


static func _sand(t: ItemTriggers.Trigger) -> void:
	if not t.killed and t.triggers.ready(t, t.value("wait")):
		Effects.apply(t.world, t.owner, t.target, "freeze", t.value("time"), 1.0, 1, t.item.id)


static func _twins(t: ItemTriggers.Trigger) -> void:
	if t.is_player():
		var p: Player = t.world.players[t.owner.id]
		t.notes()["pairs"] = _found_cards(p, "").filter(func(id: String) -> bool: return int(p.items[id]) >= 2).size()


static func _twinned(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * mini(int(t.notes().get("pairs", 0)), int(t.value("most")))


static func _alms(t: ItemTriggers.Trigger) -> void:
	if t.is_player() and t.times(t.value("chance") / 100.0 * t.coef) > 0:
		t.pay(t.value("gold"))


static func _spill(t: ItemTriggers.Trigger) -> void:
	if t.is_player() and t.triggers.ready(t, t.value("wait")):
		var p: Player = t.world.players[t.owner.id]
		p.gold -= floorf(p.gold * t.value("loss") / 100.0)


## Every new planet writes some of the owner's cards out once more.
static func _copy_cards(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	for p: Player in world.players.values():
		if int(p.items.get(PAGE, 0)) <= 0:
			continue
		var left := int((Content.items[PAGE] as ItemDef).value("worth", int(p.items[PAGE])))
		# Each card at most once, taken at random while its worth still fits.
		var bag := _found_cards(p, PAGE)
		var copied := false
		while left > 0 and not bag.is_empty():
			var id: String = bag.pop_at(world.rng.randi() % bag.size())
			var worth := int(WORTH.get((Content.items[id] as ItemDef).rarity, WORTH.red))
			if id not in GIVERS and worth <= left and world.give_item(p, id) > 0:
				left -= worth
				copied = true
		if copied:
			world.push_event(["msg", p.peer_id, "HUD_TORN_PAGE_COPIED"])


# --- The later cards ---------------------------------------------------------

## The planets reached, this one among them.
static func _milestone(t: ItemTriggers.Trigger) -> float:
	return t.value("bonus") / 100.0 * mini(int(t.world.stages.info.get("stage", 0)) + 1, int(t.value("most")))


## Hits are told by their proc, so that a beam's pulses are beads as rarely as they are weak, and then strike as hard.
static func _bead(t: ItemTriggers.Trigger) -> float:
	if t.coef <= 0.0 or float(t.notes().get("told", 0.0)) < t.value("every") - 1.0:
		return 0.0
	return t.value("bonus") / 100.0 / clampf(t.coef, 0.05, 1.0)


static func _bead_told(t: ItemTriggers.Trigger) -> void:
	var told := float(t.notes().get("told", 0.0))
	if told >= t.value("every") - 1.0:
		t.notes()["told"] = 0.0
		t.show("burst", t.world.ref_pos(t.target), {"color": COLOR})
	else:
		t.notes()["told"] = told + t.coef


## A ring that opens into nothing: everybody near falls to the middle, and there it closes.
static func _hollow(t: ItemTriggers.Trigger) -> void:
	if not _great_blow(t):
		return
	var at := t.world.ref_pos(t.target)
	t.show("black_hole", at, {"important": true, "radius": t.value("radius"), "seconds": HOLE, "color": MOON})
	CardKit.gather(t, t.foes(at, t.value("radius"), 16), at, HOLE)
	t.world.after(HOLE, func() -> void:
		if t.world.ref_alive(t.owner):
			t.show("blast", at, {"radius": 3.5, "color": MOON})
			t.area(at, 3.5, t.value("damage"), "magical", 24))


## Who hears the ring turns on his own, hard and not for long.
static func _betray(t: ItemTriggers.Trigger) -> void:
	if t.killed or t.target.kind != "enemy" or not t.is_player() or t.times(t.value("chance") / 100.0 * t.coef) == 0:
		return
	var world := t.world
	var e := world.enemies
	var slot: int = t.target.id
	var mine: Array = (t.notes().get("turned", []) as Array).filter(func(code: int) -> bool:
		return world.ref_alive(world.decode_ref(code)))
	if mine.size() >= int(t.value("most")) or not e.movable(slot) or not e.sides.side_of(slot) == "" \
			or not e.set_side(slot, "players", t.owner):
		return
	var code := world.encode_ref(t.target)
	mine.append(code)
	t.notes()["turned"] = mine
	Effects.apply(world, t.owner, t.target, "risen", t.value("time") + 1.0, 1.0, 1, t.item.id)
	t.show("shockwave", e.pos[slot], {"radius": 2.5, "color": COLOR, "duration": 1.6})
	world.after(t.value("time"), func() -> void:
		var now := world.decode_ref(code)
		if world.ref_alive(now) and e.sides.is_ally(now.id):
			e.sides.ally_died(NOBODY, now.id))


## A spell shakes something else out of the censer, never the same twice running.
static func _censer(t: ItemTriggers.Trigger) -> void:
	if not CardKit.is_spell(t) or not CardKit.rested(t, "rest", t.value("wait")):
		return
	var gifts := [_censer_souls, _censer_rime, _censer_fire, _censer_storm, _censer_balm]
	var last := int(t.notes().get("last", -1))
	var k := t.world.rng.randi() % gifts.size()
	if k == last:
		k = (k + 1) % gifts.size()
	t.notes()["last"] = k
	(gifts[k] as Callable).call(t, t.world.ref_pos(t.owner), t.value("damage"))


static func _censer_souls(t: ItemTriggers.Trigger, at: Vector3, damage: float) -> void:
	var foes := CardKit.nearest(t, at, 22.0, 4)
	for k in (4 if not foes.is_empty() else 0):
		var body: Dictionary = foes[k % foes.size()]
		t.seek("seeker_soul", at, body, 0.5 + 0.08 * k + at.distance_to(t.world.ref_pos(body)) / 16.0,
			func(_at: Vector3, hit: Dictionary) -> void:
				if hit.kind != "none":
					t.deal(hit, damage), {"color": RIME, "turn": k})


static func _censer_rime(t: ItemTriggers.Trigger, at: Vector3, damage: float) -> void:
	t.show("shockwave", at, {"radius": 8.0, "color": RIME, "duration": 2.0})
	for body in t.area(at, 8.0, damage * 0.5, "magical", 24):
		if t.world.ref_alive(body):
			Effects.apply(t.world, t.owner, body, "freeze", 1.0, 1.0, 1, t.item.id)


static func _censer_fire(t: ItemTriggers.Trigger, at: Vector3, damage: float) -> void:
	var foes := CardKit.nearest(t, at, 18.0, 1)
	var there := t.world.ref_pos(foes[0]) if not foes.is_empty() else at
	t.show("fire_whirl", there, {"radius": 5.0, "color": EMBER})
	for body in t.area(there, 5.0, damage, "magical", 24):
		if t.world.ref_alive(body):
			t.apply(body, "burn", damage / 10.0 / HarvestPack.BURN)


static func _censer_storm(t: ItemTriggers.Trigger, at: Vector3, damage: float) -> void:
	var foes := CardKit.nearest(t, at, 14.0, 5)
	t.arcs(at, foes)
	for body in foes:
		t.deal(body, damage)


## In the place of a blow: a tenth of a full life for everybody near.
static func _censer_balm(t: ItemTriggers.Trigger, at: Vector3, _damage: float) -> void:
	t.show("shockwave", at, {"radius": 8.0, "color": Color(0.4, 0.95, 0.6), "duration": 2.0})
	for friend in t.friends(at, 8.0):
		t.world.ref_heal(friend, t.world.ref_max_health(friend) * 0.1, t.owner)


## Gold flies with the blow, but never the last of it: a chest can still be paid for.
static func _coins(t: ItemTriggers.Trigger) -> void:
	var p := CardKit.player(t)
	if p == null or t.killed or (t.coef < 1.0 and t.world.rng.randf() >= t.coef):
		return
	var cost := MapObjects.card_gold(t.value("cost"), t.world)
	var keep := MapObjects.card_gold(t.value("keep"), t.world)
	if Content.map_objects.has("chest_small"):
		keep = maxf(keep, t.world.objects.cost_of({"kind": "chest_small"}, p))
	if p.gold < keep + cost:
		return
	p.gold -= cost
	t.show("shards", t.world.ref_pos(t.target), {"targets": [], "color": COLOR})
	t.deal_share(t.target, t.value("share") / 100.0 / clampf(t.coef, 0.05, 1.0))


static func _coin_back(t: ItemTriggers.Trigger) -> void:
	t.pay(t.value("gold"))


## A parcel waits on every new planet.
static func _deliver(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	for p: Player in world.players.values():
		if int(p.items.get(PARCEL, 0)) <= 0:
			continue
		for k in int((Content.items[PARCEL] as ItemDef).value("cards", int(p.items[PARCEL]))):
			var id := world.objects.roll_item("", PARCEL_ODDS, [PARCEL], p)
			if id != "":
				world.give_item(p, id)
		world.push_event(["msg", p.peer_id, "HUD_LOST_PARCEL_CAME"])


## Every new planet opens some of the owner's cards into rarer ones of his packs.
static func _open_blooms(ctx: Dictionary) -> void:
	if not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	for p: Player in world.players.values():
		if int(p.items.get(BLOOM, 0)) <= 0:
			continue
		var opened := false
		for k in int((Content.items[BLOOM] as ItemDef).value("cards", int(p.items[BLOOM]))):
			var bag := _found_cards(p, BLOOM).filter(func(id: String) -> bool:
				return BLOOMS.has((Content.items[id] as ItemDef).rarity))
			if bag.is_empty():
				break
			var id: String = bag[world.rng.randi() % bag.size()]
			var better := world.objects.roll_item("", {BLOOMS[(Content.items[id] as ItemDef).rarity]: 1.0}, [BLOOM], p)
			if better != "" and world.take_item(p, id):
				world.give_item(p, better)
				opened = true
		if opened:
			world.push_event(["msg", p.peer_id, "HUD_DEEP_BLOOM_OPENED"])
