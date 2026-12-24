class_name PauseHolds
extends Node
## Pauses held by mods (World.set_pause), beside the players' own. The match stands while anybody holds it: a player's
## unpause does not end a mod's hold, and a mod releasing its hold does not end a player's pause. Nothing can leave a
## match stuck: the holds go with the run, with the last player and with a mod reload, and the host (or anyone on a
## server without a host) lifts them with the pause key.
##
## It sits at /root/Main/World/Holds on the server and on clients and carries their RPC.

var world: World
## Server: source -> the reason's translation key ("" for none). A client: what the server last said, the same way.
var holds: Dictionary = {}
## Server: a player (or a lost connection) has paused, whatever the mods hold.
var player_paused := false
## Server: who was cut off and is waited for, name -> true. Their return ends the pause their leaving set; one
## somebody asked for has nobody here and stays.
var awaited: Dictionary = {}


func _init() -> void:
	name = "Holds"


func _ready() -> void:
	world = get_parent() as World


func holding() -> bool:
	return not holds.is_empty()


## Server: `source` holds the match or lets it go. False: nothing changed, or there is no run to hold.
func set_hold(source: String, on: bool, reason_key: String = "") -> bool:
	if not world.is_server or source == "":
		return false
	if on:
		if world.run_over or world.players.is_empty():
			return false
		holds[source] = reason_key
		if not world.paused:
			world.paused = true
			world.pause_by = ""
			world.pause_disconnect = false
			world.resume_in = 0.0
		print("[server] paused by the mod source %s" % source)
		_tell()
		return true
	if not holds.erase(source):
		return false
	_go_on_if_free()
	return true


## Server: the pause key of `peer` wants the match to go on: the host's (anyone's without a host) ends the mods' holds.
func lift(peer: int) -> void:
	var host := world.host_peer()
	if holds.is_empty() or (host != 0 and host != peer):
		return
	print("[server] the mods' pause lifted by peer %d: %s" % [peer, ", ".join(holds.keys())])
	holds.clear()
	_go_on_if_free()


## Server: every hold is gone and the match goes on, unless a player has it paused.
func release_all() -> void:
	if holds.is_empty():
		return
	holds.clear()
	_go_on_if_free()


## A new run, or the lobby: forgets everything without a word to the clients (the caller tells them).
func forget() -> void:
	holds.clear()
	awaited.clear()
	player_paused = false


## Server: `pname` of the run is gone, and the match is about to pause for them.
func cut(pname: String) -> void:
	var asked := world.paused and player_paused and world.resume_in <= 0.0 and awaited.is_empty()
	if not asked:
		awaited[pname] = true


## Server: `pname` is back. True: nobody else is waited for, so the pause their leaving set may end.
func came_back(pname: String) -> bool:
	return awaited.erase(pname) and awaited.is_empty()


## Server: what `peers` are to know of the holds. World sends it with every word about the pause.
func send(peers: Array) -> void:
	for peer: int in peers:
		if world._reachable(peer):
			_s_holds.rpc_id(peer, holds)


## Client: the line of the pause menu while a mod holds the match and no player does; "" otherwise.
func note(host: bool) -> String:
	if holds.is_empty():
		return ""
	var reason := ""
	for key: String in holds.values():
		if key != "":
			reason = tr(key)
			break
	var text := reason if reason != "" else tr("PAUSE_BY_MOD")
	if host:
		text += "\n" + tr("PAUSE_HOLDS_LIFT") % [", ".join(holds.keys()), Binds.hint("pause")]
	return text


## Client: the reason to show across the screen, "" for none.
func reason_text() -> String:
	for key: String in holds.values():
		if key != "":
			return tr(key)
	return ""


func _go_on_if_free() -> void:
	# A countdown under way ends the pause by itself (World._tick_paused).
	var free := holds.is_empty() and not player_paused and world.paused and world.resume_in <= 0.0
	if free:
		world.paused = false
		print("[server] resumed")
	_tell()
	if free:
		world._end_run_if_nobody_alive()


func _tell() -> void:
	world._send_pause(world.ready_peers.keys())


@rpc("authority", "reliable")
func _s_holds(p_holds: Dictionary) -> void:
	holds = p_holds
