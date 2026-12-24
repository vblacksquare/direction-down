class_name LocalNetwork
## macOS asks the player before a program may send anything into the local network, a VPN among them, and until then drops
## what it sends. To ENet that looks like a server that does not answer.

## Privacy & Security, where the player allows it under Local Network. (That list has no address of its own.)
const SETTINGS := "x-apple.systempreferences:com.apple.preference.security?Privacy"
## Nobody answers there (discard).
const PORT := 9


## Whether the system keeps this game out of every local network this computer is in. `send`: ip -> Error, for tests.
static func refused(local: PackedStringArray = IP.get_local_addresses(), send: Callable = Callable()) -> bool:
	if send.is_null():
		if OS.get_name() != "macOS":
			return false
		var socket := PacketPeerUDP.new()
		if socket.bind(0, "0.0.0.0") != OK:
			return false
		socket.set_broadcast_enabled(true)
		send = func(ip: String) -> Error:
			socket.set_dest_address(ip, PORT)
			return socket.put_packet(PackedByteArray([0]))
	# To everybody in a network: one computer that is off does not look like a network that is shut.
	var tried := false
	for ip in ServerFinder.broadcast_addresses(local):
		if ip.begins_with("127.") or ip == "255.255.255.255":
			continue
		if send.call(ip) == OK:
			return false
		tried = true
	return tried
