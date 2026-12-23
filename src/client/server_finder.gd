class_name ServerFinder
extends Node
## Asks who is there (Discovery): everybody in the local network, by broadcast, and by name the servers the player
## remembers. Only to those does anything leave the local network. Gathers what comes back for a short while.

signal changed
signal finished

const TIMEOUT := 1.5
## Servers of the local network kept at most.
const MAX_FOUND := 64

## Servers that answered from the local network: [{"address", "ping" (ms), and the fields of Discovery.read_reply}].
var lan: Array = []
## Remembered address -> {"state": "asking" | "answered" | "silent" | "unknown", "ping", "info"}.
var saved: Dictionary = {}
var asking := false
var _socket: PacketPeerUDP
var _nonce := 0
var _sent_at := 0
## Address -> resolver item of its host name.
var _resolving: Dictionary = {}
## "ip:port" -> remembered addresses that lead there.
var _wanted: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Asks again: the remembered `addresses` ("host:port"), and with `broadcast` the local network.
func refresh(addresses: Array, broadcast: bool = true) -> void:
	_stop()
	lan = []
	saved = {}
	_wanted = {}
	_socket = PacketPeerUDP.new()
	if _socket.bind(0, "0.0.0.0") != OK:
		_socket = null
		finished.emit()
		return
	_socket.set_broadcast_enabled(true)
	_nonce = randi() & 0x7fffffff
	_sent_at = Time.get_ticks_msec()
	asking = true
	for address: String in addresses:
		if saved.has(address):
			continue
		saved[address] = {"state": "asking", "ping": -1, "info": {}}
		var host := address.get_slice(":", 0)
		if host.is_valid_ip_address():
			_ask_saved(address, host)
		else:
			_resolving[address] = IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4)
	if broadcast:
		for ip in broadcast_addresses(IP.get_local_addresses()):
			_send(ip)
	changed.emit()


## Where a question to the whole local network goes: the broadcast addresses, and this computer itself.
static func broadcast_addresses(local: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray(["127.0.0.1", "255.255.255.255"])
	for ip in local:
		if not ":" in ip and not ip.begins_with("127.") and is_local(ip):
			var subnet := ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + ".255"
			if subnet not in out:
				out.append(subnet)
	return out


## An address of a local network or of this computer.
static func is_local(ip: String) -> bool:
	return ip.begins_with("127.") or ip.begins_with("10.") or ip.begins_with("192.168.") or ip.begins_with("169.254.") \
		or (ip.begins_with("172.") and int(ip.get_slice(".", 1)) >= 16 and int(ip.get_slice(".", 1)) <= 31)


func _ask_saved(address: String, ip: String) -> void:
	var key := "%s:%d" % [ip, int(address.get_slice(":", 1))]
	if not _wanted.has(key):
		_wanted[key] = []
	_wanted[key].append(address)
	_send(ip)


## The question to every port a server may listen on there.
func _send(ip: String) -> void:
	var packet := Discovery.query(_nonce)
	for port: int in Discovery.ports():
		if _socket.set_dest_address(ip, port) == OK:
			_socket.put_packet(packet)


## Takes one packet that came from `ip`.
func receive(packet: PackedByteArray, ip: String) -> void:
	var info := Discovery.read_reply(packet, _nonce)
	if info.is_empty():
		return
	var ping := Time.get_ticks_msec() - _sent_at
	var address := "%s:%d" % [ip, info.port]
	var news := false
	for wanted: String in _wanted.get(address, []):
		if saved[wanted].state != "answered":
			saved[wanted] = {"state": "answered", "ping": ping, "info": info}
			news = true
	if is_local(ip) and lan.size() < MAX_FOUND and not lan.any(func(s: Dictionary) -> bool:
			return s.address == address or (info.id != "" and s.id == info.id)):
		var server := info.duplicate()
		server.merge({"address": address, "ping": ping})
		lan.append(server)
		news = true
	if news:
		changed.emit()


func _process(_delta: float) -> void:
	if not asking:
		return
	for address: String in _resolving.keys():
		var item: int = _resolving[address]
		var status := IP.get_resolve_item_status(item)
		if status == IP.RESOLVER_STATUS_WAITING:
			continue
		var ip := IP.get_resolve_item_address(item) if status == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(item)
		_resolving.erase(address)
		if ip == "":
			saved[address].state = "unknown"
			changed.emit()
		else:
			_ask_saved(address, ip)
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		receive(packet, _socket.get_packet_ip())
	if Time.get_ticks_msec() - _sent_at >= TIMEOUT * 1000.0:
		for address: String in saved:
			if saved[address].state == "asking":
				saved[address].state = "silent"
		_stop()
		changed.emit()
		finished.emit()


func _stop() -> void:
	asking = false
	for item: int in _resolving.values():
		IP.erase_resolve_item(item)
	_resolving = {}
	if _socket:
		_socket.close()
		_socket = null


func _exit_tree() -> void:
	_stop()
