extends RefCounted
## The relics pack: old things with a will of their own. A key that finds its chest on every planet, rings that wait for a
## great blow, glass that breaks, a rust that never stops, and hungry moons that eat the rest of the bag. Every number is
## per copy or said to be fixed, and grows linearly.

const BrinkPack := preload("brink_pack.gd")

const PACK := "relics"
const COLOR := Color(0.85, 0.68, 0.35)

const EMBER := Color(1.0, 0.42, 0.05)
const RIME := Color(0.5, 0.85, 1.0)
const MOON := Color(0.72, 0.45, 1.0)
const ASH := Color(0.8, 0.78, 0.7)
const NOBODY := {"kind": "none", "id": 0}

const KEY := "rusted_key"
const CACHE := "key_cache"
const PAGE := "torn_page"
## The most chests one level hides for all the keys together.
const MOST_CACHES := 12
## The rings count what one enemy has taken from the owner within so many seconds.
const RING_WINDOW := 1.0


static func register(api: ModApi) -> void:
	api.pack({"id": PACK, "color": COLOR})
	# One stack a point of armor, until the body falls.
	api.effect({"id": "corrosion", "color": Color(0.62, 0.36, 0.2), "priority": 5, "duration": 600.0, "max_stacks": 60, "armor": -1.0})
	# --- White ---
	_card(api, KEY, "white", {}, {"chests": [1.0, 1.0]})
	_card(api, "ash_pouch", "white", {"kill": _pouch}, {"chance": [6.0, 6.0, "%"]})
	_card(api, "glass_charm", "white", {"damage_bonus": _glass, "hurt": _crack},
		{"bonus": [20.0, 20.0, "%"], "below": [25.0, 0.0, "%"]})
	_card(api, "grave_coin", "white", {"kill": _coin}, {"chance": [15.0, 0.0, "%"], "gold": [4.0, 4.0]})
	_card(api, "crooked_die", "white", {"tick": _die},
		{"power": [20.0, 20.0, "%"], "time": [10.0, 0.0, "UNIT_SECONDS"], "wait": [12.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "treasure_compass", "white", {"loot": _found, "damage_bonus": _compass},
		{"bonus": [3.0, 3.0, "%"], "most": [10.0, 0.0]})
	_card(api, "sand_clock", "white", {"hit": _sand},
		{"time": [0.75, 0.75, "UNIT_SECONDS"], "wait": [8.0, 0.0, "UNIT_SECONDS"]})
	# --- Green ---
	_card(api, "ember_ring", "green", {"hit": _ember},
		{"need": [120.0, 0.0], "damage": [45.0, 45.0], "waves": [3.0, 0.0], "radius": [5.0, 0.0, "UNIT_METRES"],
			"wait": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "rime_ring", "green", {"hit": _rime},
		{"need": [120.0, 0.0], "damage": [120.0, 120.0], "time": [1.5, 0.0, "UNIT_SECONDS"], "radius": [4.0, 0.0, "UNIT_METRES"],
			"wait": [10.0, 0.0, "UNIT_SECONDS"]})
	_card(api, "false_bottom", "green", {"loot": _bottom}, {"chance": [15.0, 15.0, "%"]})
	_card(api, "twin_idol", "green", {"tick": _twins, "damage_bonus": _twinned},
		{"bonus": [3.0, 3.0, "%"], "most": [12.0, 0.0]})
	_card(api, "beggars_crown", "green", {"hit": _alms, "hurt": _spill},
		{"chance": [20.0, 0.0, "%"], "gold": [2.0, 2.0], "loss": [8.0, 0.0, "%"], "wait": [1.0, 0.0, "UNIT_SECONDS"]})
	# --- Red ---
	_card(api, PAGE, "red", {}, {"copies": [1.0, 1.0]})
	_card(api, "rust_mite", "red", {"hit": _rust}, {"armor": [2.0, 2.0], "cap": [60.0, 0.0]})
	_card(api, "hungry_moons", "red", {"tick": _moons},
		{"moons": [1.0, 1.0], "damage": [80.0, 0.0], "radius": [3.0, 0.0, "UNIT_METRES"], "reach": [25.0, 0.0, "UNIT_METRES"],
			"wait": [3.0, 0.0, "UNIT_SECONDS"], "meal": [60.0, 0.0, "UNIT_SECONDS"]})
	api.map_object({"id": CACHE, "count": 0, "placement": "ground", "model": "models/chest.glb", "mark": "chest",
		"sound": "chest_open", "body_size": Vector3(1.3, 1.05, 0.9), "color": Color(0.3, 0.2, 0.12),
		"trim": Color(0.75, 0.58, 0.25), "roll_tier": "key", "rarity": "green",
		"rarities": {"white": 55.0, "green": 38.0, "red": 7.0}, "can_use": _can_open})
	api.on("level.changed", _hide_caches)
	api.on("run.started", _hide_caches)
	api.on("level.changed", _copy_cards)


static func _card(api: ModApi, id: String, rarity: String, triggers: Dictionary, values: Dictionary) -> void:
	api.item({"id": id, "pack": PACK, "rarity": rarity, "triggers": triggers, "values": values, "enemy_allowed": false})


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

## Whether one enemy has now taken `need` within a second and the ring is rested: a spear and a shot, a full charge of
## the shotgun or a second under the beam all count.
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
		_eat(t)
	if now < float(notes.get("rest", 0.0)):
		return
	var at := t.world.ref_pos(t.owner)
	var foes := t.foes(at, t.value("reach"), 8)
	if foes.is_empty():
		return
	notes["rest"] = now + t.value("wait")
	for k in mini(int(t.value("moons")), 8):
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
		for k in int((Content.items[PAGE] as ItemDef).value("copies", int(p.items[PAGE]))):
			var bag := _found_cards(p, PAGE)
			if bag.is_empty():
				break
			world.give_item(p, bag[world.rng.randi() % bag.size()])
			world.push_event(["msg", p.peer_id, "HUD_TORN_PAGE_COPIED"])
