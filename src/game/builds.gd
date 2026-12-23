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
