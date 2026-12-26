extends Node
## Command-line arguments, ENet connection, the join handshake (protocol + modpack check)
## and launching the local server process.
##
## Arguments go after "--", as --key=value or --flag:
##   --server --port=27015 --max-players=8 --seed=123 --max-enemies=300 --local
##   --connect=127.0.0.1:27015 --name=Denis --bot --quit-after-sec=60 --mods-dir=/path
##   --config=/path/server.cfg --mods-cfg=/path/mods.cfg --profile=/path/profile.json --mod-set=id,id --accept-mods
##   --mods-api=http://127.0.0.1:8000 (instead of https://api.github.com) --menu=mods
##   --no-lobby --lobby-countdown=3 --friendly-fire[=false] --bot-to-lobby --server-name=NAME --no-announce
##   --servers=/path/servers.cfg --start-planet=ID (for developers: runs begin on that planet)

const PROTOCOL := 20
const DEFAULT_PORT := 27015
## Range scanned for a free UDP port when the menu starts its own server.
const LOCAL_PORT_FIRST := 27100
const LOCAL_PORT_LAST := 27999
## How the game hands its local server the host's secret. Not an argument: those are visible to other users.
const HOST_SECRET_ENV := "DD_HOST_SECRET"
## The longest a leaving game waits for its goodbye to reach the server.
const GOODBYE_MSEC := 300

signal welcomed(info: Dictionary)
## details is filled for REJECT_MODS: {"required": ["id@version"], "modpack": [entry]}.
signal rejected(reason: String, details: Dictionary)
signal connection_failed
signal server_lost
## Server only: a peer passed the handshake / disconnected after passing it.
signal peer_accepted(peer_id: int, player_name: String)
signal peer_left(peer_id: int, player_name: String)

var args: Dictionary = {}
var player_name := "Player"
var local_server_pid := -1
var _local_server_port := 0
var _local_secret := ""
## Held while this game is the owner of its local server (see LocalServerRecord).
var _owner_lock := TCPServer.new()
## Server only: sent to every accepted client.
var server_info: Dictionary = {}
## Server only: the handshake refuses more players than this (0: no limit but ENet's).
var player_limit := 0
## Server only: peer id -> player name, for peers that passed the handshake.
var accepted_peers: Dictionary = {}
## Server only, while peer_left is emitted: that player said goodbye. False: its game crashed or the line
## went dead.
var left_on_purpose := false
## Server only: peers that said goodbye and are still connected.
var _leaving: Dictionary = {}


func _ready() -> void:
	args = Boot.parse_args(OS.get_cmdline_user_args())
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(func() -> void: connection_failed.emit())
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func arg(key: String, default: String = "") -> String:
	return args.get(key, default)


func has_arg(key: String) -> bool:
	return args.has(key)


func start_server(port: int, max_players: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_players)
	if err != OK:
		return err
	# Clients only talk to the server. With the relay on, Godot also tells every client about
	# the others, and fails to send that to one that left in the same network poll.
	(multiplayer as SceneMultiplayer).server_relay = false
	_compress(peer)
	multiplayer.multiplayer_peer = peer
	return OK


func connect_to(host: String, port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		return err
	_compress(peer)
	multiplayer.multiplayer_peer = peer
	return OK


## Both ends of a connection have to agree on this, or neither understands the other.
func _compress(peer: ENetMultiplayerPeer) -> void:
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)


func disconnect_from_server() -> void:
	_say_goodbye()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null


## Tells the server that the connection about to close is closed on purpose.
func _say_goodbye() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or multiplayer.is_server() \
			or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_tell_goodbye.rpc_id(1)
	# Closing at once would lose it: ENet drops what it has not handed over once the disconnect is in. So
	# disconnect after it has arrived, and serve the connection until then, not for long.
	var server := peer.get_peer(1)
	server.peer_disconnect_later()
	var deadline := Time.get_ticks_msec() + GOODBYE_MSEC
	while server.get_state() != ENetPacketPeer.STATE_DISCONNECTED and Time.get_ticks_msec() < deadline:
		peer.host.service(5)


## A game that quits, by whichever way, is leaving on purpose too.
func _exit_tree() -> void:
	_say_goodbye()


## What the handshake compares: PROTOCOL plus a hash of the replicated layouts, so a build with a different
## layout is refused with REJECT_PROTOCOL instead of failing on every snapshot.
static func protocol_id() -> int:
	return hash([PROTOCOL, NetConst.FRAME_SIZE, PlayerMotor.layout_signature()])


## A UDP port nothing listens on, or -1. Probes by binding a throwaway ENet host, which fails
## when the port is taken; the range starts at a random offset so two menus rarely pick the same one.
func find_free_port() -> int:
	var count := LOCAL_PORT_LAST - LOCAL_PORT_FIRST + 1
	var start := randi() % count
	for i in count:
		var port := LOCAL_PORT_FIRST + (start + i) % count
		var probe := ENetMultiplayerPeer.new()
		if probe.create_server(port, 1) == OK:
			probe.close()
			return port
	return -1


## Starts the dedicated server as a separate headless process of the same executable.
## It keeps running if this client crashes; it exits by itself once nobody is connected.
func launch_local_server(port: int, more: PackedStringArray = []) -> bool:
	var exe := OS.get_executable_path()
	var a := PackedStringArray()
	if OS.has_feature("editor"):
		a.append_array(["--path", ProjectSettings.globalize_path("res://")])
	a.append_array(["--headless", "--", "--server", "--local", "--port=%d" % port])
	a.append("--invulnerable")  # TEMP: players don't die in local games while enemies are being tuned.
	for key in ["mods-dir", "mods-cfg", "mod-set", ModSet.BROKEN_ARG, "config", "no-lobby", "lobby-countdown", "max-players",
			"max-enemies", "friendly-fire", "mode", "difficulty", "modifiers", "packs-off", "server-name", "no-announce", "mod-dev",
			"mod-setting", "run-save", "continue", "start-planet", ModStart.SKIP_ARG]:
		if has_arg(key):
			a.append("--%s=%s" % [key, arg(key)])
	a.append_array(more)
	_local_secret = Crypto.new().generate_random_bytes(16).hex_encode()
	_local_server_port = port
	OS.set_environment(HOST_SECRET_ENV, _local_secret)
	local_server_pid = OS.create_process(exe, a)
	OS.unset_environment(HOST_SECRET_ENV)
	if local_server_pid <= 0:
		return false
	_record_local_server()
	return true


## The secret that makes this player the host of the server at `address`: only for the server this game
## started itself, never sent anywhere else. That includes one started by an earlier run of the game that
## crashed: `info`, what the server said on joining, must show it is that very server.
func host_secret_for(address: String, info: Dictionary = {}) -> String:
	if local_server_pid > 0 and address == "127.0.0.1:%d" % _local_server_port:
		return _local_secret
	if not address.begins_with("127.0.0.1:"):
		return ""
	var record := LocalServerRecord.orphan(int(address.get_slice(":", 1)))
	if record.is_empty() or String(record.secret).sha256_text() != info.get("host_id", ""):
		return ""
	local_server_pid = record.server_pid
	_local_server_port = record.port
	_local_secret = record.secret
	_record_local_server()
	return _local_secret


## Whether the local server this game started is still there.
func local_server_running() -> bool:
	return local_server_pid > 0 and OS.is_process_running(local_server_pid)


func local_address() -> String:
	return "127.0.0.1:%d" % _local_server_port


func stop_local_server() -> void:
	if local_server_pid > 0:
		OS.kill(local_server_pid)
		# Stopped on purpose: if it was still starting its mods, that is no start that hung (ModStart).
		ModStart.forget_local_server(local_server_pid)
		local_server_pid = -1
		LocalServerRecord.remove(_local_server_port)


func _record_local_server() -> void:
	if not _owner_lock.is_listening():
		_owner_lock.listen(0, "127.0.0.1")
	LocalServerRecord.save({"port": _local_server_port, "server_pid": local_server_pid,
		"secret": _local_secret, "lock_port": _owner_lock.get_local_port()})


## Starts a new client process with the same arguments plus `overrides`; the caller then quits.
## Needed because mounted mod packs cannot be unmounted or reloaded.
func restart_client(overrides: Dictionary) -> bool:
	return OS.create_process(OS.get_executable_path(), restart_args(overrides)) > 0


## The command line restart_client starts with.
func restart_args(overrides: Dictionary) -> PackedStringArray:
	var a := PackedStringArray()
	if OS.has_feature("editor"):
		a.append_array(["--path", ProjectSettings.globalize_path("res://")])
	if DisplayServer.get_name() == "headless":
		a.append("--headless")
	a.append("--")
	var merged := args.duplicate()
	merged.merge(overrides, true)
	# Restarting into a server's mods: a start without mods (ModStart) ends here, or none of them would run.
	if overrides.has("mod-set"):
		merged.erase(ModStart.SKIP_ARG)
	for key: String in merged:
		a.append("--%s=%s" % [key, merged[key]])
	return a


# --- Handshake -------------------------------------------------------------

func _on_connected_to_server() -> void:
	_c_hello.rpc_id(1, protocol_id(), player_name, Mods.network_signature())


func _on_server_disconnected() -> void:
	multiplayer.multiplayer_peer = null
	server_lost.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	var said_goodbye := _leaving.erase(peer_id)
	if accepted_peers.has(peer_id):
		left_on_purpose = said_goodbye
		var pname: String = accepted_peers[peer_id]
		accepted_peers.erase(peer_id)
		ModMessages.forget(peer_id)
		peer_left.emit(peer_id, pname)


## Named to sort after the handshake's RPCs: Godot numbers them by name, and a build of another protocol
## must still be told so.
@rpc("any_peer", "reliable")
func _tell_goodbye() -> void:
	if multiplayer.is_server():
		_leaving[multiplayer.get_remote_sender_id()] = true


## A message of a mod (ModMessages), either way. Sorts after the handshake's RPCs, like _tell_goodbye.
@rpc("any_peer", "reliable")
func _to_mod(mod_id: String, message: String, data: Variant) -> void:
	var from := multiplayer.get_remote_sender_id()
	if multiplayer.is_server():
		if accepted_peers.has(from):
			ModMessages.from_client(from, mod_id, message, data)
	elif from == 1:
		ModMessages.from_server(mod_id, message, data)


## Sends a mod's message to `peer`, 1 for the server. False if there is no connection to it.
func send_to_mod(peer: int, mod_id: String, message: String, data: Variant) -> bool:
	var line := multiplayer.multiplayer_peer
	if line == null or line is OfflineMultiplayerPeer \
			or line.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or peer not in multiplayer.get_peers():
		return false
	# ENet may have dropped a peer that Godot has not reported yet: two leaving at once, one is told of the other.
	if line is ENetMultiplayerPeer and (line as ENetMultiplayerPeer).get_peer(peer).get_state() != ENetPacketPeer.STATE_CONNECTED:
		return false
	_to_mod.rpc_id(peer, mod_id, message, data)
	return true


@rpc("any_peer", "reliable")
func _c_hello(protocol: int, p_name: String, mod_signature: Array) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	# One hello a connection: another would rename a player who is already in, and names key saved state.
	if accepted_peers.has(peer):
		return
	var reason := ""
	var details := {}
	if protocol != protocol_id():
		reason = "REJECT_PROTOCOL"
	elif server_info.has("refuse"):
		reason = server_info.refuse
	elif player_limit > 0 and accepted_peers.size() >= player_limit:
		reason = "REJECT_FULL"
	else:
		var ours := Mods.network_signature()
		var missing := ours.filter(func(s: String) -> bool: return s not in mod_signature)
		var extra := mod_signature.filter(func(s: Variant) -> bool: return s not in ours)
		if not missing.is_empty() or not extra.is_empty():
			reason = "REJECT_MODS|%s|%s" % [", ".join(missing), ", ".join(extra)]
			details = {"required": ours, "modpack": server_info.get("modpack", [])}
	if reason != "":
		print("[net] rejected peer %d: %s" % [peer, reason])
		_s_reject.rpc_id(peer, reason, details)
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer and peer in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(peer))
		return
	var pname := _unique_name(p_name.strip_edges().left(24))
	accepted_peers[peer] = pname
	print("[net] peer %d joined as %s" % [peer, pname])
	_s_welcome.rpc_id(peer, server_info)
	peer_accepted.emit(peer, pname)


@rpc("authority", "reliable")
func _s_welcome(info: Dictionary) -> void:
	welcomed.emit(info)


@rpc("authority", "reliable")
func _s_reject(reason: String, details: Dictionary) -> void:
	rejected.emit(reason, details)


func _unique_name(wanted: String) -> String:
	if wanted == "":
		wanted = "Player"
	var taken: Array = accepted_peers.values()
	var n := wanted
	var i := 2
	while n in taken:
		n = "%s%d" % [wanted, i]
		i += 1
	return n
