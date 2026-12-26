class_name Variations
extends Node
## What a shard of a dead star does. Whoever holds one (ItemDef.reforges) may give it an inborn ability of his, passive or
## ultimate alike: the ability keeps its level and its key and from then on is another of its variations
## (ItemDef.variant_of), which one nobody knows before. A second shard makes yet another of it, never the one it was.
## For the run: the next one begins with the abilities as they are. A child of the World at the same path on both sides.
##
## Hook: "ability.vary".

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

## A player gives a shard and `item_id` for one of its variations. Returns the id of what he has now, "" if nothing came
## of it: no shard, no such ability, or a mod held it back.
func change(p: Player, item_id: String) -> String:
	var shard := shard_of(p) if p else ""
	if shard == "" or not p.alive or world.run_over or item_id not in open_to(p):
		return ""
	var became := vary(p, item_id)
	if became == "":
		return ""
	world.take_item(p, shard)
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
	if _limit.allow(peer):
		change(world.players.get(peer), item_id)


# --- Client --------------------------------------------------------------------------

## The player gives this ability of his to the shard he holds.
func give(item_id: String) -> void:
	_c_change.rpc_id(1, item_id)


## A bot has no use for a choice: it gives whatever comes.
func bot_got(p: Player) -> void:
	if not (world.is_bot or world.autoplay) or shard_of(p) == "":
		return
	get_tree().create_timer(BOT_THINKS).timeout.connect(func() -> void:
		if is_instance_valid(p) and shard_of(p) != "":
			var open := open_to(p)
			if not open.is_empty():
				give(open.pick_random()))
