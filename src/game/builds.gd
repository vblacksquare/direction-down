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
	var def := Content.character(character_id)
	var collected := _collected(p) if keep_items else {}
	var full := float(p.stats.get("max_health", 0.0))
	var share := p.hp / full if full > 0.0 else 1.0
	p.character = def.id if def else ""
	p.items.clear()
	p.items.merge(_starting(p, p.character))
	for item_id: String in collected:
		p.items[item_id] = int(p.items.get(item_id, 0)) + int(collected[item_id])
	p.recompute_stats()
	# A form keeps the share of health, so changing back and forth neither heals nor hurts.
	if keep_items and p.alive:
		p.hp = clampf(share * float(p.stats["max_health"]), 1.0, p.stats["max_health"])
	world.unlocks.send_skins()
	for rp: int in world.ready_peers:
		_s_character.rpc_id(rp, p.peer_id, p.character, p.items)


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
func _s_character(peer_id: int, character: String, items: Dictionary) -> void:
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
