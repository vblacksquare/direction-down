class_name Variations
extends Node
## What a shard of a dead star does. Whoever holds one (ItemDef.reforges) is offered three of his inborn abilities, passive
## or ultimate alike, and gives it one of them: the ability keeps its level and its key and from then on is another of its
## variations (ItemDef.variant_of), which one nobody knows before. A second shard makes yet another of it, never the one
## it was.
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
		refresh(p)
		send(p)


func send(p: Player) -> void:
	if world.ready_peers.has(p.peer_id) and world._reachable(p.peer_id):
		_s_star.rpc_id(p.peer_id, p.star_offer)


## A player gives a shard and `item_id` for one of its variations. Returns the id of what he has now, "" if nothing came
## of it: no shard, no such ability, or a mod held it back.
func change(p: Player, item_id: String) -> String:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or item_id not in p.star_offer or item_id not in open_to(p):
		return ""
	var became := vary(p, item_id)
	if became == "":
		return ""
	# The next shard offers three anew.
	p.star_offer.clear()
	world.take_item(p, shard)
	refresh(p)
	return became


## The same without a shard, for mods and the console. to: the variation; "" for any but the one it is.
func vary(p: Player, item_id: String, to: String = "") -> String:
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
	put(p, item_id, ctx.to)
	world.push_event(["varied", p.peer_id, ctx.to])
	print("[server] %s: %s became %s" % [p.player_name, item_id, ctx.to])
	return ctx.to


## One item in the place of another, with its copies.
func put(p: Player, item_id: String, to: String) -> void:
	var health := p.hp
	var before := p.items.duplicate()
	p.items.clear()
	for id: String in before:
		p.items[to if id == item_id else id] = before[id]
	if p.raised.has(item_id):
		var own := StatLevels.carried(p.raised[item_id], Content.items[to])
		p.raised.erase(item_id)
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


# --- Client --------------------------------------------------------------------------

## The player gives this ability of his to the shard he holds. The cards are gone at once.
func give(item_id: String) -> void:
	if world.local_player:
		if not world.is_server:
			world.local_player.star_offer.clear()
		_c_change.rpc_id(1, item_id)


@rpc("authority", "reliable")
func _s_star(items: Array) -> void:
	var p := world.local_player
	if p == null:
		return
	p.star_offer.assign(items)
	# A bot has no use for a choice: it gives whatever comes.
	if not items.is_empty() and (world.is_bot or world.autoplay):
		get_tree().create_timer(BOT_THINKS).timeout.connect(func() -> void:
			if is_instance_valid(p) and not p.star_offer.is_empty():
				give(p.star_offer.pick_random()))
