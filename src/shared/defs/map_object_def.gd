class_name MapObjectDef
extends RefCounted
## Something that stands on the map and is used with the interact key: a chest, a barrel, an altar, anything a mod adds.
## The server places, sells and opens them (MapObjects); clients draw them (MapObjectView).
##
## How many appear: with a `group` (see ModApi.map_object_group) the group has one count and its members
## are rolled by `weight`; without a group the object has its own `count`.

## A player standing against the corner of a body still reaches the object: metres past the corner.
const BESIDE := 1.2

var id := ""
var name_key := ""
var group := ""
var weight := 1.0
var count := 0
## "ground", "high" (on a platform the default jump can reach), "mixed" (`high_share` of them high) or a
## Callable(level: Level, rng: RandomNumberGenerator) -> Variant (Vector3, or null to leave it out).
var placement: Variant = "ground"
var high_share := 0.35
## The first price, and the currency given, shared between the living players. Neither grows with the difficulty
## (MapObjects.PRICE_POWER is 0), a price only where `price_difficulty` says so. A price rises only with what its buyer
## has bought (`price_curve`, `price_growth`); what gold is given grows with the planet (MapObjects.pay_step).
var cost := 0.0
## The power of the difficulty the price grows by (0: it does not); `gold` always grows by MapObjects.PRICE_POWER.
var price_difficulty := MapObjects.PRICE_POWER
## Share of the price added for every object of its group (without a group: of its id) the player has already paid
## gold for in this run, times the rule "price_growth_scale". Each player has a count and a price of their own.
var price_growth := 0.0
## The price rises by the game's curve instead, as a chest's does (rules "price_*"): slowly at first, then ever faster.
## `price_growth` is then not read.
var price_curve := false
## `price_curve` or `price_growth` counts the purchases of this group (or id) instead of its own; "": its own.
var price_follows := ""
## The currency `cost` is in (CurrencyDef id); "": gold.
var currency := ""
## Where it is placed by itself: PlanetDef ids ("" the first planet) and GameModeDef ids; [] for every one.
var planets: Array = []
var modes: Array = []
var gold := 0.0
## Rarity weights of the item it gives ({} = no item), and the tier "chest.roll" handlers are told.
var rarities: Dictionary = {}
var roll_tier := ""
## Server: func(world: World, player: Player, object: Dictionary), after the rest was given (`deferred`: instead of it).
var on_use: Callable
# --- Deals (altars) ----------------------------------------------------------
## Times it gives its reward before it is spent.
var uses := 1
## Every paid try multiplies the price and the health share by this.
var cost_growth := 1.0
## Price in health: this share (0..1) of what the player has now. It never takes the last point.
var health_cost := 0.0
## Chance a paid try gives anything at all; a miss takes the price and does not count against `uses`.
var chance := 1.0
## Chance the item of `rarities` comes along with a successful try.
var item_chance := 1.0
## The reward is not given at once: the object stays busy until the mod calls world.objects.complete().
var deferred := false
## The item is thrown out once for every living player.
var per_player := false
## Numbers of your own for your callables.
var params: Dictionary = {}
## Server: func(world, player, object) -> String: a text key why it refuses, "" to let the player pay.
var can_use: Callable
## Client: func(world, player, object) -> String: the line by the interact key, instead of "Open: name — price".
var hint: Callable
## Server: func(world, player, object, result: Dictionary) -> Array: [text key, values...] the player is told after
## a try; [] for nothing. result: won, cost, health, gold, item, spent.
var report: Callable
## Client: func(world, object) -> String: words that stand over the picture of whoever is within `words_reach` metres of
## it, as those of the fog past the border of the map do, and instead of them (BorderWords); "" while it has none:
## the fog round it is silent then too.
var words: Callable
var words_reach := 30.0
# --- Choices (trade) ---------------------------------------------------------
## With `choose`, a use costs nothing and opens a panel on the player's screen (TradePanel) after `on_use`.
## Client: func(world, player, object) -> Array of rows {"key": int or String, "item": item id, "cost": int,
## "enabled": bool, "note": String}; it reads object.state and the player's items.
var choices: Callable
## Server: func(world, player, object, key) -> Dictionary: the player has picked a row. {"error": text key} refuses;
## anything else is a use: it counts against `uses` and reaches `report` and "object.used" (with "item" and "cost").
## It takes the price itself. `key` comes from the client: check it.
var choose: Callable
## Seconds nothing hurts the player from the opening of the panel, and from its closing on. Only the first visit of each
## player to each object is safe, or its door would be a shield; 0 for none.
var safe_inside := 10.0
var safe_after := 3.0
## Test bots use it.
var bot := true
## Also opened by hitting it (weapons), within hit_radius metres of its centre.
var breakable := false
var hit_radius := 0.6
## Gone once used; otherwise it stays, open if its model has a lid, its glow switched off.
var remove_on_use := false
## The solid box players and shots run into, metres before `scale`, standing on the object's origin (used or not);
## Vector3.ZERO for something to walk through. The same on server and clients: it never comes from the model.
var body_size := Vector3(1.2, 0.7, 0.8)
## A structure: it stands straight whatever the slope, and is put on level ground with room for its whole body.
var upright := false
## func(level: Level, position: Vector3) -> float: how far it is turned about its middle, radians (0: its front to +z).
## Asked on the server and on every client, which must come to the same.
var turn: Callable
## How far from its middle (metres) a player can use it; 0: MapObjects.RANGE, or more round a body wider than that.
var reach := 0.0
# --- Looks and sound (clients) ----------------------------------------------
## A .glb with "body" and "neon" surfaces (relative to the mod's folder); without one, a box.
var model := ""
var scale := 1.0
var color := Color(0.16, 0.17, 0.2)
## Colour of the "plate" parts: plinths, cornices.
var trim := Color(0.43, 0.435, 0.43)
## Colours of surfaces with names of your own: name -> Color (wood, cloth...). An alpha below 1 makes it still water, seen
## through and gone once the object is spent.
var paints: Dictionary = {}
## How the node "lid" of the model lies once it is open, from where it was: turned by this (degrees) about its
## origin, and moved (metres).
var lid_turn := Vector3(112.0, 0.0, 0.0)
var lid_move := Vector3.ZERO
## Colour of the "neon" parts: the rarity's colour when `rarity` is set.
var rarity := ""
var glow := Color(1.0, 0.75, 0.3)
## A light of that colour burning in it until it is spent: where, metres before `scale` (Vector3.ZERO: none), and how
## far it reaches, metres.
var lamp := Vector3.ZERO
var lamp_reach := 1.5
## func(def: MapObjectDef) -> Node3D: a look of the mod's own, instead of the model.
var look: Callable
## Client: func(node: Node3D, object: Dictionary), when the object appears (also for one who joins), and on every change of
## its state (tries, wins, state, used, moving), so that the look follows it.
var update: Callable
## Its body is also part of the ground (LevelStamps): enemies go round it, or over it if it is low, and projectiles stop
## on it. Without it they pass through.
var obstacle := false
## Mark on the minimap: "chest", "altar", "dot" or "" (none).
var mark := "dot"
## The kind of mark (PingDef) a player pointing at it puts on it: "" picks "chest", "terminal" or "object",
## "-" makes it nothing to point at.
var ping := ""
## Sound id played where it is used.
var sound := ""
## Id of a looping SoundDef heard round it until it is used up, so that it is found by ear; "" for silence.
var voice := ""
var mod_id := ""


func _init(d: Dictionary = {}, p_mod_id: String = "") -> void:
	id = str(d.get("id", ""))
	name_key = str(d.get("name_key", "OBJECT_%s_NAME" % id.to_upper()))
	group = str(d.get("group", ""))
	weight = float(d.get("weight", 1.0))
	count = int(d.get("count", 0))
	placement = d.get("placement", "ground")
	high_share = float(d.get("high_share", 0.35))
	cost = float(d.get("cost", 0.0))
	price_difficulty = float(d.get("price_difficulty", MapObjects.PRICE_POWER))
	price_growth = float(d.get("price_growth", 0.0))
	price_curve = bool(d.get("price_curve", false))
	price_follows = str(d.get("price_follows", ""))
	currency = str(d.get("currency", ""))
	planets = d.get("planets", [])
	modes = d.get("modes", [])
	gold = float(d.get("gold", 0.0))
	rarities = d.get("rarities", {})
	roll_tier = str(d.get("roll_tier", id))
	on_use = d.get("on_use", Callable())
	uses = maxi(int(d.get("uses", 1)), 1)
	cost_growth = float(d.get("cost_growth", 1.0))
	health_cost = float(d.get("health_cost", 0.0))
	chance = float(d.get("chance", 1.0))
	item_chance = float(d.get("item_chance", 1.0))
	deferred = bool(d.get("deferred", false))
	per_player = bool(d.get("per_player", false))
	params = d.get("params", {})
	can_use = d.get("can_use", Callable())
	hint = d.get("hint", Callable())
	words = d.get("words", Callable())
	words_reach = float(d.get("words_reach", words_reach))
	report = d.get("report", Callable())
	choices = d.get("choices", Callable())
	choose = d.get("choose", Callable())
	safe_inside = maxf(float(d.get("safe_inside", safe_inside)), 0.0)
	safe_after = maxf(float(d.get("safe_after", safe_after)), 0.0)
	bot = bool(d.get("bot", true))
	breakable = bool(d.get("breakable", false))
	hit_radius = float(d.get("hit_radius", 0.6))
	remove_on_use = bool(d.get("remove_on_use", false))
	body_size = d.get("body_size", body_size)
	model = str(d.get("model", ""))
	scale = float(d.get("scale", 1.0))
	color = d.get("color", color)
	trim = d.get("trim", trim)
	paints = d.get("paints", {})
	lid_turn = d.get("lid_turn", lid_turn)
	lid_move = d.get("lid_move", lid_move)
	rarity = str(d.get("rarity", ""))
	glow = d.get("glow", glow)
	lamp = d.get("lamp", lamp)
	lamp_reach = float(d.get("lamp_reach", lamp_reach))
	look = d.get("look", Callable())
	update = d.get("update", Callable())
	obstacle = bool(d.get("obstacle", false))
	upright = bool(d.get("upright", false))
	turn = d.get("turn", Callable())
	reach = float(d.get("reach", 0.0))
	mark = str(d.get("mark", "dot"))
	ping = str(d.get("ping", ""))
	sound = str(d.get("sound", ""))
	voice = str(d.get("voice", ""))
	mod_id = p_mod_id


## Metres from its middle to the farthest corner of its body.
func footprint() -> float:
	return Vector2(body_size.x, body_size.z).length() * 0.5 * scale


## How far from its middle a player can use it, metres.
func use_range() -> float:
	return reach if reach > 0.0 else maxf(MapObjects.RANGE, footprint() + BESIDE)
