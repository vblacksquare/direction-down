class_name RunJournal
extends RefCounted
## Server: tells each player what it has come across, for its journal. A "deed" is a short string: "planet:<id>"
## ("planet:first" the first one), "seen:<enemy>", "carried:<enemy>:<item>", "object:<map object>", "camp:<camp>",
## "boss:<boss>", "cleared:<how many in the run>", "died", "revived", "won"; won where the journey is over (PlanetDef
## journey_end), "chapter:<planet>", and "held:<planet>" or "left:<planet>" by whether somebody stayed to hold the boss
## point. A mod tells its own with add().
## The client keeps them in its profile (Profile.add_journal); nothing here changes play.

## The mod id the messages go under (ModMessages).
const MOD := "game:journal"
## An enemy this near to a player, and alive, has been seen by it.
const SEE_RANGE := 35.0
## Seconds between looks around.
const LOOK_EVERY := 1.0
const MAX_PENDING := 256

var world: World
## Peer id -> {deed: true}: said once a run, such as a creature seen.
var _said: Dictionary = {}
## Peer id -> [deeds] not yet sent.
var _pending: Dictionary = {}
var _wait := 0.0


func _init(p_world: World) -> void:
	world = p_world
	Hooks.on("enemy.killed", _on_kill)
	Hooks.on("object.used", _on_object)
	Hooks.on("camp.cleared", _on_camp)
	Hooks.on("boss.killed", _on_boss)
	Hooks.on("planet.cleared", _on_planet)
	Hooks.on("player.died", _on_died)
	Hooks.on("player.revived", _on_revived)
	Hooks.on("run.ended", _on_ended)


func clear() -> void:
	_said.clear()
	_pending.clear()


## A deed of the player of this peer, told every time.
func add(peer: int, deed: String) -> void:
	var list: Array = _pending.get_or_add(peer, [])
	if list.size() < MAX_PENDING and deed not in list:
		list.append(deed)


## A deed told once a run.
func once(p: Player, deed: String) -> void:
	var said: Dictionary = _said.get_or_add(p.peer_id, {})
	if not said.has(deed):
		said[deed] = true
		add(p.peer_id, deed)


func add_all(deed: String) -> void:
	for p: Player in world.players.values():
		if not p.waiting:
			add(p.peer_id, deed)


func tick(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		look()
	send()


## What is around the players now.
func look() -> void:
	var planet := str(world.stages.info.get("planet", ""))
	var here := "planet:" + (planet if planet != "" else "first")
	var enemies := world.enemies
	for p: Player in world.players.values():
		if p.waiting:
			continue
		once(p, here)
		for i in enemies.size:
			if enemies.alive[i] == 1 and enemies.pos[i].distance_squared_to(p.position) <= SEE_RANGE * SEE_RANGE:
				once(p, "seen:" + enemies.defs[enemies.etype[i]].id)


## A peer still loading the level keeps its deeds until it is ready.
func send() -> void:
	for peer: int in _pending.keys():
		if world.ready_peers.has(peer):
			Net.send_to_mod(peer, MOD, "deeds", _pending[peer])
			_pending.erase(peer)
		elif not world.players.has(peer):
			_pending.erase(peer)


func _on_kill(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.attacker.kind != "player":
		return
	var carried: PackedStringArray = []
	for id: String in Content.visible_items(world.enemies.items[ctx.enemy]):
		carried.append("carried:%s:%s" % [ctx.def_id, id])
	for p: Player in world.players.values():
		if not p.waiting and p.position.distance_squared_to(ctx.position) <= SEE_RANGE * SEE_RANGE:
			once(p, "seen:" + str(ctx.def_id))
			for deed in carried:
				once(p, deed)


func _on_object(ctx: Dictionary) -> void:
	if ctx.world == world:
		add_all("object:%s" % ctx.def_id)


func _on_camp(ctx: Dictionary) -> void:
	if ctx.world == world:
		add_all("camp:%s" % ctx.camp)


func _on_boss(ctx: Dictionary) -> void:
	if ctx.world == world:
		add_all("boss:%s" % ctx.def_id)


func _on_planet(ctx: Dictionary) -> void:
	if ctx.world == world:
		add_all("cleared:%d" % world.journey.cleared)


func _on_died(ctx: Dictionary) -> void:
	if ctx.world == world:
		add(ctx.player.id, "died")


func _on_revived(ctx: Dictionary) -> void:
	if ctx.world == world and ctx.by.get("kind") == "player":
		add(ctx.player.id, "revived")


func _on_ended(ctx: Dictionary) -> void:
	if ctx.world == world and ctx.won:
		add_all("won")
		# Where the journey is over: the chapter, and whether somebody stayed there or everybody left.
		if Journey.over_at(world.stages.info):
			var planet := str(world.stages.info.planet)
			add_all("chapter:%s" % planet)
			add_all(("held:%s" if not world.evacuation.holding.is_empty() else "left:%s") % planet)
		send()
