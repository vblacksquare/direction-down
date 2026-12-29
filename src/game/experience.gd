class_name Experience
extends Node
## The hero's own level in a run. Kills give the living experience; enough of it is a level, and a level is a choice of one
## of three inborn abilities (ItemDef.levels), whose numbers it makes better, by more the rarer the card. The match does
## not stop for it: what is not chosen yet waits, further levels queue behind it. A child of the World at the same path on
## both sides: the server counts, offers and takes the choice, the client is told its own offer.
##
## Rules (Dials): what a level takes is "xp_first", "xp_growth", "xp_slowdown", "xp_slowdown_level", "xp_bend_at" and
## "xp_bend_power"; what is gained is "xp_split", "xp_planet_levels" and "xp_over_share", and the dial "xp" multiplies it.
## The cards: "upgrade_<rarity>_weight" and "upgrade_<rarity>_points".
## Hooks: "xp.gain", "level.gained", "level.offer".

## Client: another offer, or none, stands to be chosen from.
signal offered

const CHOICES := 3
## In place of the number of a card: none of them.
const NONE := -1
## The most levels one gain brings, whatever a mod or the console gives.
const MOST_AT_ONCE := 100
## What a client's bot takes to choose, seconds.
const BOT_THINKS := 1.5

var world: World
## Client: the items to choose from now, [] for none; the number of this offer, which its choice names; and how many
## choices wait, this one included.
var offer: Array = []
## Client: beside `offer`, the one stat each card raises, "" for all of them, and the rarity of each, "" for none.
var offer_stats: Array = []
var offer_rarities: Array = []
var number := 0
var waiting := 0
var _limit := RateLimit.new(10.0, 5.0)


func _init(p_world: World) -> void:
	world = p_world
	name = "Experience"


## The experience it takes to get from this level to the next: the price of the first, dearer by "xp_growth" with each
## one, by the steep start (slowdown) and by the bend that takes over far up (0 as "xp_bend_at": none).
static func needed(level: int) -> float:
	var at := Dials.of("xp_bend_at")
	var bend := 0.0 if at <= 0.0 else pow(maxi(level - 1, 0) / at, Dials.of("xp_bend_power"))
	return Dials.of("xp_first") * (1.0 + Dials.of("xp_growth") * maxi(level - 1, 0)) * slowdown(level) * (1.0 + bend)


## How many times as dear the steep start makes this level, so that the first comes soon and a pack brings no more than
## one later: 1 at the first one, smoothly up to the rule "xp_slowdown" at the level "xp_slowdown_level", and no further.
static func slowdown(level: int) -> float:
	var share := clampf((level - 1.0) / maxf(Dials.of("xp_slowdown_level") - 1.0, 1.0), 0.0, 1.0)
	return lerpf(1.0, Dials.of("xp_slowdown"), smoothstep(0.0, 1.0, share))


# --- Server --------------------------------------------------------------------------

## An enemy fell to `team` ("" everybody): each of the living gets a part of what it is worth, as of its gold. `share`
## is what is paid for one the waves sent (Director.wave_pay: less the bigger the crowd), 1 for any other. A group
## shares it out (rule "xp_split"), nobody's part depends on who struck the blow, and one kill never brings more than
## one level.
func killed(def: EnemyDef, elite: EliteDef, team: String = "", share: float = 1.0) -> void:
	if team != "" and Dials.of("team_gold") < 0.5:
		team = ""
	var heroes: Array = world.players.values().filter(func(p: Player) -> bool:
		return p.alive and (team == "" or world.teams.team_of(p.peer_id) == team))
	if heroes.is_empty():
		return
	var each := def.xp * (elite.xp_mult if elite else 1.0) * share / (1.0 + Dials.of("xp_split") * (heroes.size() - 1))
	for p: Player in heroes:
		gain(p, minf(each * Dials.of("xp"), needed(p.hero_level)), "kill")


## Gives a hero experience, and the levels it makes. reason: "kill" or a mod's own. Only what kills give is held to the
## planet's limit of levels.
func gain(p: Player, amount: float, reason: String = "give") -> void:
	_count_planet(p)
	if reason == "kill" and is_finite(amount):
		amount = _held_to_limit(p, amount)
	if Hooks.has_handlers("xp.gain"):
		var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "amount": amount, "reason": reason}
		Hooks.emit("xp.gain", ctx)
		amount = float(ctx.amount)
	if amount <= 0.0 or not is_finite(amount):
		return
	p.xp += amount
	var gained := 0
	while p.xp >= needed(p.hero_level):
		if gained == MOST_AT_ONCE:
			p.xp = 0.0
			break
		p.xp -= needed(p.hero_level)
		p.hero_level += 1
		gained += 1
	if gained == 0:
		return
	p.planet_levels += gained
	p.choices += gained
	world.push_event(["level_up", p.peer_id, p.hero_level])
	Hooks.emit("level.gained", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "level": p.hero_level,
		"gained": gained})
	if p.offer.is_empty():
		_offer(p)
	else:
		send(p)


## The levels a hero gained are counted planet by planet.
func _count_planet(p: Player) -> void:
	var stage := int(world.stages.info.get("stage", 0))
	# Ahead of the level only after gold was exchanged for the planet flown to (GoldExchange).
	if p.planet_stage < stage:
		p.planet_stage = stage
		p.planet_levels = 0


## What of `amount` counts: all of it up to the last level of the planet's limit (rule "xp_planet_levels"), and of what
## goes beyond that only the rule "xp_over_share".
func _held_to_limit(p: Player, amount: float) -> float:
	var limit := int(Dials.of("xp_planet_levels"))
	if limit <= 0:
		return amount
	var room := -p.xp
	for i in maxi(limit - p.planet_levels, 0):
		room += needed(p.hero_level + i)
	room = clampf(room, 0.0, amount)
	return room + (amount - room) * Dials.of("xp_over_share")


## The next offer: three of what may still grow, each as likely as the others, and each card of a rarity of its own. With
## nothing left to raise the choices are gone.
func _offer(p: Player) -> void:
	p.offer = []
	var rarities: Array = []
	if p.choices > 0:
		var open: Array = p.items.keys().filter(func(id: String) -> bool:
			return Content.items.has(id) and world.builds.grows(p, Content.items[id]))
		while p.offer.size() < CHOICES and not open.is_empty():
			var dealt := _deal(p, open)
			p.offer.append(open.pop_at(dealt[0]))
			rarities.append(dealt[1])
		if Hooks.has_handlers("level.offer"):
			var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "level": p.hero_level,
				"items": p.offer, "rarities": rarities}
			Hooks.emit("level.offer", ctx)
			var items: Array = ctx.items
			var said: Array = ctx.rarities
			p.offer = []
			rarities = []
			for i in items.size():
				if p.offer.size() < CHOICES and Content.items.has(items[i]):
					p.offer.append(items[i])
					rarities.append(str(said[i]) if i < said.size() else "")
		if p.offer.is_empty():
			p.choices = 0
	p.offer_rarities = []
	p.offer_stats = []
	for i in p.offer.size():
		# Again: what a mod has put there or said of it has to be something the card can give.
		var rarity := _fitted(p, p.offer[i], rarities[i])
		p.offer_rarities.append(rarity)
		p.offer_stats.append(_drawn(p, p.offer[i], StatLevels.points(rarity)))
	p.offer_number += 1
	send(p)


## A rarity by the weights of the rules "upgrade_<rarity>_weight".
func _rolled() -> String:
	var usual := _weighted(StatLevels.RARITIES)
	var at := world.rng.randf() * float(usual.reduce(func(sum: float, rarity: String) -> float:
		return sum + Dials.of("upgrade_%s_weight" % rarity), 0.0))
	for rarity: String in usual:
		at -= Dials.of("upgrade_%s_weight" % rarity)
		if at < 0.0:
			return rarity
	return StatLevels.RARITIES[0] if usual.is_empty() else str(usual[0])


## Those of `rarities` whose weight is not 0.
static func _weighted(rarities: Array) -> Array:
	return rarities.filter(func(rarity: String) -> bool: return Dials.of("upgrade_%s_weight" % rarity) > 0.0)


## The highest of `rarities`, the least first, that is no rarer than `wanted`; "" if all are.
static func _at_most(rarities: Array, wanted: String) -> String:
	var under := rarities.filter(func(rarity: String) -> bool:
		return StatLevels.RARITIES.find(rarity) <= StatLevels.RARITIES.find(wanted))
	return "" if under.is_empty() else str(under.back())


## The rarities a card of this item can come in; none for a card without one.
func _can(p: Player, item_id: String) -> Array:
	var def: ItemDef = Content.items.get(item_id)
	if not p.items.has(item_id) or not StatLevels.rated(def):
		return []
	var have := int(p.items[item_id])
	return StatLevels.rarities(def, have, p.raised.get(item_id, {}), def.room(p.character, have))


## The next card of an offer: [which of `open`, its rarity]. The card rolls how rare it is, and the items are drawn until
## one takes that or less. Only with none left that does, one of them comes rarer, in a rarity of weight 0 last of all.
func _deal(p: Player, open: Array) -> Array:
	var rolled := _rolled()
	var left := range(open.size())
	var higher: Array = []
	var last: Array = []
	while not left.is_empty():
		var at: int = left.pop_at(world.rng.randi_range(0, left.size() - 1))
		var can := _can(p, open[at])
		# A card without a rarity suits any roll.
		if can.is_empty():
			return [at, ""]
		var usual := _weighted(can)
		var under := _at_most(usual, rolled)
		if under != "":
			return [at, under]
		if not usual.is_empty():
			if higher.is_empty():
				higher = [at, usual[0]]
		elif last.is_empty():
			last = [at, _fitted(p, open[at], rolled)]
	return higher if not higher.is_empty() else last


## The rarity a card of this item comes in when it is not dealt anew: `wanted`, rolled if that is none, when the item takes
## it; else the next lower one it takes, else the next higher. "" for a card without a rarity.
func _fitted(p: Player, item_id: String, wanted: String = "") -> String:
	var can := _can(p, item_id)
	if can.is_empty():
		return ""
	if wanted in can:
		return wanted
	if not _weighted(can).is_empty():
		can = _weighted(can)
	var under := _at_most(can, wanted if wanted in StatLevels.RARITIES else _rolled())
	return str(can[0]) if under == "" else under


## Which stat of an item a card of `count` points offers to raise: any of those that take them, each as likely. "" for a
## card that raises all there is.
func _drawn(p: Player, item_id: String, count: int = 1) -> String:
	var def: ItemDef = Content.items.get(item_id)
	if not p.items.has(item_id) or not StatLevels.splits(def):
		return ""
	var open := StatLevels.open(def, int(p.items[item_id]), p.raised.get(item_id, {}), count)
	return "" if open.is_empty() else open[world.rng.randi_range(0, open.size() - 1)]


## A hero wants nothing of the offer `of_number`: its level counts, but it raises nothing. False if that offer is gone.
func decline(p: Player, of_number: int) -> bool:
	if p == null or world.run_over or of_number != p.offer_number or p.offer.is_empty():
		return false
	p.choices -= 1
	_offer(p)
	return true


## A hero chose the `at`th of the offer `of_number`. False if that offer is gone or he cannot take it.
func choose(p: Player, of_number: int, at: int) -> bool:
	if p == null or world.run_over or of_number != p.offer_number or at < 0 or at >= p.offer.size():
		return false
	if _stale(p):
		_offer(p)
		return false
	var id: String = p.offer[at]
	var rarity: String = p.offer_rarities[at] if at < p.offer_rarities.size() else ""
	# A card put there without saying how rare: the least there is.
	if rarity == "":
		rarity = _fitted(p, id, StatLevels.RARITIES[0])
	var terms := world.builds.terms(p, id, StatLevels.points(rarity), "level")
	if terms.count < 1:
		# A mod keeps it from him: another offer, not the same one for ever.
		world.builds.tell(p, terms.why)
		_offer(p)
		return false
	p.choices -= 1
	var stat: String = p.offer_stats[at] if at < p.offer_stats.size() else ""
	# Cards a hook or a test has put there without saying which number: it is drawn now.
	var def: ItemDef = Content.items[id]
	if p.items.has(id) and StatLevels.splits(def) and stat not in StatLevels.stats_of(def):
		stat = _drawn(p, id, StatLevels.points(rarity))
	if stat != "":
		var own: Dictionary = p.raised.get_or_add(id, {})
		own[stat] = int(own.get(stat, 0)) + terms.count
		p.last_raised[id] = [int(p.items.get(id, 0)) + terms.count, stat, terms.count]
	world.builds.add(p, id, terms.count)
	_announce(p, def, rarity)
	_offer(p)
	return true


## A card of a rarity that is told to all (RarityDef.announce), as an item of it would be.
func _announce(p: Player, def: ItemDef, rarity: String) -> void:
	var tier: RarityDef = Content.rarities.get(rarity)
	if tier and tier.announce and world.chat:
		world.chat.system("CHAT_UPGRADE", [Chat.clean(p.player_name), {"tr": tier.name_key}, {"tr": def.name_key}])


## What a hero has or is has changed otherwise (another character): an offer of what he cannot raise any more is made anew.
func renew(p: Player) -> void:
	if _stale(p):
		_offer(p)


## Whether something of the offer is no use to him now. What a mod put in (hook "level.offer") is its own business.
func _stale(p: Player) -> bool:
	for i in p.offer.size():
		var def: ItemDef = Content.items.get(p.offer[i])
		if def == null or def.levels and not world.builds.grows(p, def):
			return true
		var stat: String = p.offer_stats[i] if i < p.offer_stats.size() else ""
		if stat == "":
			continue
		var rarity: String = p.offer_rarities[i] if i < p.offer_rarities.size() else ""
		var at := p.item_level(def.id, stat)
		if rarity == "" or not StatLevels.rated(def):
			if not StatLevels.grows(def, stat, at):
				return true
		elif StatLevels.points(rarity) > def.room(p.character, int(p.items.get(def.id, 0))) \
				or not StatLevels.takes(def, stat, at, StatLevels.points(rarity)):
			return true
	return false


## A new run: everybody begins at the first level.
func new_run() -> void:
	for p: Player in world.players.values():
		p.hero_level = 1
		p.xp = 0.0
		p.choices = 0
		p.offer = []
		p.offer_stats = []
		p.offer_rarities = []
		p.raised.clear()
		p.planet_levels = 0
		p.planet_stage = 0
		p.offer_number += 1
		send(p)


## `p` has entered, or come back with what he had: choices that were saved without their offer get one.
func entered(p: Player) -> void:
	if p.offer.is_empty() and p.choices > 0:
		_offer(p)
	else:
		renew(p)
		send(p)


func send(p: Player) -> void:
	if world.ready_peers.has(p.peer_id) and world._reachable(p.peer_id):
		_s_offer.rpc_id(p.peer_id, p.offer_number, p.offer, p.choices, p.offer_stats, p.offer_rarities)


@rpc("any_peer", "reliable")
func _c_choose(of_number: int, at: int) -> void:
	if not world.is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	var p: Player = world.players.get(peer)
	# Refused: the client has put the offer away already, it gets what stands now.
	if p and _limit.allow(peer) and not (decline(p, of_number) if at == NONE else choose(p, of_number, at)):
		send(p)


# --- Client --------------------------------------------------------------------------

## Takes the `at`th of the offer, or none of them (NONE). It is gone at once, so a second press cannot take one of the next.
func pick(at: int) -> bool:
	if offer.is_empty() or at < NONE or at >= offer.size() or world.run_over:
		return false
	_c_choose.rpc_id(1, number, at)
	offer = []
	offered.emit()
	return true


@rpc("authority", "reliable")
func _s_offer(p_number: int, items: Array, p_waiting: int, stats: Array, rarities: Array) -> void:
	number = p_number
	offer = items
	offer_stats = stats
	offer_rarities = rarities
	waiting = p_waiting
	offered.emit()
	if not offer.is_empty() and (world.is_bot or world.autoplay):
		get_tree().create_timer(BOT_THINKS).timeout.connect(func() -> void:
			if number == p_number:
				pick(randi() % maxi(offer.size(), 1)))
