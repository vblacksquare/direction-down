class_name Variations
extends Node
## What a shard of a dead star does. Whoever holds one (ItemDef.reforges) is offered three variations (ItemDef.variant_of),
## each of another of his inborn abilities, passive or ultimate alike, and takes one in the place of that ability, with
## its level and its key, or none of them. The shard is gone either way, so there is no drawing again and again. A second
## shard may make yet another of the same ability, never the one it was.
##
## What a boss leaves for later (ItemDef.aboard) is owed (Player.owed) until the party has left that planet: aboard the
## ship, on the next planet where there is no ship, at once in a mode without a journey.
## For the run: the next one begins with the abilities as they are. A child of the World at the same path on both sides.
##
## Hook: "ability.vary".

## How many variations a shard offers, each of another ability.
const CHOICES := 3
## What a client's bot takes to choose, seconds.
const BOT_THINKS := 2.0

var world: World
var _limit := RateLimit.new(10.0, 5.0)


func _init(p_world: World) -> void:
	world = p_world
	name = "Variations"


## The id of the shard a player holds, "" for none.
static func shard_of(p: Player) -> String:
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and def.reforges and int(p.items[id]) > 0:
			return id
	return ""


## The items of a player that a shard can change: they have variations other than the one they are, and are of use to his
## character (CharacterDef.no_growth).
static func open_to(p: Player) -> Array[String]:
	var out: Array[String] = []
	var hero: CharacterDef = Content.characters.get(p.character)
	for id: String in p.items:
		var root := Content.root_of(id)
		if hero and root in hero.no_growth:
			continue
		if Content.variations(root).any(func(other: String) -> bool: return other != id):
			out.append(id)
	return out


# --- Server --------------------------------------------------------------------------

## A boss has left these ({item id: copies}) for every player, to be had later: those gone for the moment too.
func owe(things: Dictionary) -> void:
	var stage := int(world.stages.info.get("stage", 0))
	for p: Player in world.players.values():
		for id: String in things:
			p.owed[id] = int(p.owed.get(id, 0)) + int(things[id])
		p.owed_stage = stage
	for state: Dictionary in world.saved_players.values():
		var owed: Dictionary = state.get("owed", {})
		for id: String in things:
			owed[id] = int(owed.get(id, 0)) + int(things[id])
		state["owed"] = owed
		state["owed_stage"] = stage
	deliver_due()


## Hands out what is owed to everybody whose time has come.
func deliver_due() -> void:
	for p: Player in world.players.values():
		deliver(p)


## ... to one, if the party has left the planet it was earned on.
func deliver(p: Player) -> void:
	if p.owed.is_empty() or world.run_over or (Journey.on() and not world.flight.on()
			and int(world.stages.info.get("stage", 0)) <= p.owed_stage):
		return
	var due := p.owed
	p.owed = {}
	for id: String in due:
		if Content.items.has(id):
			world.give_item(p, id, int(due[id]))


## The variations a player's shard offers. They stand until he has chosen: only one that cannot be had any more makes
## room for another.
func refresh(p: Player) -> void:
	if not world.is_server:
		return
	var before := p.star_offer.duplicate()
	var open: Array[String] = []
	if shard_of(p) != "":
		open = open_to(p)
	p.star_offer.assign(before.filter(func(id: String) -> bool: return _replaces(p, id) in open))
	for id: String in p.star_offer:
		open.erase(_replaces(p, id))
	while p.star_offer.size() < CHOICES and not open.is_empty():
		var made := _draw(p, open.pop_at(world.rng.randi_range(0, open.size() - 1)))
		if made != "":
			p.star_offer.append(made)
	if p.star_offer != before:
		send(p)


## The item of a player that the variation `id` would stand in for, "" if he has none or has this very one.
static func _replaces(p: Player, id: String) -> String:
	if not Content.items.has(id) or Content.root_of(id) == id:
		return ""
	var has := p.variation_of(Content.root_of(id))
	return has if has != id else ""


## `p` has entered, or come back with what he had.
func entered(p: Player) -> void:
	deliver(p)
	refresh(p)
	send(p)


func new_run() -> void:
	for p: Player in world.players.values():
		p.owed = {}
		p.star_offer.clear()
		refresh(p)
		send(p)


func send(p: Player) -> void:
	if world.ready_peers.has(p.peer_id) and world._reachable(p.peer_id):
		_s_star.rpc_id(p.peer_id, p.star_offer)


## A player gives a shard for `to`, one of the variations it offers him. Returns its id, "" if nothing came of it: no
## shard, or not offered.
func change(p: Player, to: String) -> String:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or to not in p.star_offer:
		return ""
	var has := _replaces(p, to)
	if has == "":
		return ""
	# The next shard offers three anew.
	p.star_offer.clear()
	world.take_item(p, shard)
	_become(p, has, to)
	send(p)
	return to


## He wants none of the three: the shard is gone. False if he has none.
func refuse(p: Player) -> bool:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or p.star_offer.is_empty():
		return false
	p.star_offer.clear()
	world.take_item(p, shard)
	refresh(p)
	send(p)
	return true


## The same without a shard, for mods and the console. to: the variation; "" for any but the one it is.
func vary(p: Player, item_id: String, to: String = "") -> String:
	var became := _draw(p, item_id, to)
	if became != "":
		_become(p, item_id, became)
	return became


func _draw(p: Player, item_id: String, to: String = "") -> String:
	if p == null or int(p.items.get(item_id, 0)) < 1:
		return ""
	var root := Content.root_of(item_id)
	var pool := Content.variations(root).filter(func(id: String) -> bool: return id != item_id)
	var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "item": item_id, "root": root,
		"pool": pool, "to": to if to != "" or pool.is_empty() else str(pool[world.rng.randi_range(0, pool.size() - 1)]),
		"cancel": false}
	Hooks.emit("ability.vary", ctx)
	if ctx.cancel or ctx.to == item_id or not Content.items.has(ctx.to) or Content.root_of(ctx.to) != root:
		return ""
	return ctx.to


func _become(p: Player, item_id: String, to: String) -> void:
	put(p, item_id, to)
	world.push_event(["varied", p.peer_id, to])
	print("[server] %s: %s became %s" % [p.player_name, item_id, to])


## What a player's levels of `item_id` are worth on `to` in its place: [copies, {stat: times}] (Player.items, raised).
static func moved(p: Player, item_id: String, to: String) -> Array:
	var copies := int(p.items.get(item_id, 0))
	var own: Dictionary = p.raised.get(item_id, {})
	# The variation of an older mod counts a level in one copy, not in two (StatLevels.rated).
	var halves := StatLevels.rated(Content.items.get(item_id))
	if Content.items.has(item_id) and halves != StatLevels.rated(Content.items[to]):
		var over := StatLevels.recounted(copies, own, halves)
		copies = over[0]
		own = over[1]
	return [copies, StatLevels.carried(own, Content.items[to])]


## One item in the place of another, with its copies.
func put(p: Player, item_id: String, to: String) -> void:
	var health := p.hp
	var before := p.items.duplicate()
	var over := moved(p, item_id, to)
	p.items.clear()
	for id: String in before:
		p.items[to if id == item_id else id] = before[id]
	p.raised.erase(item_id)
	if p.items.has(to):
		p.items[to] = over[0]
	if not (over[1] as Dictionary).is_empty():
		p.raised[to] = over[1]
	p.recompute_stats()
	p.hp = minf(health, p.stats["max_health"])
	world.builds.changed(p, before)
	world.pickups._send_items(p)
	world.experience.renew(p)


@rpc("any_peer", "reliable")
func _c_change(to: String) -> void:
	_answered(func(p: Player) -> bool: return change(p, to) != "")


@rpc("any_peer", "reliable")
func _c_refuse() -> void:
	_answered(refuse)


## Refused: the client has put the cards away already, it gets what stands now.
func _answered(what: Callable) -> void:
	if not world.is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	var p: Player = world.players.get(peer)
	if p and _limit.allow(peer) and not what.call(p):
		send(p)


# --- Client --------------------------------------------------------------------------

## The player gives his shard for this one of the variations it offers. The cards are gone at once.
func give(to: String) -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_offer.clear()
		_c_change.rpc_id(1, to)


## None of the three: the shard is thrown away.
func decline() -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_offer.clear()
		_c_refuse.rpc_id(1)


@rpc("authority", "reliable")
func _s_star(offer: Array) -> void:
	var p := world.local_player
	if p == null:
		return
	p.star_offer.assign(offer)
	# A bot has no use for a choice: it takes whatever comes.
	if not offer.is_empty() and (world.is_bot or world.autoplay):
		get_tree().create_timer(BOT_THINKS).timeout.connect(func() -> void:
			if is_instance_valid(p) and not p.star_offer.is_empty():
				give(p.star_offer.pick_random()))
