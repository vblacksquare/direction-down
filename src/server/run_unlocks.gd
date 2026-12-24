class_name RunUnlocks
extends RefCounted
## Server: what the players of the match have open (their claims, Unlocks.clean_claim), and what follows from it:
## which locked cards chests may give, which locked modifiers the host may turn on, the starting kit and the skin of
## each player.

var world: World
## Peer id -> clean claim.
var _claims: Dictionary = {}
## A client's claims: one costs a look through the achievements and a message to everybody.
var _limit := RateLimit.new(8.0, 1.0)


func _init(p_world: World) -> void:
	world = p_world
	ModMessages.receive("server", Unlocks.MOD, "claim", _on_claim)
	Net.peer_left.connect(_on_left)


func _on_claim(ctx: Dictionary) -> void:
	if ctx.world == world and _limit.allow(ctx.player.id):
		set_claim(ctx.player.id, ctx.data)


## Takes a player's claim; also for tests and mods.
func set_claim(peer: int, raw: Variant) -> void:
	var claim := Unlocks.clean_claim(raw)
	if _claims.get(peer) == claim:
		return
	_claims[peer] = claim
	_send_team()
	# The lobby shows everybody in what they wear.
	if world.lobby and world.lobby.open:
		world.lobby.refresh()


func _on_left(peer: int, _player_name: String = "") -> void:
	_limit.forget(peer)
	if _claims.erase(peer):
		_send_team()


## Open for the match: not locked, or one player has it.
func allows(kind: String, id: String) -> bool:
	if not Unlocks.is_locked(kind, id):
		return true
	return _claims.values().any(func(c: Dictionary) -> bool: return c.open[kind].has(id))


func allows_item(id: String) -> bool:
	return allows("item", id)


## The ids of a kind that allows() says no to, {id: true}: for going through a whole list, a card at a time costs a
## look through every achievement each.
func shut(kind: String) -> Dictionary:
	var out := Unlocks.locked(kind)
	for claim: Dictionary in _claims.values():
		for id: Variant in claim.open[kind]:
			out.erase(id)
	return out


## The host's settings without the modifiers nobody has open; one already on stays.
func filter_settings(values: Dictionary, now: Array) -> Dictionary:
	if not values.get("modifiers") is Array:
		return values
	var out := values.duplicate()
	out.modifiers = (values.modifiers as Array).filter(func(id: Variant) -> bool:
		return id is String and (id in now or allows("modifier", id)))
	return out


## What `p` starts a run with as `def`: the kit it has chosen, or the character's own items.
func start_items(p: Player, def: CharacterDef) -> Dictionary:
	var kit := str(_loadout(p.peer_id, def.id).get("kit", ""))
	return (Content.kits[kit] as KitDef).items if Content.kits.has(kit) else def.items


func skin_of(p: Player) -> String:
	return skin_for(p.peer_id, p.character)


## What `peer` wears as `character`, "" for the usual colours.
func skin_for(peer: int, character: String) -> String:
	return str(_loadout(peer, character).get("skin", ""))


func _loadout(peer: int, character: String) -> Dictionary:
	return _claims.get(peer, {}).get("loadout", {}).get(character, {})


## Tells everybody who wears what; called when a player gets a character.
func send_skins() -> void:
	var table := {}
	for p: Player in world.players.values():
		var skin := skin_of(p)
		if skin != "":
			table[p.peer_id] = skin
	for peer: int in world.ready_peers:
		Net.send_to_mod(peer, Unlocks.MOD, "skins", table)


func _send_team() -> void:
	var ids := {}
	for claim: Dictionary in _claims.values():
		ids.merge(claim.open.modifier)
	for peer: int in Net.accepted_peers:
		Net.send_to_mod(peer, Unlocks.MOD, "team", ids.keys())
