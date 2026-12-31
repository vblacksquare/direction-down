class_name RunStats
extends RefCounted
## Server: what each player did in the run, gathered from the game's hooks and turned into the summary
## the end screen shows. Kept by player name, so it survives a reconnect; clear() starts a new run.
##
## Damage is attributed to an item through the "source" tag of Combat.deal (an item id, or the id of the
## ability an item grants). Damage over time carries the item that applied its effect (Effects.apply).

## The summary travels in one reliable RPC: every list in it is bounded. It holds as many players as a host
## may let in, those in the run before those who left it.
const MAX_PLAYERS := MatchSettings.MAX_PLAYERS
const MAX_ITEMS := 24
## A run of so few players is told in full (RunSummaryScreen): every kind of item held, and what did the damage.
const FEW_PLAYERS := 2
const MAX_ITEMS_FEW := 96
const MAX_SOURCES := 6
const MAX_KILLER_ITEMS := 8
const MAX_PLAYER_LINES := 4
const MAX_TEAM_LINES := 6
const MAX_LINE_LENGTH := 120
const MAX_LINE_ARGS := 4
## Before other handlers of the same hook: a handler may end the run (a boss dying), and the last kill
## has to be counted by then.
const EARLY := -1000
## After other handlers: a cancelled effect.apply never reaches it.
const LATE := 1000
## Lists of a player's own record (record_for) are bounded too: it travels in one reliable RPC.
const MAX_RECORD_IDS := 256

var world: World
## name -> record, see _record().
var _players: Dictionary = {}
## Peer id -> name: damage over time goes on after its caster has left.
var _names: Dictionary = {}
## Who died last: over them the camera of a lost run rises (EndingWorld).
var _last_fallen := ""
## Tells one run from another in the players' profiles.
var run_id := ""
## What achievements count beyond the numbers here.
var facts: RunFacts
## What the players come across, for their journals.
var journal: RunJournal


func _init(p_world: World) -> void:
	world = p_world
	Hooks.on("damage.after", _on_damage, EARLY)
	Hooks.on("enemy.killed", _on_kill, EARLY)
	Hooks.on("player.died", _on_died, EARLY)
	Hooks.on("item.picked", _on_item, EARLY)
	Hooks.on("item.taken", _on_item_taken, EARLY)
	Hooks.on("boss.killed", _on_boss_killed, EARLY)
	Hooks.on("effect.apply", _on_effect, LATE)
	facts = RunFacts.new(world)
	journal = RunJournal.new(world)
	_new_id()


func clear() -> void:
	_players.clear()
	_names.clear()
	_last_fallen = ""
	facts.clear()
	journal.clear()
	_new_id()


## Everybody's records, for a saved run.
func state() -> Dictionary:
	return _players.duplicate(true)


## The records of a saved run, under its id: a profile credits a run once however often it is gone on with.
func restore(id: String, players: Dictionary) -> void:
	run_id = id
	_players = players.duplicate(true)
	_names.clear()


func _new_id() -> void:
	run_id = Crypto.new().generate_random_bytes(8).hex_encode()


## Time in the run, for everybody who has been more than a late joiner watching.
func tick(delta: float) -> void:
	journal.tick(delta)
	for p: Player in world.players.values():
		if p.waiting:
			continue
		var rec := _record(p.peer_id)
		if not rec.is_empty():
			rec.played = true
			rec.play_time += delta


## What the player of this peer adds to its profile (Profile.record_run), as the run stands. Empty if it
## has not played: it only watched, or did nothing yet.
func record_for(peer: int, over: bool, won: bool) -> Dictionary:
	var p: Player = world.players.get(peer)
	var rec: Dictionary = _players.get(p.player_name, {}) if p else {}
	if not rec.get("played", false):
		return {}
	# What it holds counts as found too: a starting weapon is never picked up.
	var found: Dictionary = rec.found.duplicate()
	found.merge(Content.visible_items(p.items))
	var record := {"run_id": run_id, "over": over, "won": won, "played": true, "time": world.run_time,
		"mode": GameModeDef.now().id, "mods": {},
		"difficulty": world.difficulty, "character": p.character, "play_time": rec.play_time,
		"planets": world.journey.cleared,
		"kills": rec.kills, "damage": roundi(rec.damage), "deaths": rec.deaths,
		"items_found": found.keys().slice(0, MAX_RECORD_IDS),
		"enemies_killed": _bounded(rec.enemies_killed), "bosses_beaten": _bounded(rec.bosses_beaten),
		# Counted by the profile like the two above: this run, and its win, by difficulty and by modifier.
		"difficulty_runs": {RunOptions.difficulty: 1}, "difficulty_wins": {RunOptions.difficulty: 1} if won else {},
		"modifier_runs": _once(RunOptions.modifiers), "modifier_wins": _once(RunOptions.modifiers) if won else {},
		"facts": facts.record(p, rec, won)}
	# A mode that does not count (GameModeDef.records) leaves the player's totals alone.
	if not GameModeDef.now().records:
		return {}
	# Mods add what they keep between runs under record.mods[their id]; it reaches "profile.recorded" on the client.
	Hooks.emit("run.record", {"world": world, "player": {"kind": "player", "id": peer}, "record": record, "over": over})
	return record


func _once(ids: Array) -> Dictionary:
	var out := {}
	for id: String in ids.slice(0, MAX_RECORD_IDS):
		out[id] = 1
	return out


func _bounded(counts: Dictionary) -> Dictionary:
	var out := {}
	for id: String in counts:
		if out.size() >= MAX_RECORD_IDS:
			break
		out[id] = counts[id]
	return out


## The record of a player in the run, for tests and mods: empty if there is none.
func record_of(player_name: String) -> Dictionary:
	return _players.get(player_name, {})


func _record(peer: int) -> Dictionary:
	var p: Player = world.players.get(peer)
	if p:
		_names[peer] = p.player_name
	var pname: String = _names.get(peer, "")
	if pname == "":
		return {}
	if not _players.has(pname):
		_players[pname] = {"kills": 0, "damage": 0.0, "taken": 0.0, "deaths": 0, "picked": 0,
			"sources": {}, "dot_items": {}, "last_hit": {}, "killer": {},
			"played": false, "play_time": 0.0, "found": {}, "enemies_killed": {}, "bosses_beaten": {}}
	return _players[pname]


func _enemy_info(slot: int) -> Dictionary:
	if slot < 0 or slot >= world.enemies.size:
		return {}
	var info := {"enemy": world.enemies.defs[world.enemies.etype[slot]].id, "items": world.enemies.items[slot].duplicate()}
	var elite := world.enemies.elite_of(slot)
	if elite:
		info["elite"] = elite.id
	return info


func _on_damage(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var attacker: Dictionary = ctx.attacker
	var target: Dictionary = ctx.target
	# An entity is neither a kill nor a wound of anybody.
	if target.kind == "entity":
		return
	if target.kind == "enemy":
		if attacker.kind != "player":
			return
		var rec := _record(attacker.id)
		if rec.is_empty():
			return
		# What went past zero health hurt nobody.
		var dealt := float(ctx.amount) - maxf(-world.enemies.hp[target.id], 0.0)
		if dealt <= 0.0:
			return
		rec.damage += dealt
		var source := ""
		if ctx.tags.get("dot", false):
			source = rec.dot_items.get(ctx.tags.get("effect", ""), "")
		else:
			source = str(ctx.tags.get("source", ""))
		source = _source_item(source)
		if source != "":
			rec.sources[source] = float(rec.sources.get(source, 0.0)) + dealt
		# Items that made the hit stronger ("damage_bonus") get their share of it.
		var credit: Dictionary = ctx.get("credit", {})
		for item_id: String in credit:
			rec.sources[item_id] = float(rec.sources.get(item_id, 0.0)) + dealt * float(credit[item_id])
	else:
		var p: Player = world.players.get(target.id)
		var rec := _record(target.id)
		if p == null or rec.is_empty():
			return
		rec.taken += maxf(float(ctx.amount) - float(ctx.absorbed) - maxf(-p.hp, 0.0), 0.0)
		if attacker.kind == "enemy":
			rec.last_hit = _enemy_info(attacker.id)


## An item id for a damage source: the id itself, or the item that grants the ability of that id.
func _source_item(source: String) -> String:
	if source == "" or Content.items.has(source):
		return source
	for def: ItemDef in Content.items.values():
		if def.ability == source:
			return def.id
	return ""


func _on_kill(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.attacker.kind != "player":
		return
	var rec := _record(ctx.attacker.id)
	if not rec.is_empty():
		rec.kills += 1
		rec.enemies_killed[ctx.def_id] = int(rec.enemies_killed.get(ctx.def_id, 0)) + 1


func _on_died(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var rec := _record(ctx.player.id)
	if rec.is_empty():
		return
	rec.deaths += 1
	_last_fallen = str(world.players[ctx.player.id].player_name)
	var attacker: Dictionary = ctx.attacker
	# An enemy that is gone by now (its fire still burning): whoever hit last.
	rec.killer = _enemy_info(attacker.id) if attacker.kind == "enemy" else rec.last_hit
	if attacker.kind == "player" and attacker.id != ctx.player.id:
		rec.killer = {}  # friendly fire: no enemy to blame


func _on_item(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var rec := _record(ctx.player.id)
	var def: ItemDef = Content.items.get(ctx.item)
	if not rec.is_empty() and def and not def.hidden:
		rec.picked += int(ctx.count)
		rec.found[ctx.item] = true


## An item somebody dropped: not a new one for the run, but found by this player.
func _on_item_taken(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	var rec := _record(ctx.player.id)
	var def: ItemDef = Content.items.get(ctx.item)
	if not rec.is_empty() and def and not def.hidden:
		rec.found[ctx.item] = true


## A boss is the team's: everybody playing has beaten it, the fallen too.
func _on_boss_killed(ctx: Dictionary) -> void:
	if ctx.world != world:
		return
	for p: Player in world.players.values():
		if p.waiting:
			continue
		var rec := _record(p.peer_id)
		if not rec.is_empty():
			rec.bosses_beaten[ctx.def_id] = int(rec.bosses_beaten.get(ctx.def_id, 0)) + 1


func _on_effect(ctx: Dictionary) -> void:
	if ctx.world != world or ctx.source.get("kind") != "player":
		return
	var rec := _record(ctx.source.id)
	if not rec.is_empty():
		rec.dot_items[ctx.effect] = str(ctx.get("item", ""))


## The summary of the run as it stands, ready to send:
## {won, time, difficulty, lines, players: [{name, kills, damage, taken, deaths, picked, items: [[id, n]],
##  more_items, best: [item id, damage] or [], killer: [enemy id, [[item id, n]], (elite id)] or [], lines}]}.
## With FEW_PLAYERS or fewer each also has character (CharacterDef id) and sources: [[item id, damage]], the most first.
## Mods add lines through "run.summary".
func summary(won: bool) -> Dictionary:
	# name -> items, players in the run first, then those who left it.
	var bodies: Dictionary = {}
	var peers: Dictionary = {}
	for p: Player in world.players.values():
		_record(p.peer_id)
		bodies[p.player_name] = p.items
		peers[p.player_name] = p.peer_id
	for pname: String in world.saved_players:
		if not bodies.has(pname):
			bodies[pname] = world.saved_players[pname].items
	var names: Array = bodies.keys().slice(0, MAX_PLAYERS)

	var ctx := {"world": world, "won": won, "title": "", "facts": [], "lines": [], "players": []}
	for pname: String in names:
		ctx.players.append({"name": pname, "peer_id": int(peers.get(pname, 0)), "lines": []})
	Hooks.emit("run.summary", ctx)

	var few := names.size() <= FEW_PLAYERS
	var out: Array = []
	for pname: String in names:
		var entry := _entry(pname, bodies[pname], _lines_of(ctx.players, pname), MAX_ITEMS_FEW if few else MAX_ITEMS)
		if few:
			entry.merge({"sources": _sources_of(pname), "character": _character_of(pname)})
		out.append(entry)
	return {"won": won, "time": world.run_time, "difficulty": world.difficulty, "players": out,
		"stage": int(world.stages.info.stage), "planets": world.journey.cleared, "options": RunOptions.state(),
		"mode": GameModeDef.now().id, "title": str(ctx.title), "facts": _clean_lines(ctx.facts, MAX_TEAM_LINES),
		"lines": _clean_lines(ctx.lines, MAX_TEAM_LINES), "ending": _ending_facts()}


## What the end of the run is told by (EndingDef's facts, beside what the summary already says): the planet it ended
## on, those burned, who did not come back and how many set out.
func _ending_facts() -> Dictionary:
	var lost: Array = []
	var party := 0
	var away: Array = world.evacuation.saved if world.evacuation.stage == "over" else []
	# Whoever holds the boss point as the ship leaves, connected or not: neither aboard nor lost.
	var holding: Dictionary = world.evacuation.holding if world.evacuation.stage == "over" else {}
	var held: Array = []
	for p: Player in world.players.values():
		if p.waiting:
			continue
		party += 1
		if holding.has(p.peer_id):
			held.append(p.player_name)
		elif not p.alive or (not away.is_empty() and p.peer_id not in away):
			lost.append(p.player_name)
	for pname: String in world.saved_players:
		var state: Dictionary = world.saved_players[pname]
		if pname in holding.values():
			party += 1
			held.append(pname)
		elif not state.waiting and not state.alive and _players.get(pname, {}).get("played", false):
			party += 1
			lost.append(pname)
	return {"planet": str(world.stages.info.get("planet", "")), "burned": world.journey.all_burned(),
		"lost": lost.slice(0, MAX_PLAYERS), "held": held.slice(0, MAX_PLAYERS), "players": party, "last": _last_fallen}


## What the walls of the ship show of those in the match (ShipFlight): the entries of a summary's "players", the one with
## the most damage first, with "peer_id", "character" (CharacterDef id) and "share" (of all the damage dealt, 0 to 1).
## Mods add lines through "flight.boards".
func boards() -> Array:
	var ctx := {"world": world, "players": []}
	for p: Player in world.players.values().slice(0, MAX_PLAYERS):
		_record(p.peer_id)
		ctx.players.append({"name": p.player_name, "peer_id": p.peer_id, "lines": []})
	var about: Array = ctx.players.duplicate()
	Hooks.emit("flight.boards", ctx)
	var out: Array = []
	var total := 0.0
	for who: Dictionary in about:
		var p: Player = world.players[who.peer_id]
		var entry := _entry(p.player_name, p.items, _lines_of(ctx.players, p.player_name))
		entry.merge({"peer_id": p.peer_id, "character": p.character})
		total += float(entry.damage)
		out.append(entry)
	for entry: Dictionary in out:
		entry.share = float(entry.damage) / maxf(total, 1.0)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.damage > b.damage or (a.damage == b.damage and a.peer_id < b.peer_id))
	return out


## What did a player's damage: the items and abilities that did the most, each with how much.
func _sources_of(pname: String) -> Array:
	var sources: Dictionary = _players.get(pname, {}).get("sources", {})
	var out: Array = []
	for id: String in sources:
		if Content.items.has(id) and roundi(sources[id]) > 0:
			out.append([id, roundi(sources[id])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and a[0] < b[0]))
	return out.slice(0, MAX_SOURCES)


func _character_of(pname: String) -> String:
	for p: Player in world.players.values():
		if p.player_name == pname:
			return p.character
	return str(world.saved_players.get(pname, {}).get("character", ""))


func _entry(pname: String, held: Dictionary, lines: Array, most_items: int = MAX_ITEMS) -> Dictionary:
	var rec: Dictionary = _players.get(pname, {})
	var items := _item_list(held, most_items)
	var best: Array = []
	var sources: Dictionary = rec.get("sources", {})
	for id: String in sources:
		var def: ItemDef = Content.items.get(id)
		if (def == null or not def.hidden) and (best.is_empty() or sources[id] > best[1]):
			best = [id, sources[id]]
	if not best.is_empty():
		best[1] = roundi(best[1])
	var killer: Array = []
	var by: Dictionary = rec.get("killer", {})
	if not by.is_empty():
		killer = [by.enemy, _item_list(by["items"], MAX_KILLER_ITEMS)[0]]
		if by.has("elite"):
			killer.append(by.elite)
	return {"name": pname, "kills": int(rec.get("kills", 0)), "damage": roundi(rec.get("damage", 0.0)),
		"taken": roundi(rec.get("taken", 0.0)), "deaths": int(rec.get("deaths", 0)),
		"picked": int(rec.get("picked", 0)), "items": items[0], "more_items": items[1], "best": best,
		"killer": killer, "lines": _clean_lines(lines, MAX_PLAYER_LINES),
		"currencies": _currencies_of(pname)}


func _currencies_of(pname: String) -> Dictionary:
	for p: Player in world.players.values():
		if p.player_name == pname:
			return world.currencies.all_of(p)
	return {}


## [[[id, count]] without hidden items, how many kinds did not fit].
func _item_list(items: Dictionary, limit: int) -> Array:
	var shown := Content.visible_items(items)
	var out: Array = []
	for id: String in shown:
		if out.size() >= limit:
			break
		out.append([id, int(shown[id])])
	return [out, shown.size() - out.size()]


func _lines_of(players: Array, pname: String) -> Array:
	for entry: Dictionary in players:
		if entry.name == pname:
			return entry.lines
	return []


## A mod's line is a text or a translation key, or [key, value, ...] for a text with {0}, {1}...
## Anything else is dropped, and everything is cut to size.
func _clean_lines(lines: Array, limit: int) -> Array:
	var out: Array = []
	for line: Variant in lines:
		if out.size() >= limit:
			break
		if line is String:
			out.append((line as String).left(MAX_LINE_LENGTH))
		elif line is Array and not line.is_empty() and line[0] is String:
			var clean: Array = [(line[0] as String).left(MAX_LINE_LENGTH)]
			for value: Variant in line.slice(1, MAX_LINE_ARGS + 1):
				if value is String:
					clean.append((value as String).left(MAX_LINE_LENGTH))
				elif value is int or value is float:
					clean.append(value)
			out.append(clean)
	return out
