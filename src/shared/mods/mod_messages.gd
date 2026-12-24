class_name ModMessages
## Messages of mods between the server and the clients (ModApi.send_*, receive_*): reliable and in order, unlike
## World.push_event, so they fit game state and requests. Net carries them; a message names the mod it is for.
## What a client sends is checked for size and number only: whether the player may ask for it is up to the mod.

## Largest message, bytes as Godot encodes them.
const MAX_BYTES := 16384
## Messages a second one client may send; more are dropped.
const MAX_PER_SECOND := 60

## The match under way in this process, null in the menu and the lobby of a client. World sets it.
static var world: World
## "server" or "client" -> {"mod id/name": Callable}
static var _handlers := {"server": {}, "client": {}}
## Peer id -> [second, messages in it].
static var _counts: Dictionary = {}
static var _warned: Dictionary = {}


static func receive(on_side: String, mod_id: String, name: String, handler: Callable) -> void:
	_handlers[on_side][_key(mod_id, name)] = handler


## False if the data is too large to send.
static func fits(mod_id: String, name: String, data: Variant) -> bool:
	var size := var_to_bytes(data).size()
	if size <= MAX_BYTES:
		return true
	push_error("[mods] %s: message %s is %d bytes, the most is %d: not sent" % [mod_id, name, size, MAX_BYTES])
	return false


## Server: a message of the client `peer`.
static func from_client(peer: int, mod_id: String, name: String, data: Variant) -> void:
	var now := Time.get_ticks_msec() / 1000
	var count: Array = _counts.get(peer, [now, 0])
	if count[0] != now:
		count = [now, 0]
	count[1] += 1
	_counts[peer] = count
	if count[1] > MAX_PER_SECOND:
		_warn_once("flood %d" % peer, "peer %d sends more than %d messages a second: the rest is dropped" % [peer, MAX_PER_SECOND])
		return
	if var_to_bytes(data).size() > MAX_BYTES:
		_warn_once("size %d" % peer, "peer %d sent %s a message that is too large" % [peer, _key(mod_id, name)])
		return
	_deliver("server", mod_id, name, {"world": world, "player": {"kind": "player", "id": peer}, "data": data})


## Client: a message of the server.
static func from_server(mod_id: String, name: String, data: Variant) -> void:
	_deliver("client", mod_id, name, {"world": world, "data": data})


## Client: whether there is a server to send to.
static func client_connected() -> bool:
	var line := Net.multiplayer.multiplayer_peer
	return line != null and not line is OfflineMultiplayerPeer and not Net.multiplayer.is_server() \
		and line.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED



static func forget(peer: int) -> void:
	_counts.erase(peer)


static func clear() -> void:
	_handlers = {"server": {}, "client": {}}
	_counts.clear()
	_warned.clear()


static func _deliver(on_side: String, mod_id: String, name: String, ctx: Dictionary) -> void:
	var handler: Callable = _handlers[on_side].get(_key(mod_id, name), Callable())
	if handler.is_valid():
		var from := Time.get_ticks_usec() if ModProfiler.on else 0
		handler.call(ctx)
		if from > 0:
			ModProfiler.add(mod_id, "message " + name, Time.get_ticks_usec() - from)
	else:
		_warn_once(_key(mod_id, name).left(100), "nobody receives the message %s on the %s" % [_key(mod_id, name).left(100), on_side])


static func _warn_once(key: String, text: String) -> void:
	# Bounded: the names come over the network.
	if _warned.has(key) or _warned.size() >= 64:
		return
	_warned[key] = true
	push_warning("[mods] " + text)


static func _key(mod_id: String, name: String) -> String:
	return "%s/%s" % [mod_id, name]
