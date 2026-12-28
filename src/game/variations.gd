class_name Variations
extends Node
## What a shard of a dead star does. Whoever holds one (ItemDef.reforges) is offered three of his inborn abilities, passive
## or ultimate alike, and gives it one of them: it is drawn which other of its variations (ItemDef.variant_of) that one
## would be, and he takes it, with its level and its key, or leaves the ability as it is. The shard is gone either way, so
## there is no drawing again and again. He may give it nothing at all, too. A second shard makes yet another of it, never
## the one it was.
##
## What a boss leaves for later (ItemDef.aboard) is owed (Player.owed) until the party has left that planet: aboard the
## ship, on the next planet where there is no ship, at once in a mode without a journey.
## For the run: the next one begins with the abilities as they are. A child of the World at the same path on both sides.
##
## Hook: "ability.vary".

## How many of his abilities a shard offers.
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


## The three a player's shard offers, drawn anew only when there is none or one of them cannot change any more.
func refresh(p: Player) -> void:
	if not world.is_server:
		return
	if not p.star_change.is_empty():
		if _stands(p):
			return  # first this one
		p.star_change.clear()
		send(p)
	var open: Array[String] = []
	if shard_of(p) != "":
		open = open_to(p)
	var keep := p.star_offer.size() == mini(CHOICES, open.size()) \
		and p.star_offer.all(func(id: String) -> bool: return id in open)
	if keep:
		return
	p.star_offer.clear()
	for i in mini(CHOICES, open.size()):
		p.star_offer.append(open.pop_at(world.rng.randi_range(0, open.size() - 1)))
	send(p)


## `p` has entered, or come back with what he had.
func entered(p: Player) -> void:
	deliver(p)
	refresh(p)
	send(p)


func new_run() -> void:
	for p: Player in world.players.values():
		p.owed = {}
		p.star_offer.clear()
		p.star_change.clear()
		refresh(p)
		send(p)


func send(p: Player) -> void:
	if world.ready_peers.has(p.peer_id) and world._reachable(p.peer_id):
		_s_star.rpc_id(p.peer_id, p.star_offer, p.star_change)


## Whether what a shard has made is still to be had: he has the ability it was made of.
static func _stands(p: Player) -> bool:
	return p.star_change.size() == 2 and int(p.items.get(p.star_change[0], 0)) > 0 and Content.items.has(p.star_change[1]) \
		and Content.root_of(p.star_change[0]) == Content.root_of(p.star_change[1])


## A player gives a shard and `item_id` for one of its variations, which he then takes or leaves (settle). Returns its id,
## "" if nothing came of it: no shard, no such ability, or a mod held it back.
func change(p: Player, item_id: String) -> String:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or not p.star_change.is_empty() or item_id not in p.star_offer or item_id not in open_to(p):
		return ""
	var became := _draw(p, item_id)
	if became == "":
		return ""
	p.star_offer.clear()
	p.star_change.assign([item_id, became])
	world.take_item(p, shard)
	send(p)
	return became


## He takes what the shard has made, or leaves his ability as it is. False if there is nothing to take or leave.
func settle(p: Player, take: bool) -> bool:
	if p == null or not p.alive or world.run_over or not _stands(p):
		return false
	var made := p.star_change.duplicate()
	p.star_change.clear()
	if take:
		_become(p, made[0], made[1])
	# The next shard offers three anew.
	refresh(p)
	send(p)
	return true


## He wants none of the three: the shard is gone. False if he has none, or is still to take or leave what one has made.
func refuse(p: Player) -> bool:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or p.star_offer.is_empty() or not p.star_change.is_empty():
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


## One item in the place of another, with its copies.
func put(p: Player, item_id: String, to: String) -> void:
	var health := p.hp
	var before := p.items.duplicate()
	p.items.clear()
	for id: String in before:
		p.items[to if id == item_id else id] = before[id]
	var own: Dictionary = p.raised.get(item_id, {})
	p.raised.erase(item_id)
	# The variation of an older mod counts a level in one copy, not in two (StatLevels.rated).
	var halves := StatLevels.rated(Content.items.get(item_id))
	if p.items.has(to) and Content.items.has(item_id) and halves != StatLevels.rated(Content.items[to]):
		var over := StatLevels.recounted(int(p.items[to]), own, halves)
		p.items[to] = over[0]
		own = over[1]
	own = StatLevels.carried(own, Content.items[to])
	if not own.is_empty():
		p.raised[to] = own
	p.recompute_stats()
	p.hp = minf(health, p.stats["max_health"])
	world.builds.changed(p, before)
	world.pickups._send_items(p)
	world.experience.renew(p)


@rpc("any_peer", "reliable")
func _c_change(item_id: String) -> void:
	if not world.is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	var p: Player = world.players.get(peer)
	# Refused: the client has put the cards away already, it gets what stands now.
	if p and _limit.allow(peer) and change(p, item_id) == "":
		send(p)


@rpc("any_peer", "reliable")
func _c_settle(take: bool) -> void:
	_answered(func(p: Player) -> bool: return settle(p, take))


@rpc("any_peer", "reliable")
func _c_refuse() -> void:
	_answered(refuse)


func _answered(what: Callable) -> void:
	if not world.is_server:
		return
	var peer := multiplayer.get_remote_sender_id()
	var p: Player = world.players.get(peer)
	if p and _limit.allow(peer) and not what.call(p):
		send(p)


# --- Client --------------------------------------------------------------------------

## The player gives this ability of his to the shard he holds. The cards are gone at once.
func give(item_id: String) -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_offer.clear()
		_c_change.rpc_id(1, item_id)


## He takes what the shard has made of it, or leaves his ability as it is.
func answer(take: bool) -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_change.clear()
		_c_settle.rpc_id(1, take)


## None of the three: the shard is thrown away.
func decline() -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_offer.clear()
		_c_refuse.rpc_id(1)


@rpc("authority", "reliable")
func _s_star(items: Array, change_made: Array) -> void:
	var p := world.local_player
	if p == null:
		return
	p.star_offer.assign(items)
	p.star_change.assign(change_made)
	# A bot has no use for a choice: it gives whatever comes.
	if not (items.is_empty() and change_made.is_empty()) and (world.is_bot or world.autoplay):
		get_tree().create_timer(BOT_THINKS).timeout.connect(func() -> void:
			if is_instance_valid(p) and not p.star_change.is_empty():
				answer(true)
			elif is_instance_valid(p) and not p.star_offer.is_empty():
				give(p.star_offer.pick_random()))
