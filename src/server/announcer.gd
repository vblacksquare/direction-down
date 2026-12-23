class_name Announcer
extends Node
## The server's answer to "who is there?" (Discovery): its name, players, mode, level, mods. Off with the setting
## "announce": false of server.cfg or --no-announce. Questions are few from one address and few in all, so it can't
## be made to talk at will.

## Addresses remembered by the limit before it starts over.
const MAX_CALLERS := 512
## Packets looked at in one frame; the rest wait.
const PER_FRAME := 32

## func() -> Dictionary: what to say now.
var info := Callable()
## The port it listens on, -1 when it does not.
var port := -1
var _socket := PacketPeerUDP.new()
var _each := RateLimit.new(8.0, 2.0)
var _all := RateLimit.new(60.0, 30.0)
var _callers: Dictionary = {}


func _init(p_info: Callable = Callable()) -> void:
	name = "Announcer"
	info = p_info


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## What the game server says of itself. Hook "server.announce" {info} lets mods change it, within what
## Discovery.read_reply takes.
static func describe(id: String, game_port: int, settings: MatchSettings, world: World, lobby: Lobby) -> Dictionary:
	var host := ""
	for peer: int in lobby.members:
		if lobby.members[peer].host:
			host = str(Net.accepted_peers.get(peer, ""))
	var info := {"id": id, "port": game_port, "name": settings.server_name, "host": host,
		"players": Net.accepted_peers.size(), "max": settings.max_players, "mode": settings.mode,
		"stage": 0 if lobby.open else int(world.stages.info.get("stage", 0)) + 1,
		"difficulty": snappedf(world.difficulty, 0.1), "lobby": lobby.open,
		"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"protocol": Net.protocol_id(), "mods": Mods.network_signature()}
	if Hooks.has_handlers("server.announce"):
		Hooks.emit("server.announce", {"world": world, "info": info})
	return info


## Listens on the first free port of the range. False if there is none.
func start() -> bool:
	for p: int in Discovery.ports():
		if _socket.bind(p, "0.0.0.0") == OK:
			port = p
			return true
	return false


func stop() -> void:
	_socket.close()
	port = -1


## The answer to a packet from `ip`, empty for none.
func answer(packet: PackedByteArray, ip: String, now := -1) -> PackedByteArray:
	var nonce := Discovery.read_query(packet)
	if nonce < 0 or not info.is_valid():
		return PackedByteArray()
	if _callers.size() >= MAX_CALLERS and not _callers.has(ip):
		_callers.clear()
		_each = RateLimit.new(8.0, 2.0)
	_callers[ip] = true
	if not _each.allow(ip, now) or not _all.allow(0, now):
		return PackedByteArray()
	return Discovery.reply(nonce, info.call())


func _process(_delta: float) -> void:
	if port < 0:
		return
	for i in PER_FRAME:
		if _socket.get_available_packet_count() == 0:
			return
		var packet := _socket.get_packet()
		var ip := _socket.get_packet_ip()
		var from := _socket.get_packet_port()
		var out := answer(packet, ip)
		if not out.is_empty() and from > 0 and _socket.set_dest_address(ip, from) == OK:
			_socket.put_packet(out)


func _exit_tree() -> void:
	stop()
