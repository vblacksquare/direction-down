class_name RunFacts
extends RefCounted
## Server: the facts of a run that achievements count, per player, gathered from the game's hooks. They travel in the
## player's run record (RunStats.record_for) and are added up in its profile. A mod counts its own with ModApi.count.
## Facts whose content is not in the game are simply never counted.

## Before other handlers of the same hook: a handler may end the run.
const EARLY := -1000
## The most facts kept for one player: the record travels in one RPC.
const MAX_FACTS := 256

var world: World
## Name -> {fact: number}; by name, so that it survives a reconnect.
var _players: Dictionary = {}
## Name -> true: was hurt standing in the tide on this planet.
var _wet: Dictionary = {}


func _init(p_world: World) -> void:
	world = p_world
	Hooks.on("damage.after", _on_damage, EARLY)
	Hooks.on("enemy.killed", _on_kill, EARLY)
	Hooks.on("player.revived", _on_revived)
	Hooks.on("object.used", _on_object)
	Hooks.on("camp.cleared", _on_camp)
	Hooks.on("planet.cleared", _on_planet)
	Hooks.on("level.changed", _on_level)


func clear() -> void:
	_players.clear()
	_wet.clear()


## Everybody's counted facts, for a saved run.
func state() -> Dictionary:
	return _players.duplicate(true)


func restore(players: Dictionary) -> void:
	clear()
	_players = players.duplicate(true)


## Adds to a fact of the player of this peer.
func add(peer: int, fact: String, amount: int = 1) -> void:
	var p: Player = world.players.get(peer)
	if p == null:
		return
	fact = FormerIds.today(fact)
	var facts: Dictionary = _players.get_or_add(p.player_name, {})
	if facts.has(fact) or facts.size() < MAX_FACTS:
		facts[fact] = int(facts.get(fact, 0)) + amount


## Everybody playing, the fallen too.
func add_all(fact: String, amount: int = 1) -> void:
	for p: Player in world.players.values():
		if not p.waiting:
			add(p.peer_id, fact, amount)


## The facts of a player's record: the counted ones and what holds at this moment. `rec` is the player's
## record in RunStats.
func record(p: Player, rec: Dictionary, won: bool) -> Dictionary:
	var facts: Dictionary = _players.get(p.player_name, {}).duplicate()
	facts["stage"] = int(world.stages.info.stage) + 1
	facts["planets_run"] = world.journey.cleared
	var carried := 0
	for id: String in p.items:
		var def: ItemDef = Content.items.get(id)
		if def and not def.hidden and not def.innate:
			carried += int(p.items[id])
	facts["items_carried"] = carried
	if won:
		facts["win_modifiers"] = RunOptions.modifiers.size()
		if int(rec.get("deaths", 0)) == 0:
			facts["deathless_win"] = 1
		if world.players.values().filter(func(q: Player) -> bool: return not q.waiting).size() > 1:
			facts["team_win"] = 1
	return facts


func _on_damage(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.target.kind != "player" or float(ctx.amount) <= 0.0:
		return
	# The tide of a planet that has one (Level.tide).
	var tide: Variant = world.level.get("tide")
	var p: Player = world.players.get(ctx.target.id)
	if tide != null and p and float(tide.depth_at(p.position)) > 0.0:
		_wet[p.player_name] = true


func _on_kill(ctx: Dictionary) -> void:
	if ctx.world == world and ctx.attacker.kind == "player" and str(ctx.get("elite", "")) != "":
		add(ctx.attacker.id, "elites")


func _on_revived(ctx: Dictionary) -> void:
	if ctx.world == world and ctx.by.get("kind") == "player" and ctx.by.id != ctx.player.id:
		add(ctx.by.id, "revives")


func _on_object(ctx: Dictionary) -> void:
	if ctx.world != world or not ctx.get("won", false) or not ctx.has("player"):
		return
	var def: MapObjectDef = Content.map_objects.get(ctx.def_id)
	if def and def.group == "chest":
		add(ctx.player.id, "chests")
	elif str(ctx.def_id).begins_with("altar_"):
		add(ctx.player.id, "altars")


func _on_camp(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	add_all("camps")
	add_all("camp:%s" % ctx.camp)


func _on_planet(ctx: Dictionary) -> void:
	if ctx.world != world or world.level.get("tide") == null:
		return
	for p: Player in world.players.values():
		if not p.waiting and not _wet.has(p.player_name):
			add(p.peer_id, "dry_planets")


func _on_level(ctx: Dictionary) -> void:
	if ctx.get("world", world) == world:
		_wet.clear()
