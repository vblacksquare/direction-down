class_name Lobby
extends Node
## Where players wait before a run: who is connected, their characters, who is ready, and the server's
## settings. It sits at /root/Main/Lobby on the server and on clients, so it carries the lobby's RPCs.
##
## While `open`, the server's World stands still. Once everybody is ready a short countdown runs, which a
## player cancels by taking the ready back (or by joining); then the clients are told to enter the World.
## Only the host may change the settings: the player whose game started this server, who proves it with a
## secret the game handed to its own server process. A dedicated server has no host.
##
## The packs of cards are not among them: every player, the host or not, leaves some out for themself (set_packs).
##
## A server without a lobby (--no-lobby), or one where a run is under way, sends a joining player straight
## into the World.

## Seconds between everybody being ready and the run (--lobby-countdown=SEC).
const COUNTDOWN := 3.0

## Client: the state below changed. See `state`.
signal state_changed(state: Dictionary)
## Client: enter the World.
signal start_requested

# --- Server ------------------------------------------------------------------

var world: World
var settings: MatchSettings
## False: no lobby at all (--no-lobby).
var enabled := true
var open := false
var host_secret := ""
var countdown := 0.0
var countdown_length := COUNTDOWN
## What the server itself leaves out for everybody. A saved run brings a list of its own, which ends with it (reopen).
var server_packs_off: Array[String] = []
## Peer id -> {"character": String, "ready": bool, "host": bool, "team": String, "picked": bool, "packs_off": Array}.
## Everybody who joined, lobby open or not. The team is that of a mode with teams (Teams), "" otherwise; "picked": the
## team was chosen by the player; "packs_off": the packs of cards the player leaves out (see packs_of).
var members: Dictionary = {}

# --- Client ------------------------------------------------------------------

## The server's last word: {"open", "countdown", "settings", "host_known",
## "members": [[peer, name, character, ready, host, team (only with one)]]}.
var state: Dictionary = {}
## The level to build on entering the World (Stages.info).
var level_info: Dictionary = {}
## The host's peer id as the server said it, 0 for none.
var _host := 0
## Server: what "lobby.changed" was last told, and the settings of mods it went by.
var _told := 0
var _seen_settings := 0


func _init() -> void:
	name = "Lobby"


## `p_world` is the server's match, which this lobby holds back while it is open.
func setup_server(p_world: World, p_settings: MatchSettings, p_enabled: bool, p_secret: String = "") -> void:
	world = p_world
	settings = p_settings
	enabled = p_enabled
	open = p_enabled
	host_secret = p_secret
	server_packs_off = p_settings.packs_off.duplicate()
	world.lobby = self
	apply_settings()
	Net.peer_left.connect(leave)


func _physics_process(delta: float) -> void:
	# A mode's option is changed past the lobby (ModSettings): say so.
	if world != null and open and _seen_settings != ModSettings.revision:
		_tell_hooks()
	if world == null or not open or countdown <= 0.0:
		return
	countdown -= delta
	if countdown <= 0.0:
		start()


## True while the match must not advance: the lobby is open, or nobody has entered the started run yet.
func holds_run() -> bool:
	return open or (enabled and world.awaiting_players and world.players.is_empty())


## A connected player arrives. With the lobby closed they go straight into the World.
## `packs_off`: the packs of cards they leave out, as their game says (checked: it comes from a client).
func join(peer: int, character: String, secret: String = "", packs_off: Variant = []) -> void:
	if not Net.accepted_peers.has(peer) or members.has(peer):
		return
	members[peer] = {"character": _played_character(peer, character), "ready": false,
		"host": host_secret != "" and secret == host_secret, "team": "", "picked": false,
		"packs_off": RunOptions.clean({"packs_off": packs_off}).packs_off}
	_send_host()
	if open:
		_evaluate()
	else:
		_send_start(peer)


func leave(peer: int, _player_name: String = "") -> void:
	if not members.erase(peer):
		return
	_send_host()
	# Everybody gone between the countdown and the first one's entering: there is no run to come back to.
	if members.is_empty() and not open and holds_run():
		open = true
		world.awaiting_players = false
	if open:
		_evaluate()


func set_ready(peer: int, ready: bool) -> void:
	if not open or not members.has(peer) or members[peer].ready == ready:
		return
	members[peer].ready = ready
	_evaluate()


func set_character(peer: int, character: String) -> void:
	if not members.has(peer):
		return
	members[peer].character = _played_character(peer, character)
	if open:
		_broadcast()


## A player chooses the packs of cards they leave out, until the run starts. False: refused. Unknown packs and those
## nobody can leave out are dropped. One who comes back to a saved run plays it with the packs they had (packs_of).
func set_packs(peer: int, packs_off: Variant) -> bool:
	if not open or not members.has(peer):
		return false
	members[peer].packs_off = RunOptions.clean({"packs_off": packs_off}).packs_off
	_broadcast()
	return true


## The packs `peer` leaves out for themself: those they had when they left this run (a saved run too), else those they
## chose.
func packs_of(peer: int) -> Array:
	var saved: Dictionary = _left_behind(peer)
	if saved.has("packs_off"):
		return saved.packs_off
	return members[peer].get("packs_off", []) if members.has(peer) else []


## A player picks a team, in a mode whose "team_choice" is "pick". False: refused.
func set_team(peer: int, team: String) -> bool:
	if not open or not members.has(peer) or GameModeDef.now().team_choice != "pick" or team not in Teams.of_mode():
		return false
	members[peer].team = team
	members[peer].picked = true
	_broadcast()
	return true


## Deals everybody into the mode's teams (Teams.deal), while the lobby is open.
func _deal() -> void:
	if open:
		Teams.deal(Teams.of_mode(), members, GameModeDef.now().team_choice != "pick")


## The host changes settings. False: refused (not the host, or the lobby is closed).
func change_settings(peer: int, values: Dictionary) -> bool:
	if not open or not members.has(peer) or not members[peer].host:
		print("[server] refused a change of settings by peer %d" % peer)
		return false
	# What the server leaves out for everybody was settled as it started.
	if values.has("packs_off"):
		print("[server] refused to change the packs left out for everybody, asked by peer %d" % peer)
		return false
	if _resumed():
		return false
	var asked := world.unlocks.filter_settings(values, settings.modifiers)
	# The story takes no modifiers: a change of them there is dropped, those chosen for a trial wait.
	var mode: Variant = asked.get("mode")
	if not GameModeDef.takes_modifiers(mode if mode is String and Content.modes.has(mode) else settings.mode):
		asked.erase("modifiers")
	settings.merge(asked)
	apply_settings()
	_broadcast()
	return true


## Puts the settings, after the mods' say, into effect.
func apply_settings() -> void:
	settings.apply_hooks()
	if _resumed():
		settings.merge(world.keeper.run_settings())
	world.apply_settings(settings)
	Net.player_limit = settings.max_players


## Everybody was ready long enough: the run begins.
func start() -> void:
	_deal()
	open = false
	countdown = 0.0
	world.awaiting_players = true
	print("[server] lobby: the run starts")
	# A saved run goes on from the level it was saved on.
	var next := world.stages.info if _resumed() else world.stages.choose("run")
	var other := not world.stages.is_current(next)
	if other:
		world.stages.info = next
	for peer: int in members:
		members[peer].ready = false
		_send_start(peer)
	if other:
		world.stages.begin(next)


## The match is over and someone asked for the lobby: everybody goes back to it.
func reopen() -> void:
	if not enabled:
		return
	for peer: int in members:
		var p: Player = world.players.get(peer)
		if p:
			members[peer].character = p.character
		members[peer].ready = false
	world.remove_players()
	open = true
	countdown = 0.0
	# A saved run's list of packs left out for everybody ended with it: nobody could switch them back on.
	if not _resumed() and settings.packs_off != server_packs_off:
		settings.packs_off = server_packs_off.duplicate()
		apply_settings()
	print("[server] back to the lobby")
	_broadcast()


## Tells everybody the state again: something in it changed past the lobby (what somebody wears).
func refresh() -> void:
	if open:
		_broadcast()


## Starts or cancels the countdown as readiness demands, and tells everybody.
func _evaluate() -> void:
	var all_ready := not members.is_empty() and members.values().all(func(m: Dictionary) -> bool: return m.ready)
	if not all_ready:
		countdown = 0.0
	elif countdown <= 0.0:
		if countdown_length <= 0.0:
			start()
			return
		countdown = countdown_length
	_broadcast()


func current_state() -> Dictionary:
	var list: Array = []
	for peer: int in members:
		var m: Dictionary = members[peer]
		var row := [peer, Net.accepted_peers.get(peer, "?"), m.character, m.ready, m.host]
		# A sixth entry only in a mode with teams.
		if m.get("team", "") != "":
			row.append(m.team)
		list.append(row)
	var shown := settings.to_dict()
	shown.modifiers = settings.run_options().modifiers
	var out := {"open": open, "countdown": countdown, "settings": shown,
		"host_known": host_secret != "", "members": list, "resumed": _resumed()}
	# Only those who wear something of their own: everybody else is in the usual colours.
	var skins := {}
	if world.unlocks != null:
		for peer: int in members:
			var skin := world.unlocks.skin_for(peer, members[peer].character)
			if skin != "":
				skins[peer] = skin
	if not skins.is_empty():
		out.skins = skins
	# Whom a pack is off for, and who cannot change that: they go on with a saved run.
	var packs := {}
	var held: Array = []
	for peer: int in members:
		if not packs_of(peer).is_empty():
			packs[peer] = packs_of(peer)
		if _left_behind(peer).has("packs_off"):
			held.append(peer)
	if not packs.is_empty():
		out.packs = packs
	if not held.is_empty():
		out.held_packs = held
	return out


## A saved run waits in the lobby or is being played: its settings are not to be changed.
func _resumed() -> bool:
	return world.keeper != null and world.keeper.resuming


## Whom `peer` will play: who they were when they left this run (a saved run too), else whom they picked.
func _played_character(peer: int, picked: String) -> String:
	var saved: Dictionary = _left_behind(peer)
	if saved.has("character"):
		return _known_character(str(saved.character))
	var def := Content.character(picked)
	return def.id if def and def.selectable else ""


## What `peer` left behind in this run (World.saved_players), {} if they are new to it.
func _left_behind(peer: int) -> Dictionary:
	return world.saved_players.get(Net.accepted_peers.get(peer, ""), {}) if world else {}


func _known_character(id: String) -> String:
	var def := Content.character(id)
	return def.id if def else ""


## False for a peer that is gone (and in tests without a network). When several drop at once, ENet has let go of the
## others before Godot has said so: sending to one of those is an engine error.
func _connected(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	return enet != null and peer in multiplayer.get_peers() \
		and enet.get_peer(peer).get_state() == ENetPacketPeer.STATE_CONNECTED


func _broadcast() -> void:
	_deal()
	var now := current_state()
	for peer: int in members:
		if _connected(peer):
			_s_state.rpc_id(peer, now)
	_tell_hooks()


## The host's peer id, 0 without one. A client knows it from the server.
func host_peer() -> int:
	for peer: int in members:
		if members[peer].host:
			return peer
	return _host


func _send_host() -> void:
	var host := host_peer()
	for peer: int in members:
		if _connected(peer):
			_s_host.rpc_id(peer, host)


## "lobby.changed", when the mode, the difficulty, the mode's options or the players differ from what it last was.
func _tell_hooks() -> void:
	_seen_settings = ModSettings.revision
	if world == null or not open or not Hooks.has_handlers("lobby.changed"):
		_told = 0
		return
	var options := {}
	var mode: GameModeDef = Content.modes.get(settings.mode)
	for key: String in (mode.options if mode else []):
		options[key] = ModSettings.value(key)
	var list: Array = []
	for peer: int in members:
		var m: Dictionary = members[peer]
		list.append({"peer": peer, "name": Net.accepted_peers.get(peer, "?"), "character": m.character,
			"ready": m.ready, "host": m.host, "team": m.get("team", "")})
	var now := [settings.mode, settings.difficulty, options, list].hash()
	if now == _told:
		return
	_told = now
	Hooks.emit("lobby.changed", {"world": world, "mode": settings.mode, "difficulty": settings.difficulty,
		"options": options, "players": list})


func _send_start(peer: int) -> void:
	if _connected(peer):
		world.allow_loading(peer)
		_s_start.rpc_id(peer, world.stages.info)


# === RPC: client -> server ===================================================

@rpc("any_peer", "reliable")
func _c_join(character: String, secret: String, packs_off: Variant) -> void:
	if world == null:
		return
	var peer := multiplayer.get_remote_sender_id()
	if Net.accepted_peers.has(peer):
		world.limit_timeout(peer)
		join(peer, character, secret, packs_off)


@rpc("any_peer", "reliable")
func _c_set_ready(ready: bool) -> void:
	if world:
		set_ready(multiplayer.get_remote_sender_id(), ready)


@rpc("any_peer", "reliable")
func _c_set_character(character: String) -> void:
	if world:
		set_character(multiplayer.get_remote_sender_id(), character)


@rpc("any_peer", "reliable")
func _c_set_packs(packs_off: Variant) -> void:
	if world:
		set_packs(multiplayer.get_remote_sender_id(), packs_off)


@rpc("any_peer", "reliable")
func _c_set_team(team: String) -> void:
	if world:
		set_team(multiplayer.get_remote_sender_id(), team)


@rpc("any_peer", "reliable")
func _c_set_settings(values: Dictionary) -> void:
	if world:
		change_settings(multiplayer.get_remote_sender_id(), values)


# === Client ==================================================================

func send_join(character: String, secret: String, packs_off: Array = []) -> void:
	_c_join.rpc_id(1, character, secret, packs_off)
	ModSettings.send()  # after the join, on the same channel: the server knows by then whether this is its host


func send_ready(ready: bool) -> void:
	_c_set_ready.rpc_id(1, ready)


func send_character(character: String) -> void:
	_c_set_character.rpc_id(1, character)


func send_packs(packs_off: Array) -> void:
	_c_set_packs.rpc_id(1, packs_off)


func send_team(team: String) -> void:
	_c_set_team.rpc_id(1, team)


func send_settings(values: Dictionary) -> void:
	_c_set_settings.rpc_id(1, values)


## This player's row in `state`, or an empty array.
func own_row() -> Array:
	for row: Array in state.get("members", []):
		if row[0] == multiplayer.get_unique_id():
			return row
	return []


@rpc("authority", "reliable")
func _s_host(peer: int) -> void:
	_host = peer


@rpc("authority", "reliable")
func _s_state(p_state: Dictionary) -> void:
	state = p_state
	state_changed.emit(state)


@rpc("authority", "reliable")
func _s_start(info: Dictionary) -> void:
	level_info = info
	start_requested.emit()
