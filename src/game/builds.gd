class_name Builds
extends Node
## What a player is made of in a run: its character and what mods change of it. A child of the World, at the same path
## on the server and on every client, so what only the server knows is sent with the RPCs here.

var world: World


func _init(p_world: World) -> void:
	world = p_world
	name = "Builds"


## Server: see World.set_character.
func set_character(p: Player, character_id: String, keep_items: bool) -> void:
	character_id = FormerIds.hero(character_id)
	var def := Content.character(character_id)
	if character_id != "" and not Content.characters.has(character_id):
		push_warning("[characters] no character '%s': %s gets the default one" % [character_id, p.player_name])
	var collected := _collected(p) if keep_items else {}
	var full := float(p.stats.get("max_health", 0.0))
	var share := p.hp / full if full > 0.0 else 1.0
	var before := p.items.duplicate()
	# The levels and variations of what the old character was born with wait for it; the new one's own come back.
	for item_id: String in collected.keys():
		if (Content.items[item_id] as ItemDef).levels if Content.items.has(item_id) else false:
			p.put_aside[item_id] = int(p.put_aside.get(item_id, 0)) + int(collected[item_id])
			collected.erase(item_id)
	p.character = def.id if def else ""
	if def and def.selectable:
		p.picked = def.id
	p.items.clear()
	p.items.merge(_starting(p, p.character))
	for item_id: String in collected:
		p.items[item_id] = int(p.items.get(item_id, 0)) + int(collected[item_id])
	if keep_items:
		_take_back(p)
	else:
		p.put_aside.clear()
		p.raised.clear()
	p.recompute_stats()
	# A form keeps the share of health, so changing back and forth neither heals nor hurts.
	if keep_items and p.alive:
		p.hp = clampf(share * float(p.stats["max_health"]), 1.0, p.stats["max_health"])
	world.unlocks.send_skins()
	for rp: int in world.ready_peers:
		_s_character.rpc_id(rp, p.peer_id, p.character, p.items, p.raised)
	changed(p, before)
	world.experience.renew(p)


## What was put aside of the inborn items this character has: their levels, and a variation in the place of the ability it
## is one of.
func _take_back(p: Player) -> void:
	for item_id: String in p.put_aside.keys():
		var root := Content.root_of(item_id)
		if not p.items.has(root):
			continue
		if root == item_id:
			p.items[root] = int(p.items[root]) + int(p.put_aside[item_id])
		else:
			var had := p.items.duplicate()
			p.items.clear()
			for id: String in had:
				p.items[item_id if id == root else id] = p.put_aside[item_id] if id == root else had[id]
		p.put_aside.erase(item_id)


## Server: the character of one who enters. A form (CharacterDef.selectable) cannot be picked; who left as one comes
## back as it.
func joining(picked: String, left: Dictionary) -> String:
	var was: CharacterDef = Content.characters.get(str(left.get("character", "")))
	if was and not was.selectable:
		return was.id
	var def: CharacterDef = Content.characters.get(picked)
	return picked if def == null or def.selectable else ""


## Server: whom a player starts the next run as: not as a form.
func next_run_character(p: Player) -> String:
	var def: CharacterDef = Content.characters.get(p.character)
	return p.picked if def and not def.selectable else p.character


## What a character has before anything is found: the game's innate items and its own starting ones.
func _starting(p: Player, character_id: String) -> Dictionary:
	var out := Content.innate_items(character_id)
	var def: CharacterDef = Content.characters.get(character_id)
	if def:
		var kit := world.unlocks.start_items(p, def)
		for item_id: String in kit:
			if Content.items.has(item_id):
				out[item_id] = int(out.get(item_id, 0)) + int(kit[item_id])
	return out


## Server: how many copies of an item a player may be given now, and why none ({"count": int, "why": translation key}):
## ItemDef.max_copies and characters, then the hook "item.before_take". reason: "give", "pickup", "pass", "level"
## (chosen for a level, Experience) or "check".
func terms(p: Player, item_id: String, count: int, reason: String) -> Dictionary:
	var def: ItemDef = Content.items.get(item_id)
	var have := int(p.items.get(item_id, 0))
	var room := def.room(p.character, have) if def else ItemDef.NO_LIMIT
	var n := mini(count, room)
	var why := "HUD_ITEM_MAX" if def == null or def.characters.is_empty() or p.character in def.characters \
		else "HUD_ITEM_CHARACTER"
	if n > 0 and Hooks.has_handlers("item.before_take"):
		var ctx := {"world": world, "player": {"kind": "player", "id": p.peer_id}, "item": item_id, "count": n,
			"reason": reason, "why": "HUD_ITEM_REFUSED", "cancel": false}
		Hooks.emit("item.before_take", ctx)
		n = 0 if ctx.cancel else mini(int(ctx.count), room)
		why = str(ctx.why)
	return {"count": maxi(n, 0), "why": why if n <= 0 else ""}


## Whether a level of an inborn item (ItemDef.levels) raises what this player has: he has it, may have more of it, it is of
## use to his character (CharacterDef.no_growth) and in this run (ModifierDef.no_growth), and some number of it has not reached its end.
func grows(p: Player, def: ItemDef) -> bool:
	var have := int(p.items.get(def.id, 0))
	if not def.levels or have < 1 or def.room(p.character, have) < 1:
		return false
	var hero: CharacterDef = Content.characters.get(p.character)
	if hero and def.id in hero.no_growth or RunOptions.stunts(Content.root_of(def.id)):
		return false
	if StatLevels.rated(def):
		return not StatLevels.rarities(def, have, p.raised.get(def.id, {}), def.room(p.character, have)).is_empty()
	if StatLevels.splits(def):
		return not StatLevels.open(def, have, p.raised.get(def.id, {})).is_empty()
	var ability: AbilityDef = Content.abilities.get(def.ability)
	return def.grows_at(have) or ability != null and ability.grows_at(p.level_of(ability.id))


## Server: a short line on the screen of the player: why it did not take something.
func tell(p: Player, key: String) -> void:
	if key != "":
		world.push_event(["msg", p.peer_id, key])


## Server: copies of an item become a player's, without asking `terms` again.
func add(p: Player, item_id: String, count: int) -> void:
	var before := p.items.duplicate()
	p.items[item_id] = int(p.items.get(item_id, 0)) + count
	p.recompute_stats()
	Hooks.emit("item.picked", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "item": item_id,
		"count": count})
	changed(p, before)
	world.pickups._send_items(p)
	world.push_event(["pickup", p.peer_id, item_id])


## Server: emits "items.changed" for every item whose count is not what it was in `before`.
func changed(p: Player, before: Dictionary) -> void:
	world.variations.refresh(p)
	if not Hooks.has_handlers("items.changed"):
		return
	var found: Array = []
	for id: String in before:
		if int(before[id]) != int(p.items.get(id, 0)):
			found.append([id, int(before[id]), int(p.items.get(id, 0))])
	for id: String in p.items:
		if not before.has(id):
			found.append([id, 0, int(p.items[id])])
	for f: Array in found:
		Hooks.emit("items.changed", {"world": world, "player": {"kind": "player", "id": p.peer_id}, "item": f[0],
			"before": f[1], "after": f[2]})


## How much of `amount` of health ("heal.before") or mana ("mana.before") a body is to get, after the mods. On the
## server, and for mana that comes back by itself on the owning client too.
func gain(event: String, target: Dictionary, source: Dictionary, reason: String, amount: float) -> float:
	var ctx := {"world": world, "target": target, "source": source if not source.is_empty() else {"kind": "none", "id": 0},
		"reason": reason, "amount": amount, "cancel": false}
	Hooks.emit(event, ctx)
	if ctx.cancel:
		return 0.0
	return maxf(float(ctx.amount), 0.0) if amount >= 0.0 else float(ctx.amount)


## Server: see World.set_modifier.
func set_modifier(ref: Dictionary, source: String, stats: Dictionary) -> bool:
	var known := {}
	for id: Variant in stats:
		if Content.stats.has(id) and typeof(stats[id]) in [TYPE_INT, TYPE_FLOAT]:
			known[str(id)] = float(stats[id])
		else:
			push_warning("[mods] set_modifier %s: no stat \"%s\" or not a number%s" % [source, id,
				ModCheck.hint(str(id), Content.stats.keys())])
	var p: Player = world.players.get(ref.id) if ref.get("kind") == "player" else null
	if p:
		if _put(p.modifiers, source, known):
			p.restat()
			_send_modifiers(p)
		return true
	if ref.get("kind") != "enemy" or not world.ref_alive(ref):
		return false
	var mine: Dictionary = world.enemies.modifiers.get(ref.id, {})
	if _put(mine, source, known):
		world.enemies.modifiers[ref.id] = mine
		world.enemies.restat(ref.id)
	return true


## Whether `sources` is different with `stats` as what `source` gives; empty takes the source away.
static func _put(sources: Dictionary, source: String, stats: Dictionary) -> bool:
	if stats.is_empty():
		return sources.erase(source)
	if sources.get(source) == stats:
		return false
	sources[source] = stats
	return true


## Server: a new run is about to begin, nothing a mod set stays.
func new_run() -> void:
	for p: Player in world.players.values():
		if not p.modifiers.is_empty():
			p.modifiers.clear()
			_send_modifiers(p)


## Server: `np` has entered, on `peer` and on everybody else's screen: what a spawn does not carry.
func entered(peer: int, np: Player) -> void:
	for p: Player in world.players.values():
		if p != np and not p.modifiers.is_empty():
			_s_modifiers.rpc_id(peer, p.peer_id, p.modifiers)
	if not np.modifiers.is_empty():
		_send_modifiers(np)


func _send_modifiers(p: Player) -> void:
	for rp: int in world.ready_peers:
		_s_modifiers.rpc_id(rp, p.peer_id, p.modifiers)


## The copies a player has beyond what its character came with.
func _collected(p: Player) -> Dictionary:
	var out := p.items.duplicate()
	var came_with := _starting(p, p.character)
	for item_id: String in came_with:
		if out.has(item_id):
			out[item_id] = int(out[item_id]) - int(came_with[item_id])
			if out[item_id] <= 0:
				out.erase(item_id)
	return out


# A player who joins later gets the character and the items with the spawn (World._s_spawn_player).
@rpc("authority", "reliable")
func _s_character(peer_id: int, character: String, items: Dictionary, raised: Dictionary) -> void:
	var p: Player = world.players.get(peer_id)
	if p == null:
		return
	p.items = items
	if p.character != character:
		p.change_character(character)
	else:
		p.recompute_stats()
	if p == world.local_player and world.hud:
		world.hud.refresh_items()


@rpc("authority", "reliable")
func _s_modifiers(peer_id: int, modifiers: Dictionary) -> void:
	var p: Player = world.players.get(peer_id)
	if p:
		p.modifiers = modifiers
		p.restat()
