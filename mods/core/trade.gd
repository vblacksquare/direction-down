extends RefCounted
## The trade of the ancients: a terminal that sells one of three cards, and an exchanger that takes a copy of a card
## and gives another of the same rarity. Both are map objects whose use opens a panel of choices (MapObjectDef.choices
## and choose), made with the same calls a mod has (docs/modding.md, Trade). Prices are those of the first planet; each
## planet's are higher (MapObjects.planet_step), and the terminal's rise with every chest a player has bought on it, more
## slowly than a chest's (docs/rebalance/pace.md).

const Altars := preload("altars.gd")
## A terminal draws again when it has drawn a card it already shows, at most this often.
const REDRAWS := 12


static func register(api: ModApi) -> void:
	api.sound({"id": "trade_use", "files": ["sounds/world/altar_use_01.wav", "sounds/world/altar_use_02.wav"],
		"volume_db": -8.0, "max_distance": 50.0})
	var stone := {"mark": "altar", "sound": "trade_use", "bot": false, "upright": true, "obstacle": true,
		"scale": Altars.STRUCTURE_SCALE}
	api.map_object(_with(stone, {"id": "terminal", "count": 2, "model": "models/terminal.glb", "voice": "voice_terminal",
		"body_size": Vector3(4.9, 6.0, 4.8), "glow": Color(0.06, 0.9, 0.72), "lamp": Vector3(-1.05, 1.7, -2.19), "lamp_reach": 0.7,
		"color": Color(0.43, 0.44, 0.44), "trim": Color(0.55, 0.47, 0.34), "paints": {"steel": Altars.STEEL}, "uses": 3, "roll_tier": "terminal",
		"price_growth": 0.044, "price_follows": "chest",
		"params": {"offers": 3, "rarities": {"white": 1475.0 / 18.0, "green": 110.0 / 9.0, "epic": 5.0, "red": 5.0 / 6.0},
			"prices": {"white": 30.0, "green": 95.0, "epic": 190.0, "red": 575.0}},
		"on_use": _stock, "choices": _terminal_choices, "choose": _buy, "hint": _terminal_hint,
		"report": _terminal_report}))
	api.map_object(_with(stone, {"id": "exchanger", "count": 1, "model": "models/exchanger.glb", "voice": "voice_exchanger",
		"body_size": Vector3(5.9, 6.0, 1.4), "glow": Color(0.42, 1.0, 0.55), "lamp": Vector3(0.02, 2.8, 0.04),
		"color": Color(0.31, 0.33, 0.35), "trim": Color(0.7, 0.67, 0.6),
		"paints": {"glass": Color(0.36, 0.56, 0.47, 0.55), "root": Altars.ROOT, "steel": Altars.STEEL}, "uses": 4, "cost": 12.0, "cost_growth": 1.5, "roll_tier": "exchanger",
		"choices": _exchange_choices, "choose": _exchange, "hint": _exchange_hint, "report": _exchange_report}))


static func _with(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d


static func _title(def: MapObjectDef) -> String:
	return Describe.label(def.name_key, def.id)


static func _left(def: MapObjectDef, object: Dictionary) -> int:
	return def.uses - int(object.get("wins", 0))


static func _item_name(item_id: String) -> String:
	var item: ItemDef = Content.items.get(item_id)
	return Describe.label(item.name_key, item_id) if item else item_id


# --- Terminal: state.offers is [[item id, price at difficulty 1, who bought it or ""], ...] ----

## Server, at the first use: what this terminal sells, kept in its state so that everybody sees the same.
static func _stock(world: World, _p: Player, object: Dictionary) -> void:
	if object.state.has("offers"):
		return
	var def := MapObjects.def_of(object)
	var offers: Array = []
	var taken: Array = []
	for i in int(def.params.offers):
		var item_id := ""
		for again in REDRAWS:
			var rarity := _rarity(world, def.params.rarities)
			item_id = world.objects.roll_item(def.roll_tier, {rarity: 1.0})
			if item_id != "" and item_id not in taken:
				break
			item_id = ""
		if item_id == "":
			continue
		taken.append(item_id)
		offers.append([item_id, float(def.params.prices.get((Content.items[item_id] as ItemDef).rarity, 50.0)), ""])
	var ctx := {"world": world, "id": object.id, "def_id": def.id, "offers": offers}
	Hooks.emit("trade.offers", ctx)
	object.state = {"offers": ctx.offers}


static func _rarity(world: World, weights: Dictionary) -> String:
	var total := 0.0
	for weight: float in weights.values():
		total += weight
	var roll := world.rng.randf() * total
	for id: String in weights:
		roll -= float(weights[id])
		if roll <= 0.0:
			return id
	return str(weights.keys().back())


## What a card of the terminal asks of `p` now; `base`: its price at difficulty 1 before any chest is bought.
static func _terminal_price(world: World, p: Player, object: Dictionary, base: float) -> int:
	var def := MapObjects.def_of(object)
	return world.objects.price_here(def, base * MapObjects.growth(def, p))


static func _terminal_choices(world: World, p: Player, object: Dictionary) -> Array:
	var rows: Array = []
	var offers: Array = object.get("state", {}).get("offers", [])
	for i in offers.size():
		var offer: Array = offers[i]
		var price := _terminal_price(world, p, object, offer[1])
		var sold := str(offer[2]) != ""
		rows.append({"key": i, "item": offer[0], "cost": price, "enabled": not sold and p.gold >= price,
			"note": Describe.t("TRADE_SOLD") % offer[2] if sold else ""})
	return rows


## Server: the player buys one of the offers; it is theirs at once, nobody can snatch it.
static func _buy(world: World, p: Player, object: Dictionary, key: Variant) -> Dictionary:
	var offers: Array = object.get("state", {}).get("offers", [])
	if typeof(key) != TYPE_INT or key < 0 or key >= offers.size():
		return {"error": "HUD_TRADE_GONE"}
	var offer: Array = offers[key]
	if str(offer[2]) != "":
		return {"error": "HUD_TRADE_GONE"}
	var price := _terminal_price(world, p, object, offer[1])
	if p.gold < price:
		return {"error": "HUD_NOT_ENOUGH_GOLD"}
	var refused := world.take_refusal(p, offer[0])
	if refused != "":
		return {"error": refused}
	p.gold -= price
	offer[2] = p.player_name
	world.give_item(p, offer[0])
	return {"item": offer[0], "cost": price}


static func _terminal_hint(_world: World, _p: Player, object: Dictionary) -> String:
	var def := MapObjects.def_of(object)
	return Describe.t("TRADE_TERMINAL_HINT") % _title(def)


static func _terminal_report(_world: World, _p: Player, _object: Dictionary, result: Dictionary) -> Array:
	return ["TRADE_BOUGHT", _item_name(result.item), result.cost]


# --- Exchanger: one copy for another card of the same rarity ------------------

## Whether a player's copy of this can be given up: what may be passed on, and only cards of a pack that chests give,
## with at least one other card of the rarity to get for it.
static func _tradable(p: Player, item_id: String) -> bool:
	var item: ItemDef = Content.items.get(item_id)
	if item == null or int(p.items.get(item_id, 0)) < 1 or not Pickups.can_drop(p.character, item_id):
		return false
	if not item.chest_allowed or item.pack == "":
		return false
	var packs := Content.pack_weights(p.packs_off)
	var another := func(other: ItemDef) -> bool:
		return (other.id != item_id and other.rarity == item.rarity and other.chest_allowed
			and float(packs.get(other.pack, 0.0)) > 0.0
			# The server's to say: a client's panel only lists what may be given up.
			and p.world.item_open(other.id))
	return Content.items.values().any(another)


static func _exchange_choices(world: World, p: Player, object: Dictionary) -> Array:
	var price := world.objects.cost_of(object, p)
	var rows: Array = []
	for item_id: String in p.items:
		if _tradable(p, item_id):
			rows.append({"key": item_id, "item": item_id, "cost": price, "enabled": p.gold >= price,
				"gives": true})
	return rows


static func _exchange(world: World, p: Player, object: Dictionary, key: Variant) -> Dictionary:
	if typeof(key) != TYPE_STRING or not _tradable(p, key):
		return {"error": "HUD_TRADE_GONE"}
	var price := world.objects.cost_of(object, p)
	if p.gold < price:
		return {"error": "HUD_NOT_ENOUGH_GOLD"}
	var def := MapObjects.def_of(object)
	var rarity := (Content.items[key] as ItemDef).rarity
	var full: Array = Content.items.values().filter(func(d: ItemDef) -> bool:
		return d.room(p.character, int(p.items.get(d.id, 0))) < 1).map(func(d: ItemDef) -> String: return d.id)
	var got := world.objects.roll_item(def.roll_tier, {rarity: 1.0}, [key] + full, p)
	if got == "":
		return {"error": "HUD_TRADE_GONE"}
	var refused := world.take_refusal(p, got)
	if refused != "":
		return {"error": refused}
	p.gold -= price
	world.take_item(p, key)
	world.give_item(p, got)
	return {"item": got, "cost": price, "gave": key}


static func _exchange_hint(world: World, p: Player, object: Dictionary) -> String:
	var def := MapObjects.def_of(object)
	return Describe.t("TRADE_EXCHANGER_HINT") % [_title(def), world.objects.cost_of(object, p), _left(def, object)]


static func _exchange_report(_world: World, _p: Player, _object: Dictionary, result: Dictionary) -> Array:
	return ["TRADE_EXCHANGED", _item_name(result.gave), _item_name(result.item)]
