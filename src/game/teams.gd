class_name Teams
extends Node
## Teams of players (TeamDef) and the one answer to who is hostile to whom (World.hostile). It sits at
## /root/Main/World/Teams on the server and on clients and carries their RPC.
##
## The server deals: a mode with teams gives everybody one as they enter (the lobby's choice, or the smallest team),
## World.set_team moves anybody at any time. A team stays with a player who reconnects and is dealt anew with the next
## run, unless the mode keeps them (GameModeDef.keep_teams). Clients are told every change, late joiners all of it.
## Without a team in play everything here rests and the game is as ever.

## Somebody's team has changed, on either side.
signal changed

var world: World
## Peer id -> team id. Those who left stay: what they left behind is still theirs.
var of: Dictionary = {}
## Whether anybody is in a team.
var active := false
## Server: player name -> team id, for one who comes back.
var _by_name: Dictionary = {}
var _look_wait := 0.0


func _init() -> void:
	name = "Teams"


## Whether two teams fight: both are teams, and not the same one.
static func apart(a: String, b: String) -> bool:
	return a != "" and b != "" and a != b


## The team ids of the mode being played.
static func of_mode() -> Array:
	return GameModeDef.now().teams.filter(func(id: Variant) -> bool: return Content.teams.has(id))


func team_of(peer: int) -> String:
	return of.get(peer, "")


## The team of a body: a player's own, that of the owner of an ally or an entity, "" for everything else.
func of_body(r: Dictionary) -> String:
	if not active:
		return ""
	if r.get("kind") == "player":
		return of.get(r.id, "")
	if r.get("kind") == "enemy" and world.enemies:
		return world.enemies.sides.team_id(r.id)
	if r.get("kind") == "entity":
		return world.entities.team_id(r.id)
	return ""


## The peers of a team who are in the match, lowest first.
func members(id: String) -> Array[int]:
	var out: Array[int] = []
	for peer: int in world.players:
		if id != "" and of.get(peer, "") == id:
			out.append(peer)
	out.sort()
	return out


## Whether the attacks of `a` go for `b` and reach it (World.hostile).
func hostile(a: Dictionary, b: Dictionary) -> bool:
	var from: String = a.get("kind", "none")
	var to: String = b.get("kind", "none")
	if to == "none" or a == b:
		return false
	# What is left behind by a body that is gone hurts whoever it meets.
	if from == "none":
		return true
	if active:
		var mine := of_body(a)
		var theirs := of_body(b)
		if mine != "" and theirs != "":
			return mine != theirs
	if from == "entity" or to == "entity":
		return _side_of(a) != _side_of(b) or (from == "player" and world.friendly_fire)
	var sides := world.enemies.sides if world.enemies else null
	if from == "player":
		if to == "player":
			return world.friendly_fire
		if sides:
			return world.friendly_fire or not sides.is_ally(b.id)
		return world.enemy_view == null or not world.enemy_view.spared(b.id)
	if to == "player":
		return sides == null or not sides.fights_for_players(a)
	return sides == null or sides.opposed(a.id, b.id)  # gdlint: ignore=max-returns


## The side (EnemySides) of a body, on a client as far as it knows.
func _side_of(r: Dictionary) -> int:
	if world.enemies:
		return world.enemies.sides.team_of(r)
	if r.kind == "enemy":
		return world.enemy_view.side_of(r.id) if world.enemy_view else EnemySides.HOSTILE
	return EnemySides.PLAYERS if r.kind == "player" else int(world.entities.info(r.id).get("team", EnemySides.HOSTILE))


## Server: whether damage, or a harmful effect, of `attacker` does not reach `target`: teammates and their minions
## never hurt each other, members of different teams always do; otherwise as EnemySides.blocks. A body always reaches
## itself.
func spares(attacker: Dictionary, target: Dictionary) -> bool:
	if attacker == target:
		return false
	if active:
		var mine := of_body(attacker)
		var theirs := of_body(target)
		if mine != "" and theirs != "":
			return mine == theirs
	var sides := world.enemies.sides
	var entity: bool = attacker.get("kind") == "entity" or target.kind == "entity"
	return (sides.allies > 0 or entity) and sides.blocks(attacker, target)


## Whether what `source` gives (health, a buff) does not reach `target`, of another team.
func withholds(source: Dictionary, target: Dictionary) -> bool:
	return active and not source.is_empty() and source.kind != "none" and apart(of_body(source), of_body(target))


## Whether the player `to` is let see or hear what `from` shows its own (pings, the team channel).
func sees(from: int, to: int) -> bool:
	var mine := team_of(from)
	return mine == "" or mine == team_of(to)


# === Server: dealing =========================================================

## World.set_team.
func set_team(peer: int, id: String) -> bool:
	var p: Player = world.players.get(peer)
	if not world.is_server or p == null or (id != "" and not Content.teams.has(id)):
		return false
	if team_of(peer) == id:
		return true
	_put(peer, id)
	_by_name[p.player_name] = id
	_told()
	return true


## The team of `ids` with the fewest in `counts`, the first of them on a tie; "" without any.
static func smallest(ids: Array, counts: Dictionary) -> String:
	var best := ""
	for id: String in ids:
		if best == "" or int(counts.get(id, 0)) < int(counts.get(best, 0)):
			best = id
	return best


## Deals the lobby's members (peer -> {"team", "picked", ...}) into the teams `ids`. Those without a team join the
## smallest; where the server balances (`auto`), and among those who did not pick, the latest move to even them out.
static func deal(ids: Array, rows: Dictionary, auto: bool) -> void:
	var counts := {}
	for row: Dictionary in rows.values():
		if row.get("team", "") not in ids:
			row["team"] = ""
			row["picked"] = false
		elif row.team != "":
			counts[row.team] = int(counts.get(row.team, 0)) + 1
	if ids.is_empty():
		return
	for row: Dictionary in rows.values():
		if row.team == "":
			row.team = smallest(ids, counts)
			counts[row.team] = int(counts.get(row.team, 0)) + 1
	var order := rows.values()
	order.reverse()
	for n in rows.size():
		var least := smallest(ids, counts)
		var moved := false
		for row: Dictionary in order:
			if (auto or not row.get("picked", false)) and int(counts.get(row.team, 0)) - int(counts.get(least, 0)) > 1:
				counts[row.team] = int(counts.get(row.team, 0)) - 1
				counts[least] = int(counts.get(least, 0)) + 1
				row.team = least
				moved = true
				break
		if not moved:
			return


## A player enters the world: one who comes back gets their team, then the lobby's choice counts, then the smallest.
func entered(peer: int, player_name: String) -> void:
	var id: String = _by_name.get(player_name, "")
	if id == "" or not Content.teams.has(id):
		id = _dealt(peer)
	if id != "":
		_put(peer, id)
		_by_name[player_name] = id
		_told()
	elif active:
		send_to(peer)


## A new run: every team is dealt anew, unless the mode keeps them.
func new_run() -> void:
	if GameModeDef.now().keep_teams:
		return
	var had := active
	of.clear()
	_by_name.clear()
	active = false
	for p: Player in world.players.values():
		var id := _dealt(p.peer_id)
		if id != "":
			_put(p.peer_id, id)
			_by_name[p.player_name] = id
	if had or active:
		_told()


func _dealt(peer: int) -> String:
	var ids := of_mode()
	if ids.is_empty():
		return ""
	if world.lobby and world.lobby.members.get(peer, {}).get("team", "") in ids:
		return world.lobby.members[peer].team
	var counts := {}
	for other: int in world.players:
		if other != peer:
			counts[team_of(other)] = int(counts.get(team_of(other), 0)) + 1
	return smallest(ids, counts)


func _put(peer: int, id: String) -> void:
	if id == "":
		of.erase(peer)
	else:
		of[peer] = id
	active = not of.is_empty()


func _told() -> void:
	if world.enemies:
		# Everybody looks for whom to go for again.
		world.enemies.sides.pick_at.fill(0)
	for rp: int in world.ready_peers:
		send_to(rp)
	changed.emit()


func send_to(peer: int) -> void:
	if world._reachable(peer):
		_s_teams.rpc_id(peer, of)


# === The end of a run ========================================================

## World.finish_run's `winners` (a team id, or peer ids) as {"team", "peers"}; {} for none given.
func winners(given: Variant) -> Dictionary:
	if given is String:
		return {} if given == "" else {"team": given, "peers": Array(members(given))}
	if not given is Array or given.is_empty():
		return {}
	var peers: Array = given.duplicate()
	var shared := team_of(int(peers[0]))
	for peer: Variant in peers:
		if team_of(int(peer)) != shared:
			shared = ""
	return {"team": shared, "peers": peers}


## Adds to the summary of a run (RunStats.summary) who won and each player's team, the winners first and then team by
## team, so that the end screen shows them so.
func sum_up(summary: Dictionary, won_by: Dictionary) -> Dictionary:
	if not won_by.is_empty():
		summary["winner_team"] = won_by.team
		summary["winners"] = won_by.peers
	if not active:
		return summary
	var order: Array = [won_by.get("team", "")]
	order.append_array(Content.teams.keys())
	var rows: Array = summary.players
	for row: Dictionary in rows:
		row["team"] = _by_name.get(row.name, "")
	var sorted: Array = []
	for id: String in order:
		for row: Dictionary in rows:
			if row.team == id and id != "" and row not in sorted:
				sorted.append(row)
	for row: Dictionary in rows:
		if row not in sorted:
			sorted.append(row)
	summary.players = sorted
	return summary


# === Client ==================================================================

func _process(delta: float) -> void:
	if world == null or world.is_server or world.is_bot:
		return
	# A hero's model is made anew now and then: a few looks a second keep the outline on it.
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.25
		TeamLook.dress(world)


@rpc("authority", "reliable")
func _s_teams(map: Dictionary) -> void:
	of = map
	active = not of.is_empty()
	_look_wait = 0.0
	changed.emit()
